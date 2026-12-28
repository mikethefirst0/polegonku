import 'package:flutter/material.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_water_intake_usecase.dart';
import 'package:opennutritracker/features/home/presentation/widgets/log_water_dialog.dart';
import 'package:opennutritracker/features/lazy/backup_status.dart';
import 'package:opennutritracker/features/lazy/evidence_page.dart';
import 'package:opennutritracker/features/lazy/fasting_card.dart';
import 'package:opennutritracker/features/lazy/first_steps.dart';
import 'package:opennutritracker/features/lazy/if_then_plans.dart';
import 'package:opennutritracker/features/lazy/measurements.dart';
import 'package:opennutritracker/features/lazy/portion_guide.dart';
import 'package:opennutritracker/features/lazy/goal_forecast.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/lazy/week_summary.dart';
import 'package:opennutritracker/features/lazy/food_myths.dart';
import 'package:opennutritracker/features/lazy/habit_reminder.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/features/lazy/insights.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:opennutritracker/features/lazy/photo_diary_page.dart';
import 'package:opennutritracker/features/lazy/photo_store.dart';
import 'package:opennutritracker/features/lazy/quick_flows.dart';
import 'package:opennutritracker/features/lazy/product_sets.dart';
import 'package:opennutritracker/features/lazy/support_page.dart';
import 'package:opennutritracker/features/lazy/trend_chart.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/features/lazy/water_card.dart';
import 'package:opennutritracker/features/lazy/water_reminder.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';
import 'package:opennutritracker/core/presentation/widgets/app_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/core/utils/reload_diary_and_trends.dart';
import 'package:opennutritracker/features/fasting/domain/usecase/get_active_fasting_session_usecase.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/adaptive_goal_screen.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/scheduled_backup_screen.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule_store.dart';

/// Вкладка «Легко»: загружает данные и передаёт их в [LazyView].
class LazyPage extends StatefulWidget {
  const LazyPage({super.key});

  @override
  State<LazyPage> createState() => _LazyPageState();
}

class _LazyPageState extends State<LazyPage> {
  List<TrendPoint> _trend = [];
  List<CalorieSource> _sources = [];
  HabitState _habit = const HabitState();
  HabitReminder _habitReminder = const HabitReminder();
  bool _habitReminderBusy = false;
  WaterReminder _waterReminder = const WaterReminder();
  bool _waterReminderBusy = false;
  List<DateTime> _photoTimes = [];
  List<DateTime> _checkInTimes = [];
  List<DateTime> _weighTimes = [];
  double? _targetKg;
  double? _profileKg;
  BodyWeightUnit _unit = BodyWeightUnit.kg;

  /// Последнее прочитанное состояние копии по расписанию; null — неизвестно
  /// (хранилище недоступно), карточка копии тогда не показывается.
  BackupSchedule? _backupSchedule;

  /// Вода за сегодня и дневная цель; null — данных ещё нет или журнал воды
  /// прочитать не удалось. Тогда карточка воды либо не показывается (журнала
  /// нет в приложении), либо показывает ошибку с кнопкой повтора.
  int? _waterMl;
  int _waterGoalMl = 0;
  bool _usesImperialUnits = false;
  bool _waterFailed = false;

  /// Активное голодание: сколько прошло и какова цель; null — карточки нет
  /// (сессии нет, она уже закрыта, цель достигнута или таймер недоступен).
  ({Duration elapsed, Duration target})? _fasting;

  /// Идёт первая загрузка: показываем индикатор, а не нули и пустые карточки.
  bool _loading = true;

