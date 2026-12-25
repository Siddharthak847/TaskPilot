import 'package:flutter/material.dart';

import '../logic/rules.dart';
import '../models/task.dart';
import '../state/task_store.dart';
import 'theme.dart';
import 'widgets/sound_picker.dart';
import 'widgets/task_tile.dart' show dayLabel;

/// Opens the add/edit sheet. Pass [task] to edit, or [preset] to prefill a new one.
Future<void> showTaskEditor(BuildContext context, TaskStore store, {Task? task, QuickTask? preset}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TaskEditor(store: store, task: task, preset: preset),
  );
}

class _TaskEditor extends StatefulWidget {
  const _TaskEditor({required this.store, this.task, this.preset});
  final TaskStore store;
  final Task? task;
  final QuickTask? preset;

  @override
  State<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<_TaskEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late DateTime _due;
  late String _list;
  late TaskPriority _prio;
  late Repeat _repeat;
  late bool _alarm;
  late int _pre;
  String? _soundId;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    final p = widget.preset;
    _title = TextEditingController(text: t?.title ?? p?.title ?? '');
    _notes = TextEditingController(text: t?.notes ?? '');
    _due = t?.due ?? p?.due ?? _defaultDue();
    _list = t?.list ?? p?.list ?? 'personal';
    _prio = t?.priority ?? p?.priority ?? TaskPriority.normal;
    _repeat = t?.repeat ?? Repeat.none;
    _alarm = t?.alarm ?? true;
    _pre = t?.preMinutes ?? 10;
    _soundId = t?.soundId;
  }

  static DateTime _defaultDue() {
    final t = DateTime.now().add(const Duration(hours: 1));
    return t.minute < 30 ? DateTime(t.year, t.month, t.day, t.hour, 30) : DateTime(t.year, t.month, t.day, t.hour + 1);
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _due.isBefore(now) ? now : _due,
      firstDate: startOfDay(now).subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365 * 3)),
    );
    if (d != null) setState(() => _due = DateTime(d.year, d.month, d.day, _due.hour, _due.minute));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_due));
    if (t != null) setState(() => _due = DateTime(_due.year, _due.month, _due.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final store = widget.store;
    final messenger = ScaffoldMessenger.of(context);
    final loc = MaterialLocalizations.of(context);
    final existing = widget.task;
    final whenText = '${dayLabel(context, _due).toLowerCase()} ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(_due))}';
    if (existing != null) {
      final timeChanged = existing.due != _due;
      existing
        ..title = _title.text.trim()
        ..notes = _notes.text.trim()
        ..due = _due
        ..list = _list
        ..priority = _prio
        ..repeat = _repeat
        ..alarm = _alarm
        ..preMinutes = _pre
        ..soundId = _soundId;
      await store.updated(existing, timeChanged: timeChanged);
      messenger.showSnackBar(const SnackBar(content: Text('Saved')));
    } else {
      final t = store.newTask(title: _title.text.trim(), due: _due)
        ..notes = _notes.text.trim()
        ..list = _list
        ..priority = _prio
        ..repeat = _repeat
        ..alarm = _alarm
        ..preMinutes = _pre
        ..soundId = _soundId;
      await store.add(t);
      messenger.showSnackBar(SnackBar(content: Text(_alarm ? 'Alarm set for $whenText' : 'Task added')));
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final t = widget.task!;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    final removed = await widget.store.remove(t.id);
    if (removed != null) {
      messenger.showSnackBar(SnackBar(
        content: Text('Deleted “${removed.title}”'),
        action: SnackBarAction(label: 'Undo', onPressed: () => widget.store.restore(removed)),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final loc = MaterialLocalizations.of(context);
    Widget label(String s) => Padding(
          padding: const EdgeInsets.only(bottom: 6, top: 14),
          child: Text(s, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.muted)),
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.task == null ? 'New task' : 'Edit task', style: display(context, 22)),
            label('Task'),
            TextFormField(
              controller: _title,
              autofocus: widget.task == null,
              maxLength: 140,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'What do you need to remember?', counterText: ''),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Give the task a name' : null,
            ),
            label('When'),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_rounded, size: 18),
                  label: Text(dayLabel(context, _due)),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.schedule_rounded, size: 18),
                  label: Text(loc.formatTimeOfDay(TimeOfDay.fromDateTime(_due)), style: mono(context, 14)),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ),
            ]),
            label('List'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final l in taskLists)
                ChoiceChip(
                  label: Text(l.name),
                  avatar: CircleAvatar(backgroundColor: l.color, radius: 5),
                  selected: _list == l.id,
                  onSelected: (_) => setState(() => _list = l.id),
                ),
            ]),
            label('Priority'),
            SegmentedButton<TaskPriority>(
              segments: const [
                ButtonSegment(value: TaskPriority.low, label: Text('Low')),
                ButtonSegment(value: TaskPriority.normal, label: Text('Normal')),
                ButtonSegment(value: TaskPriority.high, label: Text('High')),
              ],
              selected: {_prio},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _prio = s.first),
            ),
            label('Repeat'),
            DropdownButtonFormField<Repeat>(
              initialValue: _repeat,
              items: [for (final r in Repeat.values) DropdownMenuItem(value: r, child: Text(r.label))],
              onChanged: (r) => setState(() => _repeat = r ?? Repeat.none),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.line),
              ),
              child: SwitchListTile(
                value: _alarm,
                onChanged: (v) => setState(() => _alarm = v),
                title: const Text('Alarm', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Rings at the task time, even if the app is closed'),
              ),
            ),
            if (_alarm) ...[
              label('Heads-up before'),
              DropdownButtonFormField<int>(
                initialValue: _pre,
                items: const [
                  DropdownMenuItem(value: 0, child: Text('No heads-up')),
                  DropdownMenuItem(value: 5, child: Text('5 minutes before')),
                  DropdownMenuItem(value: 10, child: Text('10 minutes before')),
                  DropdownMenuItem(value: 15, child: Text('15 minutes before')),
                  DropdownMenuItem(value: 30, child: Text('30 minutes before')),
                  DropdownMenuItem(value: 60, child: Text('1 hour before')),
                ],
                onChanged: (v) => setState(() => _pre = v ?? 0),
              ),
            ],
            label('Alarm & reminder song'),
            OutlinedButton.icon(
              onPressed: () => showSongPickerSheet(
                context: context,
                store: widget.store,
                title: 'Task alarm & reminder song',
                selectedId: _soundId,
                defaultLabel: 'Use default from Settings',
                onSelected: (id) async {
                  if (mounted) setState(() => _soundId = id);
                },
              ),
              icon: const Icon(Icons.music_note_rounded, size: 18),
              label: Text(
                widget.store.settings.soundById(_soundId)?.name ?? 'Use default from Settings',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
            ),
            label('Notes'),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              minLines: 2,
              maxLength: 500,
              decoration: const InputDecoration(hintText: 'Optional details', counterText: ''),
            ),
            const SizedBox(height: 20),
            Row(children: [
              if (widget.task != null)
                TextButton(
                  onPressed: _delete,
                  style: TextButton.styleFrom(foregroundColor: c.danger),
                  child: const Text('Delete'),
                ),
              const Spacer(),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              const SizedBox(width: 8),
              FilledButton(onPressed: _save, child: const Text('Save task')),
            ]),
          ]),
        ),
      ),
    );
  }
}
