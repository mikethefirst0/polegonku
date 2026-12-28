import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:meta/meta.dart';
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
import 'package:opennutritracker/core/utils/backup/backup_assembler.dart';
import 'package:opennutritracker/core/utils/csv_data_exporter.dart';
import 'package:opennutritracker/core/utils/export_write_verifier.dart';
import 'package:opennutritracker/core/utils/lazy_backup.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/settings/domain/export_import_failure.dart';
import 'package:opennutritracker/features/settings/domain/tracked_day_boundary_record.dart';

/// The two export shapes available from Settings → Export / Import App Data.
/// JSON is the canonical backup-and-restore format the app re-imports from;
/// CSV is a one-way spreadsheet-friendly view for analysis / sharing.
enum ExportFormat { json, csv }

/// Outcome of a manual export from Settings.
///
/// [saved] is false when the user dismissed the system save dialog.
/// [omittedPhotos] counts the «Легко» food-diary photos that did not fit the
/// per-archive photo budget of a JSON bundle, so the dialog can tell the user
/// instead of dropping them silently. CSV exports never carry those photos,
/// so they report zero.
class ExportDataResult {
  const ExportDataResult({required this.saved, this.omittedPhotos = 0});

  /// The user closed the save dialog without choosing a location.
  static const cancelled = ExportDataResult(saved: false);

  final bool saved;
  final int omittedPhotos;
}

class ExportDataUsecase {
  final UserActivityRepository _userActivityRepository;
  final IntakeRepository _intakeRepository;
  final TrackedDayRepository _trackedDayRepository;
  final RecipeRepository _recipeRepository;
  final CustomMealDataSource _customMealDataSource;
  final WeightLogRepository _weightLogRepository;
  final CustomActivityTemplateRepository _customActivityTemplateRepository;
  final ConfigRepository _configRepository;
  final FavouriteMealRepository _favouriteMealRepository;

