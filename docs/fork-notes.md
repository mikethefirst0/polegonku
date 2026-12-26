# Fork notes (Easedown)

- The fork adds `lib/features/lazy/` (the "Easy" tab) on branch `lazy-0.1`.
- Its data lives in JSON files beside the Hive database, named in
  `lib/core/utils/lazy_data.dart`, not in Hive.
- Its strings are hard-coded Russian (not yet in the ARBs).
- Its tests: `flutter test test/features/lazy`; layout tests render every screen
  at 320/411/800 px and text scale 1.0/1.3/2.0.
- `analysis_options.yaml` is modified locally and must not be committed.
