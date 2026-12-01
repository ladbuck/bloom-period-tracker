import 'package:flutter/material.dart';

import 'data/cycle_store.dart';
import 'screens/home_shell.dart';
import 'screens/lock_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/sync_service.dart';
import 'theme.dart';
import 'widgets/common.dart';

class BloomApp extends StatefulWidget {
  const BloomApp({super.key, required this.store, this.sync});

  final CycleStore store;

  /// Google Drive sync. Created (inactive) if not given, e.g. in tests.
  final SyncService? sync;

  @override
  State<BloomApp> createState() => _BloomAppState();
}

class _BloomAppState extends State<BloomApp> {
  late final SyncService _sync = widget.sync ?? SyncService(widget.store);

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: widget.store,
      child: SyncScope(
        sync: _sync,
        child: MaterialApp(
          title: 'Bloom',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          builder: (context, child) => LockGate(
            store: StoreScope.of(context),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const RootSwitcher(),
        ),
      ),
    );
  }
}

/// Shows onboarding until it's completed, then the main app.
class RootSwitcher extends StatelessWidget {
  const RootSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return store.settings.onboarded ? const HomeShell() : const OnboardingScreen();
  }
}
