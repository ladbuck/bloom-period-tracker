import 'package:flutter/material.dart';

import 'data/cycle_store.dart';
import 'screens/home_shell.dart';
import 'screens/lock_screen.dart';
import 'screens/onboarding_screen.dart';
import 'theme.dart';
import 'widgets/common.dart';

class BloomApp extends StatelessWidget {
  const BloomApp({super.key, required this.store});

  final CycleStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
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