  ExportDataUsecase(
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

  /// Exports user activity, intake, tracked day, recipe, weight-log, Custom
  /// activity template and favourites data, plus the profile's goal
  /// settings, to a zip at a user-specified location, in the [format] the
  /// user picked.
  ///
  /// JSON export contains JSON files only and is what the app re-imports
  /// from. CSV export contains CSV files only and is intended for
  /// opening in a spreadsheet — recipes, photos, the weight log, Custom
  /// activity templates, goal settings and favourites are omitted from CSV
  /// because their shape doesn't flatten cleanly. A user who wants both can
  /// run the export twice. See `docs/export-format.md` for the schema.
  Future<ExportDataResult> exportData(
    String exportZipFileName,
    String userActivityJsonFileName,
    String userIntakeJsonFileName,
    String trackedDayJsonFileName,
    String recipeJsonFileName,
    String weightLogJsonFileName,
    String customActivityTemplateJsonFileName, {
    ExportFormat format = ExportFormat.json,
    String favouriteJsonFileName = 'user_favourites.json',
    String userActivityCsvFileName = 'user_activity.csv',
    String userIntakeCsvFileName = 'user_intake.csv',
    String trackedDayCsvFileName = 'user_tracked_day.csv',
    String goalSettingsJsonFileName = 'goal_settings.json',
  }) async {
    final report = await assembleArchiveWithReport(
      format: format,
      userActivityJsonFileName: userActivityJsonFileName,
      userIntakeJsonFileName: userIntakeJsonFileName,
      trackedDayJsonFileName: trackedDayJsonFileName,
      recipeJsonFileName: recipeJsonFileName,
      weightLogJsonFileName: weightLogJsonFileName,
      customActivityTemplateJsonFileName: customActivityTemplateJsonFileName,
      goalSettingsJsonFileName: goalSettingsJsonFileName,
      favouriteJsonFileName: favouriteJsonFileName,
      userActivityCsvFileName: userActivityCsvFileName,
      userIntakeCsvFileName: userIntakeCsvFileName,
      trackedDayCsvFileName: trackedDayCsvFileName,
    );

    // Save the zip file to the user-specified location
    final zipBytes = ZipEncoder().encode(report.archive);
    if (zipBytes.isEmpty) {
      // We built the archive ourselves a few lines up, so this should be
      // unreachable — but if it ever happens, fail loudly rather than
      // handing FilePicker.saveFile an empty payload and calling that
      // a successful export.
      throw StateError('Export archive was empty, refusing to save it');
    }

    // Anything the save dialog or the read-back check throws is a failure
    // to get the bytes onto disk, and is reported as such (#1103) — the
    // verifier's StateError in particular carries the path and the byte
    // count that make it diagnosable.
    return ExportImportFailure.guard(
      ExportImportFailureReason.writeFailed,
      'Could not save $exportZipFileName',
      () async {
        final result = await FilePicker.saveFile(
          fileName: exportZipFileName,
          type: FileType.custom,
          allowedExtensions: ['zip'],
          bytes: Uint8List.fromList(zipBytes),
        );

        if (result == null) {
          // User cancelled the save dialog.
          return ExportDataResult.cancelled;
        }

        ExportWriteVerifier.verify(result, zipBytes.length);
        return ExportDataResult(
          saved: true,
          omittedPhotos: report.omittedPhotos,
        );
      },
    );
  }

  /// Builds the bundle in memory, without touching the file picker.
  ///
  /// Split out so a test can assert what actually lands in the archive.
  /// `exportData` cannot be driven from a test — it ends in
  /// `FilePicker.saveFile` — so before this seam existed, the only thing
  /// covered was which photo paths get *collected*. Nothing checked that
  /// the bytes reached the zip under the right name, which is the half of
  /// #1061 that matters to someone restoring a backup.
  ///
  /// Extracted from @AzazelSensei's #1083, which had the seam and the test
  /// this exists for.
  @visibleForTesting
  Future<Archive> assembleArchive({
    required ExportFormat format,
    required String userActivityJsonFileName,
    required String userIntakeJsonFileName,
    required String trackedDayJsonFileName,
    required String recipeJsonFileName,
    required String weightLogJsonFileName,
    required String customActivityTemplateJsonFileName,
    String goalSettingsJsonFileName = 'goal_settings.json',
    String favouriteJsonFileName = 'user_favourites.json',
    String userActivityCsvFileName = 'user_activity.csv',
    String userIntakeCsvFileName = 'user_intake.csv',
    String trackedDayCsvFileName = 'user_tracked_day.csv',
  }) async {
    final report = await assembleArchiveWithReport(
      format: format,
      userActivityJsonFileName: userActivityJsonFileName,
      userIntakeJsonFileName: userIntakeJsonFileName,
      trackedDayJsonFileName: trackedDayJsonFileName,
      recipeJsonFileName: recipeJsonFileName,
      weightLogJsonFileName: weightLogJsonFileName,
      customActivityTemplateJsonFileName: customActivityTemplateJsonFileName,
      goalSettingsJsonFileName: goalSettingsJsonFileName,
      favouriteJsonFileName: favouriteJsonFileName,
      userActivityCsvFileName: userActivityCsvFileName,
      userIntakeCsvFileName: userIntakeCsvFileName,
      trackedDayCsvFileName: trackedDayCsvFileName,
    );
    return report.archive;
  }

  /// Builds the bundle in memory and reports how many «Легко» food-diary
  /// photos did not fit the photo budget of a JSON archive.
  ///
  /// [photoBudgetBytes] is exposed so a test can force the omission without
  /// writing a hundred megabytes; production callers keep the default.
  Future<({Archive archive, int omittedPhotos})> assembleArchiveWithReport({
    required ExportFormat format,
    required String userActivityJsonFileName,
    required String userIntakeJsonFileName,
    required String trackedDayJsonFileName,
    required String recipeJsonFileName,
    required String weightLogJsonFileName,
    required String customActivityTemplateJsonFileName,
    String goalSettingsJsonFileName = 'goal_settings.json',
    String favouriteJsonFileName = 'user_favourites.json',
    String userActivityCsvFileName = 'user_activity.csv',
    String userIntakeCsvFileName = 'user_intake.csv',
    String trackedDayCsvFileName = 'user_tracked_day.csv',
    int photoBudgetBytes = LazyBackup.photoBudgetBytes,
  }) async {
    if (format == ExportFormat.json) {
      final sink = MemoryArchiveSink();
      final lazyResult =
          await BackupAssembler(
            _userActivityRepository,
            _intakeRepository,
            _trackedDayRepository,
            _recipeRepository,
            _customMealDataSource,
            _weightLogRepository,
            _customActivityTemplateRepository,
            _configRepository,
            _favouriteMealRepository,
          ).assembleJsonToSink(
            sink,
            userActivityJsonFileName: userActivityJsonFileName,
            userIntakeJsonFileName: userIntakeJsonFileName,
            trackedDayJsonFileName: trackedDayJsonFileName,
            recipeJsonFileName: recipeJsonFileName,
            weightLogJsonFileName: weightLogJsonFileName,
            customActivityTemplateJsonFileName:
                customActivityTemplateJsonFileName,
            goalSettingsJsonFileName: goalSettingsJsonFileName,
            favouriteJsonFileName: favouriteJsonFileName,
            photoBudgetBytes: photoBudgetBytes,
          );
      return (archive: sink.archive, omittedPhotos: lazyResult.omittedPhotos);
    }

    final archive = Archive();

    // Serialize the data and its boundary together before a boundary move
    // or profile switch can change either half of the backup.
    await withTrackedDayLock(() async {
      // Activity dataset
      final fullUserActivity = await _userActivityRepository
          .getAllUserActivityDBO();
      final activityBytes = utf8.encode(
        CsvDataExporter.userActivitiesToCsv(fullUserActivity),
      );
      archive.addFile(
        ArchiveFile(
          userActivityCsvFileName,
          activityBytes.length,
          activityBytes,
        ),
      );

      // Intake dataset
      final fullIntake = await _intakeRepository.getAllIntakesDBO();
      final intakeBytes = utf8.encode(CsvDataExporter.intakesToCsv(fullIntake));
      archive.addFile(
        ArchiveFile(userIntakeCsvFileName, intakeBytes.length, intakeBytes),
      );

      // Tracked day dataset
      final fullTrackedDay = await _trackedDayRepository.getAllTrackedDaysDBO();
      final trackedDayBytes = utf8.encode(
        CsvDataExporter.trackedDaysToCsv(fullTrackedDay),
      );
      archive.addFile(
        ArchiveFile(
          trackedDayCsvFileName,
          trackedDayBytes.length,
          trackedDayBytes,
        ),
      );

      // The boundary those rows are keyed by (#1317), so a restore under
      // another one can move them. Left out while this profile's rows have
      // none on record, which reads the same as a bundle from before it.
      final keyedBy =
          (await _configRepository.getConfigDBO()).trackedDaysOffsetMinutes;
      if (keyedBy != null) {
        final bytes = utf8.encode(TrackedDayBoundaryRecord.toCsv(keyedBy));
        archive.addFile(
          ArchiveFile(
            TrackedDayBoundaryRecord.csvFileName,
            bytes.length,
            bytes,
          ),
        );
      }
    });
    return (archive: archive, omittedPhotos: 0);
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
  @visibleForTesting
  static List<String> userImagePaths({
    required Iterable<RecipeDBO> recipes,
    required Iterable<MealDBO> customMeals,
    required Iterable<IntakeDBO> intakes,
    Iterable<FavouriteMealDBO> favourites = const [],
  }) {
    return BackupAssembler.userImagePaths(
      recipes: recipes,
      customMeals: customMeals,
      intakes: intakes,
      favourites: favourites,
    );
  }
}
