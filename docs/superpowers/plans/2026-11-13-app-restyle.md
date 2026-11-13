# PlatCare App Restyle Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give PlatCare the look of the reference plant apps: a new theme, a floating pill bottom bar with a raised centre scan button, and restyled Home and Settings screens. Settings gets a "For organisations" card.

**Architecture:** One theme file sets colours and component shapes, so every screen changes at once. Two new shared widgets, `PlatNavBar` and `ToolTile`, are added to `lib/widgets/`. Home and Settings are rewritten on top of them. Logic and routes stay as they are, except for one new placeholder route.

**Tech Stack:** Flutter 3.47, Riverpod 3, go_router 18, flutter_test.

**Spec:** `docs/superpowers/specs/2026-11-13-app-restyle-and-upgrade-design.md` (this plan is step 1: theme, shell, Home and Settings). Joel decided on 13 Nov: farmers never see upgrade prompts. The organisation entry exists only in Settings.

## Global Constraints

- Colours come from `BrandColors` in `lib/widgets/brand.dart`: ink `#003B2C`, leaf `#3FC404`, leafLight `#7DF200`, leafDark `#198F10`, mint `#F1F8EE`.
- Not copied from the reference apps: their images, names, ads, trials and paywalls.
- Scanning, results, advice and help keep working offline. No network calls in this plan.
- The 24 existing app tests stay green. Run `cd app && flutter test` and `flutter analyze` (expect "No issues found!").
- Branch `app/platcare-brand`. Commit as Joel: `git -c user.name=Joel commit`, ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Phone builds: `JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64 flutter build apk --release --split-per-abi --target-platform android-arm64`.

## Review Focus

1. **Text scaling.** Farmers often use large system font sizes. At 1.5x text scale, the Home tiles and nav bar labels must not overflow. Test in Task 2 and Task 3.
2. **Back button.** Android back on a tab other than Home should return to Home, not exit the app. `StatefulShellRoute` already handles this; the new bar must keep calling `shell.goBranch`. Test in Task 2.
3. **Content behind the bar.** The last list item on every tab must not sit hidden under the floating bar. Bottom padding is added through `PlatNavBar.height`. Test in Task 2.
4. **Dark mode.** Dark theme screens must keep readable contrast. Test in Task 1.
5. **First scan without the guide.** The centre scan button must still route to `/guide/<crop>` until the photo guide has been seen, like Home did. Test in Task 2.

---

### Task 1: Theme

**Files:**
- Create: `app/lib/theme.dart`
- Modify: `app/lib/app.dart` (use the new theme; remove the inline `theme()` function)
- Test: `app/test/theme_test.dart`

**Interfaces:**
- Produces: `ThemeData platCareTheme(Brightness brightness)`.

- [ ] **Step 1: Write failing tests** `theme_test.dart`:
  - `light theme uses brand colours`: `colorScheme.primary == BrandColors.leafDark`, `scaffoldBackgroundColor == BrandColors.mint`, and `filledButtonTheme` has a stadium (pill) shape.
  - `cards are large and rounded`: `cardTheme.shape` is a `RoundedRectangleBorder` with radius 24 and elevation 0.
  - `dark theme keeps contrast`: `ThemeData.estimateBrightnessForColor(dark.scaffoldBackgroundColor) == Brightness.dark` and `onSurface` is light.
- [ ] **Step 2:** Run `flutter test test/theme_test.dart`. Expected: FAIL (file missing).
- [ ] **Step 3:** Implement `platCareTheme`. Seed is `BrandColors.leafDark`, with primary overridden to leafDark. Light scaffold is mint and dark scaffold is `#0F1A14`. Set `appBarTheme` (no elevation, background matches scaffold, left-aligned title weight 800), `cardTheme`, `filledButtonTheme` and `elevatedButtonTheme` (stadium, min height 52), `listTileTheme` (radius 16), and `inputDecorationTheme` (filled, radius 28, no border).
- [ ] **Step 4:** Run `flutter test`. Expected: all pass.
- [ ] **Step 5:** Commit: `feat(app): PlatCare theme`.

