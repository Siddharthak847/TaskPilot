import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../logic/rules.dart';
import '../models/task.dart';
import '../state/task_store.dart';

/// Notification slots per task: id = nid * 16 + slot.
class Slot {
  static const pre = 0;
  static const alarm = 1;
  static const forgot = 2;
  static const firstNag = 3; // 3..6
  static const nagCount = 4;
}

const reviewId = 1;
const testId = 2;

/// iOS keeps at most 64 pending notifications per app; stay under it.
const maxPending = 60;

const _alarmChannel = AndroidNotificationChannel(
  'tether_alarms',
  'Alarms',
  description: 'Rings at the task time until you act on it',
  importance: Importance.max,
  audioAttributesUsage: AudioAttributesUsage.alarm,
);
const _checkerChannel = AndroidNotificationChannel(
  'tether_checker',
  'Forgotten tasks',
  description: 'Reminds you about tasks whose time has passed',
  importance: Importance.high,
);
const _headsUpChannel = AndroidNotificationChannel(
  'tether_headsup',
  'Heads-up before a task',
  description: 'A gentle note a few minutes before a task is due',
  importance: Importance.defaultImportance,
);
const _reviewChannel = AndroidNotificationChannel(
  'tether_review',
  'Evening check',
  description: 'A nightly summary of unfinished tasks',
  importance: Importance.defaultImportance,
);

const _darwinCategory = 'tether_task';

/// Runs in a background isolate when "Mark done" / "Snooze" is tapped on
/// Android while the app is closed. Must be a top-level function.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse r) async {
  DartPluginRegistrant.ensureInitialized();
  await NotificationService.instance.configureTimeZone();
  final store = TaskStore();
  await store.load();
  await store.handleNotificationAction(r.actionId, r.payload);
}

