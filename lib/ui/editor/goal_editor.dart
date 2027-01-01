import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/dates.dart';
import '../../domain/goal.dart';
import '../../services/notifications/reminder.dart';
import '../../state/providers.dart';
import '../../domain/icon_keys.dart';
import '../icons.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<void> openGoalEditor(BuildContext context, {Goal? goal}) =>
    showAdaptiveSheet(context, builder: (_) => GoalEditor(goal: goal));

const _cadences = {
  0: 'Never',
  1: 'Every day',
  2: 'Every 2 days',
  3: 'Every 3 days',
  7: 'Every week',
};

class GoalEditor extends ConsumerStatefulWidget {
  const GoalEditor({super.key, this.goal});
  final Goal? goal;

  @override
  ConsumerState<GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends ConsumerState<GoalEditor> {
  late Goal _draft;
  late final TextEditingController _title;
  late final TextEditingController _target;
  late final TextEditingController _unit;
  bool get _isNew => widget.goal == null;

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    _draft =
        widget.goal ??
        Goal(
          id: newId(),
          title: '',
          target: 0,
          startDate: today,
          deadline: addDays(today, 30),
          createdAt: DateTime.now(),
        );
    _title = TextEditingController(text: _draft.title);
    _target = TextEditingController(
      text: _draft.target > 0
          ? formatNumber(_draft.target).replaceAll(',', '')
          : '',
    );
    _unit = TextEditingController(text: _draft.unit);
  }

  @override
  void dispose() {
    _title.dispose();
    _target.dispose();
    _unit.dispose();
    super.dispose();
  }

  double? get _targetValue =>
      double.tryParse(_target.text.replaceAll(',', '').trim());

  bool get _valid => _title.text.trim().isNotEmpty && (_targetValue ?? 0) > 0;

  void _set(Goal g) => setState(() => _draft = g);

  Future<void> _save() async {
    if (!_valid) return;
    final goal = _draft.copyWith(
      title: _title.text.trim(),
      target: _targetValue,
      unit: _unit.text.trim(),
    );
    await ref.read(goalsProvider.notifier).save(goal);
    if (goal.remindEveryDays > 0) {
      final sink = ref.read(reminderSinkProvider);
      if (await sink.permission() == NotificationPermission.notDetermined) {
        await sink.requestPermission();
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickDeadline() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.deadline,
      firstDate: _draft.startDate,
      lastDate: DateTime(2100),
      helpText: 'Finish by',
    );
    if (picked != null) _set(_draft.copyWith(deadline: dateOnly(picked)));
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.startDate,
      firstDate: DateTime(2020),
      lastDate: _draft.deadline,
      helpText: 'Start on',
    );
    if (picked != null) _set(_draft.copyWith(startDate: dateOnly(picked)));
  }

  Future<void> _pickTime() async {
    final m = _draft.remindAtMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
    );
    if (picked != null) {
      _set(_draft.copyWith(remindAtMinutes: picked.hour * 60 + picked.minute));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final days = daysBetween(dateOnly(DateTime.now()), _draft.deadline);

    Widget valueChip(String label, VoidCallback onTap) => Tappable(
      onTap: onTap,
      radius: 6,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Text(label, style: context.text.bodyMedium),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: _isNew ? 'New goal' : 'Edit goal'),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PopupMenuButton<String>(
                      tooltip: 'Icon',
                      onSelected: (e) => _set(_draft.copyWith(icon: e)),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          enabled: false,
                          child: SizedBox(
                            width: 240,
                            child: Wrap(
                              children: [
                                for (final e in goalIconKeys)
                                  Tappable(
                                    padding: const EdgeInsets.all(8),
                                    onTap: () => Navigator.of(context).pop(e),
                                    selected: e == _draft.icon,
                                    child: Icon(
                                      goalIcon(e),
                                      size: 22,
                                      color: p.text,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      child: Container(
                        width: 48,
                        height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.tag(_draft.colorIndex).bg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          goalIcon(_draft.icon),
                          size: 24,
                          color: p.tag(_draft.colorIndex).fg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _title,
                        autofocus: _isNew,
                        textCapitalization: TextCapitalization.sentences,
                        style: context.text.headlineSmall,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Goal, e.g. Walk 30,000 steps',
                          hintStyle: context.text.headlineSmall!.copyWith(
                            color: p.faint,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: _Labelled(
                        label: 'Target',
                        child: TextField(
                          controller: _target,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(hintText: '30000'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _Labelled(
                        label: 'Unit',
                        child: TextField(
                          controller: _unit,
                          decoration: const InputDecoration(hintText: 'steps'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(color: p.border),
                const SizedBox(height: 8),
                PropertyRow(
                  icon: Icons.play_arrow_outlined,
                  label: 'Start',
                  child: valueChip(
                    DateFormat.yMMMd().format(_draft.startDate),
                    _pickStart,
                  ),
                ),
                PropertyRow(
                  icon: Icons.flag_outlined,
                  label: 'Finish by',
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      valueChip(
                        DateFormat.yMMMd().format(_draft.deadline),
                        _pickDeadline,
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Text(
                          days >= 0
                              ? '$days day${days == 1 ? '' : 's'} from now'
                              : 'in the past',
                          style: context.text.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
                PropertyRow(
                  icon: Icons.notifications_none,
                  label: 'Remind me',
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ChoiceButton<int>(
                        value: _draft.remindEveryDays,
                        options: {..._cadences}
                          ..putIfAbsent(
                            _draft.remindEveryDays,
                            () => 'Every ${_draft.remindEveryDays} days',
                          ),
                        onChanged: (v) =>
                            _set(_draft.copyWith(remindEveryDays: v)),
                      ),
                      if (_draft.remindEveryDays > 0) ...[
                        Text('at', style: context.text.bodySmall),
                        valueChip(
                          formatMinutes(_draft.remindAtMinutes),
                          _pickTime,
                        ),
                      ],
                    ],
                  ),
                ),
                PropertyRow(
                  icon: Icons.palette_outlined,
                  label: 'Colour',
                  child: ColorDots(
                    selected: _draft.colorIndex,
                    onChanged: (i) => _set(_draft.copyWith(colorIndex: i)),
                  ),
                ),
                if (_draft.remindEveryDays > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      'Each reminder tells you how many days are left and the '
                      'daily pace needed to finish on time.',
                      style: context.text.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
        ),
        Divider(color: p.border),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _valid ? _save : null,
                child: Text(_isNew ? 'Create goal' : 'Save'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 6),
        child: Text(label, style: context.text.labelSmall),
      ),
      child,
    ],
  );
}
