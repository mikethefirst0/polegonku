# Fork notes (Easedown)

- The fork adds `lib/features/lazy/` (the "Easy" tab) on branch `lazy-0.1`.
- Its data lives in JSON files beside the Hive database, named in
  `lib/core/utils/lazy_data.dart`, not in Hive.
- Its strings are hard-coded Russian (not yet in the ARBs).
- Its tests: `flutter test test/features/lazy`; layout tests render every screen
  at 320/411/800 px and text scale 1.0/1.3/2.0.
- `analysis_options.yaml` is modified locally and must not be committed.
- The plan 004 spike (`advisor/004-steps-spike`, not yet in `lazy-0.1`) adds a
  fork-only `READ_STEPS` Health Connect permission for the Movement screen's
  daily/weekly step totals. It is acceptable only for sideloaded APKs outside
  Google Play; remove or re-justify it before any Play build. Upstream removed
  this permission deliberately, so expect a conflict in
  `AndroidManifest.xml` and resolve it by keeping upstream's two permissions
  plus the commented fork block.
- The Movement screen shows a neutral steps card on Android. The grant is
  requested only when the user taps the card button (never at startup);
  denials, missing Health Connect and read errors stay inside the card and do
  not affect reminders or the rest of the screen. Other platforms hide the
  card.
