import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../data/repos.dart';
import '../../domain/dates.dart';
import '../../shared/format.dart';
import '../../shared/widgets.dart';
import '../../state/providers.dart';

final _moneyFormatter = FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'));

String _centsText(int? cents) => cents == null || cents == 0 ? '' : (cents / 100).toStringAsFixed(cents % 100 == 0 ? 0 : 2);

/// Add / edit an expense or income.
Future<void> showTxnEditor(BuildContext context, WidgetRef ref, {Txn? txn, String type = TxnType.expense}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _TxnEditor(txn: txn, initialType: txn?.type ?? type),
  );
}

class _TxnEditor extends ConsumerStatefulWidget {
  const _TxnEditor({this.txn, required this.initialType});
  final Txn? txn;
  final String initialType;

  @override
  ConsumerState<_TxnEditor> createState() => _TxnEditorState();
}

class _TxnEditorState extends ConsumerState<_TxnEditor> {
  late String _type;
  late String _category;
  late bool _need;
  late DateTime _date;
  late final TextEditingController _amount, _note;

  @override
  void initState() {
    super.initState();
    final t = widget.txn;
    _type = widget.initialType;
    _category = t?.category ?? (_type == TxnType.expense ? 'food' : 'salary');
    _need = t?.isNeed ?? true;
    _date = t == null ? today() : parseYmd(t.date);
    _amount = TextEditingController(text: _centsText(t?.amountCents));
    _note = TextEditingController(text: t?.note ?? '');
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = parseMoney(_amount.text);
    if (cents == null || cents <= 0) {
      showSnack(context, 'Enter an amount');
      return;
    }
    await ref.read(reposProvider).money.saveTxn(Txn(
          id: widget.txn?.id,
          type: _type,
          amountCents: cents,
          category: _category,
          isNeed: _type == TxnType.expense ? _need : true,
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          date: ymd(_date),
          recurringId: widget.txn?.recurringId,
        ));
    await afterChange(ref);
    if (!mounted) return;
    Navigator.pop(context);
    showSnack(context, '${_type == TxnType.expense ? 'Expense' : 'Income'} saved · ${formatMoney(cents, ref.read(currencyProvider), decimals: true)}');
  }

  @override
  Widget build(BuildContext context) {
    final currency = ref.watch(currencyProvider);
    final cats = _type == TxnType.expense ? Categories.expense : Categories.income;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          SegmentTabs(
            options: const {TxnType.expense: 'Expense', TxnType.income: 'Income'},
            selected: _type,
            onChanged: (v) => setState(() {
              _type = v;
              _category = v == TxnType.expense ? 'food' : 'salary';
            }),
          ),
          TextField(
            controller: _amount,
            autofocus: widget.txn == null,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_moneyFormatter],
            decoration: InputDecoration(prefixText: currencySymbol(currency), hintText: '0', border: InputBorder.none, filled: false),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
            for (final c in cats)
              ChoiceChip(
                label: Text('${Categories.icon(c)} ${Categories.label(c)}'),
                selected: _category == c,
                onSelected: (_) => setState(() => _category = c),
              ),
          ]),
          const SizedBox(height: 12),
          if (_type == TxnType.expense)
            SegmentTabs(
              options: const {'need': 'Need', 'want': 'Want'},
              selected: _need ? 'need' : 'want',
              onChanged: (v) => setState(() => _need = v == 'need'),
            ),
          TextField(controller: _note, decoration: const InputDecoration(hintText: 'Note (optional)'), textCapitalization: TextCapitalization.sentences),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(fmtDayLong(_date)),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: today());
              if (d != null) setState(() => _date = d);
            },
          ),
          Row(children: [
            if (widget.txn != null) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    await ref.read(reposProvider).money.deleteTxn(widget.txn!.id!);
                    await afterChange(ref);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Delete'),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(flex: 2, child: FilledButton(onPressed: _save, child: const Text('Save'))),
          ]),
        ]),
      ),
    );
  }
}

