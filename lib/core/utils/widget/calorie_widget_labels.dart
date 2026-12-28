import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter/widgets.dart' show basicLocaleListResolution;
import 'package:opennutritracker/core/l10n/app_locales.dart';
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_snapshot.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// The iOS widget's text, translated on the Dart side.
///
/// The extension cannot read the generated Dart strings, and copy written
/// in Swift would sit outside the ARB/Weblate pipeline. So the app writes
/// the already-localized labels into the App Group next to the numbers,
/// and the extension falls back to English only until the first write.
class CalorieWidgetLabels {
  /// The App Group key of the labels that depend only on the language, as
  /// one JSON string. They hold nothing about the profile, so a wipe keeps
  /// them and the placeholder stays translated. The labels that carry the
  /// figures travel inside the snapshot instead
  /// ([CalorieWidgetSnapshot.encode]), so they always describe it.
  static const storageKey = 'ont_calorie_labels';

  final String title;
  final String unit;
  final String goal;
  final String accessibility;
  final String openApp;
  final String description;

  /// Macro-row names and the gram unit, so an Android widget composes
  /// its rows without a shader of its own Dart. Language-only like
  /// everything else here.
  final String protein;
  final String carbs;
  final String fat;
  final String gram;

  /// The water row's name ("Water"). Language-only like the macro names.
  final String water;

  /// The water figures ("750 / 2000 ml") with the unit inside, so the
  /// reader shows one string and no unit logic of its own. Empty when the
  /// snapshot carries no water goal, which is what hides the row.
  final String waterFigures;

  const CalorieWidgetLabels({
    required this.title,
    required this.unit,
    required this.goal,
    required this.accessibility,
    required this.openApp,
    required this.description,
    this.protein = '',
    this.carbs = '',
    this.fat = '',
    this.gram = '',
    this.water = '',
    this.waterFigures = '',
  });

  /// The labels for [snapshot] in the language of [s]. The goal and the
  /// VoiceOver line carry the snapshot's figures, so they are written
  /// together with it.
  factory CalorieWidgetLabels.of(S s, CalorieWidgetSnapshot snapshot) =>
      CalorieWidgetLabels.forFigures(
        s,
        consumedKcal: snapshot.consumedKcal,
        goalKcal: snapshot.goalKcal,
        waterMl: snapshot.waterMl,
        waterGoalMl: snapshot.waterGoalMl,
      );

  /// The labels for figures already stored, for when only the language
  /// changed.
  factory CalorieWidgetLabels.forFigures(
    S s, {
    required int consumedKcal,
    required int goalKcal,
    int waterMl = 0,
    int waterGoalMl = 0,
  }) {
    final consumed = '$consumedKcal';
    final goal = '$goalKcal';
    final hasWater = waterGoalMl > 0;
    final water = '$waterMl';
    final waterGoal = '$waterGoalMl';
    return CalorieWidgetLabels(
      title: s.trendsCaloriesLabel,
      unit: s.kcalLabel,
      goal: s.calorieWidgetGoalLabel(goal),
      accessibility: hasWater
          ? s.calorieWidgetAccessibilityWithWaterLabel(
              consumed,
              goal,
              water,
              waterGoal,
            )
          : s.calorieWidgetAccessibilityLabel(consumed, goal),
      openApp: s.calorieWidgetOpenAppHint,
      description: s.calorieWidgetDescription,
      protein: s.proteinLabel,
      carbs: s.carbsLabel,
      fat: s.fatLabel,
      gram: s.gramUnit,
      water: s.trendsWaterLabel,
      waterFigures: hasWater ? s.waterChipLabel(waterMl, waterGoalMl) : '',
    );
  }

  /// The labels in the language the app is being read in.
  factory CalorieWidgetLabels.forAppLocale(CalorieWidgetSnapshot snapshot) =>
      CalorieWidgetLabels.of(appStrings(), snapshot);

  /// The strings for the language the app is being read in. Home publishes
  /// without a BuildContext, so this resolves [AppLocale] against the
  /// shipped locales the same way `main.dart` does for the reminder text;
  /// `lookupS` throws on a locale it does not know.
  static S appStrings() {
    final language = AppLocale.localeName.split(RegExp('[_-]')).first;
    final locale = basicLocaleListResolution([
      Locale(language),
    ], appLocales(S.supportedLocales));
    return lookupS(locale);
  }

  Map<String, String> languageJson() => {
    'title': title,
    'unit': unit,
    'openApp': openApp,
    'description': description,
    // Empty strings rather than absent keys: a wipe keeps the labels
    // storage, so the reader must not branch on key presence for text
    // that the language, not the profile, decides.
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'gram': gram,
    'water': water,
  };

  Map<String, String> figureJson() => {
    'goal': goal,
    'accessibility': accessibility,
    // Absent when the snapshot has no water goal, so the widget hides the
    // water line instead of drawing an empty one.
    if (waterFigures.isNotEmpty) 'water': waterFigures,
  };

  String encodeLanguage() => jsonEncode(languageJson());
}
