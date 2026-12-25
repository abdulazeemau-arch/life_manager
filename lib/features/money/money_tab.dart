import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../data/repos.dart';
import '../../domain/dates.dart';
import '../../shared/charts.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/loaders.dart';
import '../../state/providers.dart';
import 'money_editors.dart';

class MoneyTab extends ConsumerWidget {
  const MoneyTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seg = ref.watch(moneySegProvider);
    final period = ref.watch(periodProvider('money'));
    return ListView(padding: pagePadding, children: [
      Row(children: [
        const Expanded(child: Text('Money', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
        IconButton.filledTonal(
          tooltip: seg == 'spending' ? 'Add expense' : 'Add investment',
          icon: const Icon(Icons.add),
          onPressed: () => seg == 'spending' ? showTxnEditor(context, ref) : showInvestmentEditor(context, ref),
        ),
      ]),
      const SizedBox(height: 8),
      SegmentTabs(
        options: const {'spending': 'Spending', 'investment': 'Investment'},
        selected: seg,
        onChanged: (v) => ref.read(moneySegProvider.notifier).state = v,
      ),
      PeriodBar(period: period, onChanged: (p) => ref.read(periodProvider('money').notifier).state = p),
      if (seg == 'spending') SpendingView(period: period) else InvestmentView(period: period),
    ]);
  }
}

// ───────────────────────── Spending ─────────────────────────

class CategoryTotal {
  CategoryTotal(this.category, this.cents, this.budgetCents);
  final String category;
  final int cents, budgetCents;
}

class SpendingData {
  SpendingData({
    required this.txns,
    required this.spent,
    required this.income,
    required this.budget,
    required this.categories,
    required this.series,
    required this.seriesLabels,
    required this.need,
    required this.want,
    required this.recurring,
  });

  final List<Txn> txns;
  final int spent, income, budget, need, want;
  final List<CategoryTotal> categories;
  final List<double> series;
  final List<String> seriesLabels;
  final List<RecurringItem> recurring;
}

final spendingDataProvider = FutureProvider.family<SpendingData, Period>((ref, p) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final txns = await r.money.txnsBetween(p.start, p.end);
  final expenses = txns.where((x) => x.type == TxnType.expense).toList();
  final spent = expenses.fold<int>(0, (s, x) => s + x.amountCents);
  final income = txns.where((x) => x.type == TxnType.income).fold<int>(0, (s, x) => s + x.amountCents);
  final budgets = await r.money.budgets();

  final byCat = <String, int>{};
  for (final x in expenses) {
    byCat[x.category] = (byCat[x.category] ?? 0) + x.amountCents;
  }
  final budgetCats = budgets.where((b) => b.category != 'total').map((b) => b.category).toSet();
  final cats = {...byCat.keys, ...budgetCats}.map((c) => CategoryTotal(c, byCat[c] ?? 0, categoryBudgetFor(budgets, c, p))).toList()
    ..sort((a, b) => b.cents.compareTo(a.cents));

  final series = <double>[];
  final labels = <String>[];
  if (p.type == PeriodType.month) {
    for (var d = p.start; !d.isAfter(p.end); d = addDays(d, 1)) {
      series.add(expenses.where((x) => x.date == ymd(d)).fold<int>(0, (s, x) => s + x.amountCents) / 100);
      labels.add(fmtMonthDay(d));
    }
  } else if (p.type == PeriodType.year) {
    for (var m = 1; m <= 12; m++) {
      final prefix = '${p.anchor.year}-${m.toString().padLeft(2, '0')}';
      series.add(expenses.where((x) => x.date.startsWith(prefix)).fold<int>(0, (s, x) => s + x.amountCents) / 100);
      labels.add(monthShort[m - 1]);
    }
  }

  return SpendingData(
    txns: txns,
    spent: spent,
    income: income,
    budget: await totalBudgetFor(r, p),
    categories: cats,
    series: series,
    seriesLabels: labels,
    need: expenses.where((x) => x.isNeed).fold<int>(0, (s, x) => s + x.amountCents),
    want: expenses.where((x) => !x.isNeed).fold<int>(0, (s, x) => s + x.amountCents),
    recurring: await r.money.recurring(activeOnly: true),
  );
});

