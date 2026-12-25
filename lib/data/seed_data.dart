import 'package:sqflite_common/sqlite_api.dart';

/// Seed data: the 13 life areas (design doc Section 2) and activity templates (Section 6).
class SeedArea {
  const SeedArea(this.key, this.name, this.icon, this.color);
  final String key, name, icon, color;
}

const seedAreas = <SeedArea>[
  SeedArea('health', 'Physical Health', '💪', '#2a78d6'),
  SeedArea('mind', 'Mental & Emotional Health', '🧠', '#6250d6'),
  SeedArea('spirit', 'Spiritual Life & Purpose', '🕊️', '#008300'),
  SeedArea('learning', 'Learning & Growth', '📚', '#eda100'),
  SeedArea('relationships', 'Relationships', '❤️', '#1baf7a'),
  SeedArea('career', 'Career & Work', '💼', '#eb6834'),
  SeedArea('finance', 'Finance', '💰', '#898781'),
  SeedArea('character', 'Character & Values', '🧭', '#898781'),
  SeedArea('time', 'Time Management & Habits', '⏰', '#898781'),
  SeedArea('communication', 'Communication Skills', '🗣️', '#898781'),
  SeedArea('contribution', 'Contribution & Giving Back', '🤝', '#898781'),
  SeedArea('rest', 'Rest, Fun & Balance', '🌴', '#e87ba4'),
  SeedArea('home', 'Home & Environment', '🏠', '#898781'),
];

class SeedTemplate {
  const SeedTemplate(this.area, this.title, this.frequency, {this.input = 'checkbox', this.unit, this.target, this.agg = 'count'});
  final String area, title, frequency, input, agg;
  final String? unit;
  final double? target;
}

const _d = 'daily', _m = 'monthly', _y = 'yearly';

