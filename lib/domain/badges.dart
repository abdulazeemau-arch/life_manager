import '../data/models.dart';
import '../data/repos.dart';
import 'dates.dart';
import 'scoring.dart';

class BadgeDef {
  const BadgeDef(this.key, this.emoji, this.name, this.description);
  final String key, emoji, name, description;
}

const badgeDefs = <BadgeDef>[
  BadgeDef('first_step', '👣', 'First step', 'Complete your first activity'),
  BadgeDef('centurion', '💯', 'Centurion', '100 activity completions'),
  BadgeDef('streak_7', '🔥', 'On fire', '7-day streak on any daily activity'),
  BadgeDef('streak_30', '🏆', 'Unstoppable', '30-day streak on any daily activity'),
  BadgeDef('self_aware', '📝', 'Self-aware', '7 daily check-ins'),
  BadgeDef('grateful', '🙏', 'Grateful', '30 gratitude notes'),
  BadgeDef('reflective', '🪞', 'Reflective', '4 weekly reviews'),
  BadgeDef('mover', '🏃', 'Mover', '100 Physical Health completions'),
  BadgeDef('calm_mind', '🧘', 'Calm mind', '50 Mental & Emotional completions'),
  BadgeDef('bookworm', '📚', 'Bookworm', 'Finish 5 books'),
  BadgeDef('connector', '🤝', 'Connector', '20 catch-ups with people'),
  BadgeDef('goal_getter', '🎯', 'Goal getter', 'Complete a goal'),
  BadgeDef('investor', '📈', 'Investor', 'Add your first investment'),
  BadgeDef('saver', '💰', 'Saver', 'Save 20% of your income in a month'),
];

BadgeDef? badgeByKey(String key) {
  for (final b in badgeDefs) {
    if (b.key == key) return b;
  }
  return null;
}

/// Awards any newly earned badges and returns them.
Future<List<BadgeDef>> evaluateBadges(Repos r) async {
  final earned = await r.badges.all();
  final t = today();
  final newly = <BadgeDef>[];
  final pending = badgeDefs.where((b) => !earned.containsKey(b.key)).map((b) => b.key).toSet();
  if (pending.isEmpty) return newly;

  Future<void> award(String key, bool condition) async {
    if (pending.contains(key) && condition) {
      await r.badges.earn(key, t);
      newly.add(badgeByKey(key)!);
    }
  }

  final areas = await r.areas.all();
  int? areaId(String key) {
    for (final a in areas) {
      if (a.key == key) return a.id;
    }
    return null;
  }

  if (pending.contains('first_step') || pending.contains('centurion')) {
    final n = await r.activities.countLogs();
    await award('first_step', n >= 1);
    await award('centurion', n >= 100);
  }
  if (pending.contains('streak_7') || pending.contains('streak_30')) {
    final acts = (await r.activities.activities(activeOnly: true)).where((a) => a.frequency == Freq.daily).toList();
    if (acts.isNotEmpty) {
      final logs = LogIndex(await r.activities.logsBetween(addDays(t, -40), t));
      var best = 0;
      for (final a in acts) {
        final s = streak(a, logs, t);
        if (s > best) best = s;
      }
      await award('streak_7', best >= 7);
      await award('streak_30', best >= 30);
    }
  }
  if (pending.contains('self_aware')) await award('self_aware', await r.checkIns.count() >= 7);
  if (pending.contains('grateful')) await award('grateful', await r.checkIns.count(withGratitude: true) >= 30);
  if (pending.contains('reflective')) await award('reflective', await r.reviews.countReviews() >= 4);
  if (pending.contains('mover')) {
    final id = areaId('health');
    if (id != null) await award('mover', await r.activities.countLogs(areaId: id) >= 100);
  }
  if (pending.contains('calm_mind')) {
    final id = areaId('mind');
    if (id != null) await award('calm_mind', await r.activities.countLogs(areaId: id) >= 50);
  }
  if (pending.contains('bookworm')) await award('bookworm', await r.books.countFinished() >= 5);
  if (pending.contains('connector')) await award('connector', await r.contacts.countInteractions() >= 20);
  if (pending.contains('goal_getter')) await award('goal_getter', await r.goals.countDone() >= 1);
  if (pending.contains('investor')) await award('investor', await r.investments.countInvestments() >= 1);
  if (pending.contains('saver')) {
    // Last complete month, or the current month once income is recorded.
    for (final m in [DateTime(t.year, t.month - 1, 1), DateTime(t.year, t.month, 1)]) {
      final txns = await r.money.txnsBetween(m, DateTime(m.year, m.month + 1, 0));
      final income = txns.where((x) => x.type == TxnType.income).fold<int>(0, (s, x) => s + x.amountCents);
      final spent = txns.where((x) => x.type == TxnType.expense).fold<int>(0, (s, x) => s + x.amountCents);
      if (income > 0 && (income - spent) / income >= 0.2) {
        await award('saver', true);
        break;
      }
    }
  }
  return newly;
}