### Task 2: Floating bottom bar with centre scan button

**Files:**
- Create: `app/lib/widgets/nav_bar.dart`
- Create: `app/lib/widgets/crop_chooser.dart`
- Modify: `app/lib/app.dart` (`_TabScaffold` uses `PlatNavBar`, `extendBody: true`)
- Test: `app/test/nav_bar_test.dart`, `app/test/test_helpers.dart`

**Interfaces:**
- Produces:
  - `class PlatNavBar extends StatelessWidget { PlatNavBar({required int currentIndex, required ValueChanged<int> onSelect, required VoidCallback onScan}); static const double height = 96; static const scanKey = Key('nav-scan'); }`. There are 4 items, Home, History, Library and Help, with indexes 0 to 3. The selected item shows a filled green pill with its icon and label, and the others show the icon only, as in the reference apps. A raised round scan button sits in the centre, between History and Library.
  - `Future<void> showCropChooser(BuildContext context, {required bool guideDone})` is a bottom sheet with two large tiles, "Cassava" and "Maize". A tile pushes `/capture/<crop>` if `guideDone`, else `/guide/<crop>`.
  - `test_helpers.dart` provides `Future<void> pumpApp(WidgetTester tester, Widget child, {Map<String, Object> prefs = const {}})`. It wraps `child` in a `ProviderScope` with `preferencesProvider` (mock SharedPreferences), `contentProvider` (`FakeContent`, a `ContentRepository` with no classes or places) and the `platCareTheme`. A second helper, `pumpRouter(tester, {required String location, Map<String, Object> prefs})`, pumps the full `routerProvider` app.
- [ ] **Step 1: Write failing tests** `nav_bar_test.dart`:
  - `shows four tabs and a scan button`: finds `Icons.home_rounded`, `Icons.history_rounded`, `Icons.menu_book_rounded`, `Icons.place_rounded`, and `PlatNavBar.scanKey`. The selected label 'Home' is shown.
  - `tapping a tab reports its index`: tapping the Library icon calls `onSelect(2)`.
  - `scan opens the crop chooser and goes to the guide first`: with `pumpRouter(location: '/home', prefs: {'welcome_done': true})`, tap the scan key, tap 'Maize', and expect `PhotoGuideScreen` to be shown.
  - `scan goes to the camera once the guide is done`: with prefs `{'welcome_done': true, 'guide_done': true}`, expect `CaptureScreen`.
  - `back from Library returns to Home`: go to the Library tab, call `tester.binding.handlePopRoute()`, and expect `HomeScreen`.
  - `fits at 1.5x text`: with `MediaQuery(textScaler: TextScaler.linear(1.5))`, no overflow exception (`tester.takeException()` is null).
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement. The bar is a white `Material` with radius 40 and shadow, a 16 margin, and a height of 72 plus bottom safe area. The scan button is a 64 circle filled with leaf and leafLight, with the mark icon `Icons.document_scanner_rounded`, raised 18 px above the bar. Each tab page gets bottom padding `PlatNavBar.height` through `MediaQuery` padding, via `extendBody`.
- [ ] **Step 4:** Run `flutter test`. Expected: all pass.
- [ ] **Step 5:** Commit: `feat(app): floating bottom bar with centre scan button`.

### Task 3: Home

**Files:**
- Create: `app/lib/widgets/tool_tile.dart`
- Modify: `app/lib/screens/home_screen.dart` (rewrite the layout; keep `startScan` logic, `ScanTile`, `DemoBanner`, `SupportCallButton`)
- Test: `app/test/home_screen_test.dart`