/// Monthly budgets: overall total and per category.
Future<void> showBudgetEditor(BuildContext context, WidgetRef ref) async {
  final repo = ref.read(reposProvider).money;
  final existing = await repo.budgets();
  final currency = ref.read(currencyProvider);
  final keys = ['total', ...Categories.expense];
  final ctrls = {
    for (final k in keys)
      k: TextEditingController(text: _centsText(existing.where((b) => b.category == k && b.period == 'monthly').map((b) => b.amountCents).firstOrNull)),
  };
  if (!context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Monthly budgets'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final k in keys)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: ctrls[k],
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [_moneyFormatter],
                decoration: InputDecoration(
                  labelText: k == 'total' ? '💸 Total monthly budget' : '${Categories.icon(k)} ${Categories.label(k)}',
                  prefixText: currencySymbol(currency),
                ),
              ),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
      ],
    ),
  );
  if (ok == true) {
    for (final k in keys) {
      await repo.setBudget(k, 'monthly', parseMoney(ctrls[k]!.text) ?? 0);
    }
    await afterChange(ref);
  }
  for (final c in ctrls.values) {
    c.dispose();
  }
}

/// Add / edit a recurring bill, income or investment (SIP).
Future<void> showRecurringEditor(BuildContext context, WidgetRef ref, {RecurringItem? item}) async {
  final r = ref.read(reposProvider);
  final investments = await r.investments.investments();
  final currency = ref.read(currencyProvider);
  if (!context.mounted) return;
  final title = TextEditingController(text: item?.title ?? '');
  final amount = TextEditingController(text: _centsText(item?.amountCents));
  var kind = item?.kind ?? RecurringKind.expense;
  var category = item?.category ?? 'bills';
  var investmentId = item?.investmentId ?? investments.firstOrNull?.id;
  var frequency = item?.frequency ?? Freq.monthly;
  var next = item == null ? today() : parseYmd(item.nextDue);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: Text(item == null ? 'New recurring item' : 'Edit recurring item'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            LabeledDropdown<String>(
              label: 'Type',
              value: kind,
              items: {
                RecurringKind.expense: 'Bill / subscription',
                RecurringKind.income: 'Income (e.g. salary)',
                if (investments.isNotEmpty) RecurringKind.investment: 'Investment (SIP)',
              },
              onChanged: (v) => setState(() {
                kind = v;
                category = v == RecurringKind.income ? 'salary' : 'bills';
              }),
            ),
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Name (e.g. Rent, Netflix)')),
            const SizedBox(height: 8),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_moneyFormatter],
              decoration: InputDecoration(labelText: 'Amount', prefixText: currencySymbol(currency)),
            ),
            const SizedBox(height: 8),
            if (kind == RecurringKind.investment && investments.isNotEmpty)
              LabeledDropdown<int>(
                label: 'Holding',
                value: investmentId ?? investments.first.id!,
                items: {for (final i in investments) i.id!: i.name},
                onChanged: (v) => setState(() => investmentId = v),
              )
            else
              LabeledDropdown<String>(
                label: 'Category',
                value: category,
                items: {
                  for (final k in (kind == RecurringKind.income ? Categories.income : Categories.expense)) k: '${Categories.icon(k)} ${Categories.label(k)}',
                },
                onChanged: (v) => setState(() => category = v),
              ),
            LabeledDropdown<String>(
              label: 'Repeats',
              value: frequency,
              items: const {Freq.weekly: 'Weekly', Freq.monthly: 'Monthly', Freq.yearly: 'Yearly'},
              onChanged: (v) => setState(() => frequency = v),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text('Next due ${fmtMonthDay(next)}, ${next.year}'),
              onTap: () async {
                final d = await showDatePicker(context: c, initialDate: next, firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (d != null) setState(() => next = d);
              },
            ),
          ]),
        ),
        actions: [
          if (item != null)
            TextButton(
              onPressed: () async {
                await r.money.deleteRecurring(item.id!);
                if (c.mounted) Navigator.pop(c, true);
              },
              child: const Text('Delete'),
            ),
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Save')),
        ],
      ),
    ),
  );
  if (ok != true) return;
  final cents = parseMoney(amount.text);
  if (title.text.trim().isNotEmpty && cents != null && cents > 0) {
    final existsStill = item == null || (await r.money.recurring()).any((x) => x.id == item.id);
    if (existsStill) {
      await r.money.saveRecurring(RecurringItem(
        id: item?.id,
        kind: kind,
        title: title.text.trim(),
        amountCents: cents,
        category: kind == RecurringKind.investment ? null : category,
        investmentId: kind == RecurringKind.investment ? investmentId : null,
        frequency: frequency,
        nextDue: ymd(next),
      ));
    }
  }
  await afterChange(ref, reschedule: true);
}

