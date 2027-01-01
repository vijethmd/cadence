import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart';
import '../../domain/goal.dart';
import '../../domain/goal_pace.dart';
import '../../domain/task.dart';
import '../../state/providers.dart';
import '../goals/goal_detail.dart';
import '../goals/goals_page.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';
import 'quick_add_bar.dart';

class TodayPage extends ConsumerWidget {
  const TodayPage({super.key, this.quickAddFocus});

  final FocusNode? quickAddFocus;

  static String greeting(int hour) {
    if (hour < 5) return 'Good night';
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final today = ref.watch(todayProvider);
    final tasks = ref.watch(tasksProvider);
    final goals = sortGoals(
      ref.watch(goalsProvider),
    ).where((g) => !g.isAchieved).toList();

    final todays = occurrencesOn(tasks, today);
    final overdue = overdueOccurrences(tasks, today);
    final anytime = anytimeOccurrences(tasks);
    final anytimeOpen = anytime.where((o) => o.isPending).toList();
    final anytimeSettled = anytime.where((o) => !o.isPending).toList();

    SliverList list(List<Occurrence> items, {bool showDate = false}) =>
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (context, i) => TaskTile(
            items[i],
            key: ValueKey(items[i].key),
            showDate: showDate,
          ),
        );

    return PageFrame(
      title: greeting(DateTime.now().hour),
      subtitle: DateFormat.MMMMEEEEd().format(today),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
            child: _DaySummary(today: today, tasks: tasks, todays: todays),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
            child: QuickAddBar(defaultDate: today, focusNode: quickAddFocus),
          ),
        ),
        if (overdue.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionLabel(
              'Overdue',
              count: overdue.length,
              color: p.danger,
            ),
          ),
          list(overdue, showDate: true),
        ],
        SliverToBoxAdapter(child: SectionLabel('Today', count: todays.length)),
        if (todays.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              emoji: overdue.isEmpty ? '🌤️' : '📋',
              title: 'Nothing planned for today',
              message: 'Add something above, or enjoy the open day.',
            ),
          )
        else
          list(todays),
        if (anytime.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionLabel('Anytime', count: anytimeOpen.length),
          ),
          list([...anytimeOpen, ...anytimeSettled]),
        ],
        if (goals.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SectionLabel('Goals in progress')),
          SliverList.builder(
            itemCount: goals.length,
            itemBuilder: (context, i) => _GoalRow(goal: goals[i], today: today),
          ),
        ],
      ],
    );
  }
}

/// Progress ring for the day, what is next, and the last seven days.
class _DaySummary extends StatelessWidget {
  const _DaySummary({
    required this.today,
    required this.tasks,
    required this.todays,
  });

  final DateTime today;
  final List<Task> tasks;
  final List<Occurrence> todays;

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
      headline = 'A clear day';
      detail = 'Nothing scheduled yet.';
    } else if (done == total) {
      headline = 'All done';
      detail = 'Everything for today is finished.';
    } else {
      headline = '$done of $total done';
      detail = next != null
          ? 'Next: ${next.task.title} at ${formatMinutes(next.task.startMinutes!)}'
          : '${total - done} left for today.';
    }

    final week = [
      for (var i = 6; i >= 0; i--)
        () {
          final day = addDays(today, -i);
          final occ = occurrencesOn(
            tasks,
            day,
          ).where((o) => o.status != TaskStatus.skipped).toList();
          return (
            day: day,
            total: occ.length,
            done: occ.where((o) => o.isDone).length,
          );
        }(),
    ];

    return Surface(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          ProgressRing(
            value: total == 0 ? 0 : done / total,
            size: 64,
            stroke: 7,
            color: done == total && total > 0 ? p.success : p.accent,
            child: total > 0 && done == total
                ? Icon(Icons.check_rounded, color: p.success, size: 28)
                : Text(
                    total == 0 ? '–' : '${(done / total * 100).round()}%',
                    style: context.text.titleSmall,
                  ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(headline, style: context.text.titleLarge),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium!.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            label: 'Completion over the last seven days',
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in week)
                  Tooltip(
                    message:
                        '${DateFormat.E().format(d.day)}: ${d.done} of ${d.total} done',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2.5),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 8,
                            height: 40,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: AnimatedContainer(
                                duration: Motion.slow,
                                curve: Motion.ease,
                                width: 8,
                                height: d.total == 0
                                    ? 4
                                    : 4 + 36 * d.done / d.total,
                                decoration: BoxDecoration(
                                  color: d.total == 0
                                      ? p.hover
                                      : d.done == d.total
                                      ? p.success
                                      : p.accent.withValues(
                                          alpha: d.done == 0 ? 0.25 : 0.8,
                                        ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            DateFormat.E().format(d.day)[0],
                            style: context.text.labelSmall!.copyWith(
                              fontSize: 10,
                              color: sameDay(d.day, today) ? p.text : p.faint,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.goal, required this.today});
  final Goal goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pace = GoalPace(goal, today);
    final tag = p.tag(goal.colorIndex);
    return Tappable(
      onTap: () => openGoalDetail(context, goal.id),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        children: [
          ProgressRing(
            value: goal.fraction,
            size: 36,
            stroke: 4,
            color: tag.fg,
            child: Text(goal.emoji, style: const TextStyle(fontSize: 14)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  goal.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  '${pace.progressLabel} · ${pace.daysLeftLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${(goal.fraction * 100).round()}%',
            style: context.text.labelLarge!.copyWith(color: tag.fg),
          ),
        ],
      ),
    );
  }
}
