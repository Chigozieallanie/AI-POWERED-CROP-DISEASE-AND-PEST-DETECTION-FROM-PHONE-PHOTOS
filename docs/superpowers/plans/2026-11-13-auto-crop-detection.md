# Automatic Crop Detection Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The farmer scans without choosing cassava or maize. The leaf-check model decides the crop, and the result says which crop it found, with a one-tap correction.

**Architecture:** The leaf check already labels each photo `cassava_leaf`, `maize_leaf` or `other`. Two pure functions decide per leaf (`decideLeaf`) and per plant (`pickCrop`). The engine runs the matching disease model. Routes and screens lose their crop parameter. An optional `crop` override on `diagnose` powers "Not maize? Check as cassava".

**Tech Stack:** Flutter, Riverpod 3, go_router, flutter_test.

**Design (agreed with Joel in chat, 13 Nov):**
- There is no crop question anywhere. The scan button goes to the photo tips the first time, then the camera.
- The crop with the most accepted leaves wins. On a tie, the crop of the first accepted leaf wins. Leaves of the other crop are set aside, and the result says how many.
- Photos the leaf check calls `other`, or scores below 0.6, are still "This does not look like a leaf".
- The result title names the detected crop. A button, "Not <crop>? Check as <other crop>", re-runs the other crop's disease model on every leaf photo that is not `other`, and replaces the saved result.
- Home tools become: Check a plant (the scan), Library, Nearby help.

## Global Constraints

- Offline. No new dependencies.
- Keep the gate threshold `gateMinScore` (0.6) and the verdict rules unchanged.
- All existing app tests are updated or kept green. Run with `cd app && flutter test 2>&1 | cat` and `flutter analyze` (expect no issues).
- Commit as Joel (`git -c user.name=Joel commit`), with the Co-Authored-By line.

## Review Focus

1. **A photo of a bean leaf mixed with maize leaves:** the bean photo must be rejected as not a leaf, and must not count toward the crop. Test in Task 1.
2. **All photos rejected:** no crop can be picked, and the check screen offers "Retake photos" as before. Test in Task 3.
3. **Override with zero usable leaves:** if every photo is `other`, the override button must not appear. Test in Task 4.
4. **Old saved results:** `PlantResult` gains fields with defaults, so existing code paths that build results still compile. Test in Task 1 (`setAside` defaults to 0).
5. **Demo engine:** the app still works with no models. The demo engine must implement the new API and say it picked a crop. Test in Task 2.

---

### Task 1: Crop decision rules

**Files:**
- Create: `app/lib/domain/crop_detection.dart`
- Modify: `app/lib/domain/models.dart` (`PhotoCheck` gains `Crop? crop`; `PlantResult` gains `int setAside = 0` and `bool cropDetected = true`)
- Test: `app/test/crop_detection_test.dart`

**Interfaces:**
- Produces:
  - `class LeafDecision { final PhotoStatus status; final Crop? crop; }`
  - `LeafDecision decideLeaf(String gateLabel, double gateScore, {double minScore = gateMinScore})`. `cassava_leaf` and `maize_leaf` at or above `minScore` are accepted with their crop. `other`, or anything below `minScore`, gives `notLeaf` with no crop.
  - `Crop? pickCrop(List<Crop> leafCrops)`. The majority crop wins; on a tie, the first in the list wins; an empty list gives null.
- [ ] **Step 1: Write failing tests:** `maize leaf above threshold is accepted as maize`; `other is not a leaf`; `cassava below 0.6 is not a leaf`; `majority wins` (`[maize, cassava, maize]` gives maize); `tie goes to first` (`[cassava, maize]` gives cassava); `no leaves gives null`; `bean leaf among maize does not count` (`decideLeaf('other', 0.9)` has a null crop, so `pickCrop` only sees the maize leaves); `PlantResult defaults: setAside 0, cropDetected true`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement. Move `gateMinScore` into `crop_detection.dart` if it lives in the engine, and re-export it so the engine keeps compiling.
- [ ] **Step 4:** Run `flutter test`. Expected: all pass.
- [ ] **Step 5:** Commit: `feat(app): crop decision rules`.

### Task 2: Engine detects the crop

**Files:**
- Modify: `app/lib/data/services.dart`: `Future<PhotoCheck> checkPhoto(String imagePath)`, `Future<PlantResult> diagnose(List<String> imagePaths, {Crop? crop})`
- Modify: `app/lib/data/tflite_diagnosis.dart` and `app/lib/data/demo_diagnosis.dart`
- Test: `app/test/demo_engine_test.dart`

