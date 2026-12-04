import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:workmanager/workmanager.dart';

import '../api/api_client.dart';
import '../storage/local_store.dart';
import 'sync_service.dart';

const _periodicTask = 'go-green-periodic-outbox-sync';
const _oneOffTask = 'go-green-oneoff-outbox-sync';
const _taskName = 'sync-outbox';

/// Must remain a top-level entry point: Android invokes it from a background isolate.
@pragma('vm:entry-point')
void goGreenBackgroundCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    if (task != _taskName && task != Workmanager.iOSBackgroundTask) return true;

    const storage = FlutterSecureStorage();
    final token = await storage.read(key: 'access_token');
    if (token == null || token.isEmpty) return true;

    final store = await LocalStore.open();
    try {
      await SyncService(store, ApiClient(storage)).syncNow();
      // Per-record transient errors are already back-off scheduled in SQLite.
      // A periodic pass will revisit them without creating duplicate operations.
      return true;
    } finally {
      await store.close();
    }
  });
}

class BackgroundSyncScheduler {
  BackgroundSyncScheduler._();
  static final instance = BackgroundSyncScheduler._();

  Future<void> initialize() async {
    await Workmanager().initialize(goGreenBackgroundCallbackDispatcher);
    await Workmanager().registerPeriodicTask(
      _periodicTask,
      _taskName,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 1),
    );
  }

  Future<void> scheduleImmediate() async {
    await Workmanager().registerOneOffTask(
      _oneOffTask,
      _taskName,
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingWorkPolicy.keep,
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 1),
    );
  }

  Future<void> cancelImmediate() async {
    await Workmanager().cancelByUniqueName(_oneOffTask);
    // Keep the periodic task registered: a later login in this same app
    // installation must not require reinstalling the background schedule.
  }
}
