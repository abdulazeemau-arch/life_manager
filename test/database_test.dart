import 'package:flutter_test/flutter_test.dart';
import 'package:life_manager/data/database.dart';
import 'package:life_manager/data/models.dart';
import 'package:life_manager/data/repos.dart';
import 'package:life_manager/data/seed_data.dart';
import 'package:life_manager/domain/dates.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Runs the real schema, seed data and repositories on an in-memory SQLite database.
void main() {
  late AppDatabase app;
  late Repos r;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: AppDatabase.options);
    app = AppDatabase(db);
    r = Repos(app);
  });

  tearDown(() async => app.db.close());

  test('schema creates and seeds 13 areas and all templates', () async {
    final areas = await r.areas.all();
    expect(areas.length, 13);
    expect(areas.first.key, 'health');
    final templates = await r.activities.templates();
    expect(templates.length, seedTemplates.length);
    expect(templates.map((t) => t.frequency).toSet(), {'daily', 'monthly', 'yearly'});
  });

  test('profile and settings round trip', () async {
    expect(await r.profile.get(), isNull);
    await r.profile.save(Profile(name: 'Alex', currency: 'EUR', coreValues: ['Honesty'], createdAt: DateTime(2026, 1, 1)));
    final p = await r.profile.get();
    expect(p!.name, 'Alex');
    expect(p.coreValues, ['Honesty']);
    await r.profile.setSetting('theme', 'dark');
    expect((await r.profile.settings())['theme'], 'dark');
  });

  test('activity logs and duration time entries', () async {
    final areas = await r.areas.all();
    final t = (await r.activities.templates(areaId: areas.first.id)).firstWhere((t) => t.inputType == InputType.duration);
    final id = await r.activities.add(t.toUserActivity());
    final a = (await r.activities.activities()).firstWhere((x) => x.id == id);
    final day = DateTime(2026, 12, 20);
    await r.activities.setLog(a, day, 30);
    await r.activities.setLog(a, day, 45); // replaces
    final logs = await r.activities.logsFor(id);
    expect(logs.length, 1);
    expect(logs.single.value, 45);
    final entries = await r.time.entriesForDays(day, day);
    expect(entries.length, 1);
    expect(entries.single.minutes, 45);
    await r.activities.setLog(a, day, null);
    expect(await r.activities.logsFor(id), isEmpty);
    expect(await r.time.entriesForDays(day, day), isEmpty);
  });

  test('money: transactions, budgets and recurring confirmation', () async {
    await r.money.saveTxn(Txn(type: TxnType.expense, amountCents: 1250, category: 'food', date: '2026-12-25'));
    await r.money.saveTxn(Txn(type: TxnType.income, amountCents: 400000, category: 'salary', date: '2026-12-01'));
    expect((await r.money.txnsBetween(DateTime(2026, 12, 1), DateTime(2026, 12, 31))).length, 2);

    await r.money.setBudget('total', 'monthly', 250000);
    await r.money.setBudget('total', 'monthly', 260000); // upsert
    expect((await r.money.budgets()).single.amountCents, 260000);

    final recId = await r.money.saveRecurring(RecurringItem(
      kind: RecurringKind.expense,
      title: 'Rent',
      amountCents: 65000,
      category: 'bills',
      frequency: Freq.monthly,
      nextDue: '2027-01-01',
    ));
    final rec = (await r.money.recurring()).firstWhere((x) => x.id == recId);
    await r.money.confirmRecurring(rec, r.investments);
    expect((await r.money.recurring()).single.nextDue, '2027-02-01');
    expect((await r.money.txnsBetween(DateTime(2027, 1, 1), DateTime(2027, 1, 1))).single.amountCents, 65000);
  });

  test('investments: invested, valuation and net worth', () async {
    final id = await r.investments.addInvestment(Investment(name: 'ETF', assetType: 'stock', createdAt: DateTime(2026, 1, 1)));
    await r.investments.addTxn(InvestmentTxn(investmentId: id, type: 'buy', amountCents: 100000, date: '2026-01-10'));
    var inv = (await r.investments.investments()).single;
    expect(inv.investedCents, 100000);
    expect(inv.valueCents, 100000); // no valuation yet -> invested

    await r.investments.setValuation(id, DateTime(2026, 6, 1), 120000);
    inv = (await r.investments.investments()).single;
    expect(inv.valueCents, 120000);
    expect(await r.investments.portfolioValueAt(DateTime(2026, 3, 1)), 100000);
    expect(await r.investments.portfolioValueAt(DateTime(2026, 7, 1)), 120000);

    await r.investments.addLiability('Car loan', 'loan', 50000);
    expect(await r.investments.liabilitiesAt(today()), 50000);
  });

  test('journal tags, contacts and goals', () async {
    final areas = await r.areas.all();
    await r.journal.save(JournalEntry(date: '2026-12-24', text: 'Great walk', createdAt: DateTime.now(), areaIds: [areas.first.id]));
    expect((await r.journal.list(areaId: areas.first.id)).single.text, 'Great walk');
    expect(await r.journal.list(areaId: areas.last.id), isEmpty);

    final cid = await r.contacts.save(Contact(name: 'Mom', relation: 'family', contactEveryDays: 7));
    await r.contacts.logInteraction(cid, DateTime(2026, 12, 20), type: 'call');
    expect((await r.contacts.all()).single.lastContacted, '2026-12-20');

    final gid = await r.goals.save(Goal(areaId: areas.first.id, title: 'Run 10K', createdAt: DateTime.now()));
    await r.goals.addMilestone(gid, 'Run 5K');
    await r.goals.addMilestone(gid, 'Run 7K');
    final ms = await r.goals.milestones(gid);
    expect(ms.map((m) => m.sortOrder), [0, 1]);
  });
}
