# Task UI-03B — Tourist Discovery, Map and Favorites Integration Report

## Outcome

Integrated the compatible tourist discovery presentation in the existing isolated `ui-integration-review` worktree. The incoming visual commit was inspected, not merged or cherry-picked. Destination data continues to use the existing `DestinationRecord` and service contracts. No production CARS provider, routing source, database path, or GPS arrival behavior was activated.

## Worktree and preservation

- Integration worktree: `C:\Users\63910\Capstone_Project\SamalNav-ui-integration`
- Integration branch and HEAD: `ui-integration-review`, `1c8a9ae96bc26e988fcc957e2331cec480902dca`
- Protected original worktree: `C:\Users\63910\Capstone_Project\SamalNav`
- Original branch and HEAD after work: `secondtemppush`, `1c8a9ae96bc26e988fcc957e2331cec480902dca`
- Original worktree status was clean after validation.
- UI-03A changes and its report were preserved in the integration worktree.
- No files were staged or committed. The incoming branch was not changed.
- Flutter dependency resolution changed only line endings in seven generated platform registrant files. Those exact files were normalized back to their pre-test CRLF form. `pubspec.lock` is unchanged.

## Files changed or added

UI-03B changes:

- `lib/screens/tourist_screens/home_page.dart`
- `lib/screens/tourist_screens/favorite_page.dart`
- `lib/screens/tourist_screens/map_page.dart`
- `lib/services/tourist_favorites_repository.dart` (new)
- `test/tourist_favorites_repository_test.dart` (new)
- `test/tourist_discovery_pages_test.dart` (new)
- `docs/TASK_UI_03B_TOURIST_DISCOVERY_INTEGRATION_REPORT.md` (this report)

Preserved UI-03A files include `mainlanding.dart`, `palette.dart`, the shared destination photo resolver/widget, its tests, the hero asset, `pubspec.yaml`, and the UI-03A report. UI-03B added no package dependency, asset, navigation-shell edit, lockfile change, or database change. The existing `assets/images/` declaration is from UI-03A.

## Integrated presentation and behavior

### Home and destination discovery

- Replaced the hard-coded tourist destination catalogue with `DestinationService.getAll()` and the existing `DestinationRecord` model.
- Preserved the destination UUID and source on each presentation object. Only database-source UUIDs can be saved as account favorites. Fallback records remain visibly labeled `OFFLINE LISTING - NOT VERIFIED` and are not represented as verified evidence.
- Kept search by destination name, location, and category, and category browsing. Detail cards use available model fields; absent description, owner, rating, image, and price information is not filled with invented destination facts.
- Existing destination review controls remain in the detail presentation and continue to use `DestinationReviewSection`.
- Home photos use the UI-03A URL resolver and shared photo provider/widget path where the layout supports it. Missing photo URLs do not become destination verification.
- Corrected narrow layouts in the Home header/sections, detail price and Plan action, and the review heading. The Plan action continues to navigate through the existing `/plan` route.
- Removed the hard-coded sample notification list and notification dot. The notification panel now says that delivery is not connected. The display does not claim that package data is available, and does not display simulated current-weather values.

### Favorites

- Added `TouristFavoritesRepository` with an injectable Supabase implementation and test seam.
- Reads are scoped to the authenticated `user_id`. Persisted identity and deletion use destination UUIDs; upsert protects against duplicate `(user_id, destination_id)` rows. Snapshot display text is not treated as identity, and unverified rating/price/image values are not written as authoritative favorite evidence.
- Guest accounts see an account sign-in state; no favorites are loaded or mutated for a guest. Load errors, retry, empty state, category filters, and removal rollback are retained.
- Favorite details join the stored UUID to current database destination records when available. Recently viewed sample entries and fabricated average ratings were removed.
- The old public in-memory `FavoriteItem` helper was retained as a compatibility type for existing callers/tests. Persisted screen records use `TouristFavorite` and UUID identity.

### Map

- Map places are built from actual destination records and keep the destination UUID, supplied coordinates, and available rating state. No name-based coordinate overrides or fabricated pins were introduced.
- Pins are limited to database-source records with usable bounded coordinates. Fallback catalogue entries are not map evidence.
- Device location is requested only after the tourist taps the location control. Denied/unavailable/timeout results are reported without a substitute coordinate, and device location does not change the selected trip origin.
- The existing map display route remains separate from qualified MO-GA route evidence. No Haversine route input, incoming OSRM configuration, incoming `RoutingService`, `TourNavigation` persistence, GPS-proximity completion, or protected-stop advancement was connected.
- Map tile rendering can be disabled through a page test parameter so tests do not contact external tile services.

