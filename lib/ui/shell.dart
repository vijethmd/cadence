import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/task.dart';
import '../state/providers.dart';
import 'calendar/calendar_page.dart';
import 'editor/task_editor.dart';
import 'goals/goals_page.dart';
import 'places/places_page.dart';
import 'settings/settings_page.dart';
import 'theme.dart';
import 'today/today_page.dart';
import 'widgets/common.dart';

class _Destination {
  const _Destination(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = [
  _Destination('Today', Icons.wb_sunny_outlined, Icons.wb_sunny),
  _Destination('Calendar', Icons.calendar_month_outlined, Icons.calendar_month),
  _Destination('Goals', Icons.flag_outlined, Icons.flag),
  _Destination('Places', Icons.place_outlined, Icons.place),
  _Destination('Settings', Icons.settings_outlined, Icons.settings),
];

/// The app frame: a sidebar on wide screens, a bottom bar on phones.
class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> with WidgetsBindingObserver {
  int _index = 0;
  final _quickAddFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _quickAddFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Catch up on everything that may have moved while we were away.
    ref.read(todayProvider.notifier).refresh();
    ref.read(reminderCoordinatorProvider).onResume();
    if (ref.read(syncProvider).enabled) {
      ref.read(syncProvider.notifier).syncNow();
    }
  }

  void _go(int index) => setState(() => _index = index);

  void _newTask() => openTaskEditor(context);

  @override
  Widget build(BuildContext context) {
    // Watching these keeps reminders, place watching and sync running for
    // as long as the app is on screen.
    ref.watch(reminderCoordinatorProvider);
    ref.watch(placeWatchProvider);
    final sync = ref.watch(syncProvider);

    final wide = context.isWide;
    final page = AnimatedSwitcher(
      duration: Motion.medium,
      switchInCurve: Motion.ease,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.012),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(children: [?current]),
      child: KeyedSubtree(
        key: ValueKey(_index),
        child: switch (_index) {
          0 => TodayPage(quickAddFocus: _quickAddFocus),
          1 => const CalendarPage(),
          2 => const GoalsPage(),
          3 => const PlacesPage(),
          _ => const SettingsPage(),
        },
      ),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _newTask,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): _newTask,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: wide
              ? Row(
                  children: [
                    _Sidebar(
                      index: _index,
                      onSelect: _go,
                      onNew: _newTask,
                      sync: sync,
                    ),
                    Expanded(child: page),
                  ],
                )
              : page,
          bottomNavigationBar: wide
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: context.palette.border),
                    ),
                  ),
                  child: NavigationBar(
                    selectedIndex: _index,
                    onDestinationSelected: _go,
                    destinations: [
                      for (final d in _destinations)
                        NavigationDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.selectedIcon),
                          label: d.label,
                        ),
                    ],
                  ),
                ),
          floatingActionButton: wide || _index > 1
              ? null
              : FloatingActionButton(
                  tooltip: 'New task',
                  onPressed: _newTask,
                  child: const Icon(Icons.add),
                ),
        ),
      ),
    );
  }
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 26});
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.accent,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(Icons.check_rounded, size: size * 0.72, color: p.onAccent),
    );
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({
    required this.index,
    required this.onSelect,
    required this.onNew,
    required this.sync,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onNew;
  final SyncState sync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final today = ref.watch(todayProvider);
    final pendingToday = ref.watch(
      tasksProvider.select(
        (tasks) =>
            occurrencesOn(tasks, today).where((o) => o.isPending).length +
            overdueOccurrences(tasks, today).length,
      ),
    );

    Widget item(int i, {int? badge}) {
      final d = _destinations[i];
      final selected = i == index;
      return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Tappable(
          onTap: () => onSelect(i),
          selected: selected,
          radius: 7,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(
                selected ? d.selectedIcon : d.icon,
                size: 18,
                color: selected ? p.text : p.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  d.label,
                  style: context.text.labelLarge!.copyWith(
                    color: selected ? p.text : p.muted,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (badge != null && badge > 0)
                Text(
                  '$badge',
                  style: context.text.labelSmall!.copyWith(color: p.faint),
                ),
            ],
          ),
        ),
      );
    }

    final (syncIcon, syncLabel, syncColor) = switch (sync.status) {
      SyncStatus.off => (Icons.cloud_off_outlined, 'Sync is off', p.faint),
      SyncStatus.syncing => (Icons.sync, 'Syncing…', p.muted),
      SyncStatus.error => (Icons.error_outline, 'Sync problem', p.danger),
      SyncStatus.idle => (Icons.cloud_done_outlined, 'Synced', p.muted),
    };

    return Container(
      width: 248,
      decoration: BoxDecoration(
        color: p.sidebar,
        border: Border(right: BorderSide(color: p.border)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 18, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Row(
              children: [
                const Logo(),
                const SizedBox(width: 10),
                Text('Cadence', style: context.text.titleMedium),
              ],
            ),
          ),
          Tappable(
            onTap: onNew,
            radius: 8,
            color: p.bg,
            border: Border.all(color: p.border),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(Icons.add, size: 18, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('New task', style: context.text.labelLarge),
                ),
                Text(
                  Theme.of(context).platform == TargetPlatform.macOS
                      ? '⌘K'
                      : 'Ctrl K',
                  style: context.text.labelSmall!.copyWith(color: p.faint),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          item(0, badge: pendingToday),
          item(1),
          item(2),
          item(3),
          const Spacer(),
          Tappable(
            onTap: () => onSelect(4),
            radius: 7,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            semanticLabel: syncLabel,
            child: Row(
              children: [
                Icon(syncIcon, size: 16, color: syncColor),
                const SizedBox(width: 10),
                Text(
                  syncLabel,
                  style: context.text.labelMedium!.copyWith(color: syncColor),
                ),
              ],
            ),
          ),
          item(4),
        ],
      ),
    );
  }
}