/// Add a new investment holding.
Future<void> showInvestmentEditor(BuildContext context, WidgetRef ref) async {
  final r = ref.read(reposProvider);
  final goals = (await r.goals.all()).where((g) => g.status == GoalStatus.active).toList();
  final currency = ref.read(currencyProvider);
  if (!context.mounted) return;
  final name = TextEditingController();
  final amount = TextEditingController();
  final value = TextEditingController();
  var type = 'stock';
  int? goalId;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: const Text('Add investment'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Name (e.g. S&P 500 ETF)')),
            const SizedBox(height: 8),
            LabeledDropdown<String>(
              label: 'Type',
              value: type,
              items: {for (final t in AssetType.all) t: AssetType.label(t)},
              onChanged: (v) => setState(() => type = v),
            ),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_moneyFormatter],
              decoration: InputDecoration(labelText: 'Amount invested so far', prefixText: currencySymbol(currency)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: value,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [_moneyFormatter],
              decoration: InputDecoration(labelText: 'Current value (optional)', prefixText: currencySymbol(currency)),
            ),
            const SizedBox(height: 8),
            LabeledDropdown<int>(
              label: 'Linked goal (optional)',
              value: goalId ?? 0,
              items: {0: 'None', for (final g in goals) g.id!: g.title},
              onChanged: (v) => setState(() => goalId = v == 0 ? null : v),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
        ],
      ),
    ),
  );
  if (ok != true || name.text.trim().isEmpty) return;
  final id = await r.investments.addInvestment(Investment(name: name.text.trim(), assetType: type, goalId: goalId, createdAt: DateTime.now()));
  final invested = parseMoney(amount.text) ?? 0;
  if (invested > 0) await r.investments.addTxn(InvestmentTxn(investmentId: id, type: 'buy', amountCents: invested, date: ymd(today())));
  final current = parseMoney(value.text);
  if (current != null && current > 0) await r.investments.setValuation(id, today(), current);
  await afterChange(ref);
}

/// Actions on one holding: add money, withdraw, dividend, update value, link goal, delete.
Future<void> showHoldingSheet(BuildContext context, WidgetRef ref, Investment inv) {
  final currency = ref.read(currencyProvider);
  final r = ref.read(reposProvider);
  Future<int?> askAmount(BuildContext ctx, String title) async {
    final v = await promptText(ctx, title, keyboardType: const TextInputType.numberWithOptions(decimal: true), hint: currencySymbol(currency));
    return v == null ? null : parseMoney(v);
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(inv.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        Text('${AssetType.label(inv.assetType)} · value ${formatMoney(inv.valueCents, currency)} · invested ${formatMoney(inv.investedCents, currency)}',
            style: TextStyle(fontSize: 12, color: Pal.of(sheet).muted)),
        const SizedBox(height: 6),
        for (final (type, label, icon) in const [
          ('buy', 'Add money (buy)', Icons.add_circle_outline),
          ('sell', 'Withdraw (sell)', Icons.remove_circle_outline),
          ('dividend', 'Record dividend / interest', Icons.payments_outlined),
        ])
          ListTile(
            leading: Icon(icon),
            title: Text(label),
            onTap: () async {
              Navigator.pop(sheet);
              final cents = await askAmount(context, label);
              if (cents == null || cents <= 0) return;
              await r.investments.addTxn(InvestmentTxn(investmentId: inv.id!, type: type, amountCents: cents, date: ymd(today())));
              await afterChange(ref);
            },
          ),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: const Text('Update current value'),
          onTap: () async {
            Navigator.pop(sheet);
            final cents = await askAmount(context, 'Current value of ${inv.name}');
            if (cents == null) return;
            await r.investments.setValuation(inv.id!, today(), cents);
            await afterChange(ref);
          },
        ),
        ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: const Text('Link to a goal'),
          onTap: () async {
            Navigator.pop(sheet);
            final goals = (await r.goals.all()).where((g) => g.status != GoalStatus.dropped).toList();
            if (!context.mounted) return;
            final picked = await showDialog<int>(
              context: context,
              builder: (c) => SimpleDialog(title: const Text('Linked goal'), children: [
                SimpleDialogOption(onPressed: () => Navigator.pop(c, 0), child: const Text('None')),
                for (final g in goals) SimpleDialogOption(onPressed: () => Navigator.pop(c, g.id), child: Text(g.title)),
              ]),
            );
            if (picked == null) return;
            await r.investments.updateInvestment(Investment(
              id: inv.id,
              name: inv.name,
              assetType: inv.assetType,
              goalId: picked == 0 ? null : picked,
              createdAt: inv.createdAt,
            ));
            await afterChange(ref);
          },
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Delete holding'),
          onTap: () async {
            Navigator.pop(sheet);
            if (!await confirmDialog(context, 'Delete ${inv.name}?', 'Its transactions and value history are deleted too.')) return;
            await r.investments.deleteInvestment(inv.id!);
            await afterChange(ref);
          },
        ),
      ]),
    ),
  );
}

