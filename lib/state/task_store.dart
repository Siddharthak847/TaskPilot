import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/rules.dart';
import '../models/task.dart';
import '../services/notifications.dart';

/// Single source of truth. Used by the UI and by the background
/// notification-action isolate (which constructs its own instance).
class TaskStore extends ChangeNotifier {
  static const _key = 'tether.v2';
  final _prefs = SharedPreferencesAsync();
  final _rand = Random();

  List<Task> tasks = [];
  Settings settings = Settings();
  int _nextNid = 1;
  bool seeded = false;
  DateTime lastSeen = DateTime.now();

  /// Tasks that became forgotten while the app was closed (shown once on open).
  List<Task> slippedWhileAway = [];

  /// Fires when an alarm comes due while the app is in the foreground.
  final ringStream = StreamController<Task>.broadcast();
  final Set<String> _rungInApp = {};
  Timer? _ticker;

  // ---------- persistence ----------

  Future<void> load() async {
    try {
      final raw = await _prefs.getString(_key);
      if (raw == null) return;
      final j = jsonDecode(raw) as Map<String, dynamic>;
      tasks = (j['tasks'] as List).map((e) => Task.fromJson(e as Map<String, dynamic>)).toList();
      settings = Settings.fromJson((j['settings'] as Map<String, dynamic>?) ?? {});
      _nextNid = (j['nextNid'] as int?) ?? 1;
      seeded = (j['seeded'] as bool?) ?? false;
      final ls = j['lastSeen'] as int?;
      if (ls != null) lastSeen = DateTime.fromMillisecondsSinceEpoch(ls);
    } catch (e) {
      debugPrint('Tether: could not read saved tasks: $e');
    }
  }

  Future<void> save({bool sync = true}) async {
    final j = {
      'tasks': tasks.map((t) => t.toJson()).toList(),
      'settings': settings.toJson(),
      'nextNid': _nextNid,
      'seeded': seeded,
      'lastSeen': lastSeen.millisecondsSinceEpoch,
    };
    await _prefs.setString(_key, jsonEncode(j));
    if (sync) await NotificationService.instance.sync(tasks, settings);
  }

  Future<void> _commit() async {
    notifyListeners();
    await save();
  }

  /// Picks up changes made by the background isolate (e.g. "Mark done" from a notification).
  Future<void> reload() async {
    await load();
    catchUp();
    notifyListeners();
  }

  // ---------- lifecycle ----------

