import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models.dart';
import '../../domain/dates.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';
import '../journal/journal_screen.dart';
import '../money/money_editors.dart';
import '../time/time_view.dart';

/// The ➕ sheet: one-tap logging of anything.
void showQuickAdd(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) {
      void close() => Navigator.pop(sheet);
      final items = <(String, String, VoidCallback)>[
        ('💸', 'Expense', () {
          close();
          showTxnEditor(context, ref);
        }),
        ('💵', 'Income', () {
          close();
          showTxnEditor(context, ref, type: TxnType.income);
        }),
        ('✅', 'Activity', () {
          close();
          ref.read(activitySegProvider.notifier).state = 'activities';
          ref.read(periodProvider('activity').notifier).state = Period(PeriodType.day, today());
          ref.read(tabIndexProvider.notifier).state = 1;
        }),
        ('⏱️', 'Time', () {
          close();
          showManualTimeEntry(context, ref, day: DateTime.now());
        }),
        ('📈', 'Investment', () {
          close();
          ref.read(moneySegProvider.notifier).state = 'investment';
          ref.read(tabIndexProvider.notifier).state = 3;
          showInvestmentEditor(context, ref);
        }),
        ('📓', 'Journal', () {
          close();
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JournalScreen()));
        }),
      ];
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Quick add', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TileGrid(columns: 3, children: [
              for (final (emoji, label, onTap) in items)
                AppCard(
                  margin: EdgeInsets.zero,
                  onTap: onTap,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(children: [
                    Text(emoji, style: const TextStyle(fontSize: 26)),
                    const SizedBox(height: 6),
                    Text(label, style: const TextStyle(fontSize: 12)),
                  ]),
                ),
            ]),
          ]),
        ),
      );
    },
  );
}
