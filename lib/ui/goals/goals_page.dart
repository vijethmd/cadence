import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/goal.dart';
import '../../domain/goal_pace.dart';
import '../../state/providers.dart';
import '../editor/goal_editor.dart';
import '../icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'goal_detail.dart';
import 'goal_widgets.dart';

/// Active goals first (nearest deadline on top), then achieved ones.
List<Goal> sortGoals(List<Goal> goals) => [...goals]
  ..sort((a, b) {
    if (a.isAchieved != b.isAchieved) return a.isAchieved ? 1 : -1;
    return a.deadline.compareTo(b.deadline);
  });

class GoalsPage extends ConsumerWidget {
  const GoalsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = sortGoals(ref.watch(goalsProvider));
    final today = ref.watch(todayProvider);
    final active = goals.where((g) => !g.isAchieved).toList();
    final achieved = goals.where((g) => g.isAchieved).toList();

    SliverGrid grid(List<Goal> list) => SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 400,
        mainAxisExtent: 158,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: list.length,
      itemBuilder: (context, i) => GoalCard(goal: list[i], today: today),
    );

    return PageFrame(
      title: 'Goals',
      subtitle: 'Targets with a deadline',
      trailing: FilledButton.icon(
        onPressed: () => openGoalEditor(context),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('New goal'),
      ),
      slivers: [
        if (goals.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.flag_outlined,
              title: 'Set your first goal',
              message:
                  'Pick a target and a date, like 30,000 steps by the end of the '
                  'month. Cadence tracks your pace and reminds you how many days '
                  'are left.',
              action: OutlinedButton.icon(
                onPressed: () => openGoalEditor(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Create a goal'),
              ),
            ),
          ),
        if (active.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 22)),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            sliver: grid(active),
          ),
        ],
        if (achieved.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: SectionLabel('Achieved', count: achieved.length),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            sliver: grid(achieved),
          ),
        ],
      ],
    );
  }
}

class GoalCard extends StatelessWidget {
  const GoalCard({super.key, required this.goal, required this.today});
  final Goal goal;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final pace = GoalPace(goal, today);
    final tag = p.tag(goal.colorIndex);
    return Tappable(
      onTap: () => openGoalDetail(context, goal.id),
      radius: 12,
      color: p.raised,
      border: Border.all(color: p.border),
      padding: const EdgeInsets.all(16),
      semanticLabel:
          '${goal.title}, ${pace.progressLabel}, ${pace.daysLeftLabel}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tag.bg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(goalIcon(goal.icon), size: 20, color: tag.fg),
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
                      style: context.text.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(pace.daysLeftLabel, style: context.text.bodySmall),
                  ],
                ),
              ),
              Text(
                '${(goal.fraction * 100).round()}%',
                style: context.text.titleMedium!.copyWith(color: tag.fg),
              ),
            ],
          ),
          const Spacer(),
          ProgressBar(value: goal.fraction, color: tag.fg),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  pace.progressLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall,
                ),
              ),
              PacePill(pace),
            ],
          ),
        ],
      ),
    );
  }
}
