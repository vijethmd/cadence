import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart';
import '../../domain/goal.dart';
import '../../domain/goal_pace.dart';
import '../../state/providers.dart';
import '../editor/goal_editor.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'goal_widgets.dart';

Future<void> openGoalDetail(BuildContext context, String goalId) =>
    showAdaptiveSheet(
      context,
      maxWidth: 560,
      builder: (_) => GoalDetail(goalId: goalId),
    );

class GoalDetail extends ConsumerStatefulWidget {
  const GoalDetail({super.key, required this.goalId});
  final String goalId;

  @override
  ConsumerState<GoalDetail> createState() => _GoalDetailState();
}

class _GoalDetailState extends ConsumerState<GoalDetail> {
  final _amount = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _amount.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _log(Goal goal, [double? preset]) {
    final amount =
        preset ?? double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amount == null || amount == 0) {
      _focus.requestFocus();
      return;
    }
    HapticFeedback.lightImpact();
    final willAchieve =
        !goal.isAchieved && goal.progress + amount >= goal.target;
    ref.read(goalsProvider.notifier).addProgress(goal.id, amount);
    _amount.clear();
    // Get the sheet out of the way so the celebration has the whole screen.
    if (willAchieve) Navigator.of(context).pop();
  }

  /// A few sensible one-tap amounts based on the pace needed.
  List<double> _presets(Goal goal, GoalPace pace) {
    final base = pace.perDay > 0 ? pace.perDay : goal.target / 30;
    double nice(double v) {
      if (v <= 1) return 1;
      final mag = [
        1,
        2,
        5,
        10,
        20,
        25,
        50,
        100,
        200,
        250,
        500,
        1000,
        2000,
        2500,
        5000,
        10000,
        20000,
        50000,
      ];
      return mag.lastWhere((m) => m <= v, orElse: () => 1).toDouble();
    }

    final a = nice(base / 2), b = nice(base), c = nice(base * 2);
    return {a, b, c}.toList()..sort();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final goal = ref.watch(
      goalsProvider.select(
        (list) => list.where((g) => g.id == widget.goalId).firstOrNull,
      ),
    );
    if (goal == null) return const SizedBox(height: 120);
    final today = ref.watch(todayProvider);
    final pace = GoalPace(goal, today);
    final tag = p.tag(goal.colorIndex);
    final logs = goal.logs.reversed.toList();
    final unit = goal.unit.isEmpty ? '' : ' ${goal.unit}';

    Widget stat(String value, String label) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: context.text.titleLarge,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: context.text.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(
          title: 'Goal',
          actions: [
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: () => openGoalEditor(context, goal: goal),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () {
                final goals = ref.read(goalsProvider.notifier);
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(context).pop();
                goals.delete(goal.id);
                messenger
                  ..clearSnackBars()
                  ..showSnackBar(
                    SnackBar(
                      content: Text('Deleted "${goal.title}"'),
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () => goals.save(goal),
                      ),
                    ),
                  );
              },
            ),
          ],
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ProgressRing(
                      value: goal.fraction,
                      size: 92,
                      stroke: 8,
                      color: tag.fg,
                      child: Text(
                        goal.emoji,
                        style: const TextStyle(fontSize: 34),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(goal.title, style: context.text.headlineSmall),
                          const SizedBox(height: 4),
                          Text(
                            pace.progressLabel,
                            style: context.text.bodyMedium!.copyWith(
                              color: p.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          PacePill(pace),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Surface(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 8,
                  ),
                  child: Row(
                    children: [
                      stat('${(goal.fraction * 100).round()}%', 'complete'),
                      stat(
                        goal.isAchieved ? '🎉' : '${pace.daysLeft.abs()}',
                        goal.isAchieved
                            ? 'achieved'
                            : pace.daysLeft < 0
                            ? 'days overdue'
                            : pace.daysLeft == 1
                            ? 'day left'
                            : 'days left',
                      ),
                      stat(
                        goal.isAchieved
                            ? '0'
                            : formatNumber(pace.perDay.ceilToDouble()),
                        '${goal.unit.isEmpty ? '' : '${goal.unit} '}per day needed',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text('Log progress', style: context.text.titleSmall),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _amount,
                        focusNode: _focus,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        onSubmitted: (_) => _log(goal),
                        decoration: InputDecoration(
                          hintText: 'Amount',
                          suffixText: goal.unit,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: tag.fg,
                        foregroundColor: p.bg,
                      ),
                      onPressed: () => _log(goal),
                      child: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final v in _presets(goal, pace))
                      Tappable(
                        onTap: () => _log(goal, v),
                        radius: 6,
                        color: tag.bg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Text(
                          '+${formatNumber(v)}',
                          style: context.text.labelMedium!.copyWith(
                            color: tag.fg,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                GoalChart(goal: goal, today: today),
                const SizedBox(height: 18),
                Text('History', style: context.text.titleSmall),
                const SizedBox(height: 4),
                if (logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      'Nothing logged yet.',
                      style: context.text.bodySmall,
                    ),
                  )
                else
                  for (final log in logs.take(40))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 92,
                            child: Text(
                              '${log.amount >= 0 ? '+' : ''}${formatNumber(log.amount)}$unit',
                              style: context.text.labelLarge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              [
                                friendlyDay(dateOnly(log.at), now: today),
                                DateFormat.jm().format(log.at),
                                if (log.note.isNotEmpty) log.note,
                              ].join(' · '),
                              style: context.text.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove entry',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close, size: 15, color: p.faint),
                            onPressed: () => ref
                                .read(goalsProvider.notifier)
                                .removeLog(goal.id, log.id),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
