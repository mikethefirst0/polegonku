import 'dart:convert';
import 'dart:io';

import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/custom_activity_template_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/core/utils/backup/backup_archive_writer.dart';
import 'package:opennutritracker/core/utils/lazy_backup.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/settings/domain/goal_settings_backup.dart';
import 'package:opennutritracker/features/settings/domain/tracked_day_boundary_record.dart';

/// File names used by the canonical JSON backup format.
class BackupFileNames {
  static const userActivity = 'user_activity.json';
  static const userIntake = 'user_intake.json';
  static const trackedDay = 'user_tracked_day.json';
  static const recipe = 'user_recipes.json';
  static const weightLog = 'weight_log.json';
  static const customActivityTemplate = 'custom_activity_templates.json';
  static const goalSettings = 'goal_settings.json';
  static const favourite = 'user_favourites.json';
}

/// Builds the JSON backup archive shared by the manual and scheduled exports.
///
/// The assembler only writes to a [BackupArchiveSink]; it never encodes a ZIP
/// in memory. Binary files are passed through [BackupArchiveSink.addFile] so
/// a streaming sink can avoid loading them into memory.
class BackupAssembler {
  BackupAssembler(
    this._userActivityRepository,
    this._intakeRepository,
    this._trackedDayRepository,
    this._recipeRepository,
    this._customMealDataSource,
    this._weightLogRepository,
    this._customActivityTemplateRepository,
    this._configRepository,
    this._favouriteMealRepository,
  );

  final UserActivityRepository _userActivityRepository;
  final IntakeRepository _intakeRepository;
  final TrackedDayRepository _trackedDayRepository;
  final RecipeRepository _recipeRepository;
  final CustomMealDataSource _customMealDataSource;
  final WeightLogRepository _weightLogRepository;
  final CustomActivityTemplateRepository _customActivityTemplateRepository;
  final ConfigRepository _configRepository;
  final FavouriteMealRepository _favouriteMealRepository;

  /// Writes the full JSON bundle to [sink]. Returns lazy-backup statistics.
  Future<LazyBackupResult> assembleJsonToSink(
    BackupArchiveSink sink, {
    String userActivityJsonFileName = BackupFileNames.userActivity,
    String userIntakeJsonFileName = BackupFileNames.userIntake,
    String trackedDayJsonFileName = BackupFileNames.trackedDay,
    String recipeJsonFileName = BackupFileNames.recipe,
    String weightLogJsonFileName = BackupFileNames.weightLog,
    String customActivityTemplateJsonFileName =
        BackupFileNames.customActivityTemplate,
    String goalSettingsJsonFileName = BackupFileNames.goalSettings,
    String favouriteJsonFileName = BackupFileNames.favourite,
    Directory? lazyRoot,
    int photoBudgetBytes = LazyBackup.photoBudgetBytes,
  }) async {
    final imagePaths = <String>[];

    await withTrackedDayLock(() async {
      final fullUserActivity = await _userActivityRepository
          .getAllUserActivityDBO();
      await _addJson(
        sink,
        userActivityJsonFileName,
        fullUserActivity.map((a) => a.toJson()).toList(),
      );

      final fullIntake = await _intakeRepository.getAllIntakesDBO();
      await _addJson(
        sink,
        userIntakeJsonFileName,
        fullIntake.map((i) => i.toJson()).toList(),
      );

      final fullTrackedDay = await _trackedDayRepository.getAllTrackedDaysDBO();
      await _addJson(
        sink,
        trackedDayJsonFileName,
        fullTrackedDay.map((d) => d.toJson()).toList(),
      );

      // The boundary those rows are keyed by (#1317), so a restore under
      // another one can move them. Left out while this profile's rows have
      // none on record, which reads the same as a bundle from before it.
      final keyedBy =
          (await _configRepository.getConfigDBO()).trackedDaysOffsetMinutes;
      if (keyedBy != null) {
        await sink.addBytes(
          TrackedDayBoundaryRecord.jsonFileName,
          utf8.encode(TrackedDayBoundaryRecord.toJson(keyedBy)),
        );
      }

      final fullRecipes = _recipeRepository.getAllRecipesDBO();
      await _addJson(
        sink,
        recipeJsonFileName,
        fullRecipes.map((r) => r.toJson()).toList(),
      );

      // Export the current library version while preserving when it was
      // starred. The custom-meal and recipe libraries are not exported.
      final fullFavourites = await _favouriteMealRepository
          .getAllFavouritesDBO();
      await _addJson(
        sink,
        favouriteJsonFileName,
        fullFavourites.map((f) => f.toJson()).toList(),
      );

      imagePaths.addAll(
        userImagePaths(
          recipes: fullRecipes,
          customMeals: _customMealDataSource.getAllCustomMeals(),
          intakes: fullIntake,
          favourites: fullFavourites,
        ),
      );

      final fullWeightLog = await _weightLogRepository.getAllEntriesDBO();
      await _addJson(
        sink,
        weightLogJsonFileName,
        fullWeightLog.map((entry) => entry.toJson()).toList(),
      );

      // Custom activity templates (#70 follow-up)
      final fullTemplates = await _customActivityTemplateRepository
          .allTemplateDBOs();
      await _addJson(
        sink,
        customActivityTemplateJsonFileName,
        fullTemplates.map((template) => template.toJson()).toList(),
      );

      // The profile's goal settings (#1363), so a restore after a reset or
      // a reinstall brings back the goals and not just the diary.
      final goalSettings = GoalSettingsBackup.fromConfigDBO(
        await _configRepository.getConfigDBO(),
      );
      await _addJson(sink, goalSettingsJsonFileName, goalSettings.toJson());
    });

    await _addUserImages(sink, imagePaths);
    return LazyBackup.addToSink(
      sink,
      inRoot: lazyRoot,
      photoBudgetBytes: photoBudgetBytes,
    );
  }

