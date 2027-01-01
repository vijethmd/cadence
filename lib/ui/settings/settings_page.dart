import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/database.dart';
import '../../services/notifications/reminder.dart';
import '../../state/providers.dart';
import '../theme.dart';
import '../widgets/common.dart';

const tokenUrl =
    'https://github.com/settings/tokens/new?scopes=gist&description=Cadence%20sync';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageFrame(
      title: 'Settings',
      maxWidth: 640,
      slivers: [
        SliverList.list(
          children: const [
            SectionLabel('Sync across devices'),
            _Pad(_SyncCard()),
            SectionLabel('Notifications'),
            _Pad(_NotificationCard()),
            SectionLabel('Appearance'),
            _Pad(_AppearanceCard()),
            SectionLabel('Your data'),
            _Pad(_DataCard()),
            SizedBox(height: 28),
            _About(),
          ],
        ),
      ],
    );
  }
}

class _Pad extends StatelessWidget {
  const _Pad(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: child);
}

class _SyncCard extends ConsumerStatefulWidget {
  const _SyncCard();

  @override
  ConsumerState<_SyncCard> createState() => _SyncCardState();
}

class _SyncCardState extends ConsumerState<_SyncCard> {
  final _token = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final token = _token.text.trim();
    if (token.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final sync = ref.read(syncProvider.notifier);
    await sync.connect(token);
    // Let the rebuilt controller exist before asking it to sync.
    await Future<void>.delayed(Duration.zero);
    final error = await ref.read(syncProvider.notifier).syncNow();
    if (!mounted) return;
    if (error != null) {
      await ref.read(syncProvider.notifier).disconnect();
      if (!mounted) return;
    } else {
      _token.clear();
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final sync = ref.watch(syncProvider);

    if (sync.enabled && !_busy) {
      final (icon, color, label) = switch (sync.status) {
        SyncStatus.syncing => (Icons.sync, p.accent, 'Syncing…'),
        SyncStatus.error => (
          Icons.error_outline,
          p.danger,
          sync.message ?? 'Sync failed',
        ),
        _ => (
          Icons.cloud_done_outlined,
          p.success,
          sync.lastSynced == null
              ? 'Connected'
              : 'Up to date · last synced ${DateFormat.jm().format(sync.lastSynced!)}',
        ),
      };
      return Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 12),
                Expanded(child: Text(label, style: context.text.titleSmall)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Your tasks, goals and places sync through a private gist in your '
              'GitHub account. Use the same token on your other devices.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: sync.status == SyncStatus.syncing
                      ? null
                      : () => ref.read(syncProvider.notifier).syncNow(),
                  icon: const Icon(Icons.sync, size: 16),
                  label: const Text('Sync now'),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => ref.read(syncProvider.notifier).disconnect(),
                  child: const Text('Disconnect'),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.devices_outlined, color: p.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'See everything on your phone and laptop',
                  style: context.text.titleSmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Cadence keeps your data in a private gist in your own GitHub '
            'account, so there is no separate account to create. Make a token '
            'with only the "gist" permission, paste it here, and do the same '
            'on each device.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _token,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _connect(),
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'GitHub token (ghp_…)',
              prefixIcon: Icon(Icons.key_outlined, size: 18),
              prefixIconConstraints: BoxConstraints(minWidth: 40),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: context.text.bodySmall!.copyWith(color: p.danger),
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: _busy || _token.text.trim().isEmpty
                    ? null
                    : _connect,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Connect'),
              ),
              OutlinedButton.icon(
                onPressed: () => launchUrl(
                  Uri.parse(tokenUrl),
                  mode: LaunchMode.externalApplication,
                ),
                icon: const Icon(Icons.open_in_new, size: 15),
                label: const Text('Create a token'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends ConsumerStatefulWidget {
  const _NotificationCard();

  @override
  ConsumerState<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends ConsumerState<_NotificationCard> {
  NotificationPermission? _permission;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final value = await ref.read(reminderSinkProvider).permission();
    if (mounted) setState(() => _permission = value);
  }

  Future<void> _enable() async {
    final value = await ref.read(reminderSinkProvider).requestPermission();
    if (mounted) setState(() => _permission = value);
    ref.read(reminderCoordinatorProvider).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final permission = _permission;
    final granted = permission == NotificationPermission.granted;
    final (title, detail) = switch (permission) {
      NotificationPermission.granted => (
        'Notifications are on',
        'Reminders for events, tasks and goals will appear on this device.',
      ),
      NotificationPermission.denied => (
        'Notifications are blocked',
        'Allow notifications for Cadence in your system or browser settings.',
      ),
      NotificationPermission.unsupported => (
        'Notifications are not available here',
        'Reminders still appear inside the app while it is open.',
      ),
      _ => (
        'Turn on notifications',
        'Cadence needs permission to remind you at the right time.',
      ),
    };
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                granted
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
                color: granted ? p.success : p.muted,
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: context.text.titleSmall)),
            ],
          ),
          const SizedBox(height: 8),
          Text(detail, style: context.text.bodySmall),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              if (permission == NotificationPermission.notDetermined)
                FilledButton(
                  onPressed: _enable,
                  child: const Text('Allow notifications'),
                ),
              OutlinedButton(
                onPressed: () => ref
                    .read(reminderSinkProvider)
                    .showNow(
                      Reminder(
                        key: 'test',
                        title: 'Cadence',
                        body: 'This is what a reminder looks like.',
                        when: DateTime.now(),
                      ),
                    ),
                child: const Text('Send a test'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AppearanceCard extends ConsumerWidget {
  const _AppearanceCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final mode = ref.watch(themeModeProvider);
    Widget option(ThemeMode m, IconData icon, String label) => Expanded(
      child: Tappable(
        onTap: () => ref.read(themeModeProvider.notifier).set(m),
        selected: mode == m,
        radius: 8,
        color: mode == m ? p.hover : null,
        border: Border.all(
          color: mode == m ? p.accent : p.border,
          width: mode == m ? 1.5 : 1,
        ),
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Column(
          children: [
            Icon(icon, color: mode == m ? p.accent : p.muted),
            const SizedBox(height: 6),
            Text(label, style: context.text.labelMedium),
          ],
        ),
      ),
    );
    return Row(
      children: [
        option(ThemeMode.system, Icons.brightness_auto_outlined, 'System'),
        const SizedBox(width: 8),
        option(ThemeMode.light, Icons.light_mode_outlined, 'Light'),
        const SizedBox(width: 8),
        option(ThemeMode.dark, Icons.dark_mode_outlined, 'Dark'),
      ],
    );
  }
}

class _DataCard extends ConsumerWidget {
  const _DataCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void toast(String message) => ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));

    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Everything is stored on this device and works offline. Export a '
            'backup as JSON, or merge one back in.',
            style: context.text.bodySmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final json = const JsonEncoder.withIndent(
                    '  ',
                  ).convert(ref.read(databaseProvider).snapshot());
                  await Clipboard.setData(ClipboardData(text: json));
                  toast('Backup copied to the clipboard');
                },
                icon: const Icon(Icons.copy_all_outlined, size: 16),
                label: const Text('Copy backup'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  final text = data?.text ?? '';
                  try {
                    final raw = Database.decode(text);
                    if (raw.isEmpty) {
                      toast('The clipboard does not hold a Cadence backup');
                      return;
                    }
                    final changed = await ref.read(databaseProvider).merge(raw);
                    toast(changed ? 'Backup merged' : 'Already up to date');
                  } on UnsupportedSchema {
                    toast('That backup is from a newer version of Cadence');
                  } catch (_) {
                    toast('The clipboard does not hold a Cadence backup');
                  }
                },
                icon: const Icon(Icons.content_paste_go_outlined, size: 16),
                label: const Text('Merge from clipboard'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'Cadence 1.1.0 · Map data © OpenStreetMap contributors',
        style: context.text.bodySmall!.copyWith(color: context.palette.faint),
        textAlign: TextAlign.center,
      ),
    );
  }
}