/// Add a debt (loan, credit card, mortgage).
Future<void> showLiabilityEditor(BuildContext context, WidgetRef ref) async {
  final currency = ref.read(currencyProvider);
  final name = TextEditingController();
  final balance = TextEditingController();
  var type = 'loan';
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        title: const Text('Add debt'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Name (e.g. Car loan)')),
          const SizedBox(height: 8),
          LabeledDropdown<String>(
            label: 'Type',
            value: type,
            items: {for (final t in LiabilityType.all) t: LiabilityType.label(t)},
            onChanged: (v) => setState(() => type = v),
          ),
          TextField(
            controller: balance,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_moneyFormatter],
            decoration: InputDecoration(labelText: 'Current balance owed', prefixText: currencySymbol(currency)),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
        ],
      ),
    ),
  );
  final cents = parseMoney(balance.text);
  if (ok != true || name.text.trim().isEmpty || cents == null) return;
  await ref.read(reposProvider).investments.addLiability(name.text.trim(), type, cents);
  await afterChange(ref);
}

/// Update or delete a debt.
Future<void> showLiabilitySheet(BuildContext context, WidgetRef ref, Liability l) {
  final r = ref.read(reposProvider);
  final currency = ref.read(currencyProvider);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(l.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        Text('${LiabilityType.label(l.type)} · owed ${formatMoney(l.balanceCents, currency)}', style: TextStyle(fontSize: 12, color: Pal.of(sheet).muted)),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: const Text('Update balance owed'),
          onTap: () async {
            Navigator.pop(sheet);
            final v = await promptText(context, 'Balance owed today', keyboardType: const TextInputType.numberWithOptions(decimal: true), hint: currencySymbol(currency));
            final cents = v == null ? null : parseMoney(v);
            if (cents == null) return;
            await r.investments.setBalance(l.id!, today(), cents);
            await afterChange(ref);
          },
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Delete'),
          onTap: () async {
            Navigator.pop(sheet);
            if (!await confirmDialog(context, 'Delete ${l.name}?', 'Its balance history is deleted too.')) return;
            await r.investments.deleteLiability(l.id!);
            await afterChange(ref);
          },
        ),
      ]),
    ),
  );
}

/// Yearly investment target (stored in settings).
Future<void> showInvestTargetEditor(BuildContext context, WidgetRef ref) async {
  final r = ref.read(reposProvider);
  final s = await r.profile.settings();
  if (!context.mounted) return;
  final current = int.tryParse(s['invest_target_yearly'] ?? '');
  final v = await promptText(
    context,
    'Yearly investment target',
    initial: _centsText(current),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    hint: currencySymbol(ref.read(currencyProvider)),
  );
  if (v == null) return;
  await r.profile.setSetting('invest_target_yearly', '${parseMoney(v) ?? 0}');
  await afterChange(ref);
}
