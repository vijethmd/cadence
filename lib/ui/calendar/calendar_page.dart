import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart';
import '../../domain/task.dart';
import '../../state/providers.dart';
import '../editor/task_editor.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';

class CalendarPage extends ConsumerStatefulWidget {
  const CalendarPage({super.key});

  @override
  ConsumerState<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends ConsumerState<CalendarPage> {
  late DateTime _month;
  late DateTime _selected;
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    _selected = today;
    _month = DateTime(today.year, today.month);
  }

  void _shift(int months) => setState(() {
    _direction = months.sign;
    _month = DateTime(_month.year, _month.month + months);
  });

  void _goToday() => setState(() {
    final today = ref.read(todayProvider);
    _direction = _month.isAfter(today) ? -1 : 1;
    _selected = today;
    _month = DateTime(today.year, today.month);
  });

  void _select(DateTime day) => setState(() {
    _selected = day;
    if (day.month != _month.month || day.year != _month.year) {
      _direction = day.isBefore(_month) ? -1 : 1;
      _month = DateTime(day.year, day.month);
    }
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final today = ref.watch(todayProvider);
    final tasks = ref.watch(tasksProvider);
    final agenda = occurrencesOn(tasks, _selected);
    final firstWeekday =
        (MaterialLocalizations.of(context).firstDayOfWeekIndex + 6) % 7 + 1;

    return PageFrame(
      title: DateFormat.yMMMM().format(_month),
      subtitle: 'Calendar',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(onPressed: _goToday, child: const Text('Today')),
          IconButton(
            tooltip: 'Previous month',
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _shift(-1),
          ),
          IconButton(
            tooltip: 'Next month',
            icon: const Icon(Icons.chevron_right),
            onPressed: () => _shift(1),
          ),
        ],
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 18, 8, 0),
            child: GestureDetector(
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() > 250) _shift(v < 0 ? 1 : -1);
              },
              child: AnimatedSwitcher(
                duration: Motion.medium,
                switchInCurve: Motion.ease,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween(
                      begin: Offset(0.04 * _direction, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                layoutBuilder: (current, previous) =>
                    Stack(alignment: Alignment.topCenter, children: [?current]),
                child: _MonthGrid(
                  key: ValueKey(_month),
                  month: _month,
                  today: today,
                  selected: _selected,
                  tasks: tasks,
                  firstWeekday: firstWeekday,
                  onSelect: _select,
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SectionLabel(
            friendlyDay(_selected, now: today) ==
                    DateFormat.MMMEd().format(_selected)
                ? DateFormat.MMMMEEEEd().format(_selected)
                : '${friendlyDay(_selected, now: today)} · ${DateFormat.MMMd().format(_selected)}',
            count: agenda.isEmpty ? null : agenda.length,
            trailing: TextButton.icon(
              onPressed: () => openTaskEditor(context, date: _selected),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add'),
            ),
          ),
        ),
        if (agenda.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
              child: Text(
                'Nothing scheduled.',
                style: context.text.bodyMedium!.copyWith(color: p.faint),
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: agenda.length,
            itemBuilder: (context, i) =>
                TaskTile(agenda[i], key: ValueKey(agenda[i].key)),
          ),
      ],
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    super.key,
    required this.month,
    required this.today,
    required this.selected,
    required this.tasks,
    required this.firstWeekday,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime today;
  final DateTime selected;
  final List<Task> tasks;

  /// 1 = Monday … 7 = Sunday.
  final int firstWeekday;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lead = (month.weekday - firstWeekday) % 7;
    final gridStart = addDays(month, -lead);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final weeks = ((lead + daysInMonth) / 7).ceil();

    return LayoutBuilder(
      builder: (context, box) {
        // Roomy cells list task titles; tight ones fall back to dots.
        final roomy = box.maxWidth >= 620;
        final cellHeight = roomy ? 96.0 : 52.0;
        return Column(
          children: [
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        DateFormat.E().format(addDays(gridStart, i)),
                        textAlign: roomy ? TextAlign.start : TextAlign.center,
                        style: context.text.labelSmall!.copyWith(
                          color: p.faint,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Container(
              decoration: roomy
                  ? BoxDecoration(
                      border: Border(
                        top: BorderSide(color: p.border),
                        left: BorderSide(color: p.border),
                      ),
                    )
                  : null,
              child: Column(
                children: [
                  for (var w = 0; w < weeks; w++)
                    Row(
                      children: [
                        for (var d = 0; d < 7; d++)
                          Expanded(
                            child: _DayCell(
                              day: addDays(gridStart, w * 7 + d),
                              inMonth:
                                  addDays(gridStart, w * 7 + d).month ==
                                  month.month,
                              isToday: sameDay(
                                addDays(gridStart, w * 7 + d),
                                today,
                              ),
                              isSelected: sameDay(
                                addDays(gridStart, w * 7 + d),
                                selected,
                              ),
                              occurrences: occurrencesOn(
                                tasks,
                                addDays(gridStart, w * 7 + d),
                              ),
                              roomy: roomy,
                              height: cellHeight,
                              onTap: onSelect,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.occurrences,
    required this.roomy,
    required this.height,
    required this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final List<Occurrence> occurrences;
  final bool roomy;
  final double height;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final number = Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isToday ? p.accent : Colors.transparent,
        shape: BoxShape.circle,
      ),
      child: Text(
        '${day.day}',
        style: context.text.labelMedium!.copyWith(
          color: isToday
              ? p.onAccent
              : inMonth
              ? p.text
              : p.faint,
          fontWeight: isToday || isSelected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
    final label =
        '${DateFormat.MMMMEEEEd().format(day)}, '
        '${occurrences.isEmpty ? 'no tasks' : '${occurrences.length} task${occurrences.length == 1 ? '' : 's'}'}';

    if (!roomy) {
      return Tappable(
        onTap: () => onTap(day),
        semanticLabel: label,
        selected: isSelected,
        radius: 10,
        child: SizedBox(
          height: height,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              number,
              const SizedBox(height: 4),
              SizedBox(
                height: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final o in occurrences.take(3))
                      Container(
                        width: 5,
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          color: p
                              .tag(o.task.colorIndex)
                              .fg
                              .withValues(alpha: o.isPending ? 1 : 0.35),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    const shown = 2;
    return Tappable(
      onTap: () => onTap(day),
      semanticLabel: label,
      radius: 0,
      color: isSelected
          ? p.accent.withValues(alpha: 0.07)
          : (inMonth ? null : p.sidebar),
      border: Border(
        right: BorderSide(color: p.border),
        bottom: BorderSide(color: p.border),
      ),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(5, 4, 5, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              number,
              const SizedBox(height: 3),
              for (final o in occurrences.take(shown))
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: p
                          .tag(o.task.colorIndex)
                          .bg
                          .withValues(alpha: o.isPending ? 1 : 0.5),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      o.task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall!.copyWith(
                        fontSize: 11,
                        color: p
                            .tag(o.task.colorIndex)
                            .fg
                            .withValues(alpha: o.isPending ? 1 : 0.6),
                        decoration: o.isDone
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ),
              if (occurrences.length > shown)
                Padding(
                  padding: const EdgeInsets.only(left: 5),
                  child: Text(
                    '+${occurrences.length - shown} more',
                    style: context.text.labelSmall!.copyWith(
                      fontSize: 10.5,
                      color: p.faint,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