class SpendingView extends ConsumerWidget {
  const SpendingView({super.key, required this.period});
  final Period period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(currencyProvider);
    return asyncView(ref.watch(spendingDataProvider(period)), (d) {
      final pal = Pal.of(context);
      String money(int c, {bool dec = false}) => formatMoney(c, currency, decimals: dec);
      final p = period;
      final children = <Widget>[];

      // Spent vs budget
      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Spent', style: TextStyle(fontSize: 12, color: pal.text2)),
                Text(money(d.spent, dec: p.type == PeriodType.day), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
              ]),
            ),
            if (d.budget > 0)
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('Budget', style: TextStyle(fontSize: 12, color: pal.muted)),
                Text(money(d.budget), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
          ]),
          const SizedBox(height: 10),
          if (d.budget > 0) ...[
            ProgressBar(d.spent / d.budget, color: d.spent > d.budget ? Pal.critical : null),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: Text(
                  d.spent <= d.budget ? '${formatPct(d.spent / d.budget)} used · ${money(d.budget - d.spent)} left' : 'Over budget by ${money(d.spent - d.budget)}',
                  style: TextStyle(fontSize: 12, color: pal.muted),
                ),
              ),
              _budgetPill(d.spent, d.budget),
            ]),
          ] else
            TextButton.icon(onPressed: () => showBudgetEditor(context, ref), icon: const Icon(Icons.savings_outlined), label: const Text('Set a monthly budget')),
        ]),
      ));

      if (p.type != PeriodType.day) {
        final saved = d.income - d.spent;
        children.add(TileGrid(columns: 3, children: [
          StatTile(label: 'Income', value: money(d.income)),
          StatTile(label: 'Saved', value: money(saved)),
          StatTile(label: 'Savings rate', value: d.income > 0 ? formatPct(saved / d.income) : '–'),
        ]));
      }

      // Category donut
      final cats = d.categories.where((c) => c.cents > 0).toList();
      if (cats.isNotEmpty) {
        final shown = cats.take(5).toList();
        final otherCents = cats.skip(5).fold<int>(0, (s, c) => s + c.cents);
        final segs = [
          for (var i = 0; i < shown.length; i++)
            DonutSegment('${Categories.icon(shown[i].category)} ${Categories.label(shown[i].category)}', shown[i].cents.toDouble(), pal.series[i],
                valueText: money(shown[i].cents)),
          if (otherCents > 0) DonutSegment('Other', otherCents.toDouble(), pal.other, valueText: money(otherCents)),
        ];
        children.add(AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('By category'),
            DonutWithLegend(segments: segs, center: formatMoneyCompact(d.spent, currency), sub: 'spent'),
          ]),
        ));
      }

      // Trend
      if (d.series.isNotEmpty && d.series.any((v) => v > 0)) {
        children.add(AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardHeader(p.type == PeriodType.month ? 'Daily spending' : 'Monthly spending'),
            BarChart(
              values: d.series,
              labels: d.seriesLabels,
              format: (v) => money((v * 100).round()),
              labelEvery: p.type == PeriodType.month ? 5 : 1,
              shortLabel: p.type == PeriodType.month ? ((String l) => l.split(' ').last) : ((String l) => l[0]),
            ),
          ]),
        ));
      }

      // Budgets per category
      final withBudget = d.categories.where((c) => c.budgetCents > 0).toList();
      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader('Budgets', trailing: TextButton(onPressed: () => showBudgetEditor(context, ref), child: const Text('Edit'))),
          if (withBudget.isEmpty)
            const EmptyHint('Set category budgets to get alerts before you overspend.')
          else
            for (final c in withBudget)
              HBarRow(
                label: '${Categories.icon(c.category)} ${Categories.label(c.category)}',
                valueText: '${money(c.cents)} / ${money(c.budgetCents)}',
                fraction: c.cents / c.budgetCents,
                color: c.cents > c.budgetCents ? Pal.critical : null,
                trailing: _budgetPill(c.cents, c.budgetCents),
              ),
        ]),
      ));

      if (d.need + d.want > 0) {
        children.add(AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Need vs want'),
            SplitBar(aLabel: 'Needs', a: d.need.toDouble(), bLabel: 'Wants', b: d.want.toDouble()),
          ]),
        ));
      }

      // Recurring
      final t = today();
      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader('Recurring & upcoming', trailing: TextButton(onPressed: () => showRecurringEditor(context, ref), child: const Text('Add'))),
          if (d.recurring.isEmpty) const EmptyHint('Add bills, subscriptions, salary or monthly investments.'),
          for (final rec in d.recurring)
            InkWell(
              onTap: () => showRecurringEditor(context, ref, item: rec),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  EmojiAvatar(rec.kind == RecurringKind.investment ? '📈' : Categories.icon(rec.category ?? 'bills')),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(rec.title, style: const TextStyle(fontWeight: FontWeight.w500)),
                      Text('Due ${fmtMonthDay(parseYmd(rec.nextDue))} · ${rec.frequency}', style: TextStyle(fontSize: 12, color: pal.muted)),
                    ]),
                  ),
                  Text('${rec.kind == RecurringKind.income ? '+' : ''}${money(rec.amountCents)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (!parseYmd(rec.nextDue).isAfter(addDays(t, 3)))
                    TextButton(
                      onPressed: () async {
                        final r = ref.read(reposProvider);
                        await r.money.confirmRecurring(rec, r.investments);
                        await afterChange(ref, reschedule: true);
                        if (context.mounted) showSnack(context, 'Recorded ${rec.title}');
                      },
                      child: Text(rec.kind == RecurringKind.income ? 'Received' : 'Paid'),
                    ),
                ]),
              ),
            ),
        ]),
      ));

      // Transactions
      final list = p.type == PeriodType.day ? d.txns : ([...d.txns]..sort((a, b) => b.amountCents.compareTo(a.amountCents))).take(8).toList();
      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader(p.type == PeriodType.day ? 'Transactions' : 'Largest transactions'),
          if (list.isEmpty)
            EmptyHint('Nothing recorded for this ${p.noun}.', actionLabel: 'Add expense', onAction: () => showTxnEditor(context, ref)),
          for (final x in list)
            InkWell(
              onTap: () => showTxnEditor(context, ref, txn: x),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  EmojiAvatar(Categories.icon(x.category)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.note ?? Categories.label(x.category), style: const TextStyle(fontWeight: FontWeight.w500)),
                      Text(
                        '${Categories.label(x.category)}${x.type == TxnType.expense ? ' · ${x.isNeed ? 'need' : 'want'}' : ''}${p.type == PeriodType.day ? '' : ' · ${fmtMonthDay(parseYmd(x.date))}'}',
                        style: TextStyle(fontSize: 12, color: pal.muted),
                      ),
                    ]),
                  ),
                  Text(
                    '${x.type == TxnType.income ? '+' : '−'}${money(x.amountCents, dec: true)}',
                    style: TextStyle(fontWeight: FontWeight.w600, color: x.type == TxnType.income ? pal.up : null),
                  ),
                ]),
              ),
            ),
        ]),
      ));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    });
  }

  Widget _budgetPill(int spent, int budget) {
    final f = budget == 0 ? 0 : spent / budget;
    if (f >= 1) return const StatusPill(StatusKind.critical, 'Over');
    if (f >= 0.85) return const StatusPill(StatusKind.warning, 'Near limit');
    return const StatusPill(StatusKind.good, 'OK');
  }
}

