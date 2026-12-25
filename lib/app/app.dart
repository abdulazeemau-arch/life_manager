import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/lock/lock_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../shared/widgets.dart';
import '../state/providers.dart';
import 'shell.dart';
import 'theme.dart';

class LifeManagerApp extends ConsumerWidget {
  const LifeManagerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'Life Manager',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ref.watch(themeModeProvider),
      // The lock screen sits above every route so pushed pages are covered too.
      builder: (context, child) => _LockOverlay(child: child ?? const SizedBox()),
      home: const AppGate(),
    );
  }
}

class _LockOverlay extends ConsumerStatefulWidget {
  const _LockOverlay({required this.child});
  final Widget child;

  @override
  ConsumerState<_LockOverlay> createState() => _LockOverlayState();
}

class _LockOverlayState extends ConsumerState<_LockOverlay> with WidgetsBindingObserver {
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      final lockOn = ref.read(settingsProvider).valueOrNull?['lock_enabled'] == '1';
      if (lockOn && away > const Duration(seconds: 30)) ref.read(lockedProvider.notifier).state = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(lockedProvider);
    return Stack(children: [
      widget.child,
      if (locked) const Positioned.fill(child: LockScreen()),
    ]);
  }
}

/// Shows onboarding until a profile exists, then the main shell.
class AppGate extends ConsumerWidget {
  const AppGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: asyncView(ref.watch(profileProvider), (profile) => profile == null ? const OnboardingScreen() : const MainShell()),
    );
  }
}
