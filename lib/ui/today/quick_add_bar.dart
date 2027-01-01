import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dates.dart';
import '../../domain/place.dart';
import '../../domain/quick_add.dart';
import '../../domain/task.dart';
import '../../services/notifications/reminder.dart';
import '../../services/notifications/reminder_planner.dart';
import '../../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// One-line capture: type "Gym tomorrow 6pm @gym" and press Enter.
class QuickAddBar extends ConsumerStatefulWidget {
  const QuickAddBar({super.key, required this.defaultDate, this.focusNode});

  /// Day used when the text does not mention one.
  final DateTime defaultDate;
  final FocusNode? focusNode;

  @override
  ConsumerState<QuickAddBar> createState() => _QuickAddBarState();
}

class _QuickAddBarState extends ConsumerState<QuickAddBar> {
  final _controller = TextEditingController();
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  QuickAdd? _parsed;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    if (widget.focusNode == null) _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  Place? _matchPlace(String? name) {
    if (name == null) return null;
    final q = name.toLowerCase();
    final places = ref.read(placesProvider);
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s\-]'), '');
    return places.where((p) => norm(p.name) == norm(q)).firstOrNull ??
        places.where((p) => norm(p.name).startsWith(norm(q))).firstOrNull;
  }

  Future<void> _submit() async {
    final parsed = parseQuickAdd(_controller.text);
    final place = _matchPlace(parsed.placeName);
    var title = parsed.title;
    // An unknown @word was probably just part of the title.
    if (parsed.placeName != null && place == null) {
      title = '$title @${parsed.placeName}'.trim();
    }
    if (title.isEmpty) return;
    final task = Task(
      id: newId(),
      title: title[0].toUpperCase() + title.substring(1),
      createdAt: DateTime.now(),
      date: parsed.date ?? dateOnly(widget.defaultDate),
      startMinutes: parsed.startMinutes,
      durationMinutes: parsed.durationMinutes,
      repeat: parsed.repeat,
      reminderMinutes: parsed.startMinutes == null ? null : defaultReminderLead,
      placeId: place?.id,
    );
    _controller.clear();
    setState(() => _parsed = null);
    _focus.requestFocus();
    await ref.read(tasksProvider.notifier).save(task);
    if (task.reminderMinutes != null) {
      final sink = ref.read(reminderSinkProvider);
      if (await sink.permission() == NotificationPermission.notDetermined) {
        await sink.requestPermission();
      }
    }
    if (place != null && !ref.read(placeWatchProvider).enabled) {
      await ref.read(placeWatchProvider.notifier).enable();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final parsed = _parsed;
    final today = ref.watch(todayProvider);
    final place = _matchPlace(parsed?.placeName);
    final focused = _focus.hasFocus;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: Motion.fast,
          decoration: BoxDecoration(
            color: focused ? p.bg : p.sidebar,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: focused ? p.accent : p.border,
              width: focused ? 1.5 : 1,
            ),
          ),
          padding: EdgeInsets.all(focused ? 0 : 0.5),
          child: Row(
            children: [
              const SizedBox(width: 12),
              Icon(Icons.add, size: 20, color: focused ? p.accent : p.muted),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (v) => setState(
                    () => _parsed = v.trim().isEmpty ? null : parseQuickAdd(v),
                  ),
                  onSubmitted: (_) => _submit(),
                  style: context.text.bodyLarge,
                  decoration: InputDecoration(
                    hintText: context.isWide
                        ? 'Add a task… try "Gym tomorrow 6pm"'
                        : 'Add a task, e.g. "Gym 6pm"',
                    hintStyle: context.text.bodyLarge!.copyWith(color: p.faint),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              if (_controller.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: IconButton(
                    tooltip: 'Add task',
                    style: IconButton.styleFrom(
                      backgroundColor: p.accent,
                      foregroundColor: p.onAccent,
                      minimumSize: const Size(32, 32),
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.arrow_upward, size: 17),
                    onPressed: _submit,
                  ),
                ),
            ],
          ),
        ),
        AnimatedSize(
          duration: Motion.medium,
          curve: Motion.ease,
          alignment: Alignment.topLeft,
          child: parsed == null || !parsed.hasDetails
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (parsed.date != null)
                        Pill(
                          friendlyDay(parsed.date!, now: today),
                          icon: Icons.event_outlined,
                          fg: p.accent,
                          bg: p.accent.withValues(alpha: 0.1),
                        ),
                      if (parsed.startMinutes != null)
                        Pill(
                          formatMinutes(parsed.startMinutes!),
                          icon: Icons.schedule,
                          fg: p.accent,
                          bg: p.accent.withValues(alpha: 0.1),
                        ),
                      if (parsed.durationMinutes != null)
                        Pill(
                          formatDuration(parsed.durationMinutes!),
                          icon: Icons.timelapse,
                          fg: p.accent,
                          bg: p.accent.withValues(alpha: 0.1),
                        ),
                      if (parsed.repeat != RepeatRule.none)
                        Pill(
                          parsed.repeat.label,
                          icon: Icons.repeat,
                          fg: p.accent,
                          bg: p.accent.withValues(alpha: 0.1),
                        ),
                      if (place != null)
                        Pill(
                          '${place.emoji} ${place.name}',
                          icon: Icons.near_me_outlined,
                          fg: p.accent,
                          bg: p.accent.withValues(alpha: 0.1),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