  void startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 15), (_) => tick());
  }

  void tick() {
    final now = DateTime.now();
    for (final t in tasks) {
      if (t.done || !t.alarm) continue;
      final at = t.ringAt;
      final key = '${t.id}@${at.millisecondsSinceEpoch}';
      // Ring in-app if it came due in the last 2 minutes and we haven't shown it yet.
      if (!now.isBefore(at) && now.difference(at) < const Duration(minutes: 2) && _rungInApp.add(key)) {
        ringStream.add(t);
      }
    }
    lastSeen = now;
    notifyListeners(); // refresh relative times and forgotten flags
  }

  /// Detects tasks that slipped since the app was last open.
  void catchUp() {
    final now = DateTime.now();
    slippedWhileAway = tasks
        .where((t) => !t.done && isForgotten(t, settings, now) && forgottenAt(t, settings).isAfter(lastSeen))
        .toList();
    lastSeen = now;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    ringStream.close();
    super.dispose();
  }

  // ---------- queries ----------

  Task? byId(String id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  List<Task> get forgotten {
    final now = DateTime.now();
    return tasks.where((t) => isForgotten(t, settings, now)).toList()
      ..sort((a, b) => a.due.compareTo(b.due));
  }

  Task? get nextAlarm {
    final now = DateTime.now();
    final c = tasks.where((t) => !t.done && t.alarm && t.ringAt.isAfter(now)).toList()
      ..sort((a, b) => a.ringAt.compareTo(b.ringAt));
    return c.isEmpty ? null : c.first;
  }

  // ---------- commands ----------

  String _uid() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_rand.nextInt(1 << 20).toRadixString(36)}';

  Task newTask({required String title, required DateTime due}) =>
      Task(id: _uid(), nid: _nextNid++, title: title, due: due);

  Future<void> add(Task t) async {
    tasks.add(t);
    await _commit();
  }

  /// Call after editing fields of an existing task in place.
  Future<void> updated(Task t, {bool timeChanged = false}) async {
    if (timeChanged) t.snoozeUntil = null;
    t.example = false;
    await _commit();
  }

  /// Returns the follow-up occurrence for repeating tasks, if one was created.
  Future<Task?> complete(String id) async {
    final t = byId(id);
    if (t == null || t.done) return null;
    final now = DateTime.now();
    t.wasLate = isForgotten(t, settings, now);
    t.done = true;
    t.doneAt = now;
    t.snoozeUntil = null;
    Task? next;
    if (t.repeat != Repeat.none) {
      next = t.copyWith(id: _uid(), nid: _nextNid++, due: nextDue(t, now));
      tasks.add(next);
    }
    await NotificationService.instance.dismissShown(t);
    await _commit();
    return next;
  }

  Future<void> reopen(String id) async {
    final t = byId(id);
    if (t == null) return;
    t.done = false;
    t.doneAt = null;
    t.wasLate = false;
    await _commit();
  }

  Future<void> snooze(String id, int minutes) async {
    final t = byId(id);
    if (t == null) return;
    t.snoozeUntil = DateTime.now().add(Duration(minutes: minutes));
    await NotificationService.instance.dismissShown(t);
    await _commit();
  }

  Future<void> postpone(String id, Duration by) async {
    final t = byId(id);
    if (t == null) return;
    final now = DateTime.now();
    t.due = (t.due.isAfter(now) ? t.due : now).add(by);
    t.snoozeUntil = null;
    await NotificationService.instance.dismissShown(t);
    await _commit();
  }

  Future<void> moveToTomorrow(String id) async {
    final t = byId(id);
    if (t == null) return;
    final tomorrow = startOfDay(DateTime.now()).add(const Duration(days: 1));
    t.due = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, t.due.hour, t.due.minute);
    t.snoozeUntil = null;
    await NotificationService.instance.dismissShown(t);
    await _commit();
  }

  Future<int> moveOpenTodayToTomorrow() async {
    final end = startOfDay(DateTime.now()).add(const Duration(days: 1));
    final open = tasks.where((t) => !t.done && t.due.isBefore(end)).toList();
    for (final t in open) {
      t.due = DateTime(end.year, end.month, end.day, t.due.hour, t.due.minute);
      t.snoozeUntil = null;
    }
    await _commit();
    return open.length;
  }

  Future<Task?> remove(String id) async {
    final t = byId(id);
    if (t == null) return null;
    tasks.remove(t);
    await NotificationService.instance.dismissShown(t);
    await _commit();
    return t;
  }

  Future<void> restore(Task t) async {
    tasks.add(t);
    await _commit();
  }

  Future<void> clearSamples() async {
    tasks.removeWhere((t) => t.example);
    await _commit();
  }

  Future<void> updateSettings(void Function(Settings s) change) async {
    change(settings);
    await _commit();
  }

  /// Handles notification buttons. Payload format: `` `<kind>|<taskId>` ``.
  Future<void> handleNotificationAction(String? actionId, String? payload) async {
    final id = (payload ?? '').split('|').length > 1 ? payload!.split('|')[1] : '';
    if (id.isEmpty) return;
    if (actionId == 'done') await complete(id);
    if (actionId == 'snooze') await snooze(id, 10);
  }

  // ---------- first run ----------

  void seedSamples() {
    final now = DateTime.now();
    DateTime at(int dayOff, int h, int m) {
      final d = startOfDay(now);
      return DateTime(d.year, d.month, d.day + dayOff, h, m);
    }

    Task ex(String title, DateTime due, String list,
        {TaskPriority prio = TaskPriority.normal, int pre = 10, Repeat repeat = Repeat.none, String notes = ''}) {
      final t = newTask(title: title, due: due)
        ..list = list
        ..priority = prio
        ..preMinutes = pre
        ..repeat = repeat
        ..notes = notes
        ..example = true;
      return t;
    }

    final email = ex('Reply to the client email about the demo', now.subtract(const Duration(hours: 3)), 'work',
        prio: TaskPriority.high)
      ..done = true
      ..doneAt = now.subtract(const Duration(hours: 2));
    tasks = [
      ex('Take morning vitamins', now.subtract(const Duration(minutes: 50)), 'health', pre: 0, repeat: Repeat.daily),
      email,
      ex('Drink a glass of water', now.add(const Duration(minutes: 2)), 'health',
          pre: 0, notes: 'Watch this one ring in two minutes'),
      ex('Pay the electricity bill', now.add(const Duration(minutes: 35)), 'home', prio: TaskPriority.high),
      ex('Gym: leg day', now.add(const Duration(hours: 3)), 'health', pre: 15),
      ex('Revise DBMS unit 3', at(1, 19, 0), 'study', pre: 30, repeat: Repeat.weekdays),
      ex('Call Mom', at(1, 20, 30), 'personal'),
      ex('Team stand-up', at(2, 10, 0), 'work', pre: 5, repeat: Repeat.weekdays),
    ];
    seeded = true;
    // Make the vitamins task show up as "slipped while you were away" on first open.
    lastSeen = now.subtract(const Duration(hours: 1));
  }
}
