// Unit tests for the scheduling rules. Run with: flutter test
import 'package:flutter_test/flutter_test.dart';
import 'package:tether/logic/rules.dart';
import 'package:tether/models/task.dart';

Task _task(DateTime due, {Repeat repeat = Repeat.none, bool done = false}) =>
    Task(id: 'x', nid: 1, title: 'Test', due: due, repeat: repeat, done: done, created: due);

void main() {
  // Thursday 10 Dec 2026, 14:00
  final now = DateTime(2026, 12, 10, 14, 0);

  group('quick add parser', () {
    test('time with am/pm and list tag', () {
      final q = parseQuick('Pay rent at 6pm #home', now);
      expect(q.title, 'Pay rent');
      expect(q.due, DateTime(2026, 12, 10, 18, 0));
      expect(q.list, 'home');
    });

    test('tomorrow with 24h time and high priority', () {
      final q = parseQuick('Call bank tomorrow at 9:30 !', now);
      expect(q.title, 'Call bank');
      expect(q.due, DateTime(2026, 12, 11, 9, 30));
      expect(q.priority, TaskPriority.high);
    });

    test('relative minutes', () {
      final q = parseQuick('Take pizza out in 20 min', now);
      expect(q.title, 'Take pizza out');
      expect(q.due, now.add(const Duration(minutes: 20)));
    });

    test('a time already past today rolls to tomorrow', () {
      final q = parseQuick('Stretch at 8am', now);
      expect(q.due, DateTime(2026, 12, 11, 8, 0));
    });

    test('no time given lands on the next half hour, about an hour out', () {
      final q = parseQuick('Buy milk', DateTime(2026, 12, 10, 14, 10));
      expect(q.due, DateTime(2026, 12, 10, 15, 30));
    });
  });

  group('forgotten checker', () {
    final s = Settings(graceMinutes: 15);
    test('not forgotten inside the grace period', () {
      expect(isForgotten(_task(now.subtract(const Duration(minutes: 10))), s, now), isFalse);
    });
    test('forgotten after the grace period', () {
      expect(isForgotten(_task(now.subtract(const Duration(minutes: 16))), s, now), isTrue);
    });
    test('done tasks are never forgotten', () {
      expect(isForgotten(_task(now.subtract(const Duration(hours: 3)), done: true), s, now), isFalse);
    });
    test('snooze pushes the forgotten moment back', () {
      final t = _task(now.subtract(const Duration(minutes: 30)))..snoozeUntil = now.add(const Duration(minutes: 5));
      expect(isForgotten(t, s, now), isFalse);
    });
  });

  group('repeats', () {
    test('daily goes to the next day at the same time', () {
      expect(nextDue(_task(DateTime(2026, 12, 10, 8), repeat: Repeat.daily), now), DateTime(2026, 12, 11, 8));
    });
    test('weekdays skip the weekend', () {
      // Friday 11 Dec 2026 -> Monday 14 Dec
      final fri = DateTime(2026, 12, 11, 9);
      expect(nextDue(_task(fri, repeat: Repeat.weekdays), fri), DateTime(2026, 12, 14, 9));
    });
    test('weekly catches up past missed weeks', () {
      final old = DateTime(2026, 11, 19, 10);
      expect(nextDue(_task(old, repeat: Repeat.weekly), now), DateTime(2026, 12, 17, 10));
    });
  });

  group('custom alarm and reminder songs', () {
    test('resolves per-task override or falls back to settings defaults', () {
      const s1 = SavedSound(id: 'a1', name: 'Morning.mp3', filePath: '/tmp/a1.mp3', contentUri: 'content://a1');
      const s2 = SavedSound(id: 'r1', name: 'Chime.mp3', filePath: '/tmp/r1.mp3', contentUri: 'content://r1');
      const s3 = SavedSound(id: 't1', name: 'Urgent.mp3', filePath: '/tmp/t1.mp3', contentUri: 'content://t1');
      final settings = Settings(
        alarmSoundId: 'a1',
        reminderSoundId: 'r1',
        sounds: [s1, s2, s3],
      );

      final defaultTask = _task(now);
      expect(settings.effectiveAlarmSound(defaultTask)?.id, 'a1');
      expect(settings.effectiveReminderSound(defaultTask)?.id, 'r1');

      final overrideTask = _task(now)..soundId = 't1';
      expect(settings.effectiveAlarmSound(overrideTask)?.id, 't1');
      expect(settings.effectiveReminderSound(overrideTask)?.id, 't1');
    });

    test('round-trips saved sounds and soundId through JSON', () {
      const s1 = SavedSound(id: 'a1', name: 'Song.mp3', filePath: '/tmp/song.mp3', contentUri: 'content://song');
      final settings = Settings(alarmSoundId: 'a1', reminderSoundId: 'a1', sounds: [s1]);
      final restoredSettings = Settings.fromJson(settings.toJson());
      expect(restoredSettings.alarmSoundId, 'a1');
      expect(restoredSettings.reminderSoundId, 'a1');
      expect(restoredSettings.sounds.single.name, 'Song.mp3');
      expect(restoredSettings.sounds.single.contentUri, 'content://song');

      final task = _task(now)..soundId = 'a1';
      final restoredTask = Task.fromJson(task.toJson());
      expect(restoredTask.soundId, 'a1');
      expect(restoredTask.copyWith(id: 'y', nid: 2).soundId, 'a1');
    });
  });
}
