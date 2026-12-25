import 'package:flutter/material.dart';

enum TaskPriority { low, normal, high }

enum Repeat { none, daily, weekdays, weekly }

extension RepeatLabel on Repeat {
  String get label => switch (this) {
        Repeat.none => 'Does not repeat',
        Repeat.daily => 'Every day',
        Repeat.weekdays => 'Weekdays (Mon–Fri)',
        Repeat.weekly => 'Every week',
      };
  String get short => switch (this) {
        Repeat.none => '',
        Repeat.daily => 'Daily',
        Repeat.weekdays => 'Weekdays',
        Repeat.weekly => 'Weekly',
      };
}

class TaskList {
  const TaskList(this.id, this.name, this.color);
  final String id;
  final String name;
  final Color color;
}

const taskLists = <TaskList>[
  TaskList('personal', 'Personal', Color(0xFF7B6CF6)),
  TaskList('work', 'Work', Color(0xFF2F86EB)),
  TaskList('health', 'Health', Color(0xFF1C9C6E)),
  TaskList('home', 'Home', Color(0xFFE9862A)),
  TaskList('study', 'Study', Color(0xFFD3457C)),
];

TaskList listOf(String id) =>
    taskLists.firstWhere((l) => l.id == id, orElse: () => taskLists.first);

class Task {
  Task({
    required this.id,
    required this.nid,
    required this.title,
    required this.due,
    this.notes = '',
    this.list = 'personal',
    this.priority = TaskPriority.normal,
    this.alarm = true,
    this.preMinutes = 10,
    this.soundId,
    this.repeat = Repeat.none,
    this.done = false,
    this.doneAt,
    this.snoozeUntil,
    this.wasLate = false,
    DateTime? created,
    this.example = false,
  }) : created = created ?? DateTime.now();

  final String id;

  /// Small integer used to derive notification ids (nid * 16 + slot).
  final int nid;
  String title;
  String notes;
  String list;
  TaskPriority priority;
  DateTime due;
  bool alarm;
  int preMinutes;

  /// Optional custom song id from [Settings.sounds]; null uses the default alarm/reminder song.
  String? soundId;
  Repeat repeat;
  bool done;
  DateTime? doneAt;
  DateTime? snoozeUntil;

  /// Completed only after it had already been flagged as forgotten.
  bool wasLate;
  final DateTime created;
  bool example;

  /// The moment the alarm rings: the snooze time if snoozed, otherwise the due time.
  DateTime get ringAt => snoozeUntil ?? due;

  Task copyWith({String? id, int? nid, DateTime? due}) => Task(
        id: id ?? this.id,
        nid: nid ?? this.nid,
        title: title,
        due: due ?? this.due,
        notes: notes,
        list: list,
        priority: priority,
        alarm: alarm,
        preMinutes: preMinutes,
        soundId: soundId,
        repeat: repeat,
        example: example,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nid': nid,
        'title': title,
        'notes': notes,
        'list': list,
        'priority': priority.name,
        'due': due.millisecondsSinceEpoch,
        'alarm': alarm,
        'pre': preMinutes,
        'soundId': soundId,
        'repeat': repeat.name,
        'done': done,
        'doneAt': doneAt?.millisecondsSinceEpoch,
        'snoozeUntil': snoozeUntil?.millisecondsSinceEpoch,
        'wasLate': wasLate,
        'created': created.millisecondsSinceEpoch,
        'example': example,
      };

  static DateTime? _dt(Object? v) =>
      v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;

  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'] as String,
        nid: j['nid'] as int,
        title: j['title'] as String,
        notes: (j['notes'] as String?) ?? '',
        list: (j['list'] as String?) ?? 'personal',
        priority: TaskPriority.values.byName((j['priority'] as String?) ?? 'normal'),
        due: _dt(j['due'])!,
        alarm: (j['alarm'] as bool?) ?? true,
        preMinutes: (j['pre'] as int?) ?? 0,
        soundId: j['soundId'] as String?,
        repeat: Repeat.values.byName((j['repeat'] as String?) ?? 'none'),
        done: (j['done'] as bool?) ?? false,
        doneAt: _dt(j['doneAt']),
        snoozeUntil: _dt(j['snoozeUntil']),
        wasLate: (j['wasLate'] as bool?) ?? false,
        created: _dt(j['created']),
        example: (j['example'] as bool?) ?? false,
      );
}

class SavedSound {
  const SavedSound({
    required this.id,
    required this.name,
    required this.filePath,
    this.contentUri,
  });

  final String id;
  final String name;
  final String filePath;
  final String? contentUri;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'filePath': filePath,
        'contentUri': contentUri,
      };

  factory SavedSound.fromJson(Map<String, dynamic> j) => SavedSound(
        id: j['id'] as String,
        name: j['name'] as String,
        filePath: j['filePath'] as String,
        contentUri: j['contentUri'] as String?,
      );
}

class Settings {
  Settings({
    this.graceMinutes = 15,
    this.nagMinutes = 15,
    this.reviewHour = 21,
    this.reviewMinute = 0,
    this.themeMode = ThemeMode.system,
    this.alarmSoundId,
    this.reminderSoundId,
    List<SavedSound>? sounds,
  }) : sounds = sounds ?? [];

  /// How long after its time an unfinished task counts as forgotten.
  int graceMinutes;

  /// Re-remind interval for forgotten tasks (0 = remind once).
  int nagMinutes;
  int reviewHour;
  int reviewMinute;
  ThemeMode themeMode;

  /// Default custom song id for alarms (null = system default).
  String? alarmSoundId;

  /// Default custom song id for reminders / forgotten-task nudges (null = system default).
  String? reminderSoundId;

  /// Songs added by the user, saved locally in app storage.
  List<SavedSound> sounds;

  SavedSound? soundById(String? id) {
    if (id == null) return null;
    for (final s in sounds) {
      if (s.id == id) return s;
    }
    return null;
  }

  SavedSound? effectiveAlarmSound(Task t) => soundById(t.soundId) ?? soundById(alarmSoundId);

  SavedSound? effectiveReminderSound(Task t) => soundById(t.soundId) ?? soundById(reminderSoundId);

  Map<String, dynamic> toJson() => {
        'grace': graceMinutes,
        'nag': nagMinutes,
        'rh': reviewHour,
        'rm': reviewMinute,
        'theme': themeMode.name,
        'alarmSoundId': alarmSoundId,
        'reminderSoundId': reminderSoundId,
        'sounds': sounds.map((s) => s.toJson()).toList(),
      };

  factory Settings.fromJson(Map<String, dynamic> j) => Settings(
        graceMinutes: (j['grace'] as int?) ?? 15,
        nagMinutes: (j['nag'] as int?) ?? 15,
        reviewHour: (j['rh'] as int?) ?? 21,
        reviewMinute: (j['rm'] as int?) ?? 0,
        themeMode: ThemeMode.values.byName((j['theme'] as String?) ?? 'system'),
        alarmSoundId: j['alarmSoundId'] as String?,
        reminderSoundId: j['reminderSoundId'] as String?,
        sounds: (j['sounds'] as List?)
                ?.map((e) => SavedSound.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
      );
}
