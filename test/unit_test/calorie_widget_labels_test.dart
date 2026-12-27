import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_labels.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_snapshot.dart';
import 'package:opennutritracker/generated/l10n.dart';

void main() {
  final snapshot = CalorieWidgetSnapshot.fromHome(
    consumedKcal: 180.4,
    goalKcal: 2000.6,
    offsetMinutes: 0,
    now: DateTime(2026, 9, 23, 13, 0),
  );

  tearDown(AppLocale.reset);

  test('carries the snapshot figures into the goal and VoiceOver lines', () {
    final labels = CalorieWidgetLabels.of(
      lookupS(const Locale('en')),
      snapshot,
    );

    expect(labels.languageJson(), {
      'title': 'Calories',
      'unit': 'kcal',
      'openApp': 'Open the app',
      'description': "Today's calories, macros and water.",
      // The macro-row names and the gram unit, for an Android widget that
      // composes its rows without any Swift-side or Kotlin-side strings.
      'protein': 'protein',
      'carbs': 'carbs',
      'fat': 'fat',
      'gram': 'g',
      // The water line's name. The figures that go beside it travel in the
      // snapshot, so a snapshot without a water goal carries no water line.
      'water': 'Water',
    });
    expect(labels.figureJson(), {
      'goal': 'of 2001',
      'accessibility': '180 of 2001 kilocalories',
    });
    expect(labels.waterFigures, isEmpty);
  });

  test('a snapshot with a water goal adds the water figures and line', () {
    final withWater = CalorieWidgetSnapshot.fromHome(
      consumedKcal: 180.4,
      goalKcal: 2000.6,
      offsetMinutes: 0,
      waterMl: 750,
      waterGoalMl: 2000,
      now: DateTime(2026, 9, 23, 13, 0),
    );

    final labels = CalorieWidgetLabels.of(
      lookupS(const Locale('en')),
      withWater,
    );

    expect(labels.figureJson(), {
      'goal': 'of 2001',
      'accessibility':
          '180 of 2001 kilocalories, water 750 of 2000 millilitres',
      'water': '750 / 2000 ml',
    });
  });

  test('the water line is translated like the rest of the widget', () {
    final withWater = CalorieWidgetSnapshot.fromHome(
      consumedKcal: 180,
      goalKcal: 2000,
      offsetMinutes: 0,
      waterMl: 750,
      waterGoalMl: 2000,
      now: DateTime(2026, 9, 23, 13, 0),
    );

    final labels = CalorieWidgetLabels.of(
      lookupS(const Locale('ru')),
      withWater,
    );

    expect(labels.water, lookupS(const Locale('ru')).trendsWaterLabel);
    expect(labels.figureJson()['water'], '750 / 2000 мл');
    expect(
      labels.figureJson()['accessibility'],
      '180 из 2000 килокалорий, вода 750 из 2000 миллилитров',
    );
  });

  test('reuses the app\'s existing Calories string, so it is translated', () {
    final labels = CalorieWidgetLabels.of(
      lookupS(const Locale('de')),
      snapshot,
    );

    expect(labels.title, lookupS(const Locale('de')).trendsCaloriesLabel);
    expect(labels.title, isNot('Calories'));
  });

  test('follows the language chosen in the app', () {
    AppLocale.select('de');

    final labels = CalorieWidgetLabels.forAppLocale(snapshot);

    expect(labels.title, lookupS(const Locale('de')).trendsCaloriesLabel);
  });

  test('falls back to English for a language the app does not ship', () {
    AppLocale.select('xx_YY');

    final labels = CalorieWidgetLabels.forAppLocale(snapshot);

    expect(labels.title, 'Calories');
  });
}
