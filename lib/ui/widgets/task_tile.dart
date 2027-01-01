import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../domain/task.dart';
import '../../state/providers.dart';
import '../editor/task_editor.dart';
import '../theme.dart';
import 'common.dart';

/// The round checkbox: empty, ticked (done) or dashed (skipped).
class CheckCircle extends StatelessWidget {
  const CheckCircle({
    super.key,
    required this.status,
    required this.color,
    required this.onTap,
    this.size = 22,
    this.padding = 9,
  });

  final TaskStatus status;
  final Color color;
  final VoidCallback onTap;
  final double size;

  /// Space around the circle that still counts as the tap target.
  final double padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final done = status == TaskStatus.done;
    final skipped = status == TaskStatus.skipped;
    return Semantics(
      checked: done,
      label: done ? 'Mark as not done' : 'Mark as done',
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(padding),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: done ? 1 : 0),
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutBack,
              builder: (context, t, _) => Transform.scale(
                scale: 1 + 0.12 * (t > 0.5 ? 1 - t : t) * 2,
                child: AnimatedContainer(
                  duration: Motion.fast,
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done
                        ? color
                        : skipped
                        ? p.hover
                        : Colors.transparent,
                    border: Border.all(
                      color: done
                          ? color
                          : skipped
                          ? p.border
                          : color.withValues(alpha: 0.7),
                      width: 1.8,
                    ),
                  ),
                  child: skipped
                      ? Icon(Icons.remove, size: size * 0.6, color: p.muted)
                      : CustomPaint(
                          painter: _TickPainter(t.clamp(0.0, 1.0), p.bg),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.27, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.68)
      ..lineTo(size.width * 0.74, size.height * 0.34);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * t),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.t != t || old.color != color;
}

/// One task occurrence in a list.
class TaskTile extends ConsumerWidget {
  const TaskTile(this.occurrence, {super.key, this.showDate = false});

  final Occurrence occurrence;

  /// Show the day as well as the time, for lists that span several days.
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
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
    final today = ref.watch(todayProvider);
    final overdue =
        status == TaskStatus.pending &&
        occurrence.day != null &&
        occurrence.day!.isBefore(today);
    final streak = task.isRecurring ? task.streak(today) : 0;

    final pills = <Widget>[
      if (showDate && occurrence.day != null)
        Pill(
          friendlyDay(occurrence.day!, now: today),
          icon: Icons.event_outlined,
          fg: overdue ? p.danger : null,
          bg: overdue ? p.danger.withValues(alpha: 0.1) : null,
        ),
      if (task.startMinutes != null)
        Pill(
          task.durationMinutes == null
              ? formatMinutes(task.startMinutes!)
              : '${formatMinutes(task.startMinutes!)} · ${formatDuration(task.durationMinutes!)}',
          icon: Icons.schedule,
        ),
      if (place != null)
        Pill(
          place.name,
          icon: task.placeTrigger == PlaceTrigger.arrive
              ? Icons.near_me_outlined
              : Icons.logout,
        ),
      if (task.isRecurring) Pill(task.repeat.label, icon: Icons.repeat),
      if (streak >= 2)
        Pill(
          '$streak streak',
          icon: Icons.local_fire_department_outlined,
          fg: p.warning,
          bg: p.warning.withValues(alpha: 0.12),
        ),
      if (task.reminderMinutes != null && !settled)
        Pill('', icon: Icons.notifications_none),
      if (status == TaskStatus.skipped) const Pill('Skipped'),
    ];

    void toggle() {
      HapticFeedback.selectionClick();
      ref.read(tasksProvider.notifier).toggleDone(occurrence);
    }

    return Tappable(
      onTap: () => openTaskEditor(context, task: task),
      padding: const EdgeInsets.fromLTRB(0, 3, 4, 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CheckCircle(status: status, color: tag.fg, onTap: toggle),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 9, bottom: 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: Motion.medium,
                    style: context.text.bodyLarge!.copyWith(
                      color: settled ? p.faint : p.text,
                      decoration: status == TaskStatus.done
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: p.faint,
                    ),
                    child: Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (task.notes.isNotEmpty && !settled)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        task.notes,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodySmall,
                      ),
                    ),
                  if (pills.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: AnimatedOpacity(
                        duration: Motion.medium,
                        opacity: settled ? 0.55 : 1,
                        child: Wrap(spacing: 5, runSpacing: 5, children: pills),
                      ),
                    ),
                ],
              ),
            ),
          ),
          TaskMenu(occurrence: occurrence, overdue: overdue),
        ],
      ),
    );
  }
}

enum _Action { skip, unskip, today, tomorrow, edit, delete }

/// The "more" menu for one occurrence: skip, move, edit, delete.
class TaskMenu extends ConsumerWidget {
  const TaskMenu({
    super.key,
    required this.occurrence,
    this.overdue = false,
    this.compact = false,
    this.color,
  });

  final Occurrence occurrence;
  final bool overdue;

  /// A small button for tight spots such as timeline blocks.
  final bool compact;
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final task = occurrence.task;
    final status = occurrence.status;
    PopupMenuItem<_Action> item(
      _Action a,
      IconData icon,
      String label, {
      Color? color,
    }) => PopupMenuItem(
      value: a,
      height: 38,
      child: Row(
        children: [
          Icon(icon, size: 16, color: color ?? p.muted),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );
    return PopupMenuButton<_Action>(
      tooltip: 'More',
      icon: compact ? null : Icon(Icons.more_horiz, size: 18, color: p.faint),
      padding: EdgeInsets.zero,
      child: compact
          ? Padding(
              padding: const EdgeInsets.all(3),
              child: Icon(Icons.more_horiz, size: 15, color: color ?? p.muted),
            )
          : null,
      itemBuilder: (context) => [
        if (status == TaskStatus.skipped)
          item(_Action.unskip, Icons.undo, 'Undo skip')
        else if (status == TaskStatus.pending)
          item(_Action.skip, Icons.remove_circle_outline, "Won't do"),
        if (!task.isRecurring && status == TaskStatus.pending) ...[
          if (overdue || task.isAnytime)
            item(_Action.today, Icons.today_outlined, 'Move to today'),
          item(_Action.tomorrow, Icons.east, 'Move to tomorrow'),
        ],
        item(_Action.edit, Icons.edit_outlined, 'Edit'),
        item(_Action.delete, Icons.delete_outline, 'Delete', color: p.danger),
      ],
      onSelected: (action) {
        final tasks = ref.read(tasksProvider.notifier);
        final today = ref.read(todayProvider);
        switch (action) {
          case _Action.skip:
            tasks.setStatus(occurrence, TaskStatus.skipped);
          case _Action.unskip:
            tasks.setStatus(occurrence, TaskStatus.pending);
          case _Action.today:
            tasks.reschedule(task, today);
          case _Action.tomorrow:
            tasks.reschedule(task, addDays(today, 1));
          case _Action.edit:
            openTaskEditor(context, task: task);
          case _Action.delete:
            deleteTaskWithUndo(context, ref, task);
        }
      },
    );
  }
}

void deleteTaskWithUndo(BuildContext context, WidgetRef ref, Task task) {
  final tasks = ref.read(tasksProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);
  tasks.delete(task.id);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text('Deleted "${task.title}"'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => tasks.save(task),
        ),
      ),
    );
}