**Interfaces:**
- Consumes: Task 1.
- Produces: the service API above. With `crop` null, the engine picks the crop with `pickCrop` from the accepted leaves. It runs that crop's model on those leaves only, and `setAside` counts the accepted leaves of the other crop. With `crop` given, it runs that crop's model on every photo whose gate label is `cassava_leaf` or `maize_leaf`, with `cropDetected: false` and `setAside: 0`.
- Implementation notes for TFLite:
  - `_examine(path)` caches per path: the gate decision, plus the prepared inputs for both crop sizes (both crop models use 224 today, so prepare once per distinct `(size, centerCrop)` pair).
  - The crop model runs only in `diagnose`, per chosen crop, and is cached per `crop|path`.
- [ ] **Step 1: Write failing tests** for the demo engine, which has no native code: `demo checkPhoto reports a crop`; `demo diagnose picks maize when most paths contain 'maize'`. The demo decides crop from the file name (`maize` in the path gives maize, else cassava), so tests and the no-model fallback stay deterministic. Also `demo override uses the given crop and marks cropDetected false`.
- [ ] **Step 2:** Run. Expected: FAIL (compile).
- [ ] **Step 3:** Implement in both engines.
- [ ] **Step 4:** Run `flutter test`. Expected: all pass after the screens compile, which happens in Task 3, so run Tasks 2 and 3 to green together.
- [ ] **Step 5:** Commit after Task 3.

### Task 3: Scan flow without a crop

**Files:**
- Modify: `app/lib/app.dart` (routes `/guide`, `/capture`; the scan button goes straight there; remove `/guide/:crop`, `/capture/:crop`)
- Delete: `app/lib/widgets/crop_chooser.dart`
- Modify: `app/lib/screens/photo_guide_screen.dart`, `capture_screen.dart` (`CaptureSession(paths)`), `check_photos_screen.dart`, `home_screen.dart`
- Test: update `app/test/nav_bar_test.dart`, `app/test/home_screen_test.dart`; add `app/test/check_photos_test.dart`

**Interfaces:**
- Consumes: Task 2 API.
- Produces:
  - Check screen rows say "Cassava leaf ✓" or "Maize leaf ✓" for accepted photos.
  - It then calls `diagnose(accepted)` and opens `/result/<id>`.
  - With no accepted photos, it shows "Retake photos", which goes to `/capture`.
- [ ] **Step 1: Write and update failing tests:**
  - nav: `scan goes to the guide first` and `scan goes to the camera once the guide is done`. With no chooser, tap scan and expect `PhotoGuideScreen` or `CaptureScreen`.
  - home: tools are 'Check a plant', 'Library', 'Nearby help'. 'Check a plant' opens the guide.
  - check: with a fake engine, `accepted photos show their crop` (finds 'Maize leaf'); `all rejected offers retake` (finds 'Retake photos'; diagnose is never called).
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` and `flutter analyze`. Expected: all pass, no issues.
- [ ] **Step 5:** Commit: `feat(app): scan without choosing a crop`.

### Task 4: Result shows the crop, with a correction

**Files:**
- Modify: `app/lib/screens/result_screen.dart`, `app/lib/providers.dart` (`ScansNotifier.replace(String id, PlantResult result)`)
- Test: `app/test/result_screen_test.dart`

**Interfaces:**
- Consumes: Task 2 `diagnose(paths, crop:)`.
- Produces:
  - The result title is "<Crop> result". Under it, "Crop found automatically" when `cropDetected`.
  - If `setAside > 0`: "N photo(s) looked like <other crop> and were set aside."
  - The button "Not <crop>? Check as <other>" re-runs and replaces the saved result, with the same id.
  - The button is hidden when no photo was a leaf. The engine reports this with an empty result for the override: `acceptedLeaves == 0`.
- [ ] **Step 1: Write failing tests:**
  - `result names the detected crop`;
  - `set-aside note appears`;
  - `correction re-runs as the other crop and replaces the result` (the fake engine records `crop: Crop.cassava`; afterwards the title is 'Cassava result' and `scansProvider` still has 1 item);
  - `no correction button when the override finds no leaves`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `flutter test` and `flutter analyze`. Expected: all pass.
- [ ] **Step 5:** Commit: `feat(app): result shows detected crop with a correction`.

### Task 5: Phone check

- [ ] Build the arm64 release APK. Install it if the phone is connected. Scan a maize photo and a cassava photo from `/sdcard/Pictures/CropCheckTest`, and screenshot the check and result screens. Otherwise report the APK path.
