import 'package:flutter/material.dart';

import '../logic/rules.dart';
import '../models/task.dart';
import '../state/task_store.dart';
import 'sheets.dart';
import 'task_editor.dart';
import 'theme.dart';
import 'widgets/day_dial.dart';
import 'widgets/task_tile.dart';

enum TaskView { today, upcoming, forgotten, done }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});
  final TaskStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  TaskView _view = TaskView.today;
  String _filter = 'all';
  final _quick = TextEditingController();

  TaskStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _announceSlipped());
  }

  @override
  void dispose() {
    _quick.dispose();
    super.dispose();
  }

  void _announceSlipped() {
    final s = store.slippedWhileAway;
    if (s.isEmpty || !mounted) return;
    store.slippedWhileAway = [];
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 6),
      content: Text(s.length == 1
          ? 'While you were away, “${s.first.title}” slipped by.'
          : 'While you were away, ${s.length} tasks slipped by.'),
      action: SnackBarAction(label: 'Show', onPressed: () => setState(() => _view = TaskView.forgotten)),
    ));
  }

  void _toast(String msg, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), action: action));
  }

  Future<void> _quickAdd() async {
    final raw = _quick.text.trim();
    if (raw.isEmpty) return;
    final q = parseQuick(raw, DateTime.now());
    if (q.title.isEmpty) {
      await showTaskEditor(context, store, preset: q);
      return;
    }
    final t = store.newTask(title: q.title, due: q.due)
      ..list = q.list
      ..priority = q.priority
      ..preMinutes = q.due.difference(DateTime.now()) > const Duration(minutes: 20) ? 10 : 0;
    _quick.clear();
    final when = '${dayLabel(context, q.due)} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(q.due))}';
    final tomorrow = startOfDay(DateTime.now()).add(const Duration(days: 1));
    setState(() {
      if (_view == TaskView.done || _view == TaskView.forgotten) _view = TaskView.today;
      if (!q.due.isBefore(tomorrow)) _view = TaskView.upcoming;
    });
    await store.add(t);
    if (!mounted) return;
    _toast('Alarm set · $when');
  }

  Future<void> _complete(Task t) async {
    if (t.done) {
      await store.reopen(t.id);
      return;
    }
    final wasLate = isForgotten(t, store.settings, DateTime.now());
    final loc = MaterialLocalizations.of(context);
    final dayText = (Task n) => '${dayLabel(context, n.due).toLowerCase()} at ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(n.due))}';
    final next = await store.complete(t.id);
    if (!mounted) return;
    _toast(
      '${wasLate ? 'Caught it. ' : ''}${next != null ? 'Done. Next one ${dayText(next)}' : 'Marked done'}',
      action: SnackBarAction(label: 'Undo', onPressed: () {
        store.reopen(t.id);
        if (next != null) store.remove(next.id);
      }),
    );
  }

  Future<void> _onTileAction(Task t, TileAction a) async {
    switch (a) {
      case TileAction.edit:
        await showTaskEditor(context, store, task: t);
      case TileAction.later:
        await store.postpone(t.id, const Duration(hours: 1));
        if (mounted) _toast('Moved 1 hour later');
      case TileAction.tomorrow:
        await store.moveToTomorrow(t.id);
        if (mounted) _toast('Moved to tomorrow');
      case TileAction.delete:
        final removed = await store.remove(t.id);
        if (removed != null && mounted) {
          _toast('Deleted “${removed.title}”',
              action: SnackBarAction(label: 'Undo', onPressed: () => store.restore(removed)));
        }
    }
  }

  List<Task> _visible(DateTime now) {
    final tomorrow = startOfDay(now).add(const Duration(days: 1));
    final today0 = startOfDay(now);
    final s = store.settings;
    bool inView(Task t) => switch (_view) {
          TaskView.today => (!t.done && t.due.isBefore(tomorrow)) ||
              (t.done && t.due.isBefore(tomorrow) && (t.doneAt?.isAfter(today0) ?? false)),
          TaskView.upcoming => !t.done && !t.due.isBefore(tomorrow),
          TaskView.forgotten => isForgotten(t, s, now),
          TaskView.done => t.done,
        };
    final items = store.tasks.where((t) => (_filter == 'all' || t.list == _filter) && inView(t)).toList();
    if (_view == TaskView.done) {
      items.sort((a, b) => (b.doneAt ?? b.due).compareTo(a.doneAt ?? a.due));
    } else {
      int rank(Task t) => t.done ? 2 : (isForgotten(t, s, now) ? 0 : 1);
      items.sort((a, b) {
        final r = rank(a).compareTo(rank(b));
        return r != 0 ? r : a.due.compareTo(b.due);
      });
    }
    return items;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final c = context.c;
        final now = DateTime.now();
        final forgotten = store.forgotten;
        final items = _visible(now);
        final tomorrow = startOfDay(now).add(const Duration(days: 1));
        final counts = {
          TaskView.today: store.tasks.where((t) => !t.done && t.due.isBefore(tomorrow)).length,
          TaskView.upcoming: store.tasks.where((t) => !t.done && !t.due.isBefore(tomorrow)).length,
          TaskView.forgotten: forgotten.length,
          TaskView.done: store.tasks.where((t) => t.done).length,
        };
        final hasSamples = store.tasks.any((t) => t.example);

        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => showTaskEditor(context, store),
            backgroundColor: c.ink,
            foregroundColor: c.bg,
            icon: const Icon(Icons.add_rounded),
            label: const Text('New task', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          body: SafeArea(
            bottom: false,
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverList.list(children: [
                  _Header(store: store),
                  const SizedBox(height: 16),
                  _Overview(store: store, forgottenCount: forgotten.length),
                  const SizedBox(height: 14),
                  if (hasSamples) ...[
                    _SampleBanner(onClear: store.clearSamples),
                    const SizedBox(height: 12),
                  ],
                  if (forgotten.isNotEmpty && _view != TaskView.forgotten) ...[
                    _ForgottenPanel(
                      tasks: forgotten,
                      onDone: _complete,
                      onLater: (t) => store.postpone(t.id, const Duration(hours: 1)),
                      onTomorrow: (t) => store.moveToTomorrow(t.id),
                      onSeeAll: () => setState(() => _view = TaskView.forgotten),
                    ),
                    const SizedBox(height: 14),
                  ],
                  _QuickAdd(controller: _quick, onSubmit: _quickAdd, onDetails: () {
                    final raw = _quick.text.trim();
                    _quick.clear();
                    showTaskEditor(context, store, preset: raw.isEmpty ? null : parseQuick(raw, DateTime.now()));
                  }),
                  const SizedBox(height: 14),
                  _Tabs(view: _view, counts: counts, onChanged: (v) => setState(() => _view = v)),
                  const SizedBox(height: 10),
                  _ListFilter(selected: _filter, onChanged: (f) => setState(() => _filter = f)),
                  const SizedBox(height: 6),
                ]),
              ),
              if (items.isEmpty)
                SliverPadding(padding: const EdgeInsets.all(16), sliver: SliverToBoxAdapter(child: _Empty(view: _view)))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
                  sliver: SliverList.builder(
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final t = items[i];
                      final header = _view == TaskView.upcoming && (i == 0 || !sameDay(items[i - 1].due, t.due));
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (header)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                            child: Text(dayLabel(context, t.due).toUpperCase(),
                                style: TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: c.muted)),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: TaskTile(
                            key: ValueKey(t.id),
                            task: t,
                            settings: store.settings,
                            showDay: _view != TaskView.today || !sameDay(t.due, now),
                            onToggle: () => _complete(t),
                            onAction: (a) => _onTileAction(t, a),
                          ),
                        ),
                      ]);
                    },
                  ),
                ),
            ]),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- pieces