  /// Номер последней загрузки. Ответы устаревших загрузок отбрасываются, если
  /// изменение данных уже запустило новую, пока прежняя ещё читает диск.
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    LazyData.changed.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    LazyData.changed.removeListener(_load);
    super.dispose();
  }

  /// Читает всё нужное вкладке одним заходом: независимые источники стартуют
  /// одновременно, а не по очереди, и применяется только результат самой
  /// свежей загрузки.
  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final now = DateTime.now();
    final storedF = LazyStore.read();
    final checkInsF = CheckInStore.load();
    final photosF = _loadPhotoTimes();
    final profileF = _profile();
    final trendF = _weightTrend();
    final sourcesF = _calorieSources(now);
    final backupF = _readBackupSchedule();
    final waterF = _water();
    final fastingF = _activeFast(now);
    final stored = await storedF;
    final checkIns = await checkInsF;
    final photos = await photosF;
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _habit = HabitState.fromJson(stored['habit'], now);
      _habitReminder = HabitReminder.fromJson(stored['habitReminder']);
      _waterReminder = WaterReminder.fromJson(stored['waterReminder']);
      _photoTimes = photos;
      _checkInTimes = [for (final c in checkIns) c.at];
      _loading = false;
    });
    final profile = await profileF;
    if (!mounted || generation != _loadGeneration) return;
    if (profile != null) {
      setState(() {
        _targetKg = profile.targetKg;
        _profileKg = profile.profileKg;
        _unit = profile.unit;
      });
    }
    final trend = await trendF;
    final sources = await sourcesF;
    if (!mounted || generation != _loadGeneration) return;
    if (trend != null) {
      setState(() {
        _trend = trend.trend;
        _weighTimes = trend.weighTimes;
      });
    }
    if (sources != null) setState(() => _sources = sources);
    final backup = await backupF;
    if (!mounted || generation != _loadGeneration) return;
    if (backup != null) setState(() => _backupSchedule = backup);
    final water = await waterF;
    if (!mounted || generation != _loadGeneration) return;
    if (water != null) {
      setState(() {
        _waterMl = water.drunkMl;
        _waterGoalMl = water.goalMl;
        _usesImperialUnits = water.imperial;
        _waterFailed = false;
      });
    } else if (locator.isRegistered<GetWaterIntakeUsecase>()) {
      // Журнал воды в приложении есть, но прочитать его не удалось: показываем
      // карточку ошибки с повтором вместо молчаливого исчезновения.
      setState(() {
        _waterMl = null;
        _waterGoalMl = 0;
        _waterFailed = true;
      });
    }
    final fasting = await fastingF;
    if (!mounted || generation != _loadGeneration) return;
    setState(() => _fasting = fasting);
  }

  /// Активное голодание для карточки на вкладке. Без таймера голодания
  /// (например, в тестах) или без активной сессии карточка не показывается.
  Future<({Duration elapsed, Duration target})?> _activeFast(
    DateTime now,
  ) async {
    if (!locator.isRegistered<GetActiveFastingSessionUseCase>()) return null;
    try {
      final session = await locator<GetActiveFastingSessionUseCase>().call();
      if (session == null || !session.isActive) return null;
      final target = session.targetDuration;
      if (target <= Duration.zero) return null;
      var elapsed = session.elapsedAt(now);
      if (elapsed.isNegative) elapsed = Duration.zero;
      // Цель уже достигнута: сессию закроет сам таймер голодания, а карточка
      // «осталось 0m» только путала бы.
      if (elapsed >= target) return null;
      return (elapsed: elapsed, target: target);
    } catch (_) {
      // Таймер голодания необязателен: при ошибке вкладка работает без карточки.
      return null;
    }
  }

  Future<void> _openFasting() async {
    await Navigator.of(context).pushNamed(NavigationOptions.fastingRoute);
    // Вернулись с таймера: сессию могли начать или завершить.
    if (mounted) await _load();
  }

  /// Вода за текущие логические сутки и дневная цель. Без журнала воды
  /// (например, в тестах) вкладка работает как раньше — без карточки воды.
  Future<({int drunkMl, int goalMl, bool imperial})?> _water() async {
    if (!locator.isRegistered<GetWaterIntakeUsecase>()) return null;
    try {
      final config = await locator<GetConfigUsecase>().getConfig();
      final user = await locator<GetUserUsecase>().getUserData();
      final entries = await locator<GetWaterIntakeUsecase>().getTodayEntries(
        dayStartOffsetTotalMinutes: config.dayStartOffsetTotalMinutes,
      );
      final drunkMl = entries.fold<int>(0, (sum, e) => sum + e.amountMl);
      final goalMl = config.effectiveDailyWaterGoalMl(
        user.gender,
        caloriesProfile: user.caloriesProfile,
      );
      return (
        drunkMl: drunkMl,
        goalMl: goalMl,
        // Вода — это пищевой объём, поэтому единицы те же, что у чипа воды
        // на главном экране (HomeBloc тоже берёт usesImperialFoodUnits).
        imperial: config.usesImperialFoodUnits,
      );
    } catch (_) {
      // Журнал воды необязателен: при ошибке вкладка работает без карточки.
      return null;
    }
  }

  Future<void> _logWater() async {
    await showDialog<void>(
      context: context,
      builder: (_) => LogWaterDialog(usesImperialUnits: _usesImperialUnits),
    );
    // Диалог пишет воду через HomeBloc, а не через LazyStore, поэтому
    // обновляем вкладку сами после закрытия.
    if (mounted) await _load();
  }

  /// Состояние резервной копии по расписанию. Без хранилища копий (например,
  /// в тестах) вкладка работает как раньше — без карточки копии.
  Future<BackupSchedule?> _readBackupSchedule() async {
    try {
      return await locator<BackupScheduleStore>().read();
    } catch (_) {
      return null;
    }
  }

  /// Есть ли во вкладке пользовательские данные, которые стоит сохранить в
  /// резервную копию.
  bool get _hasData =>
      _weighTimes.isNotEmpty ||
      _photoTimes.isNotEmpty ||
      _checkInTimes.isNotEmpty ||
      _habit.habitId != null;

  Future<void> _openBackup() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ScheduledBackupScreen()),
    );
    if (mounted) _load();
  }

  /// Даты фото из фотодневника. Нет доступа к папке — вкладка работает без
  /// счётчика, как и раньше.
  Future<List<DateTime>> _loadPhotoTimes() async {
    try {
      return [for (final f in await PhotoDiary.list()) PhotoDiary.timeOf(f)!];
    } catch (_) {
      return [];
    }
  }

  Future<({double? targetKg, double? profileKg, BodyWeightUnit unit})?>
  _profile() async {
    try {
      final user = await locator<GetUserUsecase>().getUserData();
      final config = await locator<GetConfigUsecase>().getConfig();
      return (
        targetKg: user.targetWeightKg,
        profileKg: user.weightKG,
        unit: config.bodyWeightUnit,
      );
    } catch (_) {
      // Профиль ещё не заполнен — прогноз по цели просто не показываем.
      return null;
    }
  }

  Future<({List<TrendPoint> trend, List<DateTime> weighTimes})?>
  _weightTrend() async {
    try {
      final entries = await locator<GetWeightLogUsecase>().getAllEntries();
      return (
        trend: emaTrend([for (final e in entries) (e.date, e.weightKg)]),
        weighTimes: [for (final e in entries) e.date],
      );
    } catch (_) {
      // Аналитика необязательна: без записей веса вкладка работает без неё.
      return null;
    }
  }

  Future<List<CalorieSource>?> _calorieSources(DateTime now) async {
    try {
      final intakeUc = locator<GetIntakeUsecase>();
      // Все 28 запросов (7 дней × 4 приёма) стартуют сразу, а не семью
      // последовательными кругами.
      final lists = await Future.wait([
        for (var i = 0; i < 7; i++)
          ..._intakeQueriesForDay(intakeUc, now.subtract(Duration(days: i))),
      ]);
      final items = <(String, DateTime, double)>[
        for (final list in lists)
          for (final it in list)
            (it.meal.name ?? '', it.dateTime, it.totalKcal),
      ];
      return topCalorieSources(items);
    } catch (_) {
      // Аналитика необязательна: при ошибке данных вкладка работает без неё.
      return null;
    }
  }

  List<Future<List<IntakeEntity>>> _intakeQueriesForDay(
    GetIntakeUsecase intakeUc,
    DateTime day,
  ) => [
    intakeUc.getBreakfastIntakeByDay(day),
    intakeUc.getLunchIntakeByDay(day),
    intakeUc.getDinnerIntakeByDay(day),
    intakeUc.getSnackIntakeByDay(day),
  ];

  Future<void> _quickPhoto() => quickPhotoFlow(context);

  Future<void> _openAdaptiveGoal() async {
    final navigator = Navigator.of(context);
    final config = await locator<GetConfigUsecase>().getConfig();
    if (!mounted) return;
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => AdaptiveGoalScreen(
          bodyWeightUnit: config.bodyWeightUnit,
          onApplied: _onAdaptiveGoalApplied,
        ),
      ),
    );
  }

  Future<void> _onAdaptiveGoalApplied() async {
    final settings = locator<SettingsBloc>();
    settings.add(LoadSettingsEvent());
    await settings.updateTrackedDay(await settings.getCurrentLogicalDay());
    locator<HomeBloc>().add(const LoadItemsEvent());
    reloadDiaryAndTrends();
    LazyData.notifyChanged();
  }

  Future<void> _logWeight() => logWeightFlow(
    context,
    initialKg: _trend.isNotEmpty ? _trend.last.weightKg : _profileKg,
    unit: _unit,
  );

  void _setHabit(HabitState next) {
    setState(() => _habit = next);
    LazyStore.update((d) => d['habit'] = next.toJson(DateTime.now()));
  }

  Future<void> _applyHabitReminder({bool? on, TimeOfDay? time}) async {
    if (!mounted) return;
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final enable = on ?? _habitReminder.enabled;
    final h = time?.hour ?? _habitReminder.hour;
    final m = time?.minute ?? _habitReminder.minute;
    setState(() => _habitReminderBusy = true);
    var applied = enable;
    var failed = false;
    try {
      final service = locator<NotificationService>();
      if (enable) {
        if (await service.requestPermission()) {
          await service.scheduleHabitReminder(
            hour: h,
            minute: m,
            title: s.lazyHabitReminderNotificationTitle,
            body: s.lazyHabitReminderNotificationBody,
            channelName: s.lazyHabitReminderChannelName,
            channelDescription: s.lazyHabitReminderChannelDescription,
          );
        } else {
          applied = false;
          messenger.showSnackBar(
            SnackBar(content: Text(s.lazyMeasurementsNotificationsDenied)),
          );
        }
      } else {
        await service.cancelHabitReminder();
      }
    } catch (_) {
      // Keep the stored state untouched: the previously scheduled reminder
      // (if any) is still what the phone has, so the switch must not claim
      // otherwise. The snackbar offers to repeat the same action.
      failed = true;
      messenger.showSnackBar(
        SnackBar(
          content: Text(s.lazyMeasurementsReminderFailed),
          action: SnackBarAction(
            label: s.lazyMovementRetry,
            onPressed: () => _applyHabitReminder(
              on: enable,
              time: TimeOfDay(hour: h, minute: m),
            ),
          ),
        ),
      );
    }
    if (failed) {
      if (!mounted) return;
      setState(() => _habitReminderBusy = false);
      return;
    }
    final next = HabitReminder(enabled: applied, hour: h, minute: m);
    await LazyStore.update((d) => d['habitReminder'] = next.toJson());
    if (!mounted) return;
    setState(() {
      _habitReminder = next;
      _habitReminderBusy = false;
    });
  }

  Future<void> _pickHabitReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _habitReminder.hour,
        minute: _habitReminder.minute,
      ),
    );
    if (picked != null) await _applyHabitReminder(time: picked);
  }

  Future<void> _applyWaterReminder({bool? on, TimeOfDay? time}) async {
    if (!mounted) return;
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final enable = on ?? _waterReminder.enabled;
    final h = time?.hour ?? _waterReminder.hour;
    final m = time?.minute ?? _waterReminder.minute;
    setState(() => _waterReminderBusy = true);
    var applied = enable;
    var failed = false;
    try {
      final service = locator<NotificationService>();
      if (enable) {
        if (await service.requestPermission()) {
          await service.scheduleWaterReminder(
            hour: h,
            minute: m,
            title: s.lazyWaterReminderNotificationTitle,
            body: s.lazyWaterReminderNotificationBody,
            channelName: s.lazyWaterReminderChannelName,
            channelDescription: s.lazyWaterReminderChannelDescription,
          );
        } else {
          applied = false;
          messenger.showSnackBar(
            SnackBar(content: Text(s.lazyMeasurementsNotificationsDenied)),
          );
        }
      } else {
        await service.cancelWaterReminder();
      }
    } catch (_) {
      // Keep the stored state untouched: the previously scheduled reminder
      // (if any) is still what the phone has, so the switch must not claim
      // otherwise. The snackbar offers to repeat the same action.
      failed = true;
      messenger.showSnackBar(
        SnackBar(
          content: Text(s.lazyMeasurementsReminderFailed),
          action: SnackBarAction(
            label: s.lazyMovementRetry,
            onPressed: () => _applyWaterReminder(
              on: enable,
              time: TimeOfDay(hour: h, minute: m),
            ),
          ),
        ),
      );
    }
    if (failed) {
      if (!mounted) return;
      setState(() => _waterReminderBusy = false);
      return;
    }
    final next = WaterReminder(enabled: applied, hour: h, minute: m);
    await LazyStore.update((d) => d['waterReminder'] = next.toJson());
    if (!mounted) return;
    setState(() {
      _waterReminder = next;
      _waterReminderBusy = false;
    });
  }

  Future<void> _pickWaterReminderTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _waterReminder.hour,
        minute: _waterReminder.minute,
      ),
    );
    if (picked != null) await _applyWaterReminder(time: picked);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Center(
        child: Semantics(
          identifier: 'lazy-loading',
          label: S.of(context).lazyTabLoading,
          child: const CircularProgressIndicator(),
        ),
      );
    }
    final now = DateTime.now();
    return RefreshIndicator(
      onRefresh: _load,
      child: LazyView(
        now: now,
        trend: _trend,
        sources: _sources,
        habit: _habit,
        photosToday: countOnDay(_photoTimes, now),
        hasPhotos: _photoTimes.isNotEmpty,
        targetKg: _targetKg,
        weighedToday: countOnDay(_weighTimes, now) > 0,
        onLogWeight: _logWeight,
        week: WeekSummary.of(
          now: now,
          weighIns: _weighTimes,
          photos: _photoTimes,
          checkIns: _checkInTimes,
          habitDays: _habit.doneDays.length,
        ),
        onQuickPhoto: _quickPhoto,
        onOpenAdaptiveGoal: _openAdaptiveGoal,
        backup: BackupCardModel.fromSchedule(
          _backupSchedule,
          hasData: _hasData,
        ),
        onOpenBackup: _openBackup,
        waterMl: _waterMl,
        waterGoalMl: _waterMl == null ? null : _waterGoalMl,
        usesImperialUnits: _usesImperialUnits,
        onLogWater: _waterMl == null ? null : _logWater,
        waterFailed: _waterFailed,
        onRetryWater: _load,
        waterReminder: _waterReminder,
        waterReminderBusy: _waterReminderBusy,
        onToggleWaterReminder: (enabled) => _applyWaterReminder(on: enabled),
        onPickWaterReminderTime: _pickWaterReminderTime,
        fastingElapsed: _fasting?.elapsed,
        fastingTarget: _fasting?.target,
        onOpenFasting: _fasting == null ? null : _openFasting,
        onToggleHabitToday: () => _setHabit(_habit.toggle(now)),
        onPickHabit: (id) => _setHabit(_habit.pick(id)),
        habitReminder: _habitReminder,
        habitReminderBusy: _habitReminderBusy,
        onToggleHabitReminder: (enabled) => _applyHabitReminder(on: enabled),
        onPickHabitReminderTime: _pickHabitReminderTime,
      ),
    );
  }
}

