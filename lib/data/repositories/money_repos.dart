import 'package:sqflite_common/sqlite_api.dart';

import '../../domain/dates.dart';
import '../database.dart';
import '../models.dart';

abstract class _Repo {
  _Repo(this._app);
  final AppDatabase _app;
  Database get db => _app.db;
}

/// Expense and income categories (fixed list for v1.0).
abstract final class Categories {
  static const expense = ['food', 'transport', 'bills', 'shopping', 'health', 'education', 'fun', 'charity', 'other'];
  static const income = ['salary', 'business', 'gift', 'other_income'];

  static String label(String c) => const {
        'food': 'Food',
        'transport': 'Transport',
        'bills': 'Bills',
        'shopping': 'Shopping',
        'health': 'Health',
        'education': 'Education',
        'fun': 'Fun',
        'charity': 'Charity',
        'other': 'Other',
        'salary': 'Salary',
        'business': 'Business',
        'gift': 'Gift',
        'other_income': 'Other income',
        'total': 'Total',
      }[c] ??
      c;

  static String icon(String c) => const {
        'food': '🍔',
        'transport': '🚗',
        'bills': '🏠',
        'shopping': '🛍️',
        'health': '💊',
        'education': '🎓',
        'fun': '🎉',
        'charity': '🤲',
        'other': '📦',
        'salary': '💼',
        'business': '🏪',
        'gift': '🎁',
        'other_income': '💵',
        'total': '💸',
      }[c] ??
      '💸';
}

class MoneyRepo extends _Repo {
  MoneyRepo(super.app);

  Future<List<Txn>> txnsBetween(DateTime from, DateTime to) async => (await db.query(
        'transactions',
        where: 'date BETWEEN ? AND ?',
        whereArgs: [ymd(from), ymd(to)],
        orderBy: 'date DESC, id DESC',
      ))
          .map(Txn.fromMap)
          .toList();

