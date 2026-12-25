import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/rules.dart';
import '../models/task.dart';
import '../services/notifications.dart';
import '../services/sound_service.dart';
import '../state/task_store.dart';
import 'theme.dart';

/// Full-screen alarm. Shown when an alarm fires with the app open, or when the
/// user opens the app from an alarm notification / full-screen intent.
class RingScreen extends StatefulWidget {
  const RingScreen({super.key, required this.store, required this.task});
  final TaskStore store;
  final Task task;

  @override
  State<RingScreen> createState() => _RingScreenState();
}

class _RingScreenState extends State<RingScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  Timer? _buzz;

  @override
  void initState() {
    super.initState();
    HapticFeedback.heavyImpact();
    _buzz = Timer.periodic(const Duration(seconds: 2), (_) => HapticFeedback.heavyImpact());
    final sound = widget.store.settings.effectiveAlarmSound(widget.task);
    if (sound != null) {
      unawaited(SoundService.instance.playAlarm(sound));
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _buzz?.cancel();
    unawaited(SoundService.instance.stop());
    super.dispose();
  }

  Future<void> _close(Future<void> Function() action) async {
    _buzz?.cancel();
    final nav = Navigator.of(context);
    await SoundService.instance.stop();
    await action();
    if (mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final t = widget.task;
    final loc = MaterialLocalizations.of(context);
    // The alarm screen is always dark, like a bedside clock.
    const ink = Color(0xFF0C111D);
    final paper = Tokens.dark.ink;
    final minutesLate = DateTime.now().difference(t.due).inMinutes;
    return Scaffold(
      backgroundColor: ink,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(children: [
            const Spacer(),
            AnimatedBuilder(
              animation: _pulse,
              builder: (_, child) {
                final v = _pulse.value;
                return Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.accent,
                    boxShadow: [
                      BoxShadow(color: c.accent.withValues(alpha: (1 - v) * .6), spreadRadius: 34 * v, blurRadius: 0),
                    ],
                  ),
                  child: Transform.rotate(
                    angle: (v < .5 ? v : 1 - v) * .5 - .125,
                    child: child,
                  ),
                );
              },
              child: Icon(Icons.notifications_active_rounded, size: 52, color: c.accentInk),
            ),
            const SizedBox(height: 36),
            Text(minutesLate > 5 ? 'OVERDUE · ${relative(t.due, DateTime.now()).toUpperCase()}' : "IT'S TIME",
                style: mono(context, 12.5, color: c.accent, weight: FontWeight.w700)),
            const SizedBox(height: 12),
            Text(t.title, textAlign: TextAlign.center, style: display(context, 34, weight: FontWeight.w800, color: paper)),
            const SizedBox(height: 12),
            Text(loc.formatTimeOfDay(TimeOfDay.fromDateTime(t.ringAt)),
                style: mono(context, 16, color: paper.withValues(alpha: .7), weight: FontWeight.w500)),
            if (t.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(t.notes, textAlign: TextAlign.center, style: TextStyle(color: paper.withValues(alpha: .7))),
            ],
            if (widget.store.settings.effectiveAlarmSound(t) case final s?) ...[
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.music_note_rounded, size: 15, color: c.accent),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    s.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: paper.withValues(alpha: .65)),
                  ),
                ),
              ]),
            ],
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => _close(() async => widget.store.complete(t.id)),
                style: FilledButton.styleFrom(
                  backgroundColor: c.accent,
                  foregroundColor: c.accentInk,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                child: const Text('Mark as done'),
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              for (final m in const [5, 15])
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: m == 5 ? 5 : 0, left: m == 15 ? 5 : 0),
                    child: OutlinedButton(
                      onPressed: () => _close(() => widget.store.snooze(t.id, m)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: paper,
                        side: BorderSide(color: paper.withValues(alpha: .3)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text('Snooze $m min'),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => _close(() => NotificationService.instance.dismissShown(t)),
              style: TextButton.styleFrom(foregroundColor: paper.withValues(alpha: .75)),
              child: const Text('Dismiss (stays on your list)'),
            ),
          ]),
        ),
      ),
    );
  }
}
