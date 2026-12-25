import 'package:flutter/material.dart';

import '../models/task.dart';
import '../services/notifications.dart';
import '../state/task_store.dart';
import 'theme.dart';
import 'widgets/sound_picker.dart';
import 'widgets/task_tile.dart' show dayLabel;

Future<void> showSettingsSheet(BuildContext context, TaskStore store) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SettingsSheet(store: store),
    );

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet({required this.store});
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;
        final loc = MaterialLocalizations.of(context);
        Widget row(String title, String sub, Widget trailing) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(sub, style: TextStyle(fontSize: 12.5, color: c.muted)),
                  ]),
                ),
                const SizedBox(width: 12),
                trailing,
              ]),
            );
        DropdownButton<int> minutes(int value, List<int> options, String Function(int) text, void Function(int) set) =>
            DropdownButton<int>(
              value: options.contains(value) ? value : options.first,
              underline: const SizedBox.shrink(),
              items: [for (final o in options) DropdownMenuItem(value: o, child: Text(text(o)))],
              onChanged: (v) => v == null ? null : store.updateSettings((s) => set(v)),
            );

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Reminder settings', style: display(context, 22)),
            const SizedBox(height: 12),
            row('Count as forgotten after', 'How long past its time before a task is flagged',
                minutes(s.graceMinutes, const [5, 10, 15, 30, 60], (m) => '$m min', (v) => s.graceMinutes = v)),
            row('Keep reminding every', 'Repeats the nudge until you act (up to 4 times)',
                minutes(s.nagMinutes, const [0, 10, 15, 30, 60], (m) => m == 0 ? 'Once only' : '$m min',
                    (v) => s.nagMinutes = v)),
            row(
              'Evening check',
              'A nightly summary of anything still open',
              OutlinedButton(
                onPressed: () async {
                  final t = await showTimePicker(
                      context: context, initialTime: TimeOfDay(hour: s.reviewHour, minute: s.reviewMinute));
                  if (t != null) {
                    await store.updateSettings((s) {
                      s.reviewHour = t.hour;
                      s.reviewMinute = t.minute;
                    });
                  }
                },
                child: Text(loc.formatTimeOfDay(TimeOfDay(hour: s.reviewHour, minute: s.reviewMinute)),
                    style: mono(context, 13)),
              ),
            ),
            row(
              'Appearance',
              'Light, dark, or follow the phone',
              DropdownButton<ThemeMode>(
                value: s.themeMode,
                underline: const SizedBox.shrink(),
                items: const [
                  DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                  DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                  DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                ],
                onChanged: (v) => store.updateSettings((s) => s.themeMode = v ?? ThemeMode.system),
              ),
            ),
            const Divider(height: 24),
            row(
              'Alarm song',
              s.soundById(s.alarmSoundId)?.name ?? 'System default',
              OutlinedButton.icon(
                onPressed: () => showSongPickerSheet(
                  context: context,
                  store: store,
                  title: 'Default alarm song',
                  selectedId: s.alarmSoundId,
                  defaultLabel: 'System default',
                  onSelected: (id) => store.updateSettings((s) => s.alarmSoundId = id),
                ),
                icon: const Icon(Icons.music_note_rounded, size: 17),
                label: const Text('Choose'),
              ),
            ),
            row(
              'Reminder song',
              s.soundById(s.reminderSoundId)?.name ?? 'System default',
              OutlinedButton.icon(
                onPressed: () => showSongPickerSheet(
                  context: context,
                  store: store,
                  title: 'Default reminder song',
                  selectedId: s.reminderSoundId,
                  defaultLabel: 'System default',
                  onSelected: (id) => store.updateSettings((s) => s.reminderSoundId = id),
                ),
                icon: const Icon(Icons.music_note_rounded, size: 17),
                label: const Text('Choose'),
              ),
            ),
            const Divider(height: 28),
            FilledButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final ok = await NotificationService.instance.requestPermissions();
                await store.save();
                messenger.showSnackBar(SnackBar(
                    content: Text(ok
                        ? 'Notifications and alarms are allowed'
                        : 'Notifications are off. Turn them on in your phone\'s settings for Tether.')));
              },
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Allow notifications & alarms'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await NotificationService.instance.scheduleTestAlarm(store.settings);
                messenger.showSnackBar(const SnackBar(
                    content: Text('Test alarm in 10 seconds. Close the app or lock the phone to see it.')));
              },
              icon: const Icon(Icons.alarm_rounded),
              label: const Text('Ring a test alarm in 10 seconds'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
          ]),
        );
      },
    );
  }
}

Future<void> showReviewSheet(BuildContext context, TaskStore store) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReviewSheet(store: store),
    );

class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({required this.store});
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        final end = DateTime(now.year, now.month, now.day + 1);
        final open = store.tasks.where((t) => !t.done && t.due.isBefore(end)).toList()
          ..sort((a, b) => a.due.compareTo(b.due));
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Before you wrap up today', style: display(context, 22)),
            const SizedBox(height: 6),
            Text(
              open.isEmpty
                  ? 'Everything for today is done. Nice work.'
                  : '${open.length} task${open.length == 1 ? ' is' : 's are'} still open. Finish them, or move them to tomorrow so nothing gets lost.',
              style: TextStyle(color: c.muted),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final t in open) _ReviewRow(task: t, store: store),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              const Spacer(),
              TextButton(onPressed: () => Navigator.pop(context), child: Text(open.isEmpty ? 'Close' : 'Later')),
              if (open.isNotEmpty) ...[
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.accentInk),
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    final n = await store.moveOpenTodayToTomorrow();
                    nav.pop();
                    messenger.showSnackBar(SnackBar(content: Text('Moved $n to tomorrow with fresh alarms')));
                  },
                  child: const Text('Move all to tomorrow'),
                ),
              ],
            ]),
          ]),
        );
      },
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.task, required this.store});
  final Task task;
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final loc = MaterialLocalizations.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(task.title, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${dayLabel(context, task.due)} ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(task.due))}',
                style: mono(context, 12, color: c.muted, weight: FontWeight.w500)),
          ]),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: c.ok, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 14)),
          onPressed: () => store.complete(task.id),
          child: const Text('Done'),
        ),
      ]),
    );
  }
}