  Future<void> _addJson(
    BackupArchiveSink sink,
    String name,
    Object? value,
  ) async {
    await sink.addBytes(name, utf8.encode(jsonEncode(value)));
  }

  Future<void> _addUserImages(
    BackupArchiveSink sink,
    List<String> imagePaths,
  ) async {
    for (final path in imagePaths) {
      final absolute = await UserImageStorage.absolutePath(path);
      final file = File(absolute);
      if (!await file.exists()) continue;
      await sink.addFile(path, file);
    }
  }

  /// The relative slug of every user-attached photo that belongs in a JSON
  /// bundle, in archive order and without repeats.
  ///
  /// **Intakes are a source in their own right, not a duplicate of the
  /// templates.** A custom meal logged with *Save for next time* off writes
  /// no custom-meal record ([`edit_meal_screen`], #249), but the intake keeps
  /// its `localImagePath` and the diary card renders it. Gathering only from
  /// recipes and custom meals therefore put the reference in the JSON and
  /// left the bytes out of the zip, so a restore lost the photo with nothing
  /// failing anywhere (#1061).
  ///
  /// Deduplicated because the ordinary case — a saved custom meal that has
  /// also been logged — reaches this twice, and two archive entries with one
  /// name would double the bundle for every photographed meal.
  ///
  /// Pure, and separated from the file reads for that reason: which photos
  /// belong in the bundle is the part worth testing, and it needs no
  /// filesystem to answer.
  static List<String> userImagePaths({
    required Iterable<RecipeDBO> recipes,
    required Iterable<MealDBO> customMeals,
    required Iterable<IntakeDBO> intakes,
    Iterable<FavouriteMealDBO> favourites = const [],
  }) {
    final seen = <String>{};
    final paths = <String>[];

    void add(String? relativePath) {
      if (relativePath == null) return;
      final sanitized = UserImageStorage.sanitizeRelative(relativePath);
      if (sanitized == null || !seen.add(sanitized)) return;
      paths.add(sanitized);
    }

    for (final recipe in recipes) {
      add(recipe.imagePath);
    }
    for (final meal in customMeals) {
      add(meal.localImagePath);
    }
    for (final intake in intakes) {
      add(mealImagePath(intake));
    }
    for (final favourite in favourites) {
      add(mealImagePath(favourite));
    }
    return paths;
  }

  static String? mealImagePath(Object item) => switch (item) {
    IntakeDBO intake => intake.meal.localImagePath,
    FavouriteMealDBO favourite => favourite.meal.localImagePath,
    _ => null,
  };
}
