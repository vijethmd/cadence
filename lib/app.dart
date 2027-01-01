import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/providers.dart';
import 'ui/goals/celebration.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/widgets/reminder_banner.dart';

class CadenceApp extends ConsumerWidget {
  const CadenceApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Cadence',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      home: const Shell(),
      // Overlays sit above the navigator so they cover dialogs and sheets.
      builder: (context, child) => Stack(
        children: [
          ?child,
          const Material(
            type: MaterialType.transparency,
            child: ReminderBannerHost(),
          ),
          const Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: CelebrationOverlay(),
            ),
          ),
        ],
      ),
    );
  }
}