**Interfaces:**
- Consumes: `pumpApp`, `pumpRouter` (Task 2), `BrandWordmark` (brand.dart).
- Produces: `class ToolTile extends StatelessWidget { ToolTile({required IconData icon, required String label, required Color circleColor, required VoidCallback onTap}); }`. This is a white rounded card with an icon in a coloured circle and a label underneath.
- [ ] **Step 1: Write failing tests** `home_screen_test.dart`:
  - `home shows brand header and three tools`: finds `BrandWordmark`, and the texts 'Check cassava', 'Check maize' and 'Nearby help'.
  - `home has no upgrade prompts`: `find.textContaining(RegExp('upgrade|premium|organisation', caseSensitive: false))` finds nothing.
  - `Check maize starts a maize scan`: with `pumpRouter`, tap 'Check maize' and expect `PhotoGuideScreen`.
  - `recent checks appear when there are scans`: add one `PlantResult` through `scansProvider` and expect the 'Recent checks' title.
  - `fits at 1.5x text`: no overflow.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement the layout from top to bottom:
  - a header row with the wordmark (fontSize 30) and a round settings button;
  - the subline "Works without internet" with a wifi-off icon;
  - a 'Tools' section title, then a row of 3 `ToolTile`s: cassava `Icons.grass_rounded` on leafLight, maize `Icons.agriculture_rounded` on yellow `#FFE07A`, and help `Icons.place_rounded` on light blue `#D6E8FF`;
  - a large green hero card: "Take a clear photo of a sick leaf" on the left, with a "Start" pill button that opens the crop chooser;
  - 'Recent checks' (up to 3 `ScanTile`s);
  - `SupportCallButton`.
- [ ] **Step 4:** Run `flutter test`. Expected: all pass.
- [ ] **Step 5:** Commit: `feat(app): restyled home`.

### Task 4: Settings with the organisations card

**Files:**
- Modify: `app/lib/screens/settings_screen.dart`
- Create: `app/lib/screens/organisations_screen.dart` (placeholder until the paid-tier plan)
- Modify: `app/lib/app.dart` (route `/organisations`)
- Test: `app/test/settings_screen_test.dart`

**Interfaces:**
- Produces: route `/organisations` showing `OrganisationsScreen`. It is a simple page that explains the worker tools: farmer records, scan sync and reports for NGOs, co-ops and agro-dealers, priced in UGX. It says "Sign-in for organisation workers is coming soon." The paid-tier plan replaces this screen.
- [ ] **Step 1: Write failing tests** `settings_screen_test.dart`:
  - `settings shows the organisations card first`: the text 'For organisations' appears above 'Language' (compare `tester.getTopLeft(...).dy`).
  - `card opens the organisations page`: with `pumpRouter(location: '/settings')`, tap 'Learn more' and expect `OrganisationsScreen`.
  - `photo sharing switch saves the choice`: toggling the switch makes `ref.read(settingsProvider)` true.
  - `rows have chevrons`: finds 4 or more `Icons.chevron_right_rounded`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement. Use a large left title 'Settings'. The organisations card has a mint background, the `BrandAssets.mark` image on the left, the title 'For organisations', the text "Farmer records, scan sync and reports for your team", and a pill 'Learn more' button. Below it, one rounded white group of rows, each with a leading icon in a white circle on a mint pad and a trailing chevron: Language (English), Share photos (switch), Check for updates, Delete all my data and About PlatCare. The existing behaviour of each row is kept.
- [ ] **Step 4:** Run `flutter test` and `flutter analyze`. Expected: all pass, no issues.
- [ ] **Step 5:** Commit: `feat(app): restyled settings with organisations card`.

### Task 5: Check on the phone

- [ ] **Step 1:** Build the arm64 release APK (Global Constraints).
- [ ] **Step 2:** Install with `adb -s <phone> install -r` if the phone is connected. Otherwise report the APK path and stop this step.
- [ ] **Step 3:** Launch, then capture Home, the crop chooser, Library and Settings with `adb exec-out screencap -p`. Check visually for: centred content, no overflow, the bar not covering content, and the scan button above the bar.
- [ ] **Step 4:** Fix anything wrong with a test first, then repeat steps 1 to 3.
- [ ] **Step 5:** Commit any fixes. Update `docs/PROGRESS.md` (phone app line: PlatCare brand and restyle).
