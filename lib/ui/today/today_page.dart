import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart';
import '../../domain/goal.dart';
import '../../domain/goal_pace.dart';
import '../../domain/task.dart';
import '../../state/providers.dart';
import '../editor/task_editor.dart';
import '../goals/goal_detail.dart';
import '../goals/goals_page.dart';
import '../icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';
import 'quick_add_bar.dart';
import 'timeline_layout.dart';

/// How many days the timeline shows side by side.
enum TimelineSpan {
  day(1, 'Day'),
  threeDays(3, '3 days'),
  week(7, 'Week');

  const TimelineSpan(this.days, this.label);
  final int days;
  final String label;
}

const _hourHeight = 60.0;
const _gutter = 52.0;
const _gridTop = 12.0;
const _gridBottom = 96.0;

/// The main page: an hour-by-hour timeline with tasks drawn as blocks, for
/// one day on a phone and a week on a wide screen.
class TodayPage extends ConsumerStatefulWidget {
  const TodayPage({super.key, this.quickAddFocus});

  final FocusNode? quickAddFocus;

  static String greeting(int hour) {
    if (hour < 5) return 'Good night';
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage> {
  /// First day shown; null follows today.
  DateTime? _anchor;
  TimelineSpan? _span;
  late final ScrollController _scroll;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // Open with the current time a little below the top edge.
    final offset = (now.hour * 60 + now.minute - 90) * _hourHeight / 60;
    _scroll = ScrollController(initialScrollOffset: offset < 0 ? 0 : offset);
    // Keeps the "now" line moving.
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  List<TimelineSpan> _options(bool wide) => wide
      ? const [TimelineSpan.day, TimelineSpan.week]
      : const [TimelineSpan.day, TimelineSpan.threeDays];

  void _shift(int direction, TimelineSpan span, DateTime today) {
    HapticFeedback.selectionClick();
    setState(() => _anchor = addDays(_anchor ?? today, direction * span.days));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final wide = context.isWide;
    final today = ref.watch(todayProvider);
    final tasks = ref.watch(tasksProvider);
    final goals = sortGoals(
      ref.watch(goalsProvider),
    ).where((g) => !g.isAchieved).toList();

    final options = _options(wide);
    final span = options.contains(_span)
        ? _span!
        : (wide ? TimelineSpan.week : TimelineSpan.day);
    final anchor = _anchor ?? today;
    final firstWeekday =
        (MaterialLocalizations.of(context).firstDayOfWeekIndex + 6) % 7 + 1;
    final first = span == TimelineSpan.week
        ? addDays(anchor, -((anchor.weekday - firstWeekday) % 7))
        : anchor;
    final days = [for (var i = 0; i < span.days; i++) addDays(first, i)];
    final showsToday = days.any((d) => sameDay(d, today));

    final byDay = {for (final d in days) d: occurrencesOn(tasks, d)};
    final todays = occurrencesOn(tasks, today);
    final overdue = overdueOccurrences(tasks, today);
    final anytime = anytimeOccurrences(tasks);
    final hasAllDay = byDay.values.any(
      (list) => list.any((o) => o.task.startMinutes == null),
    );

    final String title;
    final String subtitle;
    if (span == TimelineSpan.day) {
      final isToday = sameDay(anchor, today);
      title = isToday
          ? TodayPage.greeting(DateTime.now().hour)
          : friendlyDay(anchor, now: today);
      subtitle = DateFormat.MMMMEEEEd().format(anchor);
    } else {
      final a = days.first, b = days.last;
      title = a.month == b.month
          ? DateFormat.yMMMM().format(a)
          : a.year == b.year
          ? '${DateFormat.MMM().format(a)} – ${DateFormat.yMMM().format(b)}'
          : '${DateFormat.yMMM().format(a)} – ${DateFormat.yMMM().format(b)}';
      subtitle = showsToday
          ? TodayPage.greeting(DateTime.now().hour)
          : '${DateFormat.MMMd().format(days.first)} – ${DateFormat.MMMd().format(days.last)}';
    }

    final nav = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _IconAction(
          icon: Icons.chevron_left,
          tooltip: 'Previous',
          onTap: () => _shift(-1, span, today),
        ),
        Tappable(
          onTap: _anchor == null ? null : () => setState(() => _anchor = null),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          border: Border.all(color: p.border),
          child: Text(
            'Today',
            style: context.text.labelLarge!.copyWith(
              color: _anchor == null ? p.faint : p.text,
            ),
          ),
        ),
        _IconAction(
          icon: Icons.chevron_right,
          tooltip: 'Next',
          onTap: () => _shift(1, span, today),
        ),
      ],
    );
    final toggle = _SpanToggle(
      options: options,
      value: span,
      onChanged: (s) => setState(() => _span = s),
    );

    final side = wide ? 32.0 : 12.0;
    final top = MediaQuery.paddingOf(context).top;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            side + 4,
            top + (wide ? 28 : 16),
            side,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                subtitle,
                style: context.text.bodyMedium!.copyWith(color: p.muted),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: wide
                          ? context.text.headlineLarge
                          : context.text.headlineMedium,
                    ),
                  ),
                  nav,
                  if (wide) ...[const SizedBox(width: 12), toggle],
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(side, 12, side, 0),
          child: QuickAddBar(
            defaultDate: span == TimelineSpan.day ? anchor : today,
            focusNode: widget.quickAddFocus,
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(side + 4, 10, side, 0),
          child: Row(
            children: [
              Expanded(
                child: _DaySummary(todays: todays, showDetail: wide),
              ),
              if (!wide) ...[const SizedBox(width: 8), toggle],
            ],
          ),
        ),
        if (overdue.isNotEmpty || anytime.isNotEmpty || goals.isNotEmpty)
          _Tray(
            side: side,
            today: today,
            overdue: overdue,
            anytime: anytime,
            goals: goals,
          ),
        const SizedBox(height: 10),
        if (span != TimelineSpan.day)
          Padding(
            padding: EdgeInsets.only(left: side + _gutter, right: side),
            child: Row(
              children: [
                for (final d in days)
                  Expanded(
                    child: _DayHeader(
                      day: d,
                      isToday: sameDay(d, today),
                      onTap: () => setState(() {
                        _anchor = sameDay(d, today) ? null : d;
                        _span = TimelineSpan.day;
                      }),
                    ),
                  ),
              ],
            ),
          ),
        if (hasAllDay)
          Padding(
            padding: EdgeInsets.only(left: side, right: side, top: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 92),
              child: SingleChildScrollView(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: _gutter,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6, right: 8),
                        child: Text(
                          'all-day',
                          textAlign: TextAlign.right,
                          style: context.text.labelSmall!.copyWith(
                            color: p.faint,
                            fontSize: 10.5,
                          ),
                        ),
                      ),
                    ),
                    for (final d in days)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final o in byDay[d]!)
                              if (o.task.startMinutes == null)
                                _AllDayChip(o, key: ValueKey(o.key)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        Divider(height: 9, thickness: 1, color: p.border),
        Expanded(
          child: GestureDetector(
            onHorizontalDragEnd: (details) {
              final v = details.primaryVelocity ?? 0;
              if (v.abs() < 250) return;
              _shift(v < 0 ? 1 : -1, span, today);
            },
            child: SingleChildScrollView(
              controller: _scroll,
              padding: EdgeInsets.symmetric(horizontal: side),
              child: SizedBox(
                height: _gridTop + 24 * _hourHeight + _gridBottom,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _GridPainter(
                          days: days.length,
                          line: p.border,
                          todayIndex: days.indexWhere((d) => sameDay(d, today)),
                          todayTint: p.accent.withValues(alpha: 0.035),
                        ),
                      ),
                    ),
                    const Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: _gutter,
                      child: _HourLabels(),
                    ),
                    Positioned.fill(
                      left: _gutter,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final d in days)
                            Expanded(
                              child: _DayColumn(
                                key: ValueKey(dayKey(d)),
                                day: d,
                                isToday: sameDay(d, today),
                                occurrences: byDay[d]!,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Tappable(
      onTap: onTap,
      semanticLabel: tooltip,
      padding: const EdgeInsets.all(6),
      child: Icon(icon, size: 20, color: context.palette.muted),
    ),
  );
}

class _SpanToggle extends StatelessWidget {
  const _SpanToggle({
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<TimelineSpan> options;
  final TimelineSpan value;
  final ValueChanged<TimelineSpan> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: p.hover,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in options)
            Semantics(
              button: true,
              selected: o == value,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(o),
                  child: AnimatedContainer(
                    duration: Motion.fast,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: o == value ? p.raised : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: o == value
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 3,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      o.label,
                      style: context.text.labelMedium!.copyWith(
                        color: o == value ? p.text : p.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One line on how today is going.
class _DaySummary extends StatelessWidget {
  const _DaySummary({required this.todays, required this.showDetail});

  final List<Occurrence> todays;

  /// Whether there is room for the second half of the line.
  final bool showDetail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final counted = todays
        .where((o) => o.status != TaskStatus.skipped)
        .toList();
    final done = counted.where((o) => o.isDone).length;
    final total = counted.length;
    final now = DateTime.now();
    final next = todays
        .where((o) => o.isPending && o.start != null && o.start!.isAfter(now))
        .firstOrNull;

    final String headline;
    final String detail;
    if (total == 0) {
      headline = 'Nothing planned for today';
      detail = 'Tap the timeline to add something.';
    } else if (done == total) {
      headline = 'All done';
      detail = 'Everything for today is finished.';
    } else {
      headline = '$done of $total done';
      detail = next != null
          ? 'Next: ${next.task.title} at ${formatMinutes(next.task.startMinutes!)}'
          : '${total - done} left for today.';
    }

    final finished = total > 0 && done == total;
    return Row(
      children: [
        ProgressRing(
          value: total == 0 ? 0 : done / total,
          size: 22,
          stroke: 3.5,
          color: finished ? p.success : p.accent,
          child: finished
              ? Icon(Icons.check_rounded, color: p.success, size: 12)
              : null,
        ),
        const SizedBox(width: 10),
        if (showDetail) ...[
          Text(headline, style: context.text.titleSmall),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall,
            ),
          ),
        ] else
          Expanded(
            child: Text(
              headline,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall,
            ),
          ),
      ],
    );
  }
}

/// A single scrolling row for what has no slot on the grid: overdue tasks,
/// anytime tasks and goals in progress.
class _Tray extends ConsumerWidget {
  const _Tray({
    required this.side,
    required this.today,
    required this.overdue,
    required this.anytime,
    required this.goals,
  });

  final double side;
  final DateTime today;
  final List<Occurrence> overdue;
  final List<Occurrence> anytime;
  final List<Goal> goals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final open = anytime.where((o) => o.isPending);
    final settled = anytime.where((o) => !o.isPending);

    Widget taskChip(Occurrence o, {bool late = false}) {
      final tag = p.tag(o.task.colorIndex);
      final isSettled = !o.isPending;
      return Padding(
        key: ValueKey('tray-${o.key}'),
        padding: const EdgeInsets.only(right: 6),
        child: Tappable(
          onTap: () => openTaskEditor(context, task: o.task),
          border: Border.all(
            color: late ? p.danger.withValues(alpha: 0.45) : p.border,
          ),
          padding: const EdgeInsets.only(right: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CheckCircle(
                status: o.status,
                color: tag.fg,
                size: 16,
                padding: 7,
                onTap: () {
                  HapticFeedback.selectionClick();
                  ref.read(tasksProvider.notifier).toggleDone(o);
                },
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  o.task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium!.copyWith(
                    color: isSettled ? p.faint : p.text,
                    decoration: o.isDone ? TextDecoration.lineThrough : null,
                    decorationColor: p.faint,
                  ),
                ),
              ),
              if (late) ...[
                const SizedBox(width: 6),
                Text(
                  friendlyDay(o.day!, now: today),
                  style: context.text.labelSmall!.copyWith(color: p.danger),
                ),
              ] else if (o.task.hasPlace) ...[
                const SizedBox(width: 6),
                Icon(Icons.near_me_outlined, size: 12, color: p.faint),
              ],
            ],
          ),
        ),
      );
    }

    Widget goalChip(Goal g) {
      final tag = p.tag(g.colorIndex);
      final pace = GoalPace(g, today);
      return Padding(
        key: ValueKey('tray-goal-${g.id}'),
        padding: const EdgeInsets.only(right: 6),
        child: Tappable(
          onTap: () => openGoalDetail(context, g.id),
          color: tag.bg,
          padding: const EdgeInsets.fromLTRB(7, 5, 10, 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(goalIcon(g.icon), size: 15, color: tag.fg),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 170),
                child: Text(
                  g.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium!.copyWith(color: tag.fg),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${(g.fraction * 100).round()}% · ${pace.daysLeftLabel}',
                style: context.text.labelSmall!.copyWith(color: tag.fg),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(side, 10, side, 0),
        children: [
          for (final o in overdue) taskChip(o, late: true),
          for (final o in open) taskChip(o),
          for (final g in goals) goalChip(g),
          for (final o in settled) taskChip(o),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.day,
    required this.isToday,
    required this.onTap,
  });

  final DateTime day;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tappable(
      onTap: onTap,
      semanticLabel: DateFormat.MMMMEEEEd().format(day),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          Text(
            DateFormat.E().format(day).toUpperCase(),
            style: context.text.labelSmall!.copyWith(
              fontSize: 10.5,
              letterSpacing: 0.6,
              color: isToday ? p.accent : p.faint,
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isToday ? p.accent : Colors.transparent,
            ),
            child: Text(
              '${day.day}',
              style: context.text.titleSmall!.copyWith(
                color: isToday ? p.onAccent : p.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// An all-day task, shown above the grid like the all-day row of a calendar.
class _AllDayChip extends ConsumerWidget {
  const _AllDayChip(this.occurrence, {super.key});

  final Occurrence occurrence;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final task = occurrence.task;
    final tag = p.tag(task.colorIndex);
    final settled = !occurrence.isPending;
    return Padding(
      padding: const EdgeInsets.fromLTRB(1, 1, 2, 1),
      child: LayoutBuilder(
        builder: (context, box) => AnimatedOpacity(
          duration: Motion.medium,
          opacity: settled ? 0.55 : 1,
          child: Tappable(
            onTap: () => openTaskEditor(context, task: task),
            color: tag.bg,
            radius: 6,
            child: Row(
              children: [
                CheckCircle(
                  status: occurrence.status,
                  color: tag.fg,
                  size: 15,
                  padding: 5,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    ref.read(tasksProvider.notifier).toggleDone(occurrence);
                  },
                ),
                Expanded(
                  child: Text(
                    task.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelLarge!.copyWith(
                      color: tag.fg,
                      decoration: occurrence.isDone
                          ? TextDecoration.lineThrough
                          : null,
                      decorationColor: tag.fg,
                    ),
                  ),
                ),
                if (box.maxWidth >= 96)
                  TaskMenu(
                    occurrence: occurrence,
                    compact: true,
                    color: tag.fg,
                  ),
                const SizedBox(width: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HourLabels extends StatelessWidget {
  const _HourLabels();

  @override
  Widget build(BuildContext context) {
    final style = context.text.labelSmall!.copyWith(
      color: context.palette.faint,
      fontSize: 10.5,
    );
    return Stack(
      children: [
        for (var h = 1; h < 24; h++)
          Positioned(
            top: _gridTop + h * _hourHeight - 7,
            right: 8,
            child: Text(
              DateFormat.j().format(DateTime(2000, 1, 1, h)),
              style: style,
            ),
          ),
      ],
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.days,
    required this.line,
    required this.todayIndex,
    required this.todayTint,
  });

  final int days;
  final Color line;
  final int todayIndex;
  final Color todayTint;

  @override
  void paint(Canvas canvas, Size size) {
    final columnWidth = (size.width - _gutter) / days;
    if (todayIndex >= 0 && days > 1) {
      canvas.drawRect(
        Rect.fromLTWH(
          _gutter + todayIndex * columnWidth,
          0,
          columnWidth,
          size.height,
        ),
        Paint()..color = todayTint,
      );
    }
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var h = 0; h <= 24; h++) {
      final y = _gridTop + h * _hourHeight;
      canvas.drawLine(Offset(_gutter - 4, y), Offset(size.width, y), paint);
    }
    for (var d = 0; d < days; d++) {
      final x = _gutter + d * columnWidth;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, _gridTop + 24 * _hourHeight),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.days != days ||
      old.line != line ||
      old.todayIndex != todayIndex ||
      old.todayTint != todayTint;
}

/// One day's strip of the grid: its task blocks and, for today, the line
/// marking the current time. Tapping empty space starts a task there.
class _DayColumn extends StatelessWidget {
  const _DayColumn({
    super.key,
    required this.day,
    required this.isToday,
    required this.occurrences,
  });

  final DateTime day;
  final bool isToday;
  final List<Occurrence> occurrences;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final placed = layoutDay(occurrences);
    final now = DateTime.now();
    final nowMinutes = now.hour * 60 + now.minute;
    const perMinute = _hourHeight / 60;

    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            final minutes = ((details.localPosition.dy - _gridTop) / perMinute)
                .clamp(0, minutesPerDay - 30);
            openTaskEditor(
              context,
              date: day,
              startMinutes: minutes ~/ 30 * 30,
            );
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final e in placed)
                Positioned(
                  key: ValueKey(e.occurrence.key),
                  top: _gridTop + e.start * perMinute + 1,
                  left: 1 + e.column * (width - 4) / e.columns,
                  width: (width - 4) / e.columns - 1,
                  height: (e.end - e.start) * perMinute - 2,
                  child: _EventBlock(e),
                ),
              if (isToday)
                Positioned(
                  top: _gridTop + nowMinutes * perMinute - 4,
                  left: -4,
                  right: 0,
                  child: IgnorePointer(
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: p.danger,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Expanded(
                          child: Container(height: 1.5, color: p.danger),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// A task drawn as a block whose height is its duration.
class _EventBlock extends ConsumerWidget {
  const _EventBlock(this.event);

  final PlacedEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final occurrence = event.occurrence;
    final task = occurrence.task;
    final status = occurrence.status;
    final tag = p.tag(task.colorIndex);
    final settled = status != TaskStatus.pending;
    final place = task.placeId == null
        ? null
        : ref.watch(
            placesProvider.select(
              (list) => list.where((x) => x.id == task.placeId).firstOrNull,
            ),
          );

    final start = task.startMinutes!;
    final duration = task.durationMinutes;
    final time = [
      if (status == TaskStatus.skipped) 'Skipped',
      duration == null
          ? formatMinutes(start)
          : '${formatMinutes(start)} – ${formatMinutes((start + duration) % minutesPerDay)}',
      if (place != null) place.name,
    ].join(' · ');

    final titleStyle = context.text.labelLarge!.copyWith(
      color: tag.fg,
      height: 1.25,
      decoration: status == TaskStatus.done ? TextDecoration.lineThrough : null,
      decorationColor: tag.fg,
    );
    final timeStyle = context.text.labelSmall!.copyWith(
      color: tag.fg.withValues(alpha: 0.8),
      fontWeight: FontWeight.w400,
      height: 1.25,
    );

    return Semantics(
      label: '${task.title}, $time',
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => openTaskEditor(context, task: task),
          child: AnimatedOpacity(
            duration: Motion.medium,
            opacity: settled ? 0.5 : 1,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: ColoredBox(
                color: Color.alphaBlend(tag.bg, p.bg),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final tall = box.maxHeight >= 38;
                    final showCheck = box.maxWidth >= 64;
                    final showMenu = box.maxWidth >= 150;
                    final titleLines = ((box.maxHeight - 22) / 16)
                        .floor()
                        .clamp(1, 3);
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(width: 3, color: tag.fg),
                        if (showCheck)
                          CheckCircle(
                            status: status,
                            color: tag.fg,
                            size: 15,
                            padding: 3.5,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(tasksProvider.notifier)
                                  .toggleDone(occurrence);
                            },
                          )
                        else
                          const SizedBox(width: 5),
                        Expanded(
                          // Never scrolls; it only lets text that is a
                          // pixel too tall clip instead of overflowing.
                          child: SingleChildScrollView(
                            physics: const NeverScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(top: 3, right: 4),
                            child: tall
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        task.title,
                                        maxLines: titleLines,
                                        overflow: TextOverflow.ellipsis,
                                        style: titleStyle,
                                      ),
                                      Text(
                                        time,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: timeStyle,
                                      ),
                                    ],
                                  )
                                : Row(
                                    children: [
                                      Flexible(
                                        flex: 3,
                                        child: Text(
                                          task.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: titleStyle,
                                        ),
                                      ),
                                      if (box.maxWidth >= 110) ...[
                                        const SizedBox(width: 6),
                                        Flexible(
                                          flex: 2,
                                          child: Text(
                                            time,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: timeStyle,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                          ),
                        ),
                        if (showMenu)
                          TaskMenu(
                            occurrence: occurrence,
                            compact: true,
                            color: tag.fg,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
