import 'database.dart';
import 'repositories/core_repos.dart';
import 'repositories/life_repos.dart';
import 'repositories/money_repos.dart';
import 'repositories/time_repo.dart';

export 'repositories/core_repos.dart';
export 'repositories/life_repos.dart';
export 'repositories/money_repos.dart';
export 'repositories/time_repo.dart';

/// All repositories over one database.
class Repos {
  Repos(this.app)
      : profile = ProfileRepo(app),
        areas = AreaRepo(app),
        activities = ActivityRepo(app),
        checkIns = CheckInRepo(app),
        priorities = PriorityRepo(app),
        reviews = ReviewRepo(app),
        goals = GoalRepo(app),
        journal = JournalRepo(app),
        contacts = ContactRepo(app),
        books = BookRepo(app),
        badges = BadgeRepo(app),
        money = MoneyRepo(app),
        investments = InvestmentRepo(app),
        time = TimeRepo(app);

  final AppDatabase app;
  final ProfileRepo profile;
  final AreaRepo areas;
  final ActivityRepo activities;
  final CheckInRepo checkIns;
  final PriorityRepo priorities;
  final ReviewRepo reviews;
  final GoalRepo goals;
  final JournalRepo journal;
  final ContactRepo contacts;
  final BookRepo books;
  final BadgeRepo badges;
  final MoneyRepo money;
  final InvestmentRepo investments;
  final TimeRepo time;
}