// ───────────────────────── Investment ─────────────────────────

class InvestmentData {
  InvestmentData({
    required this.holdings,
    required this.liabilities,
    required this.value,
    required this.invested,
    required this.contributions,
    required this.target,
    required this.growth,
    required this.growthLabels,
    required this.goals,
    required this.netWorth,
    required this.netWorthYearAgo,
  });

  final List<Investment> holdings;
  final List<Liability> liabilities;
  final int value, invested, contributions, netWorth, netWorthYearAgo;
  final int? target;
  final List<double> growth;
  final List<String> growthLabels;
  final List<(Goal, int)> goals;
}

final investmentDataProvider = FutureProvider.family<InvestmentData, Period>((ref, p) async {
  ref.watch(revisionProvider);
  final r = ref.watch(reposProvider);
  final t = today();
  final holdings = await r.investments.investments();
  final liabilities = await r.investments.liabilities();
  final end = p.end.isAfter(t) ? t : p.end;
  final buys = (await r.investments.txnsBetween(p.start, end)).where((x) => x.type == 'buy').fold<int>(0, (s, x) => s + x.amountCents);
  final settings = await r.profile.settings();
  final yearly = int.tryParse(settings['invest_target_yearly'] ?? '');
  final target = yearly == null || yearly <= 0
      ? null
      : switch (p.type) {
          PeriodType.year => yearly,
          PeriodType.month => yearly ~/ 12,
          PeriodType.day => null,
        };

  final growth = <double>[];
  final labels = <String>[];
  for (var i = 11; i >= 0; i--) {
    var me = DateTime(end.year, end.month - i + 1, 0);
    if (me.isAfter(t)) me = t;
    growth.add((await r.investments.portfolioValueAt(me)) / 100);
    labels.add(monthShort[me.month - 1]);
  }

  final goals = <(Goal, int)>[];
  for (final g in await r.goals.all()) {
    final linked = holdings.where((h) => h.goalId == g.id).fold<int>(0, (s, h) => s + h.valueCents);
    if (holdings.any((h) => h.goalId == g.id)) goals.add((g, linked));
  }

  final value = holdings.fold<int>(0, (s, h) => s + h.valueCents);
  final debt = liabilities.fold<int>(0, (s, l) => s + l.balanceCents);
  final yearAgo = addDays(t, -365);
  return InvestmentData(
    holdings: holdings,
    liabilities: liabilities,
    value: value,
    invested: holdings.fold<int>(0, (s, h) => s + h.investedCents),
    contributions: buys,
    target: target,
    growth: growth,
    growthLabels: labels,
    goals: goals,
    netWorth: value - debt,
    netWorthYearAgo: await r.investments.portfolioValueAt(yearAgo) - await r.investments.liabilitiesAt(yearAgo),
  );
});

