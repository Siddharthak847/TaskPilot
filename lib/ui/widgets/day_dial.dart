import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../logic/rules.dart';
import '../../models/task.dart';
import '../theme.dart';

/// A 24-hour clock face: today's tasks as dots, a hand for "now",
/// and an inner ring showing how much of today is done.
class DayDial extends StatelessWidget {
  const DayDial({super.key, required this.tasks, required this.settings, this.size = 168});

  final List<Task> tasks;
  final Settings settings;
  final double size;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = tasks.where((t) => sameDay(t.due, now)).toList();
    final done = today.where((t) => t.done).length;
    return SizedBox.square(
      dimension: size,
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(
          size: Size.square(size),
          painter: _DialPainter(today, settings, now, context.c),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: '$done', style: display(context, size * .19)),
            TextSpan(text: '/${today.length}', style: display(context, size * .11, color: context.c.muted)),
          ])),
          const SizedBox(height: 2),
          Text('DONE TODAY', style: mono(context, size * .052, color: context.c.muted, weight: FontWeight.w500)),
        ]),
      ]),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter(this.today, this.settings, this.now, this.c);
  final List<Task> today;
  final Settings settings;
  final DateTime now;
  final Tokens c;

  double _angle(double hours) => hours / 24 * 2 * math.pi - math.pi / 2;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.width / 2 - 10;
    final track = size.width * .07;
    Paint stroke(Color col, double w) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.butt;
    final rect = Rect.fromCircle(center: center, radius: r);

    canvas.drawCircle(center, r, stroke(c.line, track));
    // night band 22:00–06:00
    canvas.drawArc(rect, _angle(22), 8 / 24 * 2 * math.pi, false, stroke(c.surface2, track));
    // elapsed part of today
    final nowH = now.hour + now.minute / 60;
    canvas.drawArc(rect, _angle(0), nowH / 24 * 2 * math.pi, false,
        stroke(c.accent.withValues(alpha: .2), track));

    // hour ticks
    for (var h = 0; h < 24; h++) {
      final a = _angle(h.toDouble());
      final major = h % 6 == 0;
      final p0 = center + Offset(math.cos(a), math.sin(a)) * (r - track / 2 - 3);
      final p1 = center + Offset(math.cos(a), math.sin(a)) * (r - track / 2 - (major ? 10 : 6));
      canvas.drawLine(p0, p1, stroke(c.muted.withValues(alpha: major ? .8 : .35), 1.2));
    }

    // completion ring
    final pr = r * .56;
    canvas.drawCircle(center, pr, stroke(c.line, 5));
    final total = today.length;
    final done = today.where((t) => t.done).length;
    if (done > 0) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: pr), -math.pi / 2,
          done / total * 2 * math.pi, false, stroke(c.ok, 5)..strokeCap = StrokeCap.round);
    }

    // now hand
    final ha = _angle(nowH);
    canvas.drawLine(
      center + Offset(math.cos(ha), math.sin(ha)) * (pr + 6),
      center + Offset(math.cos(ha), math.sin(ha)) * (r + 2),
      stroke(c.ink, 2.5)..strokeCap = StrokeCap.round,
    );

    // task markers
    for (final t in today) {
      final a = _angle(t.due.hour + t.due.minute / 60);
      final p = center + Offset(math.cos(a), math.sin(a)) * r;
      final col = t.done ? c.ok : (isForgotten(t, settings, now) ? c.danger : c.accent);
      final rad = t.priority == TaskPriority.high ? 6.5 : 5.0;
      canvas.drawCircle(p, rad + 2.5, Paint()..color = c.surface);
      canvas.drawCircle(p, rad, Paint()..color = col);
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) => true;
}
