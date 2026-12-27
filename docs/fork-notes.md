# Fork notes (Easedown)

- The fork adds `lib/features/lazy/` (the "Easy" tab) on branch `lazy-0.1`.
- Its data lives in JSON files beside the Hive database, named in
  `lib/core/utils/lazy_data.dart`, not in Hive.
- Its strings are hard-coded Russian (not yet in the ARBs).
- Its tests: `flutter test test/features/lazy`; layout tests render every screen
  at 320/411/800 px and text scale 1.0/1.3/2.0.
- `analysis_options.yaml` is modified locally and must not be committed.
- Plan 004 (integrated from `advisor/004-steps-spike`) adds a fork-only
  `READ_STEPS` Health Connect permission for the Movement screen's
  daily/weekly step totals. A later fork step adds `READ_WEIGHT` for the
  Movement screen's latest-weight card. Both are acceptable only for
  sideloaded APKs outside Google Play; remove or re-justify them before any
  Play build. Upstream removed these permissions deliberately, so expect a
  conflict in `AndroidManifest.xml` and resolve it by keeping upstream's two
  permissions plus the commented fork block.
- The Movement screen shows a neutral steps card and a weight card on Android.
  The grants are requested only when the user taps the card button (never at
  startup); denials, missing Health Connect and read errors stay inside the
  card and do not affect reminders or the rest of the screen. The weight card
  shows the latest reading from the last 90 days and can copy it into the
  app's own weight log for the day of the measurement; nothing is written
  back to Health Connect. Other platforms hide both cards.

## Removing `READ_STEPS` and `READ_WEIGHT` for a Google Play build

`READ_STEPS` and `READ_WEIGHT` are allowed only for sideloaded builds
distributed outside Google Play. For a Play build, remove the permissions and
the Movement-screen steps/weight features together on a Play release branch or
commit, so the app neither declares these permissions nor tries to request
undeclared ones. Leave the sideload branch intact so the features can still be
built there.

1. In `android/app/src/main/AndroidManifest.xml`, delete the fork comment
   block that begins `<!-- Fork deviation from the upstream decision above:
   Easedown reads daily step totals and the latest weight ... -->` and the
   lines `<uses-permission android:name="android.permission.health.READ_STEPS"/>`
   and `<uses-permission android:name="android.permission.health.READ_WEIGHT"/>`.
   Keep the upstream `READ_EXERCISE` and `READ_TOTAL_CALORIES_BURNED`
   permissions, the Health Connect `<queries>` entry and the rationale
   activity.
2. In `android/app/src/main/kotlin/com/opennutritracker/ont/opennutritracker/MainActivity.kt`:
   - remove the `"requestStepsReadPermission"`, `"readDailySteps"`,
     `"requestWeightReadPermission"` and `"readLatestWeight"` branches
     from the `com.opennutritracker/health_connect` channel handler;
   - remove `pendingStepsPermission`, `stepsPermissionLauncher`,
     `pendingWeightPermission`, `weightPermissionLauncher`, and the
     `requestStepsReadPermission()` and `requestWeightReadPermission()`
     helpers;
   - remove the imports used only by those: `HealthConnectClient`,
     `PermissionController`, `kotlin.coroutines.resume`,
     `kotlin.coroutines.resumeWithException`, `CancellableContinuation` and
     `suspendCancellableCoroutine`.
   Keep `healthConnectScope`, `answerFromHealthConnect`, the workout channel
   branches and `HealthConnectWorkoutReader`.
3. Delete
   `android/app/src/main/kotlin/com/opennutritracker/ont/opennutritracker/HealthConnectStepsReader.kt`
   and
   `android/app/src/main/kotlin/com/opennutritracker/ont/opennutritracker/HealthConnectWeightReader.kt`.
4. Delete the Dart files `lib/features/lazy/steps_health.dart`,
   `lib/features/lazy/steps.dart` and `lib/features/lazy/weight_health.dart`.
5. In `lib/features/lazy/micro_activities.dart`:
   - remove `if (_stepsHealth.isSupported) _stepsCard(context),` and
     `if (_weightHealth.isSupported) _weightCard(context),` from the
     `ListView`;
   - remove the `stepsHealth`, `weightHealth`, `saveWeight` and `now`
     constructor parameters and the steps and weight state, `_loadSteps`,
     `_stepsCard`, `_stepsContent`, `_StepCount`, `_loadWeight`,
     `_storeLatestWeight`, `_weightCard` and `_weightContent`;
   - restore `const MicroActivitiesPage({super.key});` and remove the imports
     `package:flutter/services.dart`, `steps.dart`, `steps_health.dart`,
     `weight_health.dart` and `weekly_habit.dart`;
   - keep the reminder card, `_apply`, `_HourMenu`, `microActivities` and
     `moveReminderHours`/`moveReminderBody` unchanged.
6. Delete the step/weight tests `test/features/lazy/steps_test.dart`,
   `test/features/lazy/steps_block_test.dart`,
   `test/features/lazy/steps_health_test.dart`,
   `test/features/lazy/weight_block_test.dart` and
   `test/features/lazy/weight_health_test.dart`. The existing layout test keeps
   using `const MicroActivitiesPage()` and needs no change.
7. Check that only upstream comments or tests mention the rejected permissions:
   `rg -n "READ_STEPS|READ_WEIGHT|requestStepsReadPermission|readDailySteps|requestWeightReadPermission|readLatestWeight|HealthConnectStepsReader|HealthConnectWeightReader" android lib test`
   should show no active declaration or channel code for them; matches in
   upstream manifest comments and `test/unit_test/health_*` are expected.
8. Verify and build the Play flavor:
   - `flutter test test/features/lazy`
   - `flutter analyze lib/features/lazy`
   - `flutter build appbundle --release --flavor full`
   - optionally inspect the merged manifest or APK permissions to confirm
     `android.permission.health.READ_STEPS` and
     `android.permission.health.READ_WEIGHT` are absent before uploading the
     bundle to Play Console.