/// Число в формате текущей локали: запятая или точка, свои разделители.
String _num(String locale, double value, int digits) =>
    NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: digits,
    ).format(value);

class _Tool {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget Function() page;
  const _Tool(this.icon, this.title, this.subtitle, this.page);
}

List<_Tool> _tools(S s) => <_Tool>[
  _Tool(
    Icons.photo_camera_outlined,
    s.lazyToolPhotoDiaryTitle,
    s.lazyToolPhotoDiarySubtitle,
    () => const PhotoDiaryPage(),
  ),
  _Tool(
    Icons.psychology_alt_outlined,
    s.lazyToolHungerTitle,
    s.lazyToolHungerSubtitle,
    () => const HungerCheckInPage(),
  ),
  _Tool(
    Icons.straighten,
    s.lazyToolMeasurementsTitle,
    s.lazyToolMeasurementsSubtitle,
    () => const MeasurementsPage(),
  ),
  _Tool(
    Icons.directions_walk,
    s.lazyToolMovementTitle,
    s.lazyToolMovementSubtitle,
    () => const MicroActivitiesPage(),
  ),
  _Tool(
    Icons.pie_chart_outline,
    s.lazyToolPortionTitle,
    s.lazyToolPortionSubtitle,
    () => const PortionGuidePage(),
  ),
  _Tool(
    Icons.alt_route,
    s.lazyToolPlansTitle,
    s.lazyToolPlansSubtitle,
    () => const IfThenPlansPage(),
  ),
];