class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();

  final plugin = FlutterLocalNotificationsPlugin();
  bool _tzReady = false;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  IOSFlutterLocalNotificationsPlugin? get _ios =>
      plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  Future<void> configureTimeZone() async {
    if (_tzReady) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Unknown zone name on this device: fall back to UTC math, times stay correct
      // because we always convert from absolute instants.
      tz.setLocalLocation(tz.UTC);
    }
    _tzReady = true;
  }

  Future<void> init({required DidReceiveNotificationResponseCallback onResponse}) async {
    await configureTimeZone();
    final darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestSoundPermission: false,
      requestBadgePermission: false,
      notificationCategories: [
        DarwinNotificationCategory(_darwinCategory, actions: [
          DarwinNotificationAction.plain('done', 'Mark done',
              options: {DarwinNotificationActionOption.foreground}),
          DarwinNotificationAction.plain('snooze', 'Snooze 10 min',
              options: {DarwinNotificationActionOption.foreground}),
        ]),
      ],
    );
    await plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: darwin,
      ),
      onDidReceiveNotificationResponse: onResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
    final a = _android;
    if (a != null) {
      for (final c in [_alarmChannel, _checkerChannel, _headsUpChannel, _reviewChannel]) {
        await a.createNotificationChannel(c);
      }
    }
  }

  /// Asks for everything an alarm app needs. Safe to call repeatedly.
  Future<bool> requestPermissions() async {
    var granted = true;
    final a = _android;
    if (a != null) {
      granted = await a.requestNotificationsPermission() ?? false;
      if (await a.canScheduleExactNotifications() == false) {
        await a.requestExactAlarmsPermission();
      }
      await a.requestFullScreenIntentPermission();
    }
    final i = _ios;
    if (i != null) {
      granted = await i.requestPermissions(alert: true, sound: true, badge: true) ?? false;
    }
    return granted;
  }

  // ---------- details ----------

  String _channelId(String baseId, SavedSound? sound) =>
      sound?.contentUri != null ? '${baseId}_${sound!.id}' : baseId;

  Future<void> _ensureCustomChannel(
    AndroidNotificationChannel base,
    SavedSound? sound, {
    required AudioAttributesUsage usage,
  }) async {
    final a = _android;
    final uri = sound?.contentUri;
    if (a == null || uri == null) return;
    await a.createNotificationChannel(AndroidNotificationChannel(
      _channelId(base.id, sound),
      '${base.name} (${sound!.name})',
      description: base.description,
      importance: base.importance,
      audioAttributesUsage: usage,
      sound: UriAndroidNotificationSound(uri),
    ));
  }

  NotificationDetails _alarmDetails([SavedSound? sound]) {
    final uri = sound?.contentUri;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId(_alarmChannel.id, sound),
        _alarmChannel.name,
        channelDescription: _alarmChannel.description,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.alarm,
        fullScreenIntent: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        sound: uri != null ? UriAndroidNotificationSound(uri) : null,
        visibility: NotificationVisibility.public,
        // FLAG_INSISTENT (4): keep ringing until the user acts.
        additionalFlags: Int32List.fromList(const <int>[4]),
        actions: const [
          AndroidNotificationAction('done', 'Mark done'),
          AndroidNotificationAction('snooze', 'Snooze 10 min'),
        ],
      ),
      iOS: const DarwinNotificationDetails(
        categoryIdentifier: _darwinCategory,
        interruptionLevel: InterruptionLevel.timeSensitive,
        presentSound: true,
      ),
    );
  }

  NotificationDetails _checkerDetails([SavedSound? sound]) {
    final uri = sound?.contentUri;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId(_checkerChannel.id, sound),
        _checkerChannel.name,
        channelDescription: _checkerChannel.description,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        sound: uri != null ? UriAndroidNotificationSound(uri) : null,
        actions: const [
          AndroidNotificationAction('done', 'Mark done'),
          AndroidNotificationAction('snooze', 'Snooze 10 min'),
        ],
      ),
      iOS: const DarwinNotificationDetails(
        categoryIdentifier: _darwinCategory,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
  }

  NotificationDetails _simpleDetails(AndroidNotificationChannel c, [SavedSound? sound]) {
    final uri = sound?.contentUri;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId(c.id, sound),
        c.name,
        channelDescription: c.description,
        category: AndroidNotificationCategory.reminder,
        sound: uri != null ? UriAndroidNotificationSound(uri) : null,
      ),
      iOS: const DarwinNotificationDetails(),
    );
  }

  // ---------- scheduling ----------

  /// Rebuilds every pending notification from the current task list.
  /// Called after any change, so the OS always holds the truth.
  Future<void> sync(List<Task> tasks, Settings s) async {
    await configureTimeZone();
    final now = DateTime.now();
    final entries = <_Entry>[];
    void add(int id, DateTime at, String title, String body, NotificationDetails d, String payload) {
      if (at.isAfter(now.add(const Duration(seconds: 2)))) {
        entries.add(_Entry(id, at, title, body, d, payload));
      }
    }

    for (final t in tasks.where((t) => !t.done)) {
      final base = t.nid * 16;
      final alarmSound = s.effectiveAlarmSound(t);
      final reminderSound = s.effectiveReminderSound(t);
      await _ensureCustomChannel(_alarmChannel, alarmSound, usage: AudioAttributesUsage.alarm);
      await _ensureCustomChannel(_checkerChannel, reminderSound, usage: AudioAttributesUsage.notification);
      await _ensureCustomChannel(_headsUpChannel, reminderSound, usage: AudioAttributesUsage.notification);

      if (t.alarm && t.preMinutes > 0 && t.snoozeUntil == null) {
        add(base + Slot.pre, t.due.subtract(Duration(minutes: t.preMinutes)),
            'In ${t.preMinutes} min: ${t.title}', 'Due at ${clockText(t.due)}',
            _simpleDetails(_headsUpChannel, reminderSound), 'open|${t.id}');
      }
      if (t.alarm) {
        add(base + Slot.alarm, t.ringAt, '⏰ ${t.title}',
            t.notes.isNotEmpty ? t.notes : 'It\'s ${clockText(t.ringAt)}. Tap to open.',
            _alarmDetails(alarmSound), 'alarm|${t.id}');
      }
      final f = forgottenAt(t, s);
      add(base + Slot.forgot, f, 'Did you forget? ${t.title}',
          'It was due at ${clockText(t.ringAt)} and isn\'t marked done.',
          _checkerDetails(reminderSound), 'forgot|${t.id}');
      if (s.nagMinutes > 0) {
        for (var k = 1; k <= Slot.nagCount; k++) {
          add(base + Slot.firstNag + k - 1, f.add(Duration(minutes: s.nagMinutes * k)),
              'Still pending: ${t.title}', 'Mark it done or move it so it doesn\'t slip.',
              _checkerDetails(reminderSound), 'forgot|${t.id}');
        }
      }
    }

    // Evening check: today's if still ahead, else tomorrow's.
    var review = DateTime(now.year, now.month, now.day, s.reviewHour, s.reviewMinute);
    if (!review.isAfter(now)) review = review.add(const Duration(days: 1));
    final endOfReviewDay = startOfDay(review).add(const Duration(days: 1));
    final open = tasks.where((t) => !t.done && t.due.isBefore(endOfReviewDay)).length;
    add(reviewId, review, 'Evening check',
        open == 0 ? 'Open Tether to plan tomorrow.' : '$open task${open == 1 ? '' : 's'} still open today. Finish or move them.',
        _simpleDetails(_reviewChannel), 'review|');

    entries.sort((a, b) => a.at.compareTo(b.at));
    try {
      await plugin.cancelAllPendingNotifications();
      for (final e in entries.take(maxPending)) {
        await plugin.zonedSchedule(
          id: e.id,
          scheduledDate: tz.TZDateTime.from(e.at, tz.local),
          notificationDetails: e.details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          title: e.title,
          body: e.body,
          payload: e.payload,
        );
      }
    } catch (err) {
      debugPrint('Tether: notification sync failed: $err');
    }
  }

  /// Removes any shown notifications for a task (stops an insistent alarm).
  Future<void> dismissShown(Task t) async {
    final base = t.nid * 16;
    for (var slot = 0; slot < Slot.firstNag + Slot.nagCount; slot++) {
      await plugin.cancel(id: base + slot);
    }
  }

  Future<void> scheduleTestAlarm([Settings? settings]) async {
    await configureTimeZone();
    final sound = settings?.soundById(settings.alarmSoundId);
    await _ensureCustomChannel(_alarmChannel, sound, usage: AudioAttributesUsage.alarm);
    await plugin.zonedSchedule(
      id: testId,
      scheduledDate: tz.TZDateTime.now(tz.local).add(const Duration(seconds: 10)),
      notificationDetails: _alarmDetails(sound),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      title: '⏰ Test alarm',
      body: 'This is how Tether rings. Lock your phone to see the full-screen alarm.',
      payload: 'test|',
    );
  }
}

class _Entry {
  _Entry(this.id, this.at, this.title, this.body, this.details, this.payload);
  final int id;
  final DateTime at;
  final String title;
  final String body;
  final NotificationDetails details;
  final String payload;
}
