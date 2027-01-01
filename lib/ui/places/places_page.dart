import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/task.dart';
import '../../services/location/location_service.dart';
import '../../state/providers.dart';
import '../icons.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'place_editor.dart';

class PlacesPage extends ConsumerWidget {
  const PlacesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final places = [...ref.watch(placesProvider)]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final tasks = ref.watch(tasksProvider);
    final watch = ref.watch(placeWatchProvider);

    return PageFrame(
      title: 'Places',
      subtitle: 'Get reminded when you arrive or leave',
      trailing: FilledButton.icon(
        onPressed: () => openPlaceEditor(context),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('New place'),
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 20, 8, 0),
            child: _PlaceReminderCard(watch: watch),
          ),
        ),
        if (places.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.map_outlined,
              title: 'No places yet',
              message:
                  'Save the spots that matter, like home, work or the gym, then '
                  'attach a task to one. Cadence reminds you when you get there.',
              action: OutlinedButton.icon(
                onPressed: () => openPlaceEditor(context),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add your first place'),
              ),
            ),
          )
        else ...[
          const SliverToBoxAdapter(child: SizedBox(height: 14)),
          SliverList.builder(
            itemCount: places.length,
            itemBuilder: (context, i) {
              final place = places[i];
              final linked = tasks
                  .where(
                    (t) =>
                        t.placeId == place.id &&
                        (t.isRecurring ||
                            t.statusOn(t.date) == TaskStatus.pending),
                  )
                  .length;
              return Tappable(
                onTap: () => openPlaceEditor(context, place: place),
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.hover,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        placeIcon(place.icon),
                        size: 21,
                        color: p.text,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(place.name, style: context.text.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            '${place.radius.round()} m radius · '
                            '${linked == 0 ? 'no tasks' : '$linked task${linked == 1 ? '' : 's'}'}',
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, color: p.faint),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _PlaceReminderCard extends ConsumerWidget {
  const _PlaceReminderCard({required this.watch});
  final PlaceWatchState watch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final blocked =
        watch.access == LocationAccess.deniedForever ||
        watch.access == LocationAccess.off;
    final String detail;
    if (watch.access == LocationAccess.off) {
      detail = 'Location services are turned off on this device.';
    } else if (watch.access == LocationAccess.deniedForever) {
      detail = 'Location access is blocked. Allow it in system settings.';
    } else if (!watch.enabled) {
      detail = 'Turn on to be reminded of tasks when you reach a place.';
    } else if (watch.watching) {
      detail = 'Watching for the places tied to your tasks.';
    } else {
      detail = 'On. Starts watching when a task is tied to a place.';
    }
    return Surface(
      padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
      child: Row(
        children: [
          Icon(
            watch.watching ? Icons.near_me : Icons.near_me_outlined,
            color: watch.watching ? p.accent : p.muted,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Place reminders on this device',
                  style: context.text.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: context.text.bodySmall!.copyWith(
                    color: blocked ? p.warning : p.muted,
                  ),
                ),
              ],
            ),
          ),
          if (watch.access == LocationAccess.deniedForever)
            TextButton(
              onPressed: () => ref.read(locationServiceProvider).openSettings(),
              child: const Text('Open settings'),
            )
          else
            Switch(
              value: watch.enabled,
              onChanged: (on) {
                final c = ref.read(placeWatchProvider.notifier);
                on ? c.enable() : c.disable();
              },
            ),
        ],
      ),
    );
  }
}