class _Header extends StatelessWidget {
  const _Header({required this.store});
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final loc = MaterialLocalizations.of(context);
    return Row(children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: const Color(0xFF141B2D), borderRadius: BorderRadius.circular(12)),
        child: Icon(Icons.alarm_rounded, color: c.accent, size: 22),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tether', style: display(context, 26, weight: FontWeight.w800)),
          Text(loc.formatFullDate(DateTime.now()), style: TextStyle(color: c.muted, fontSize: 13)),
        ]),
      ),
      IconButton.outlined(
        tooltip: 'Evening check',
        onPressed: () => showReviewSheet(context, store),
        icon: const Icon(Icons.nightlight_outlined),
        style: IconButton.styleFrom(side: BorderSide(color: c.line), backgroundColor: c.surface),
      ),
      const SizedBox(width: 6),
      IconButton.outlined(
        tooltip: 'Reminder settings',
        onPressed: () => showSettingsSheet(context, store),
        icon: const Icon(Icons.tune_rounded),
        style: IconButton.styleFrom(side: BorderSide(color: c.line), backgroundColor: c.surface),
      ),
    ]);
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.store, required this.forgottenCount});
  final TaskStore store;
  final int forgottenCount;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final now = DateTime.now();
    final next = store.nextAlarm;
    final loc = MaterialLocalizations.of(context);
    Widget stat(String value, String label, {bool alert = false}) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: alert ? c.dangerSoft : c.surface2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: display(context, 24, color: alert ? c.danger : c.ink)),
              Text(label, style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.line),
      ),
      child: Row(children: [
        DayDial(tasks: store.tasks, settings: store.settings, size: 128),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              stat('$forgottenCount', 'Forgotten', alert: forgottenCount > 0),
              const SizedBox(width: 8),
              stat('${streak(store.tasks, store.settings, now)}', 'Day streak'),
            ]),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.accentSoft, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('NEXT ALARM',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: c.accent)),
                const SizedBox(height: 2),
                Text(next?.title ?? 'No alarms set',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  next == null
                      ? 'Add a task with a time'
                      : '${loc.formatTimeOfDay(TimeOfDay.fromDateTime(next.ringAt))} · ${relative(next.ringAt, now)}',
                  style: mono(context, 11.5, color: c.muted, weight: FontWeight.w500),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _ForgottenPanel extends StatelessWidget {
  const _ForgottenPanel({
    required this.tasks,
    required this.onDone,
    required this.onLater,
    required this.onTomorrow,
    required this.onSeeAll,
  });
  final List<Task> tasks;
  final void Function(Task) onDone, onLater, onTomorrow;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final now = DateTime.now();
    final loc = MaterialLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.dangerSoft, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded, color: c.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tasks.length == 1 ? 'Did you forget this?' : 'Did you forget these ${tasks.length}?',
                  style: display(context, 18)),
              const SizedBox(height: 2),
              Text('Their time has passed and they aren\'t done. Tether keeps reminding you until you act.',
                  style: TextStyle(fontSize: 13, color: c.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        for (final t in tasks.take(3))
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('Due ${loc.formatTimeOfDay(TimeOfDay.fromDateTime(t.due))} · ${relative(t.due, now)}',
                  style: TextStyle(fontSize: 12.5, color: c.danger, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                FilledButton(
                  onPressed: () => onDone(t),
                  style: FilledButton.styleFrom(
                      backgroundColor: c.ok,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      visualDensity: VisualDensity.compact),
                  child: const Text('Done'),
                ),
                OutlinedButton(
                    onPressed: () => onLater(t),
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    child: const Text('+1 hour')),
                OutlinedButton(
                    onPressed: () => onTomorrow(t),
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    child: const Text('Tomorrow')),
              ]),
            ]),
          ),
        if (tasks.length > 3)
          TextButton(onPressed: onSeeAll, child: Text('See all ${tasks.length}', style: TextStyle(color: c.danger))),
      ]),
    );
  }
}

