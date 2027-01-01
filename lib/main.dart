import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/kv_store.dart';
import 'services/notifications/sink_factory.dart';
import 'state/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await HiveKvStore.open(Database.boxes);
  final sink = createReminderSink();
  try {
    await sink.init();
  } catch (e) {
    // The app is still fully usable without notifications.
    debugPrint('Notifications unavailable: $e');
  }
  runApp(
    ProviderScope(
      overrides: [
        kvStoreProvider.overrideWithValue(store),
        reminderSinkProvider.overrideWithValue(sink),
      ],
      child: const CadenceApp(),
    ),
  );
}
