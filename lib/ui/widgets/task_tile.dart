import 'package:flutter/material.dart';

import '../../logic/rules.dart';
import '../../models/task.dart';
import '../theme.dart';

enum TileAction { edit, later, tomorrow, delete }

class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.settings,
    required this.onToggle,
    required this.onAction,
    this.showDay = false,
  });

  final Task task;
  final Settings settings;
  final VoidCallback onToggle;
  final void Function(TileAction) onAction;
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final t = task;
    final now = DateTime.now();
    final forgot = isForgotten(t, settings, now);
    final list = listOf(t.list);
    final loc = MaterialLocalizations.of(context);
    final time = loc.formatTimeOfDay(TimeOfDay.fromDateTime(t.due));
    final day = showDay ? '${dayLabel(context, t.due)} ' : '';
    final stripe = forgot ? c.danger : (t.priority == TaskPriority.high ? c.accent : Colors.transparent);

    return Opacity(
      opacity: t.done ? .62 : 1,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: forgot ? c.danger.withValues(alpha: .45) : c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onAction(TileAction.edit),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(width: 3, color: stripe),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 12, 4, 12),
                  child: Row(children: [
                    _CheckCircle(done: t.done, onTap: onToggle, label: t.title),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.title,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              decoration: t.done ? TextDecoration.lineThrough : null,
                              decorationColor: c.muted,
                            )),
                        const SizedBox(height: 4),
                        Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text('$day$time', style: mono(context, 12.5)),
                          _Meta(dot: list.color, text: list.name),
                          _Meta(
                            icon: t.alarm ? Icons.notifications_none_rounded : Icons.notifications_off_outlined,
                            text: t.alarm ? (t.preMinutes > 0 ? '${t.preMinutes}m heads-up' : 'Alarm') : 'Silent',
                          ),
                          if (t.repeat != Repeat.none) _Meta(icon: Icons.repeat_rounded, text: t.repeat.short),
                          StatePill(task: t, settings: settings),
                        ]),
                        if (t.notes.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(t.notes, style: TextStyle(fontSize: 13, color: c.muted)),
                        ],
                      ]),
                    ),
                    PopupMenuButton<TileAction>(
                      tooltip: 'Task options',
                      icon: Icon(Icons.more_vert_rounded, color: c.muted),
                      onSelected: onAction,
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: TileAction.edit, child: Text('Edit')),
                        if (!t.done) const PopupMenuItem(value: TileAction.later, child: Text('Move 1 hour later')),
                        if (!t.done) const PopupMenuItem(value: TileAction.tomorrow, child: Text('Move to tomorrow')),
                        const PopupMenuItem(value: TileAction.delete, child: Text('Delete')),
                      ],
                    ),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

String dayLabel(BuildContext context, DateTime d) {
  final now = DateTime.now();
  final diff = startOfDay(d).difference(startOfDay(now)).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  return MaterialLocalizations.of(context).formatShortMonthDay(d);
}

class StatePill extends StatelessWidget {
  const StatePill({super.key, required this.task, required this.settings});
  final Task task;
  final Settings settings;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final t = task;
    final now = DateTime.now();
    final loc = MaterialLocalizations.of(context);
    late final String text;
    late final Color fg, bg;
    if (t.done) {
      text = 'Done ${t.doneAt != null ? loc.formatTimeOfDay(TimeOfDay.fromDateTime(t.doneAt!)) : ''}';
      fg = c.ok;
      bg = c.okSoft;
    } else if (isForgotten(t, settings, now)) {
      text = 'Forgotten · ${relative(t.due, now)}';
      fg = c.danger;
      bg = c.dangerSoft;
    } else if (t.snoozeUntil != null) {
      text = 'Snoozed · rings ${relative(t.snoozeUntil!, now)}';
      fg = c.accent;
      bg = c.accentSoft;
    } else if (!t.due.isAfter(now)) {
      text = 'Due now';
      fg = c.accent;
      bg = c.accentSoft;
    } else {
      text = relative(t.due, now);
      final soon = t.due.difference(now) < const Duration(hours: 1);
      fg = soon ? c.accent : c.muted;
      bg = soon ? c.accentSoft : c.surface2;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({this.icon, this.dot, required this.text});
  final IconData? icon;
  final Color? dot;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (dot != null)
        Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
      if (icon != null) Icon(icon, size: 14, color: c.muted),
      const SizedBox(width: 4),
      Text(text, style: TextStyle(fontSize: 12.5, color: c.muted)),
    ]);
  }
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.done, required this.onTap, required this.label});
  final bool done;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: done ? 'Mark not done: $label' : 'Mark done: $label',
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? c.ok : Colors.transparent,
            border: Border.all(color: done ? c.ok : c.line, width: 2),
          ),
          child: done ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
        ),
      ),
    );
  }
}