  Future<int> saveTxn(Txn t) async {
    if (t.id == null) return db.insert('transactions', t.toMap());
    await db.update('transactions', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
    return t.id!;
  }

  Future<void> deleteTxn(int id) => db.delete('transactions', where: 'id = ?', whereArgs: [id]);

  Future<List<Budget>> budgets() async => (await db.query('budgets', orderBy: 'category')).map(Budget.fromMap).toList();

  /// Sets a budget. [cents] <= 0 removes it.
  Future<void> setBudget(String category, String period, int cents) async {
    if (cents <= 0) {
      await db.delete('budgets', where: 'category = ? AND period = ?', whereArgs: [category, period]);
    } else {
      await db.insert(
        'budgets',
        {'category': category, 'period': period, 'amount_cents': cents},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<List<RecurringItem>> recurring({bool activeOnly = false}) async => (await db.query(
        'recurring_items',
        where: activeOnly ? 'active = 1' : null,
        orderBy: 'next_due',
      ))
          .map(RecurringItem.fromMap)
          .toList();

  Future<int> saveRecurring(RecurringItem r) async {
    if (r.id == null) return db.insert('recurring_items', r.toMap());
    await db.update('recurring_items', r.toMap(), where: 'id = ?', whereArgs: [r.id]);
    return r.id!;
  }

  Future<void> deleteRecurring(int id) => db.delete('recurring_items', where: 'id = ?', whereArgs: [id]);

  /// Records the payment / income / investment for a recurring item and advances its due date.
  Future<void> confirmRecurring(RecurringItem r, InvestmentRepo investments) async {
    if (r.kind == RecurringKind.investment) {
      if (r.investmentId != null) {
        await investments.addTxn(InvestmentTxn(investmentId: r.investmentId!, type: 'buy', amountCents: r.amountCents, date: r.nextDue));
      }
    } else {
      await saveTxn(Txn(
        type: r.kind == RecurringKind.income ? TxnType.income : TxnType.expense,
        amountCents: r.amountCents,
        category: r.category ?? (r.kind == RecurringKind.income ? 'other_income' : 'bills'),
        note: r.title,
        date: r.nextDue,
        recurringId: r.id,
      ));
    }
    await db.update('recurring_items', {'next_due': r.advancedDue()}, where: 'id = ?', whereArgs: [r.id]);
  }
}

class InvestmentRepo extends _Repo {
  InvestmentRepo(super.app);

  static const _investedExpr =
      "COALESCE(SUM(CASE t.type WHEN 'buy' THEN t.amount_cents WHEN 'sell' THEN -t.amount_cents ELSE 0 END), 0)";

  Future<List<Investment>> investments() async => (await db.rawQuery('''
        SELECT i.*,
          (SELECT $_investedExpr FROM investment_transactions t WHERE t.investment_id = i.id) AS invested_cents,
          (SELECT v.value_cents FROM investment_valuations v WHERE v.investment_id = i.id
             ORDER BY v.date DESC, v.id DESC LIMIT 1) AS value_cents
        FROM investments i ORDER BY i.id'''))
          .map(Investment.fromMap)
          .toList();

  Future<int> addInvestment(Investment i) => db.insert('investments', i.toMap());

  Future<void> updateInvestment(Investment i) =>
      db.update('investments', i.toMap(), where: 'id = ?', whereArgs: [i.id]);

  Future<void> deleteInvestment(int id) => db.delete('investments', where: 'id = ?', whereArgs: [id]);

  Future<int?> _latestValue(int investmentId) async {
    final r = await db.query('investment_valuations',
        columns: ['value_cents'], where: 'investment_id = ?', whereArgs: [investmentId], orderBy: 'date DESC, id DESC', limit: 1);
    return r.isEmpty ? null : r.first['value_cents'] as int;
  }

  /// Adds a buy / sell / dividend. If the holding has valuations, buys and sells adjust today's value too.
  Future<void> addTxn(InvestmentTxn t) async {
    await db.insert('investment_transactions', t.toMap());
    if (t.type == 'dividend') return;
    final latest = await _latestValue(t.investmentId);
    if (latest != null) {
      final delta = t.type == 'buy' ? t.amountCents : -t.amountCents;
      await setValuation(t.investmentId, today(), (latest + delta).clamp(0, 1 << 52).toInt());
    }
  }

  Future<void> setValuation(int investmentId, DateTime date, int cents) => db.insert(
        'investment_valuations',
        {'investment_id': investmentId, 'date': ymd(date), 'value_cents': cents},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<List<InvestmentTxn>> txnsBetween(DateTime from, DateTime to) async => (await db.query(
        'investment_transactions',
        where: 'date BETWEEN ? AND ?',
        whereArgs: [ymd(from), ymd(to)],
        orderBy: 'date DESC, id DESC',
      ))
          .map(InvestmentTxn.fromMap)
          .toList();

  /// Total portfolio value on [date]: latest valuation on or before the date, else net invested so far.
  Future<int> portfolioValueAt(DateTime date) async {
    final d = ymd(date);
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(COALESCE(
        (SELECT v.value_cents FROM investment_valuations v WHERE v.investment_id = i.id AND v.date <= ?
           ORDER BY v.date DESC, v.id DESC LIMIT 1),
        (SELECT $_investedExpr FROM investment_transactions t WHERE t.investment_id = i.id AND t.date <= ?)
      )), 0) AS total
      FROM investments i''', [d, d]);
    return (rows.first['total'] as int?) ?? 0;
  }

  /// Current value of investments linked to a goal.
  Future<int> valueForGoal(int goalId) async {
    final list = await investments();
    return list.where((i) => i.goalId == goalId).fold<int>(0, (s, i) => s + i.valueCents);
  }

  Future<List<Liability>> liabilities() async => (await db.rawQuery('''
        SELECT l.*,
          (SELECT b.balance_cents FROM liability_balances b WHERE b.liability_id = l.id ORDER BY b.date DESC, b.id DESC LIMIT 1) AS balance_cents,
          (SELECT b.balance_cents FROM liability_balances b WHERE b.liability_id = l.id ORDER BY b.date ASC, b.id ASC LIMIT 1) AS start_balance_cents
        FROM liabilities l ORDER BY l.id'''))
          .map(Liability.fromMap)
          .toList();

  Future<void> addLiability(String name, String type, int balanceCents) async {
    final id = await db.insert('liabilities', {'name': name, 'type': type, 'created_at': isoDateTime(DateTime.now())});
    await setBalance(id, today(), balanceCents);
  }

  Future<void> setBalance(int liabilityId, DateTime date, int cents) => db.insert(
        'liability_balances',
        {'liability_id': liabilityId, 'date': ymd(date), 'balance_cents': cents},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

  Future<void> deleteLiability(int id) => db.delete('liabilities', where: 'id = ?', whereArgs: [id]);

  /// Total liabilities on [date].
  Future<int> liabilitiesAt(DateTime date) async {
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(
        (SELECT b.balance_cents FROM liability_balances b WHERE b.liability_id = l.id AND b.date <= ?
           ORDER BY b.date DESC, b.id DESC LIMIT 1)
      ), 0) AS total FROM liabilities l''', [ymd(date)]);
    return (rows.first['total'] as int?) ?? 0;
  }

  Future<int> countInvestments() async {
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM investments');
    return (rows.first['c'] as int?) ?? 0;
  }
}
