import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/activities/activity_tab.dart';
import '../features/home/home_screen.dart';
import '../features/money/money_tab.dart';
import '../features/quick_add/quick_add_sheet.dart';
import '../features/stats/stats_tab.dart';
import '../state/providers.dart';
import 'theme.dart';

/// Bottom navigation: Home · Activity · ➕ · Money · Stats.
class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(tabIndexProvider);
    final pal = Pal.of(context);
    final Widget page = switch (idx) {
      1 => const ActivityTab(),
      3 => const MoneyTab(),
      4 => const StatsTab(),
      _ => const HomeScreen(),
    };
    return Scaffold(
      body: SafeArea(bottom: false, child: page),
      bottomNavigationBar: NavigationBar(
        selectedIndex: idx,
        onDestinationSelected: (i) {
          if (i == 2) {
            showQuickAdd(context, ref);
          } else {
            ref.read(tabIndexProvider.notifier).state = i;
          }
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.check_circle_outline), selectedIcon: Icon(Icons.check_circle), label: 'Activity'),
          NavigationDestination(
            icon: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: pal.accent, shape: BoxShape.circle),
              child: const Icon(Icons.add, color: Colors.white, size: 28),
            ),
            label: 'Add',
          ),
          const NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'Money'),
          const NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart), label: 'Stats'),
        ],
      ),
    );
  }
}