class InvestmentView extends ConsumerWidget {
  const InvestmentView({super.key, required this.period});
  final Period period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = ref.watch(currencyProvider);
    return asyncView(ref.watch(investmentDataProvider(period)), (d) {
      final pal = Pal.of(context);
      String money(int c) => formatMoney(c, currency);
      final gain = d.value - d.invested;
      final children = <Widget>[];

      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Portfolio value', style: TextStyle(fontSize: 12, color: pal.text2)),
          Text(money(d.value), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
          Row(children: [
            Text('Invested ${money(d.invested)} · ', style: TextStyle(fontSize: 12, color: pal.muted)),
            DeltaText(gain / 100, format: (v) => '${formatMoney((v * 100).round(), currency)}${d.invested > 0 ? ' (${(gain / d.invested * 100).toStringAsFixed(1)}%)' : ''}'),
          ]),
        ]),
      ));

      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader('Contributions', subtitle: period.label, trailing: IconButton(
            tooltip: 'Set yearly target',
            icon: const Icon(Icons.flag_outlined, size: 20),
            onPressed: () => showInvestTargetEditor(context, ref),
          )),
          Row(children: [
            Text(money(d.contributions), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(d.target == null ? 'No target set' : 'of ${money(d.target!)} target', style: TextStyle(fontSize: 12, color: pal.muted)),
          ]),
          if (d.target != null && d.target! > 0) ...[const SizedBox(height: 8), ProgressBar(d.contributions / d.target!)],
        ]),
      ));

      if (d.holdings.isEmpty) {
        children.add(AppCard(
          child: EmptyHint('Add your investments (stocks, funds, gold, savings…) and update their value whenever you like.',
              actionLabel: 'Add investment', onAction: () => showInvestmentEditor(context, ref)),
        ));
      } else {
        children.add(AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Portfolio growth', subtitle: 'last 12 months'),
            LineChart(values: d.growth, labels: d.growthLabels, format: (v) => formatMoneyCompact((v * 100).round(), currency), labelEvery: 2),
          ]),
        ));

        final byType = <String, int>{};
        for (final h in d.holdings) {
          byType[h.assetType] = (byType[h.assetType] ?? 0) + h.valueCents;
        }
        final types = byType.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
        final colorOf = {for (var i = 0; i < AssetType.all.length; i++) AssetType.all[i]: i < 7 ? pal.series[i] : pal.other};
        if (types.isNotEmpty) {
          children.add(AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const CardHeader('Asset allocation'),
              DonutWithLegend(
                segments: [for (final e in types) DonutSegment(AssetType.label(e.key), e.value.toDouble(), colorOf[e.key] ?? pal.other, valueText: money(e.value))],
                center: '${types.length}',
                sub: types.length == 1 ? 'asset type' : 'asset types',
              ),
            ]),
          ));
        }

        children.add(AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CardHeader('Holdings', trailing: TextButton(onPressed: () => showInvestmentEditor(context, ref), child: const Text('Add'))),
            for (final h in d.holdings)
              InkWell(
                onTap: () => showHoldingSheet(context, ref, h),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: colorOf[h.assetType] ?? pal.other, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(h.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                        Text('${AssetType.label(h.assetType)} · invested ${money(h.investedCents)}', style: TextStyle(fontSize: 12, color: pal.muted)),
                      ]),
                    ),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(money(h.valueCents), style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (h.investedCents > 0)
                        DeltaText(((h.valueCents - h.investedCents) / h.investedCents * 1000).round() / 10, suffix: '%', format: (v) => v.toStringAsFixed(1)),
                    ]),
                  ]),
                ),
              ),
            Text('Tap a holding to add money, update its value or link it to a goal.', style: TextStyle(fontSize: 11, color: pal.muted)),
          ]),
        ));
      }

      if (d.goals.isNotEmpty) {
        children.add(AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardHeader('Goals'),
            for (final (g, v) in d.goals)
              HBarRow(
                label: g.title,
                valueText: g.targetValue == null ? money(v) : '${money(v)} / ${money((g.targetValue! * 100).round())}',
                fraction: g.targetValue == null || g.targetValue == 0 ? 0 : v / (g.targetValue! * 100),
              ),
          ]),
        ));
      }

      children.add(AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardHeader('Debts', trailing: TextButton(onPressed: () => showLiabilityEditor(context, ref), child: const Text('Add'))),
          if (d.liabilities.isEmpty) const EmptyHint('No debts recorded. 🎉'),
          for (final l in d.liabilities)
            HBarRow(
              label: '${LiabilityType.label(l.type)} · ${l.name}',
              valueText: '${money(l.balanceCents)} left',
              fraction: l.paidFraction,
              trailing: Text('${formatPct(l.paidFraction)} paid', style: TextStyle(fontSize: 11, color: pal.muted)),
              onTap: () => showLiabilitySheet(context, ref, l),
            ),
        ]),
      ));

      children.add(AppCard(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Net worth', style: TextStyle(fontSize: 12, color: pal.text2)),
              Text(money(d.netWorth), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
              Text('Investments ${money(d.value)} − debts ${money(d.value - d.netWorth)}', style: TextStyle(fontSize: 12, color: pal.muted)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            DeltaText((d.netWorth - d.netWorthYearAgo) / 100, format: (v) => formatMoney((v * 100).round(), currency)),
            Text('vs a year ago', style: TextStyle(fontSize: 11, color: pal.muted)),
          ]),
        ]),
      ));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    });
  }
}