const seedTemplates = <SeedTemplate>[
  // Physical Health
  SeedTemplate('health', 'Sleep 7–9 hours', _d, input: 'number', unit: 'h', target: 7, agg: 'avg'),
  SeedTemplate('health', 'Drink water', _d, input: 'number', unit: 'glasses', target: 8, agg: 'sum'),
  SeedTemplate('health', 'Walk 8,000 steps', _d, input: 'number', unit: 'steps', target: 8000, agg: 'sum'),
  SeedTemplate('health', 'Exercise', _d, input: 'duration', unit: 'min', target: 30, agg: 'sum'),
  SeedTemplate('health', 'Eat fruits & vegetables', _d),
  SeedTemplate('health', 'Stretch 10 min', _d),
  SeedTemplate('health', 'Track weight', _m, input: 'number', unit: 'kg', agg: 'last'),
  SeedTemplate('health', 'Try a new workout / sport', _m),
  SeedTemplate('health', 'Review diet & meal plan', _m),
  SeedTemplate('health', 'Fitness test (push-ups, run time)', _m),
  SeedTemplate('health', 'Restock healthy groceries', _m),
  SeedTemplate('health', 'Full medical checkup', _y),
  SeedTemplate('health', 'Blood tests', _y),
  SeedTemplate('health', 'Dental & eye checkup', _y),
  SeedTemplate('health', 'Set yearly fitness goal', _y),
  SeedTemplate('health', 'Vaccinations', _y),
  // Mental & Emotional
  SeedTemplate('mind', 'Meditation / deep breathing', _d, input: 'duration', unit: 'min', target: 10, agg: 'sum'),
  SeedTemplate('mind', 'Journal 5 min', _d),
  SeedTemplate('mind', 'Limit negative news / social media', _d),
  SeedTemplate('mind', 'Review mood patterns', _m),
  SeedTemplate('mind', 'Digital detox day', _m),
  SeedTemplate('mind', 'Identify one stress trigger and fix it', _m),
  SeedTemplate('mind', 'Do something new or fun', _m),
  SeedTemplate('mind', 'Mental health check (if needed)', _y),
  SeedTemplate('mind', 'Wellness retreat / long break', _y),
  SeedTemplate('mind', 'Review emotional growth', _y),
  SeedTemplate('mind', 'Let go of a grudge or past burden', _y),
  // Spiritual & Purpose
  SeedTemplate('spirit', 'Prayer / meditation', _d),
  SeedTemplate('spirit', 'Write 3 gratitudes', _d),
  SeedTemplate('spirit', '5 min reflection', _d),
  SeedTemplate('spirit', 'Read scripture / wisdom', _d),
  SeedTemplate('spirit', 'Read a spiritual / philosophy book', _m),
  SeedTemplate('spirit', 'Attend a community gathering', _m),
  SeedTemplate('spirit', 'Review: am I living my values?', _m),
  SeedTemplate('spirit', 'Act of charity', _m),
  SeedTemplate('spirit', 'Revisit life purpose & mission', _y),
  SeedTemplate('spirit', 'Spiritual journey / retreat', _y),
  SeedTemplate('spirit', 'Update personal values list', _y),
  SeedTemplate('spirit', 'Fasting / spiritual observance', _y),
  // Learning & Growth
  SeedTemplate('learning', 'Read pages', _d, input: 'number', unit: 'pages', target: 20, agg: 'sum'),
  SeedTemplate('learning', 'Skill practice', _d, input: 'duration', unit: 'min', target: 30, agg: 'sum'),
  SeedTemplate('learning', 'Learn 1 new thing', _d),
  SeedTemplate('learning', 'Note key learnings', _d),
  SeedTemplate('learning', 'Finish 1 book', _m),
  SeedTemplate('learning', 'Complete a course module', _m),
  SeedTemplate('learning', 'Attend a seminar / webinar', _m),
  SeedTemplate('learning', 'Review learning notes', _m),
  SeedTemplate('learning', 'Learn a major new skill / certification', _y),
  SeedTemplate('learning', 'Attend a conference / workshop', _y),
  SeedTemplate('learning', 'Review what I learned this year', _y),
  // Relationships
  SeedTemplate('relationships', 'Quality time with family', _d, input: 'duration', unit: 'min', target: 60, agg: 'sum'),
  SeedTemplate('relationships', 'Message or call someone', _d),
  SeedTemplate('relationships', 'Appreciate someone', _d),
  SeedTemplate('relationships', 'Listen actively', _d),
  SeedTemplate('relationships', 'Call / meet old friends', _m),
  SeedTemplate('relationships', 'Date night with partner', _m),
  SeedTemplate('relationships', 'Family outing / dinner', _m),
  SeedTemplate('relationships', 'Meet a mentor', _m),
  SeedTemplate('relationships', 'Family vacation / trip', _y),
  SeedTemplate('relationships', 'Celebrate anniversaries & birthdays', _y),
  SeedTemplate('relationships', 'Reconnect with distant relatives', _y),
  SeedTemplate('relationships', 'Review relationships to grow or limit', _y),
  // Career & Work
  SeedTemplate('career', 'Plan top 3 work tasks', _d),
  SeedTemplate('career', 'Deep focus work', _d, input: 'duration', unit: 'min', target: 120, agg: 'sum'),
  SeedTemplate('career', 'Log a win', _d),
  SeedTemplate('career', 'End-of-day review', _d),
  SeedTemplate('career', 'Review work goal progress', _m),
  SeedTemplate('career', 'Connect with 2–3 professionals', _m),
  SeedTemplate('career', 'Learn a career-related skill', _m),
  SeedTemplate('career', 'Ask for feedback', _m),
  SeedTemplate('career', 'Performance review / career assessment', _y),
  SeedTemplate('career', 'Update CV / LinkedIn / portfolio', _y),
  SeedTemplate('career', 'Set career goals', _y),
  SeedTemplate('career', 'Salary / job market check', _y),
  // Finance
  SeedTemplate('finance', 'Record expenses', _d),
  SeedTemplate('finance', 'No impulse purchases', _d),
  SeedTemplate('finance', 'Quick bank balance check', _d),
  SeedTemplate('finance', 'Create & review budget', _m),
  SeedTemplate('finance', 'Pay bills on time', _m),
  SeedTemplate('finance', 'Transfer to savings & investments', _m),
  SeedTemplate('finance', 'Cancel unused subscriptions', _m),
  SeedTemplate('finance', 'Track debt payoff', _m),
  SeedTemplate('finance', 'Calculate net worth', _y),
  SeedTemplate('finance', 'File taxes', _y),
  SeedTemplate('finance', 'Review insurance', _y),
  SeedTemplate('finance', 'Rebalance investments', _y),
  SeedTemplate('finance', 'Set yearly saving / investment target', _y),
  // Character & Values
  SeedTemplate('character', 'Keep promises / be honest', _d, input: 'rating', target: 4, agg: 'avg'),
  SeedTemplate('character', 'One act of kindness', _d),
  SeedTemplate('character', 'Patience & self-control', _d, input: 'rating', target: 4, agg: 'avg'),
  SeedTemplate('character', 'Evening self-check', _d),
  SeedTemplate('character', 'Rate yourself on core values', _m),
  SeedTemplate('character', 'Pick one value to focus on', _m),
  SeedTemplate('character', 'Ask someone for honest feedback', _m),
  SeedTemplate('character', 'Write "the person I want to be" letter', _y),
  SeedTemplate('character', 'Review character growth', _y),
  SeedTemplate('character', 'Identify and drop one bad habit', _y),
  // Time & Habits
  SeedTemplate('time', 'Plan the day (morning)', _d),
  SeedTemplate('time', 'Log screen time', _d, input: 'duration', unit: 'min', agg: 'avg'),
  SeedTemplate('time', 'Pomodoro focus sessions', _d, input: 'number', unit: 'sessions', target: 4, agg: 'sum'),
  SeedTemplate('time', 'Review habit success %', _m),
  SeedTemplate('time', 'Add 1 new habit / remove 1 bad one', _m),
  SeedTemplate('time', 'Monthly planning session', _m),
  SeedTemplate('time', 'Declutter workspace / digital files', _m),
  SeedTemplate('time', 'Set yearly goals / vision board', _y),
  SeedTemplate('time', 'Year in review', _y),
  SeedTemplate('time', 'Plan major milestones per quarter', _y),
  SeedTemplate('time', 'Annual life audit', _y),
  // Communication
  SeedTemplate('communication', 'Practice active listening', _d),
  SeedTemplate('communication', 'Express one opinion clearly', _d),
  SeedTemplate('communication', 'Write something', _d),
  SeedTemplate('communication', 'Say "no" politely when needed', _d),
  SeedTemplate('communication', 'Give a presentation / speak in a group', _m),
  SeedTemplate('communication', 'Have one avoided difficult conversation', _m),
  SeedTemplate('communication', 'Read about communication / negotiation', _m),
  SeedTemplate('communication', 'Public speaking course', _y),
  SeedTemplate('communication', 'Reach a new language level', _y),
  SeedTemplate('communication', 'Review communication growth', _y),
  // Contribution
  SeedTemplate('contribution', 'Help someone (small act)', _d),
  SeedTemplate('contribution', 'Share knowledge', _d),
  SeedTemplate('contribution', 'Be kind online & offline', _d),
  SeedTemplate('contribution', 'Volunteer', _m, input: 'number', unit: 'hours', target: 2, agg: 'sum'),
  SeedTemplate('contribution', 'Donate to a cause', _m),
  SeedTemplate('contribution', 'Teach someone a skill', _m),
  SeedTemplate('contribution', 'Annual charity / zakat / donation', _y),
  SeedTemplate('contribution', 'Mentor someone long-term', _y),
  SeedTemplate('contribution', 'Take part in a community project', _y),
  SeedTemplate('contribution', 'Measure total impact', _y),
  // Rest & Balance
  SeedTemplate('rest', 'Take short breaks', _d),
  SeedTemplate('rest', 'Hobby time', _d, input: 'duration', unit: 'min', target: 30, agg: 'sum'),
  SeedTemplate('rest', 'Screen-free hour before bed', _d),
  SeedTemplate('rest', 'Time outdoors', _d),
  SeedTemplate('rest', 'Weekend outing / nature trip', _m),
  SeedTemplate('rest', 'Try a new hobby / experience', _m),
  SeedTemplate('rest', 'One full rest day', _m),
  SeedTemplate('rest', 'Movie / game night', _m),
  SeedTemplate('rest', 'Vacation (1–2 weeks)', _y),
  SeedTemplate('rest', 'Travel to a new place', _y),
  SeedTemplate('rest', 'Big bucket-list experience', _y),
  SeedTemplate('rest', 'Review work-life balance', _y),
  // Home & Environment
  SeedTemplate('home', 'Make bed, tidy up', _d),
  SeedTemplate('home', 'Wash dishes', _d),
  SeedTemplate('home', 'Deep clean', _m),
  SeedTemplate('home', 'Declutter one area', _m),
  SeedTemplate('home', 'Car maintenance check', _m),
  SeedTemplate('home', 'Home maintenance / repairs', _y),
  SeedTemplate('home', 'Big declutter / donate items', _y),
  SeedTemplate('home', 'Renew documents (license, passport)', _y),
];

/// Inserts areas and templates into a freshly created database.
Future<void> seedDatabase(DatabaseExecutor db) async {
  final ids = <String, int>{};
  for (var i = 0; i < seedAreas.length; i++) {
    final a = seedAreas[i];
    ids[a.key] = await db.insert('life_areas', {
      'key': a.key,
      'name': a.name,
      'icon': a.icon,
      'color': a.color,
      'sort_order': i,
      'is_focus': 1,
    });
  }
  final batch = db.batch();
  for (final t in seedTemplates) {
    batch.insert('activity_templates', {
      'area_id': ids[t.area],
      'title': t.title,
      'frequency': t.frequency,
      'input_type': t.input,
      'unit': t.unit,
      'default_target': t.target,
      'agg_type': t.agg,
    });
  }
  await batch.commit(noResult: true);
}