/// Справочные разделы: открываются реже, поэтому списком, а не плитками.
List<_Tool> _references(S s) => <_Tool>[
  _Tool(
    Icons.shopping_basket_outlined,
    s.lazyReferenceProductsTitle,
    s.lazyReferenceProductsSubtitle,
    () => const ProductSetsPage(),
  ),
  _Tool(
    Icons.science_outlined,
    s.lazyReferenceEvidenceTitle,
    s.lazyReferenceEvidenceSubtitle,
    () => const EvidencePage(),
  ),
  _Tool(
    Icons.volunteer_activism_outlined,
    s.lazyReferenceSupportTitle,
    s.lazyReferenceSupportSubtitle,
    () => const SupportPage(),
  ),
];

/// Содержимое вкладки «Легко» без загрузки данных — удобно тестировать.
class LazyView extends StatelessWidget {
  final DateTime now;
  final List<TrendPoint> trend;
  final List<CalorieSource> sources;
  final HabitState habit;
  final int photosToday;

  /// Есть ли в фотодневнике хотя бы одно фото (для «Первых шагов»).
  final bool hasPhotos;
  final WeekSummary week;

  /// Целевой вес из профиля; null — прогноз не показывается.
  final double? targetKg;
  final bool weighedToday;

  /// null — кнопка записи веса скрыта.
  final VoidCallback? onLogWeight;
  final VoidCallback onQuickPhoto;
  final VoidCallback onOpenAdaptiveGoal;
  final VoidCallback onToggleHabitToday;
  final ValueChanged<String> onPickHabit;
  final HabitReminder habitReminder;
  final bool habitReminderBusy;
  final ValueChanged<bool>? onToggleHabitReminder;
  final VoidCallback? onPickHabitReminderTime;

