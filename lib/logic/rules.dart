// Pure scheduling rules: no Flutter or plugin imports, so they are easy to unit test.
import '../models/task.dart';

DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The moment an unfinished task becomes "forgotten".
DateTime forgottenAt(Task t, Settings s) =>
    t.ringAt.add(Duration(minutes: s.graceMinutes));

bool isForgotten(Task t, Settings s, DateTime now) =>
    !t.done && !now.isBefore(forgottenAt(t, s));

/// Next occurrence of a repeating task that is strictly after [now].
DateTime nextDue(Task t, DateTime now) {
  var d = t.due;
  do {
    switch (t.repeat) {
      case Repeat.daily:
        d = DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
      case Repeat.weekly:
        d = DateTime(d.year, d.month, d.day + 7, d.hour, d.minute);
      case Repeat.weekdays:
        do {
          d = DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
        } while (d.weekday == DateTime.saturday || d.weekday == DateTime.sunday);
      case Repeat.none:
        return d;
    }
  } while (!d.isAfter(now));
  return d;
}

/// Consecutive days (ending today) on which nothing was forgotten.
int streak(List<Task> tasks, Settings s, DateTime now) {
  if (tasks.isEmpty) return 0;
  bool badDay(DateTime day) => tasks.any((t) =>
      sameDay(t.due, day) && (t.wasLate || isForgotten(t, s, now)));
  final first = startOfDay(
      tasks.map((t) => t.created).reduce((a, b) => a.isBefore(b) ? a : b));
  var n = badDay(now) ? 0 : 1;
  if (n == 0) return 0;
  var d = startOfDay(now).subtract(const Duration(days: 1));
  while (!d.isBefore(first) && !badDay(d) && n < 999) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}

String relative(DateTime when, DateTime now) {
  final diff = when.difference(now);
  final a = diff.abs();
  String s;
  if (a.inSeconds < 60) {
    s = '${a.inSeconds < 1 ? 1 : a.inSeconds}s';
  } else if (a.inMinutes < 60) {
    s = '${(a.inSeconds / 60).round()} min';
  } else if (a.inHours < 48) {
    final m = a.inMinutes % 60;
    s = '${a.inHours}h${m > 0 ? ' ${m}m' : ''}';
  } else {
    s = '${a.inDays} days';
  }
  return diff.isNegative ? '$s ago' : 'in $s';
}

/// Plain-text time for notification bodies (no BuildContext available there).
String clockText(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

class QuickTask {
  QuickTask(this.title, this.due, this.list, this.priority);
  final String title;
  final DateTime due;
  final String list;
  final TaskPriority priority;
}

/// Understands: "at 7pm", "at 18:30", "7:15am", "in 20 min", "in 2 hours",
/// "today", "tomorrow", "tonight", "#work", and "!" for high priority.
QuickTask parseQuick(String raw, DateTime now) {
  var s = ' $raw ';
  var day = startOfDay(now);
  var dayGiven = false;
  DateTime? due;
  var list = 'personal';
  var prio = TaskPriority.normal;

  s = s.replaceAllMapped(RegExp(r'\s#(\w+)'), (m) {
    final tag = m[1]!.toLowerCase();
    for (final l in taskLists) {
      if (l.id.startsWith(tag) || l.name.toLowerCase().startsWith(tag)) list = l.id;
    }
    return ' ';
  });
  if (s.contains('!')) {
    prio = TaskPriority.high;
    s = s.replaceAll('!', ' ');
  }
  s = s.replaceFirstMapped(RegExp(r'\s(tomorrow|tmrw|tmr)\b', caseSensitive: false), (m) {
    day = DateTime(day.year, day.month, day.day + 1);
    dayGiven = true;
    return ' ';
  });
  s = s.replaceFirstMapped(RegExp(r'\stoday\b', caseSensitive: false), (m) {
    dayGiven = true;
    return ' ';
  });
  s = s.replaceFirstMapped(RegExp(r'\stonight\b', caseSensitive: false), (m) {
    dayGiven = true;
    due = DateTime(day.year, day.month, day.day, 20);
    return ' ';
  });
  s = s.replaceFirstMapped(
      RegExp(r'\sin\s+(\d+)\s*(m|min|mins|minutes?|h|hr|hrs|hours?)\b', caseSensitive: false),
      (m) {
    final n = int.parse(m[1]!);
    final isHours = m[2]!.toLowerCase().startsWith('h');
    due = now.add(isHours ? Duration(hours: n) : Duration(minutes: n));
    return ' ';
  });
  if (due == null) {
    s = s.replaceFirstMapped(
        RegExp(r'\s(?:at\s+)?(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)\b', caseSensitive: false), (m) {
      var h = int.parse(m[1]!) % 12;
      if (m[3]!.toLowerCase() == 'pm') h += 12;
      due = DateTime(day.year, day.month, day.day, h, int.parse(m[2] ?? '0'));
      return ' ';
    });
  }
  if (due == null) {
    s = s.replaceFirstMapped(RegExp(r'\sat\s+(\d{1,2})(?:[:.](\d{2}))?\b', caseSensitive: false),
        (m) {
      due = DateTime(day.year, day.month, day.day, int.parse(m[1]!) % 24, int.parse(m[2] ?? '0'));
      return ' ';
    });
  }
  if (due == null) {
    if (dayGiven && !sameDay(day, now)) {
      due = DateTime(day.year, day.month, day.day, 9);
    } else {
      // No time given: about an hour from now, on the next half hour.
      final t = now.add(const Duration(hours: 1));
      due = t.minute < 30
          ? DateTime(t.year, t.month, t.day, t.hour, 30)
          : DateTime(t.year, t.month, t.day, t.hour + 1);
    }
  } else if (!dayGiven && due!.isBefore(now)) {
    due = due!.add(const Duration(days: 1));
  }
  final title = s.replaceAll(RegExp(r'\s+'), ' ').trim().replaceAll(RegExp(r'^[,\-–\s]+|[,\-–\s]+$'), '');
  return QuickTask(title, due!, list, prio);
}
