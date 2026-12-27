import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/user_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/core/domain/entity/adaptive_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/adaptive_goal_usecase.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';

import '../fixture/physical_activity_entity_fixtures.dart';
import '../fixture/user_entity_fixtures.dart';
import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

class _FakeUserRepository extends Fake implements UserRepository {
  final UserEntity user;
  _FakeUserRepository(this.user);

  @override
  Future<UserEntity> getUserData() async => user;
}

class _FakeTrackedDayRepository extends Fake implements TrackedDayRepository {
  List<TrackedDayEntity> days = [];

  @override
  Future<List<TrackedDayEntity>> getTrackedDayByRange(
    DateTime start,
    DateTime end,
  ) async => [
    for (final d in days)
      if (!d.day.isBefore(start) && !d.day.isAfter(end)) d,
  ];
}

class _FakeWeightLogRepository extends Fake implements WeightLogRepository {
  List<WeightLogEntity> entries = [];

  @override
  Future<List<WeightLogEntity>> getAllEntries() async => entries;
}

class _FakeUserActivityRepository extends Fake
    implements UserActivityRepository {
  List<UserActivityDBO> activities = [];

  @override
  Future<List<UserActivityDBO>> getAllUserActivityDBO() async => activities;
}

void main() {
  // 02:00 with a 06:00 boundary: the logical day is still the 9th.
  final now = DateTime(2026, 11, 10, 2);
  final logicalToday = DateTime(2026, 11, 9);
  final user = UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight;
  final tdee = CalorieGoalCalc.getTdee(user);

  late Box<ConfigDBO> appBox;
  late Box<ConfigDBO> profileBox;
  late Box<ConfigDBO> otherProfileBox;
  late ConfigDataSource configs;
  late _FakeTrackedDayRepository trackedDays;
  late _FakeWeightLogRepository weights;
  late _FakeUserActivityRepository activities;
  late AdaptiveGoalUsecase usecase;

  DateTime daysAgo(int days) =>
      DateTime(logicalToday.year, logicalToday.month, logicalToday.day - days);

  ConfigDataSource sourceFor(Box<ConfigDBO> box) => ConfigDataSource(
    FakeHiveDBProvider(configBox: box, appConfigBox: appBox),
  );

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerHiveAdaptersOnce();
  });

  setUp(() async {
    DayBoundaryCalc.clock = () => now;
    addTearDown(() => DayBoundaryCalc.clock = DateTime.now);

    Hive.init('.');
    appBox = await Hive.openBox<ConfigDBO>('adaptive_goal_app_test');
    profileBox = await Hive.openBox<ConfigDBO>('adaptive_goal_a_test');
    otherProfileBox = await Hive.openBox<ConfigDBO>('adaptive_goal_b_test');
    await appBox.clear();
    await profileBox.clear();
    await otherProfileBox.clear();
    configs = sourceFor(profileBox);
    await configs.initializeConfig();
    await configs.setConfigDayStartOffset(6, 0);

    trackedDays = _FakeTrackedDayRepository()
      ..days = [
        for (var i = 1; i <= 28; i++)
          TrackedDayEntity(
            day: daysAgo(i),
            calorieGoal: tdee,
            caloriesTracked: tdee - 150,
          ),
      ];
    weights = _FakeWeightLogRepository()
      ..entries = [
        for (var i = 0; i <= 28; i++)
          WeightLogEntity(date: daysAgo(i), weightKg: user.weightKG),
      ];
    activities = _FakeUserActivityRepository();
    usecase = AdaptiveGoalUsecase(
      _FakeUserRepository(user),
      ConfigRepository(configs),
      trackedDays,
      weights,
      activities,
    );
  });

  tearDown(() async {
    await Hive.close();
    await Hive.deleteFromDisk();
  });

  test('accepting stores the adjustment and pauses the next review', () async {
    final proposal = await usecase.review() as AdaptiveGoalProposal;
    expect(proposal.changeKcal, -150);

    expect(await usecase.apply(proposal), isTrue);

    final config = await configs.getConfig();
    expect(config.userKcalAdjustment, -150);
    expect(config.adaptiveGoalAppliedDay, logicalToday);
    final next = await usecase.review() as AdaptiveGoalCoolingDown;
    expect(next.nextReviewDay, DateTime(2026, 11, 16));
  });

  test('reviewing alone changes nothing', () async {
    await usecase.review();

    final config = await configs.getConfig();
    expect(config.userKcalAdjustment, isNull);
    expect(config.adaptiveGoalAppliedDay, isNull);
  });

  test('a proposal the records no longer support is not applied', () async {
    final proposal = await usecase.review() as AdaptiveGoalProposal;
    weights.entries = [
      for (final e in weights.entries.skip(1)) e,
      WeightLogEntity(date: logicalToday, weightKg: user.weightKG - 1),
    ];

    expect(await usecase.apply(proposal), isFalse);
    expect((await configs.getConfig()).userKcalAdjustment, isNull);
  });

  test('a second tap on the same proposal does nothing', () async {
    final proposal = await usecase.review() as AdaptiveGoalProposal;

    final results = await Future.wait([
      usecase.apply(proposal),
      usecase.apply(proposal),
    ]);

    expect(results, [true, false]);
    expect((await configs.getConfig()).userKcalAdjustment, -150);
  });

  test('activities are filed by the diary day boundary', () async {
    // 01:00 on the 10th is still the 9th, which is today and not over yet.
    // 01:00 on the 9th belongs to the 8th, a full day of the window.
    activities.activities = [
      for (final (id, date) in [
        ('today', DateTime(2026, 11, 10, 1)),
        ('yesterday', DateTime(2026, 11, 9, 1)),
      ])
        UserActivityDBO.fromUserActivityEntity(
          UserActivityEntity(
            id,
            30,
            280,
            date,
            PhysicalActivityFixtures.moderateBicycling,
          ),
        ),
    ];

    final proposal = await usecase.review() as AdaptiveGoalProposal;

    expect(proposal.estimate.averageActivityKcal, closeTo(10, 1e-9));
  });

  test('a weigh-in counts on the day it was filed under', () async {
    // After a time-zone change `date` can read as the neighbouring day.
    weights.entries = [
      for (var i = 0; i <= 28; i++)
        WeightLogEntity(
          date: daysAgo(i + 40),
          weightKg: user.weightKG,
          filedDay: daysAgo(i),
        ),
    ];

    expect(await usecase.review(), isA<AdaptiveGoalProposal>());
  });

  test('the pause belongs to the profile that accepted', () async {
    final proposal = await usecase.review() as AdaptiveGoalProposal;
    await usecase.apply(proposal);

    final other = sourceFor(otherProfileBox);
    expect((await other.getConfig()).adaptiveGoalAppliedDay, isNull);
    await other.initializeConfig();
    expect((await other.getConfig()).adaptiveGoalAppliedDay, isNull);
  });

  test('the pause survives reopening the box', () async {
    final proposal = await usecase.review() as AdaptiveGoalProposal;
    await usecase.apply(proposal);
    await profileBox.close();
    profileBox = await Hive.openBox<ConfigDBO>('adaptive_goal_a_test');

    final config = await sourceFor(profileBox).getConfig();

    expect(config.adaptiveGoalAppliedDay, logicalToday);
  });
}