  /// Состояние резервной копии; null — карточку не показываем.
  final BackupCardModel? backup;
  final VoidCallback? onOpenBackup;

  /// Вода за сегодня и дневная цель; null — карточку воды не показываем.
  final int? waterMl;
  final int? waterGoalMl;
  final bool usesImperialUnits;
  final VoidCallback? onLogWater;

  /// Журнал воды не прочитался — показать карточку ошибки с повтором.
  final bool waterFailed;
  final VoidCallback? onRetryWater;

  /// Напоминание пить воду: показывается в карточке воды, если передан
  /// [onToggleWaterReminder].
  final WaterReminder waterReminder;
  final bool waterReminderBusy;
  final ValueChanged<bool>? onToggleWaterReminder;
  final VoidCallback? onPickWaterReminderTime;

  /// Активное голодание: прошло и цель; null — карточку не показываем.
  final Duration? fastingElapsed;
  final Duration? fastingTarget;
  final VoidCallback? onOpenFasting;

  const LazyView({
    super.key,
    required this.now,
    required this.trend,
    required this.sources,
    required this.habit,
    required this.photosToday,
    this.hasPhotos = false,
    required this.week,
    this.targetKg,
    this.weighedToday = false,
    this.onLogWeight,
    required this.onQuickPhoto,
    required this.onOpenAdaptiveGoal,
    required this.onToggleHabitToday,
    required this.onPickHabit,
    this.habitReminder = const HabitReminder(),
    this.habitReminderBusy = false,
    this.onToggleHabitReminder,
    this.onPickHabitReminderTime,
    this.backup,
    this.onOpenBackup,
    this.waterMl,
    this.waterGoalMl,
    this.usesImperialUnits = false,
    this.onLogWater,
    this.waterFailed = false,
    this.onRetryWater,
    this.waterReminder = const WaterReminder(),
    this.waterReminderBusy = false,
    this.onToggleWaterReminder,
    this.onPickWaterReminderTime,
    this.fastingElapsed,
    this.fastingTarget,
    this.onOpenFasting,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = S.of(context);
    final myths = foodMyths(s);
    final dayIndex = now.difference(DateTime(2026)).inDays;
    final myth = myths[dayIndex % myths.length];
    final steps = FirstSteps(
      weighed: trend.isNotEmpty,
      photographed: hasPhotos || photosToday > 0,
      habitPicked: habit.habitId != null,
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            if (!steps.complete) ...[
              FirstStepsCard(
                steps: steps,
                onWeigh: onLogWeight,
                onPhoto: onQuickPhoto,
                onPickHabit: () => showHabitPicker(
                  context,
                  current: habit.habitId,
                  onPick: onPickHabit,
                ),
              ),
              const SizedBox(height: 12),
            ],
            _QuickPhotoCard(count: photosToday, onTap: onQuickPhoto),
            const SizedBox(height: 12),
            HabitCard(
              state: habit,
              now: now,
              onToggleToday: onToggleHabitToday,
              onPick: onPickHabit,
              reminder: habitReminder,
              reminderBusy: habitReminderBusy,
              onToggleReminder: onToggleHabitReminder,
              onPickReminderTime: onPickHabitReminderTime,
            ),
            if (waterMl != null &&
                waterGoalMl != null &&
                onLogWater != null) ...[
              const SizedBox(height: 12),
              WaterCard(
                drunkMl: waterMl!,
                goalMl: waterGoalMl!,
                usesImperialUnits: usesImperialUnits,
                onAdd: onLogWater!,
                reminder: waterReminder,
                reminderBusy: waterReminderBusy,
                onToggleReminder: onToggleWaterReminder,
                onPickReminderTime: onPickWaterReminderTime,
              ),
            ] else if (waterFailed && onRetryWater != null) ...[
              const SizedBox(height: 12),
              WaterErrorCard(onRetry: onRetryWater!),
            ],
            if (fastingElapsed != null &&
                fastingTarget != null &&
                onOpenFasting != null) ...[
              const SizedBox(height: 12),
              FastingCard(
                elapsed: fastingElapsed!,
                target: fastingTarget!,
                onOpen: onOpenFasting!,
              ),
            ],
            const SizedBox(height: 12),
            WeekSummaryCard(week: week),
            const SizedBox(height: 12),
            _WeightTrendCard(
              trend: trend,
              now: now,
              targetKg: targetKg,
              weighedToday: weighedToday,
              onLogWeight: onLogWeight,
            ),
            const SizedBox(height: 12),
            _AdaptiveGoalCard(onOpen: onOpenAdaptiveGoal),
            if (sources.isNotEmpty) ...[
              const SizedBox(height: 12),
              _SwapsCard(sources: sources),
            ],
            if (backup != null && onOpenBackup != null) ...[
              const SizedBox(height: 12),
              BackupStatusCard(model: backup!, onOpen: onOpenBackup!),
            ],
            const SizedBox(height: 20),
            Text(s.lazyToolsSectionTitle, style: t.titleMedium),
            const SizedBox(height: 8),
            _ToolGrid(tools: _tools(s)),
            const SizedBox(height: 12),
            Text(s.lazyReferenceSectionTitle, style: t.titleMedium),
            const SizedBox(height: 8),
            _ReferenceList(items: _references(s)),
            const SizedBox(height: 20),
            Text(s.lazyFoodMythsTitle, style: t.titleMedium),
            const SizedBox(height: 8),
            _MythCard(myth: myth, highlighted: true),
            ExpansionTile(
              title: Text(s.lazyMythAllCardsTitle),
              children: [for (final m in myths) _MythCard(myth: m)],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReferenceList extends StatelessWidget {
  final List<_Tool> items;
  const _ReferenceList({required this.items});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: scheme.outlineVariant,
              ),
            ListTile(
              leading: Icon(items[i].icon, color: scheme.primary),
              title: Text(items[i].title),
              subtitle: Text(items[i].subtitle),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => items[i].page())),
            ),
          ],
        ],
      ),
    );
  }
}