## Screen-to-contract mapping

| Screen | Visual component | Existing model/service | Authorization boundary | Test evidence |
|---|---|---|---|---|
| Tourist Home | Responsive discovery cards, search, categories, detail sheet, review section | `DestinationRecord`, `DestinationService`, `DestinationReviewSection`, `TouristFavoritesRepository` | Public destination display fields only; database UUID required for persisted favorite; fallback records visibly unverified | Home at 360/390/768/1280/1440 px; search; detail content and `/plan` route; loading failure; fallback labeling; existing destination/review/planning tests |
| Favorites | Responsive UUID-backed cards, filters, detail, remove/retry/empty states | `TouristFavorite`, `TouristFavoritesRepository`, `DestinationService` | Current authenticated account only; guest state prevents account data access; destination UUID is identity | Mocked repository account filters/upsert/delete tests; page UUID removal, guest state, and empty state; destination/review regressions |
| Map | Map canvas, destination markers, search/control deck, explicit location action | `DestinationRecord`, `MapPlace`, existing `AppState`, explicit location loader | Database record plus usable coordinates required for pins; device location is explicit and separate from trip origin; no arrival completion | UUID/coordinate preservation; no location request on load; unavailable/denied location responses; full CARS/planning regression suite |

## Incoming visual features deferred

The incoming tourist navigation deck and route/GPS components were inspected but not imported. They combine presentation with persistence, routing, or proximity-based completion that is outside this task's authorization. A future presentation-only route overlay can be evaluated after an approved itinerary/route data contract exists. Any future completion behavior must remain based on the approved tourist-reported completion process and protected-stop rules.

`MainNavigation` was not modified: the existing Tourist tabs/routes and role/auth routing remain the navigation source. The incoming navigation visibility behavior was not needed for the discovery presentation and was not transplanted.

## Sample data, weather, assets and dependencies

- Home sample notifications, simulated weather, and unsupported tour-package claims were replaced with explicit unavailable states. No notification delivery or weather provider was added.
- No hard-coded incoming destination catalogue, recently viewed history, destination gallery relation, or external scraping was added.
- No new UI-03B asset or package dependency was added. The UI-03A hero image remains isolated in the worktree; its source redistribution/license status still needs verification before publication.
- Map tiles remain a map-display service and do not qualify route distance/time or CARS weather evidence.

## Validation

Commands were run from the integration worktree with telemetry suppression where supported.

| Check | Result |
|---|---|
| Focused discovery pages: `flutter --suppress-analytics test test/tourist_discovery_pages_test.dart` | **Passed**, exit 0; 11 tests |
| Directly affected destination/review/navigation/auth/planning regressions (20 listed test files) | **Passed**, exit 0; 106 tests |
| Full final tree: `flutter --suppress-analytics test --machine` | **Passed**, exit 0; `done.success=true`, 70 suites, 630 visible successes, 76 hidden successful runner events, 706 successful test events total, 0 failures, 0 skips |
| Scoped Dart format check: `dart --suppress-analytics format --set-exit-if-changed` on the 12 changed Dart files | **Passed**, exit 0; 12 files checked, 0 changed |
| Flutter analysis: `flutter --suppress-analytics analyze --no-pub` | **Completed with informational findings**, exit 1; 0 errors, 0 warnings, 9 info lints. All 9 are existing `curly_braces_in_flow_control_structures` findings in untouched transport/establishment files; no analyzer findings remain in changed files. UI-03A recorded the same 9 findings. |
| `git diff --check` | **Passed**, exit 0 |

The final full-suite counts include the two UI-03B test files; compared with UI-03A, the tree has two additional test suites and 15 additional visible passing tests. The hidden successful runner count rose from 74 to 76. No production Supabase calls were used by the added tests.

## Remaining limitations

- The incoming image licensing limitation documented by UI-03A remains unresolved.
- The app still has no connected notification delivery or tour-package source, and no current-weather provider was added.
- Map display tiles and markers do not establish qualified road-route distances, travel times, or destination/date-specific weather evidence.
- Incoming persistent tour navigation and GPS arrival/completion remain deferred.
- Flutter analysis exits 1 because the repository's 9 existing informational lints remain; there are no errors or warnings and no new findings in changed files.

## Final preservation check

The original repository remains clean on `secondtemppush` at `1c8a9ae96bc26e988fcc957e2331cec480902dca`. The integration branch remains `ui-integration-review` at the same checkpoint. UI-03A and UI-03B changes remain uncommitted and isolated in the integration worktree.

