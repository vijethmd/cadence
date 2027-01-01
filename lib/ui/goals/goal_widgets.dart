import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../domain/goal.dart';
import '../../domain/goal_pace.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Coloured status label for a goal's pace.
class PacePill extends StatelessWidget {
  const PacePill(this.pace, {super.key});
  final GoalPace pace;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (label, color, icon) = switch (pace.status) {
      PaceStatus.achieved => (
        'Achieved',
        p.success,
        Icons.check_circle_outline,
      ),
      PaceStatus.onTrack => ('On track', p.success, Icons.trending_up),
      PaceStatus.behind => ('Behind pace', p.warning, Icons.trending_down),
      PaceStatus.overdue => ('Past deadline', p.danger, Icons.error_outline),
    };
    return Pill(
      label,
      icon: icon,
      fg: color,
      bg: color.withValues(alpha: 0.12),
    );
  }
}

/// Cumulative progress against the straight line from zero to the target.
class GoalChart extends StatelessWidget {
  const GoalChart({super.key, required this.goal, required this.today});
  final Goal goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label:
          'Progress chart. ${formatNumber(goal.progress)} of '
          '${formatNumber(goal.target)} ${goal.unit}',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => CustomPaint(
          size: const Size(double.infinity, 150),
          painter: _ChartPainter(
            goal: goal,
            today: today,
            t: t,
            line: p.tag(goal.colorIndex).fg,
            guide: p.faint,
            grid: p.border,
            label: context.text.labelSmall!,
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.goal,
    required this.today,
    required this.t,
    required this.line,
    required this.guide,
    required this.grid,
    required this.label,
  });

  final Goal goal;
  final DateTime today;
  final double t;
  final Color line;
  final Color guide;
  final Color grid;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    const bottom = 20.0;
    const top = 8.0;
    final h = size.height - bottom - top;
    final w = size.width;
    final totalDays = (daysBetween(
      goal.startDate,
      goal.deadline,
    )).clamp(1, 100000);
    final maxY = goal.progress > goal.target ? goal.progress : goal.target;
    if (maxY <= 0) return;

    double x(num day) => w * (day / totalDays).clamp(0.0, 1.0);
    double y(double v) => top + h - h * (v / maxY);

    canvas.drawLine(
      Offset(0, top + h),
      Offset(w, top + h),
      Paint()..color = grid,
    );

    // Ideal pace, dashed.
    final ideal = Paint()
      ..color = guide
      ..strokeWidth = 1.2;
    final from = Offset(0, y(0)), to = Offset(w, y(goal.target));
    const dash = 5.0, gap = 4.0;
    final length = (to - from).distance;
    final dir = (to - from) / length;
    for (var d = 0.0; d < length; d += dash + gap) {
      final end = d + dash < length ? d + dash : length;
      canvas.drawLine(from + dir * d, from + dir * end, ideal);
    }

    // Actual cumulative progress as a step line, day by day.
    final perDay = <int, double>{};
    for (final log in goal.logs) {
      final d = daysBetween(
        goal.startDate,
        dateOnly(log.at),
      ).clamp(0, totalDays);
      perDay[d] = (perDay[d] ?? 0) + log.amount;
    }
    final lastDay = daysBetween(goal.startDate, today).clamp(0, totalDays);
    final path = Path()..moveTo(0, y(0));
    var sum = 0.0;
    for (var d = 0; d <= lastDay; d++) {
      sum += perDay[d] ?? 0;
      path.lineTo(x(d), y(sum.clamp(0, maxY) * t));
    }
    final endPoint = Offset(x(lastDay), y(sum.clamp(0, maxY) * t));
    final fill = Path.from(path)
      ..lineTo(endPoint.dx, top + h)
      ..lineTo(0, top + h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.22), line.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, top, w, h)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(endPoint, 4.5, Paint()..color = line);

    void text(String s, Offset at, {bool right = false}) {
      final tp = TextPainter(
        text: TextSpan(text: s, style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, right ? at - Offset(tp.width, 0) : at);
    }

    text(friendlyShort(goal.startDate), Offset(0, size.height - 14));
    text(
      friendlyShort(goal.deadline),
      Offset(w, size.height - 14),
      right: true,
    );
  }

  static String friendlyShort(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.t != t || old.goal != goal || old.line != line || old.today != today;
}