class _ToolGrid extends StatelessWidget {
  final List<_Tool> tools;
  const _ToolGrid({required this.tools});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = constraints.maxWidth >= 560
            ? 3
            : (constraints.maxWidth < 300 || scale > 1.6 ? 1 : 2);
        final rows = <Widget>[];
        for (var i = 0; i < tools.length; i += columns) {
          final chunk = tools.skip(i).take(columns).toList();
          rows.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < chunk.length; c++) ...[
                      if (c > 0) const SizedBox(width: 8),
                      Expanded(child: _ToolTile(tool: chunk[c])),
                    ],
                  ],
                ),
              ),
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}

class _ToolTile extends StatelessWidget {
  final _Tool tool;
  const _ToolTile({required this.tool});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => tool.page())),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: Icon(tool.icon, size: 20),
              ),
              const SizedBox(height: 10),
              Text(tool.title, style: t.titleSmall),
              const SizedBox(height: 2),
              Text(
                tool.subtitle,
                style: t.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeightTrendCard extends StatelessWidget {
  final List<TrendPoint> trend;
  final DateTime now;
  final double? targetKg;
  final bool weighedToday;
  final VoidCallback? onLogWeight;
  const _WeightTrendCard({
    required this.trend,
    required this.now,
    this.targetKg,
    this.weighedToday = false,
    this.onLogWeight,
  });

  Widget? _logButton(S s) {
    if (onLogWeight == null) return null;
    return SizedBox(
      width: double.infinity,
      // «Снять еду» остаётся единственной залитой кнопкой на экране.
      child: weighedToday
          ? TextButton.icon(
              onPressed: onLogWeight,
              icon: const Icon(Icons.edit_outlined),
              label: Text(s.lazyTrendEditToday),
            )
          : OutlinedButton.icon(
              onPressed: onLogWeight,
              icon: const Icon(Icons.monitor_weight_outlined),
              label: Text(s.lazyTrendLogWeight),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = S.of(context);
    final button = _logButton(s);
    if (trend.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.lazyTrendTitle, style: t.titleMedium),
              const SizedBox(height: 8),
              Text(s.lazyTrendEmptyHint),
              if (button != null) ...[const SizedBox(height: 12), button],
            ],
          ),
        ),
      );
    }
    final locale = s.localeName;
    final last = trend.last;
    final weekly = weeklyTrendChange(trend);
    final String verdict;
    if (weekly == null) {
      verdict = s.lazyTrendNeedMore;
    } else if (weekly < -0.05) {
      verdict = s.lazyTrendDown(_num(locale, weekly.abs(), 2));
    } else if (weekly > 0.05) {
      verdict = s.lazyTrendUp(_num(locale, weekly, 2));
    } else {
      verdict = s.lazyTrendFlat;
    }
    final forecast = goalForecast(trend, targetKg);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.lazyTrendTitle, style: t.titleMedium),
            const SizedBox(height: 8),
            Text(
              s.lazyTrendKg(_num(locale, last.trendKg, 1)),
              style: t.headlineMedium,
            ),
            Text(s.lazyTrendLastWeigh(_num(locale, last.weightKg, 1))),
            if (trend.length >= 3) ...[
              const SizedBox(height: 12),
              TrendChart(points: trend),
            ],
            const SizedBox(height: 8),
            Text(verdict),
            if (forecast != null) ...[
              const SizedBox(height: 8),
              _GoalLine(forecast: forecast, targetKg: targetKg!, now: now),
            ],
            const SizedBox(height: 4),
            Text(s.lazyTrendScaleNoise, style: t.bodySmall),
            if (button != null) ...[const SizedBox(height: 12), button],
          ],
        ),
      ),
    );
  }
}

