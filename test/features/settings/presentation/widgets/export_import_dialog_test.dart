import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/body_weight_unit_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/export_import_dialog.dart';
import 'package:opennutritracker/features/trends/presentation/bloc/trends_bloc.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Sits in the state an export or import ends in, so the dialog runs its
/// reload and, when [omittedPhotos] is positive, shows the photo-limit warning.
class _SucceededExportImportBloc extends Fake implements ExportImportBloc {
  _SucceededExportImportBloc({int omittedPhotos = 0})
    : _state = ExportImportSuccess(omittedPhotos: omittedPhotos);

  final ExportImportSuccess _state;

  @override
  ExportImportState get state => _state;

  @override
  Stream<ExportImportState> get stream =>
      const Stream<ExportImportState>.empty();
}

final _events = <Object>[];

class _HomeBloc extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) => _events.add(event);
}

class _DiaryBloc extends Fake implements DiaryBloc {
  @override
  void add(DiaryEvent event) => _events.add(event);
}

class _CalendarDayBloc extends Fake implements CalendarDayBloc {
  @override
  void add(CalendarDayEvent event) => _events.add(event);
}

class _SettingsBloc extends Fake implements SettingsBloc {
  @override
  void add(SettingsEvent event) => _events.add(event);
}

class _ProfileBloc extends Fake implements ProfileBloc {
  @override
  void add(ProfileEvent event) => _events.add(event);
}

class _TrendsBloc extends Fake implements TrendsBloc {
  _TrendsBloc(this.state);

  @override
  final TrendsState state;

  @override
  void add(TrendsEvent event) => _events.add(event);
}

void main() {
  void register(TrendsState trendsState, {int omittedPhotos = 0}) {
    _events.clear();
    locator
      ..registerSingleton<ExportImportBloc>(
        _SucceededExportImportBloc(omittedPhotos: omittedPhotos),
      )
      ..registerSingleton<HomeBloc>(_HomeBloc())
      ..registerSingleton<DiaryBloc>(_DiaryBloc())
      ..registerSingleton<CalendarDayBloc>(_CalendarDayBloc())
      ..registerSingleton<SettingsBloc>(_SettingsBloc())
      ..registerSingleton<ProfileBloc>(_ProfileBloc())
      ..registerSingleton<TrendsBloc>(_TrendsBloc(trendsState));
  }

  Future<void> pumpDialog(WidgetTester tester) => tester.pumpWidget(
    const MaterialApp(
      localizationsDelegates: [
        S.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: [Locale('en')],
      home: Scaffold(body: ExportImportDialog()),
    ),
  );

  tearDown(locator.reset);

  testWidgets('a finished import reloads the blocs that show goal settings, '
      'keeping the Trends range (#1363)', (tester) async {
    register(
      const TrendsLoaded(
        rangeDays: 30,
        windowDays: 30,
        days: [],
        priorWeek: [],
        weight: [],
        bodyWeightUnit: BodyWeightUnit.kg,
        targetWeightKg: null,
        waterByDay: {},
        waterGoalMl: 2000,
      ),
    );

    await pumpDialog(tester);

    expect(_events, contains(isA<LoadSettingsEvent>()));
    expect(_events, contains(isA<LoadProfileEvent>()));
    expect(_events, contains(isA<LoadItemsEvent>()));
    expect(_events, contains(isA<LoadDiaryYearEvent>()));
    expect(_events, contains(const LoadTrendsEvent(rangeDays: 30)));
  });

  testWidgets('Trends is left to load itself when it never has', (
    tester,
  ) async {
    register(const TrendsInitial());

    await pumpDialog(tester);

    expect(_events.whereType<LoadTrendsEvent>(), isEmpty);
  });

  testWidgets('an export that left food-diary photos out warns how many', (
    tester,
  ) async {
    register(const TrendsInitial(), omittedPhotos: 3);

    await pumpDialog(tester);

    final warning = lookupS(const Locale('en')).exportImportPhotosOmitted(3);
    expect(find.text(warning), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.identifier == 'export-import-photos-omitted',
      ),
      findsOneWidget,
    );
  });

  testWidgets('an export with every photo included shows no warning', (
    tester,
  ) async {
    register(const TrendsInitial());

    await pumpDialog(tester);

    expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.identifier == 'export-import-photos-omitted',
      ),
      findsNothing,
    );
  });

  group('exportImportPhotosOmitted plural', () {
    test(
      'English uses the singular for one photo and the plural otherwise',
      () {
        final en = lookupS(const Locale('en'));

        expect(
          en.exportImportPhotosOmitted(1),
          startsWith('1 food-diary photo was left out'),
        );
        expect(
          en.exportImportPhotosOmitted(3),
          startsWith('3 food-diary photos were left out'),
        );
      },
    );

    test('Russian picks one, few and many for 1, 2, 5 and 21', () {
      final ru = lookupS(const Locale('ru'));

      expect(ru.exportImportPhotosOmitted(1), contains('не вошло'));
      expect(ru.exportImportPhotosOmitted(2), contains('не вошли'));
      expect(ru.exportImportPhotosOmitted(5), contains('не вошли'));
      expect(ru.exportImportPhotosOmitted(21), contains('не вошло'));
    });
  });
}
