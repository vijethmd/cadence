import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../domain/task.dart';
import '../../services/notifications/reminder.dart';
import '../../services/notifications/reminder_planner.dart';
import '../../state/providers.dart';
import '../places/place_editor.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/task_tile.dart';

/// Opens the editor for [task], or for a new task (optionally on [date]).
Future<void> openTaskEditor(
  BuildContext context, {
  Task? task,
  DateTime? date,
  int? startMinutes,
  bool anytime = false,
}) => showAdaptiveSheet(
  context,
  builder: (_) => TaskEditor(
    task: task,
    initialDate: date,
    initialStart: startMinutes,
    anytime: anytime,
  ),
);

class TaskEditor extends ConsumerStatefulWidget {
  const TaskEditor({
    super.key,
    this.task,
    this.initialDate,
    this.initialStart,
    this.anytime = false,
  });

  final Task? task;
  final DateTime? initialDate;

  /// Minutes after midnight to start a new task at, as when a slot on the
  /// timeline is tapped.
  final int? initialStart;
  final bool anytime;

  @override
  ConsumerState<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends ConsumerState<TaskEditor> {
  late Task _draft;
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late final TextEditingController _amount;
  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    _draft =
        widget.task ??
        Task(
          id: newId(),
          title: '',
          createdAt: DateTime.now(),
          date: widget.anytime
              ? null
              : dateOnly(widget.initialDate ?? DateTime.now()),
          startMinutes: widget.anytime ? null : widget.initialStart,
          durationMinutes: widget.anytime || widget.initialStart == null
              ? null
              : 60,
          reminderMinutes: widget.anytime || widget.initialStart == null
              ? null
              : defaultReminderLead,
        );
    _title = TextEditingController(text: _draft.title);
    _notes = TextEditingController(text: _draft.notes);
    _amount = TextEditingController(
      text: _draft.goalAmount == null
          ? ''
          : formatNumber(_draft.goalAmount!).replaceAll(',', ''),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _set(Task next) => setState(() => _draft = next);

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final amount = double.tryParse(_amount.text.trim());
    var task = _draft.copyWith(
      title: title,
      notes: _notes.text.trim(),
      goalAmount: _draft.goalId == null ? null : amount,
    );
    // A time reminder needs a day to fire on.
    if (task.date == null) {
      task = task.copyWith(
        reminderMinutes: null,
        startMinutes: null,
        durationMinutes: null,
        repeat: RepeatRule.none,
      );
    }
    await ref.read(tasksProvider.notifier).save(task);
    if (task.reminderMinutes != null) {
      // Asking in context, right after the user chose a reminder, is when
      // the permission prompt makes sense to them.
      final sink = ref.read(reminderSinkProvider);
      if (await sink.permission() == NotificationPermission.notDetermined) {
        await sink.requestPermission();
      }
    }
    if (task.placeId != null && !ref.read(placeWatchProvider).enabled) {
      await ref.read(placeWatchProvider.notifier).enable();
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _draft.date ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) _set(_draft.copyWith(date: dateOnly(picked)));
  }

  Future<void> _pickTime() async {
    final start = _draft.startMinutes;
    final picked = await showTimePicker(
      context: context,
      initialTime: start == null
          ? TimeOfDay(hour: (TimeOfDay.now().hour + 1) % 24, minute: 0)
          : TimeOfDay(hour: start ~/ 60, minute: start % 60),
    );
    if (picked != null) {
      _set(
        _draft.copyWith(
          startMinutes: picked.hour * 60 + picked.minute,
          // A timed task almost always wants a nudge; default to one.
          reminderMinutes: _isNew && _draft.reminderMinutes == null
              ? defaultReminderLead
              : _draft.reminderMinutes,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final places = ref.watch(placesProvider);
    final goals = ref.watch(goalsProvider);
    final today = ref.watch(todayProvider);
    final date = _draft.date;

    Widget chip(String label, bool selected, VoidCallback onTap) => Tappable(
      onTap: onTap,
      radius: 6,
      selected: selected,
      color: selected ? p.accent.withValues(alpha: 0.12) : null,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      child: Text(
        label,
        style: context.text.labelMedium!.copyWith(
          color: selected ? p.accent : p.muted,
        ),
      ),
    );

    final isToday = date != null && sameDay(date, today);
    final isTomorrow = date != null && sameDay(date, addDays(today, 1));

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _save,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(
            title: _isNew ? 'New task' : 'Edit task',
            actions: [
              if (!_isNew)
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () {
                    Navigator.of(context).pop();
                    deleteTaskWithUndo(context, ref, widget.task!);
                  },
                ),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _title,
                    autofocus: _isNew,
                    textCapitalization: TextCapitalization.sentences,
                    style: context.text.headlineSmall,
                    onSubmitted: (_) => _save(),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'What needs doing?',
                      hintStyle: context.text.headlineSmall!.copyWith(
                        color: p.faint,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                  TextField(
                    controller: _notes,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    style: context.text.bodyMedium,
                    decoration: const InputDecoration(
                      hintText: 'Add notes',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: EdgeInsets.only(bottom: 10),
                    ),
                  ),
                  Divider(color: p.border),
                  const SizedBox(height: 8),
                  PropertyRow(
                    icon: Icons.event_outlined,
                    label: 'Date',
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        chip(
                          'Today',
                          isToday,
                          () => _set(_draft.copyWith(date: today)),
                        ),
                        chip(
                          'Tomorrow',
                          isTomorrow,
                          () => _set(_draft.copyWith(date: addDays(today, 1))),
                        ),
                        chip(
                          date != null && !isToday && !isTomorrow
                              ? friendlyDay(date, now: today)
                              : 'Pick a date',
                          date != null && !isToday && !isTomorrow,
                          _pickDate,
                        ),
                        chip(
                          'Anytime',
                          date == null,
                          () => _set(_draft.copyWith(date: null)),
                        ),
                      ],
                    ),
                  ),
                  if (date != null) ...[
                    PropertyRow(
                      icon: Icons.schedule,
                      label: 'Time',
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          chip(
                            _draft.startMinutes == null
                                ? 'All day'
                                : formatMinutes(_draft.startMinutes!),
                            _draft.startMinutes != null,
                            _pickTime,
                          ),
                          if (_draft.startMinutes != null) ...[
                            ChoiceButton<int?>(
                              value: _draft.durationMinutes,
                              placeholder: 'Duration',
                              options:
                                  <int?, String>{
                                    null: 'No duration',
                                    15: '15 min',
                                    30: '30 min',
                                    45: '45 min',
                                    60: '1 hour',
                                    90: '1.5 hours',
                                    120: '2 hours',
                                    180: '3 hours',
                                  }..putIfAbsent(
                                    _draft.durationMinutes,
                                    () =>
                                        formatDuration(_draft.durationMinutes!),
                                  ),
                              onChanged: (v) =>
                                  _set(_draft.copyWith(durationMinutes: v)),
                            ),
                            IconButton(
                              tooltip: 'Clear time',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close, size: 15),
                              onPressed: () => _set(
                                _draft.copyWith(
                                  startMinutes: null,
                                  durationMinutes: null,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    PropertyRow(
                      icon: Icons.repeat,
                      label: 'Repeat',
                      child: ChoiceButton<RepeatRule>(
                        value: _draft.repeat,
                        options: {
                          for (final r in RepeatRule.values) r: r.label,
                        },
                        onChanged: (v) => _set(_draft.copyWith(repeat: v)),
                      ),
                    ),
                    PropertyRow(
                      icon: Icons.notifications_none,
                      label: 'Remind me',
                      child: ChoiceButton<int?>(
                        value: _draft.reminderMinutes,
                        options: {...reminderLeadOptions}
                          ..putIfAbsent(
                            _draft.reminderMinutes,
                            () => '${_draft.reminderMinutes} minutes before',
                          ),
                        onChanged: (v) =>
                            _set(_draft.copyWith(reminderMinutes: v)),
                      ),
                    ),
                  ],
                  PropertyRow(
                    icon: Icons.place_outlined,
                    label: 'Place',
                    child: Wrap(
                      spacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChoiceButton<String?>(
                          value: places.any((x) => x.id == _draft.placeId)
                              ? _draft.placeId
                              : null,
                          options: {
                            null: 'No place',
                            for (final pl in places) pl.id: pl.name,
                            '+': 'New place…',
                          },
                          onChanged: (v) async {
                            if (v == '+') {
                              final created = await openPlaceEditor(context);
                              if (created != null) {
                                _set(_draft.copyWith(placeId: created.id));
                              }
                            } else {
                              _set(_draft.copyWith(placeId: v));
                            }
                          },
                        ),
                        if (_draft.placeId != null)
                          ChoiceButton<PlaceTrigger>(
                            value: _draft.placeTrigger,
                            options: const {
                              PlaceTrigger.arrive: 'When I arrive',
                              PlaceTrigger.leave: 'When I leave',
                            },
                            onChanged: (v) =>
                                _set(_draft.copyWith(placeTrigger: v)),
                          ),
                      ],
                    ),
                  ),
                  if (goals.isNotEmpty)
                    PropertyRow(
                      icon: Icons.flag_outlined,
                      label: 'Counts toward',
                      child: Wrap(
                        spacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ChoiceButton<String?>(
                            value: goals.any((g) => g.id == _draft.goalId)
                                ? _draft.goalId
                                : null,
                            options: {
                              null: 'No goal',
                              for (final g in goals) g.id: g.title,
                            },
                            onChanged: (v) => _set(_draft.copyWith(goalId: v)),
                          ),
                          if (_draft.goalId != null)
                            SizedBox(
                              width: 130,
                              child: TextField(
                                controller: _amount,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                style: context.text.bodyMedium,
                                decoration: InputDecoration(
                                  hintText: 'Amount',
                                  prefixText: '+ ',
                                  suffixText: goals
                                      .where((g) => g.id == _draft.goalId)
                                      .firstOrNull
                                      ?.unit,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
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
                ],
              ),
            ),
          ),
          Divider(color: p.border),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _draft.placeId != null
                        ? 'You will be reminded at this place.'
                        : '',
                    style: context.text.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _title.text.trim().isEmpty ? null : _save,
                  child: Text(_isNew ? 'Add task' : 'Save'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