/// Строка «до цели осталось…» с прогнозом срока.
class _GoalLine extends StatelessWidget {
  final GoalForecast forecast;
  final double targetKg;
  final DateTime now;
  const _GoalLine({
    required this.forecast,
    required this.targetKg,
    required this.now,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = S.of(context);
    final locale = s.localeName;
    final goal = _num(locale, targetKg, 1);
    final String text;
    if (forecast.reached) {
      text = s.lazyGoalReached(goal);
    } else {
      final left = s.lazyGoalRemaining(
        goal,
        _num(locale, forecast.remainingKg, 1),
      );
      final weeks = forecast.weeks;
      if (weeks == null) {
        text = '$left ${s.lazyGoalNoForecast}';
      } else {
        final span = s.lazyGoalSpan(weeks);
        text =
            '$left ${s.lazyGoalAtPace(span, etaLabel(s, forecast.eta!, now))}';
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              forecast.reached ? Icons.flag : Icons.flag_outlined,
              size: 20,
              color: scheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
          ],
        ),
        if (forecast.tooFast) ...[
          const SizedBox(height: 6),
          Text(s.lazyGoalTooFast, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }
}

class _MythCard extends StatelessWidget {
  final FoodMyth myth;
  final bool highlighted;
  const _MythCard({required this.myth, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = S.of(context);
    return Card(
      margin: EdgeInsets.only(bottom: highlighted ? 0 : 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (highlighted) ...[
              Text(
                s.lazyMythOfTheDayTitle,
                style: Theme.of(
                  context,
                ).textTheme.labelLarge?.copyWith(color: scheme.primary),
              ),
              const SizedBox(height: 8),
            ],
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                s.lazyMythEvidenceLevel(myth.level),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.lazyMythLabel(myth.myth),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(myth.evidence),
          ],
        ),
      ),
    );
  }
}

class _AdaptiveGoalCard extends StatelessWidget {
  final VoidCallback onOpen;
  const _AdaptiveGoalCard({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final l10n = S.of(context);
    return Semantics(
      identifier: 'lazy-adaptive-goal',
      child: AppCard(
        onTap: onOpen,
        padding: const EdgeInsets.all(Dimens.spacing16),
        child: Row(
          children: [
            Icon(
              Icons.auto_graph_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: Dimens.spacing12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.adaptiveGoalTitle, style: t.titleMedium),
                  const SizedBox(height: Dimens.spacing4),
                  Text(l10n.adaptiveGoalCardSubtitle, style: t.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: Dimens.spacing8),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

class _SwapsCard extends StatelessWidget {
  final List<CalorieSource> sources;
  const _SwapsCard({required this.sources});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = S.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.lazySwapsTitle, style: t.titleMedium),
            Text(s.lazySwapsSubtitle),
            for (final src in sources)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.swap_horiz),
                title: Text(s.lazySwapsItem(src.name, src.weeklyKcal.round())),
                subtitle: Text(swapTip(s, src.name, src.weeklyKcal)),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuickPhotoCard extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const _QuickPhotoCard({required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final s = S.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.photo_camera),
              label: Text(s.lazyQuickPhotoButton),
            ),
            const SizedBox(height: 8),
            Text(
              count == 0
                  ? s.lazyQuickPhotoEmptyHint
                  : s.lazyQuickPhotoCount(count),
              textAlign: TextAlign.center,
              style: t.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
