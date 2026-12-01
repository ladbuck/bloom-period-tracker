import 'package:flutter/material.dart';

import 'app.dart';
import 'data/cycle_store.dart';
import 'services/notification_service.dart';
import 'services/sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await CycleStore.load();
  await NotificationService.init();
  store.onScheduleChanged = NotificationService.reschedule;
  // Predictions move as days pass, so refresh reminders on every launch.
  NotificationService.reschedule(store);
  final sync = SyncService(store);
  runApp(BloomApp(store: store, sync: sync));
  sync.start();
}