class _QuickAdd extends StatelessWidget {
  const _QuickAdd({required this.controller, required this.onSubmit, required this.onDetails});
  final TextEditingController controller;
  final VoidCallback onSubmit, onDetails;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(4, 4, 6, 4),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.line),
        ),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: controller,
              onSubmitted: (_) => onSubmit(),
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Pay rent tomorrow at 6pm #home',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          IconButton(tooltip: 'Add with details', onPressed: onDetails, icon: Icon(Icons.tune_rounded, color: c.muted)),
          IconButton.filled(
            tooltip: 'Add task',
            onPressed: onSubmit,
            style: IconButton.styleFrom(backgroundColor: c.ink, foregroundColor: c.bg),
            icon: const Icon(Icons.arrow_upward_rounded),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
        child: Text('Try “at 7pm”, “in 20 min”, “tomorrow”, “#work”, or “!” for high priority.',
            style: TextStyle(fontSize: 12, color: c.muted)),
      ),
    ]);
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.view, required this.counts, required this.onChanged});
  final TaskView view;
  final Map<TaskView, int> counts;
  final ValueChanged<TaskView> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    const names = {TaskView.today: 'Today', TaskView.upcoming: 'Upcoming', TaskView.forgotten: 'Forgotten', TaskView.done: 'Done'};
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: c.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
      child: Row(children: [
        for (final v in TaskView.values)
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: view == v ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: view == v
                      ? [BoxShadow(color: Colors.black.withValues(alpha: .08), blurRadius: 8, offset: const Offset(0, 2))]
                      : null,
                ),
                child: Semantics(
                  selected: view == v,
                  button: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(names[v]!,
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13.5, color: view == v ? c.ink : c.muted)),
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: v == TaskView.forgotten && (counts[v] ?? 0) > 0 ? c.danger : c.line,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text('${counts[v] ?? 0}',
                            style: mono(context, 11,
                                color: v == TaskView.forgotten && (counts[v] ?? 0) > 0 ? Colors.white : c.ink)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _ListFilter extends StatelessWidget {
  const _ListFilter({required this.selected, required this.onChanged});
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget chip(String id, String label, Color? dot) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: FilterChip(
            selected: selected == id,
            showCheckmark: false,
            onSelected: (_) => onChanged(id),
            avatar: dot == null ? null : CircleAvatar(backgroundColor: dot, radius: 4.5),
            label: Text(label),
            labelStyle: TextStyle(
                fontWeight: FontWeight.w600, color: selected == id ? c.bg : c.muted, fontSize: 13),
            selectedColor: c.ink,
            backgroundColor: c.surface,
            side: BorderSide(color: selected == id ? c.ink : c.line),
            shape: const StadiumBorder(),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        chip('all', 'All lists', null),
        for (final l in taskLists) chip(l.id, l.name, l.color),
      ]),
    );
  }
}

class _SampleBanner extends StatelessWidget {
  const _SampleBanner({required this.onClear});
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
          color: c.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
      child: Row(children: [
        Expanded(
          child: Text('These are sample tasks so you can see alarms and the forgotten-task checker in action.',
              style: TextStyle(fontSize: 13, color: c.muted)),
        ),
        TextButton(onPressed: onClear, child: const Text('Clear')),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.view});
  final TaskView view;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (title, body) = switch (view) {
      TaskView.today => ('Nothing left for today', 'Add something above, or enjoy the quiet.'),
      TaskView.upcoming => ('No upcoming tasks', 'Plan ahead with “tomorrow at 9am”.'),
      TaskView.forgotten => ('Nothing forgotten', 'Every task whose time has passed is handled.'),
      TaskView.done => ('No finished tasks yet', 'Tick a task to see it here.'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
      child: Column(children: [
        Text(title, style: display(context, 18)),
        const SizedBox(height: 4),
        Text(body, textAlign: TextAlign.center, style: TextStyle(color: c.muted)),
      ]),
    );
  }
}
