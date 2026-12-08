# Task 101F — CARS Final Integration Validation and Closure Report

**Project:** SAMAL NAV  
**Date:** 8 December 2026 (Asia/Manila)  
**Status:** Local CARS implementation closed against the owner-approved operational contract. Production recommendations remain unavailable.  
**Evidence boundary:** Synthetic fixtures and local tests establish code behavior only; they are not Samal destination recommendations or production-data qualification.

## 1. Closure decision

The local CARS implementation phase is **closed**. The integrated provider can qualify evidence, apply the six owner-approved operational scoring rules, compute the fixed weighted sum, keep eligibility separate, rank complete candidates, and fail closed for incomplete evidence. The System-Generated Planning workflow can pass a tourist-reviewed selection into the common itinerary draft and its existing reservation-free MO-GA handoff. Manual Selection and Circuit-Based Planning remain independent of CARS.

This is not production readiness or adviser/researcher academic validation. `PlanPage` and `SystemGeneratedPlanningPage` still default to `UnavailableCarsRecommendationProvider`. No production evidence source, scoring policy, credential, endpoint, migration deployment, or remote database operation was introduced. The requirements for production use are recorded in §10, and unresolved academic/project decisions are in §11. They do not block this local closure because Task 65 records the operational rules as project-owner-approved while explicitly leaving academic validation separate.

No local CARS defect requiring a source correction was found. Task 101E did not have a separate report file, so its inspected implementation and test evidence are consolidated here.

## 2. Evidence reviewed

Inspected the live source and tests, together with Tasks 42, 44, 64, 65, 80, 98, 99, and the available 101A–101D implementation reports. The Task 98/99 MAIN facts below are identified as owner-supplied historical evidence in those reports; no MAIN or Supabase access was performed for Task 101F.

The application integration consists of:

- `CarsAssessmentInputPreparer` and `CarsCriterionScoringPolicyApplier` for typed inputs and fail-closed evidence/scoring boundaries.
- `CarsInterestActivityRecommendationAssessmentSource`, the versioned crosswalk, activity retriever, matcher, and scorer.
- `CarsRatingBudgetTimeRecommendationAssessmentSource` and `CarsOwnerOperationalScoringPolicy` for the rating, budget, available-time, distance, and weather score paths.
- `CarsWeatherEvidenceAdapter` and `CarsOsrmCandidateRouteEvidenceAdapter`, which decorate an assessment source and preserve candidate-specific evidence and provenance.
- `PreparedCarsRecommendationProvider`, `CarsRecommendationEngine`, and the existing provider injection point in System-Generated Planning.
- The common `ItineraryDraft` and draft builders/review UI. These retain the trip, selected destination IDs, CARS run reference, and Pre-Booked entries.

No second ranker or planning method was added.

## 3. Shared mathematical contract verification

The operational weighted-sum result is:

`RS(d) = Σᵢ wᵢ × Sᵢ(d)`

| Criterion | Weight |
|---|---:|
| Interest and Activity Match | 0.1548 |
| Public Destination Rating | 0.1718 |
| Weather Suitability | 0.1695 |
| Budget Compatibility | 0.1785 |
| Travel Distance Suitability | 0.1627 |
| Available Travel-Time Compatibility | 0.1627 |
| **Sum** | **1.0000** |

Verified in `CarsWeightProfile.operationalOwnerApproved` and engine tests:

- Exactly the six listed criteria are required.
- Shared criterion scores and aggregate scores are finite values in `[0,1]`.
- The weight validator requires the exact six-key map, finite nonnegative weights, and a sum within its small floating-point tolerance; it does not normalize invalid weights.
- A qualified zero is retained as zero. A missing or invalid score is not replaced with zero.
- A candidate cannot receive a numeric recommendation score unless all six criterion scores are present. Weights are not redistributed.
- The engine sums full-precision contributions; tie-breaking is deterministic by destination ID then name. The UI converts to percentages only for display.
- Eligibility is evaluated separately before scoring. A low or zero score does not itself make an otherwise eligible destination ineligible.
- The fixed vector is **owner-approved for operational use**. Its survey derivation and academic validation remain unverified/pending; the code labels that academic-validation state rather than claiming statistical revalidation.
- Isolated provisional scorer APIs also use `[0,1]` in the current tree. They remain individually qualified and policy/evidence guarded; the old `[0,100]` contract is not used by the shared engine.

`UnavailableCarsRecommendationProvider` remains the production default. Operational weights and score rules are used only by an explicitly constructed/injected provider.

## 4. Six-criterion verification and manuscript traceability

The operational score rules below come from Task 65 and the corresponding owner decisions in Task 64. They are not adviser/researcher academic approval. Each test fixture uses synthetic records and policy/catalog adapters.

| Criterion | Manuscript basis | Operational rule implemented | Evidence qualification and implementation | Supporting tests / remaining production prerequisite |
|---|---|---|---|---|
| Interest and Activity Match | Table 6 is qualitative; Equation (1) names the criterion but does not give a numeric match function. | `matchedDistinctPreferences / totalDistinctPreferences`; distinct duplicate preferences count once. Explicit confirmed no-preference is `1.0`; a complete supported no-match is `0.0`. | Canonical category UUIDs, a versioned approved crosswalk, confirmed profile state, and a complete destination-related active-and-published activity retrieval are checked by the source/matcher/scorer. Unknown/unmapped preference, unknown publication, wrong relationship, incomplete retrieval, or absent confirmation is insufficient evidence. Provenance includes mapping, activity, pagination, confirmation, and assessment data. | `cars_interest_activity_recommendation_source_test.dart`, `cars_interest_activity_evidence_infrastructure_test.dart`, matcher/scorer tests. Production selected-preference confirmation, complete category UUID mapping, approved crosswalk entries, and authoritative activity publication/pagination source remain absent/unverified. |
| Public Destination Rating | Table 6 and Equation (1) define a public rating criterion; the manuscript does not define a raw scale or normalization. | `rating / 5`, after qualification. | Requires a database-sourced, available, explicitly verified rating in `[0,5]`, the caller-configured single source identifier, nonempty provenance/retrieval/fresh-until values, and age no greater than 90 days. A source-confirmed zero is allowed; fallback/default-like zero is not proof of a rating. | `cars_rating_budget_time_recommendation_adapter_test.dart`, `cars_provisional_public_rating_scorer_test.dart`, assessment-preparer tests. MAIN report shows source/verification/freshness absent and stored zero values inconsistent with review averages; a production authoritative source and data semantics are unresolved. |
| Weather Suitability | Table 6 qualitatively describes current/forecast weather suitability; no CARS numeric function appears in the manuscript. | Classify each applicable activity as Suitable `1.0`, Caution `0.5`, or Unsuitable `0.0`; average applicable qualified activity values. | Requires destination-specific forecast evidence covering an explicit Asia/Manila visit window and complete active/published activity evidence with approved, current, activity-specific weather requirements. The forecast location/time qualification and classification policy are injected; missing/incomplete evidence is not scored as unsuitable. Severe-weather restriction remains separate; WRS is not reused. | `cars_weather_osrm_evidence_adapter_test.dart`, `cars_provisional_weather_suitability_scorer_test.dart`, destination weather adapter tests. Production activity-weather catalog, forecast qualification/freshness policy, OpenWeatherMap credential/configuration, and safety evidence remain unconfigured/unverified. |
| Budget Compatibility | Table 6 describes destination-cost compatibility. MO-GA Equation (8) is a separate itinerary-level budget penalty and does not define this CARS score. | Verified free mandatory cost gives `1.0`; otherwise `min(1, perPersonVisitBudget / mandatoryPerPersonVisitCost)`. PHP only under the current operational rule. | Requires a distinct per-person destination-visit budget plus complete, verified, fresh mandatory-price evidence with compatible PHP currency and cost basis. Package inclusion and group allocation need explicit supporting terms/group size. Optional components are excluded. Missing/incompatible cost is not free. | `cars_budget_assessment_test.dart`, budget scorer tests, `cars_rating_budget_time_recommendation_adapter_test.dart`. No production cost source/provenance or separate per-person visit-budget input is established; historical MAIN cost rows lack basis/currency/verification/completeness evidence. |
| Travel Distance Suitability | Equation (2) gives `1 − d/D_max` when `d ≤ D_max`, otherwise zero; its prose identifies road-network distance and preferred maximum distance. | `max(0, 1 − qualifiedRoadDistanceKm / DmaxKm)`. | Requires qualified OSRM road-route evidence matched to candidate, selected origin, destination endpoint, travel mode/profile, date, units, source and retrieval/freshness policy, plus explicit positive finite `DmaxKm`. Geometry/Haversine is not used as road distance. Score zero affects ranking only. | `cars_weather_osrm_evidence_adapter_test.dart`, `cars_provisional_travel_distance_scorer_test.dart`, OSRM routing-provider tests. Production endpoint, supported profile map, freshness policy, and explicit user `DmaxKm` input/configuration remain deployment prerequisites. |
| Available Travel-Time Compatibility | Criterion text is inconsistent (“Preferred Travel Time” versus “Available Travel Time Compatibility”); the manuscript gives no numeric time formula. | `min(1, availableMinutes / (oneWayRouteDurationMinutes + verifiedVisitDurationMinutes))`. | Requires a selected explicit visit day/date, that day’s explicit available-time allocation, candidate-matched qualified one-way route duration, and qualified visit duration. Minutes are normalized consistently. No return leg, arbitrary buffer, carryover, even multi-day allocation, meals, or waiting are inferred. | `cars_rating_budget_time_recommendation_adapter_test.dart`, available-time scorer tests, OSRM adapter tests, assessment-preparer tests. Production visit-duration provenance and explicit time allocation for the destination/day remain data-source prerequisites. |

The manuscript-to-implementation traceability table above preserves manuscript gaps: Task 65 supplies the operational target where the manuscript only gives qualitative definitions or illustrative normalized values. MO-GA equations and Dynamic Self-Healing/WRS decisions are outside this CARS closure and remain separate work.

## 5. Independent arithmetic and actual provider output

The calculations below were recomputed directly from the Task 65 weights and synthetic test inputs, independently of the ranker. Each observed score/ranking is asserted against the output of `PreparedCarsRecommendationProvider` using `CarsOwnerOperationalScoringPolicy`, not a fake provider returning an already-ranked result. All IDs, source references, prices, ratings, route values, forecast records, classifications, and policies are synthetic test fixtures.

### Example 1 — Two complete candidates, a genuine zero, and insufficient evidence

Source: `cars_rating_budget_time_recommendation_adapter_test.dart`, “Task 101C adapters feed all six qualified criteria through the existing provider.”

| Candidate | Synthetic raw inputs and evidence status | Six normalized scores | Weighted contributions in criterion order | Independently calculated score | Actual provider output |
|---|---|---|---|---:|---|
| `destination-b` | Confirmed single preference matched; verified rating `5/5`; suitable activity weather; PHP 100/person budget vs synthetic mandatory PHP 100/group for group of 2 (= PHP 50/person); qualified route 2 km with `Dmax=10 km`; available 60 min vs route 30 + visit 30 min. All synthetic evidence passes the injected policies. | `[1, 1, 1, 1, 0.8, 1]` | `[0.154800, 0.171800, 0.169500, 0.178500, 0.130160, 0.162700]` | `0.967460` | Ranked first at `0.96746`. |
| `destination-a` | Confirmed single preference matched; verified rating `4/5`; synthetic activity classification Unsuitable; PHP 25/person vs PHP 50/person mandatory cost; route 5 km of 10 km; available 30 min vs 30 min route + 30 min visit. All evidence except no missing inputs is qualified; weather is a genuine zero. | `[1, 0.8, 0, 0.5, 0.5, 0.5]` | `[0.154800, 0.137440, 0.000000, 0.089250, 0.081350, 0.081350]` | `0.544190` | Ranked second at `0.54419`; the weather zero remains a valid score. |
| `destination-no-rating` | Rating absent; therefore one required criterion is unavailable even though the fixture supplies other evidence. | No complete six-score vector. | None. | No numeric score. | Excluded as `insufficientData`; not treated as rating zero. |

Independent arithmetic: candidate B contributions sum to `0.967460`; candidate A contributions sum to `0.544190`. Observed order is B, A, then the unavailable candidate in `ranking.excluded`.

### Example 2 — Weather/OSRM decorated provider, incomplete candidate fails closed

Source: `cars_weather_osrm_evidence_adapter_test.dart`, “complete synthetic CARS run ranks only the candidate with all evidence.”

For synthetic UUID `123e4567-e89b-42d3-a456-426614174000`, the qualified inputs are confirmed no-preference (`1.0`); verified rating `4/5` (`0.8`); a complete forecast and test-injected Caution classification (`0.5`); verified PHP 100/person budget against PHP 50/person mandatory admission (`1.0`); OSRM test response 4.5 km with `Dmax=10 km` (`0.55`); and explicit day allocation 240 minutes against route 20 + visit 45 minutes (`1.0`, capped). The source, forecast, route response, weather requirement, freshness policy, and inputs are synthetic and do not establish provider production authority.

| Criterion | Score | Weight | Contribution |
|---|---:|---:|---:|
| Interest and Activity Match | 1.0 | 0.1548 | 0.154800 |
| Public Destination Rating | 0.8 | 0.1718 | 0.137440 |
| Weather Suitability | 0.5 | 0.1695 | 0.084750 |
| Budget Compatibility | 1.0 | 0.1785 | 0.178500 |
| Travel Distance Suitability | 0.55 | 0.1627 | 0.089485 |
| Available Travel-Time Compatibility | 1.0 | 0.1627 | 0.162700 |
| **Total** |  | **1.0000** | **0.807675** |

Observed provider output is `0.807675`, ranked for the candidate. The second candidate is excluded as `insufficientData` because its activity-specific weather requirement is missing; the provider assigns it no numeric result. The matching assertions also verify that one OSRM result supplies both distance and time evidence.

### Eligibility gate check

`cars_recommendation_provider_test.dart` supplies an otherwise scoreable synthetic candidate with an unaccepted/pending approval status. The actual prepared provider returns `ineligible`, no score, and does not invoke the scoring policy. Thus hard eligibility is not encoded as a criterion score. Together the tests demonstrate complete scores, a genuine zero, missing evidence, and ineligibility with no fabricated numeric recommendation.

## 6. Integrated tourist workflow verification

The Task 101E test `injected integrated CARS pipeline reaches the shared itinerary review` in `system_generated_cars_workflow_integration_test.dart` exercises:

1. Trip configuration and explicit selected origin/mode reach the injected provider.
2. A typed synthetic assessment source provides destination, confirmation, rating, weather, budget, route, daily availability, and visit-duration evidence.
3. The real `PreparedCarsRecommendationProvider.withOperationalWeights` and shared engine create the ranking; the test injects a test-only policy and does not call a fake provider that returns precomputed ranking output.
4. The CARS review shows suitability percentage separately from public star rating and lets the tourist select the destination.
5. The selected UUID, trip configuration, CARS run reference, and Pre-Booked list are retained in the shared System-Generated draft.
6. The unoptimized draft is reviewed, then the existing reservation-free MO-GA handoff is exercised. The optimized proposal remains subject to its existing review/acceptance controls.

`system_generated_planning_page_test.dart` also verifies provider-to-review behavior, run-status presentation, duplicate request prevention, sanitized errors, and discarding a stale asynchronous result after trip context changes. A provider-specific test confirms a context change resets affected results. `cars_recommendation_review_page_test.dart` covers selection and explicit day assignment for each selected destination.

No synthetic scoring policy or evidence source is wired into ordinary-user defaults.

## 7. Planning-method independence

| Planning method | Verified behavior | Evidence |
|---|---|---|
| Manual Selection | Tourist selects destinations directly; the workflow uses the common draft and existing MO-GA adapter without invoking CARS. | `manual_selection_workflow_test.dart`, `manual_selection_moga_adapter_test.dart`, planning page tests. |
| Circuit-Based Planning | Tourist selects/combines/customizes geographic circuit destination groups; circuit membership does not impose visit order. The draft uses the shared model and optimization guard without invoking CARS. | `circuit_based_planning_page_test.dart`, `circuit_planning_draft_builder_test.dart`, circuit repository/management tests. |
| System-Generated Planning | Uses only its injected recommendation-provider boundary, presents the ranked recommendations, and transfers tourist-selected destination IDs into the common draft. | System-generated page, draft builder/review, CARS review, and integrated workflow tests. |

No fourth planning method was added. `PlanPage` still defaults to the unavailable provider for the System-Generated path.

## 8. Pre-Booked boundary and MO-GA handoff

The common itinerary model carries a list of local tourist-entered Pre-Booked arrangements. The inspected System-Generated and Circuit-Based draft paths pass that list into the shared draft. The model preserves arrangement identity and created/updated timestamps when edited, and the UI/model tests exercise multiple records, directory snapshots, off-directory entries, dates/times, and local add/edit/remove behavior. These records are not CARS recommendations and do not receive criterion scores.

The current optimizer does not model reservation windows. The System-Generated draft review displays retained arrangements and blocks optimization for a reservation-bearing draft; the Circuit-Based page disables its optimize action in that case; the existing optimizer adapter rejects reservation-bearing drafts. Reservation-free drafts still reach the existing MO-GA review flow. Tests include `system_generated_draft_review_page_test.dart`’s reservation guard and `circuit_planning_draft_builder_test.dart`’s preservation/guard test, plus the Pre-Booked model/page/integration suites.

This verifies preservation/guard boundaries only. It does not implement reservation-aware MO-GA, booking, payment, cancellation, or external-provider confirmation.

## 9. Validation on the final source tree

### Full suite

Command:

```text
flutter --suppress-analytics test --reporter=json
```

**Passed**, exit code `0`; JSON summary reported `526` visible test successes, `63` hidden runner `testDone` events, zero visible failures, and runner `done.success = true`. The visible success count equals the Task 101E baseline of 526. The complete suite was unfiltered and included all criterion, adapter, provider, planning, Pre-Booked, draft, manual/circuit, OSRM, and MO-GA handoff tests.

The directly relevant test inventory contained 39 files:

```text
test/cars_assessment_input_preparer_test.dart
test/cars_budget_assessment_test.dart
test/cars_destination_weather_evidence_adapter_test.dart
test/cars_engine_test.dart
test/cars_interest_activity_evidence_infrastructure_test.dart
test/cars_interest_activity_matcher_test.dart
test/cars_interest_activity_recommendation_source_test.dart
test/cars_interest_activity_scorer_test.dart
test/cars_profile_preference_evidence_adapter_test.dart
test/cars_provisional_available_time_scorer_test.dart
test/cars_provisional_budget_compatibility_scorer_test.dart
test/cars_provisional_public_rating_scorer_test.dart
test/cars_provisional_travel_distance_scorer_test.dart
test/cars_provisional_weather_suitability_scorer_test.dart
test/cars_rating_budget_time_recommendation_adapter_test.dart
test/cars_recommendation_provider_test.dart
test/cars_recommendation_review_page_test.dart
test/cars_travel_assessment_test.dart
test/cars_weather_osrm_evidence_adapter_test.dart
test/circuit_based_planning_page_test.dart
test/circuit_planning_draft_builder_test.dart
test/itinerary_draft_repository_test.dart
test/itinerary_draft_test.dart
test/local_itinerary_draft_store_test.dart
test/local_itinerary_draft_ui_test.dart
test/manual_selection_moga_adapter_test.dart
test/manual_selection_workflow_test.dart
test/moga_engine_test.dart
test/osrm_travel_routing_provider_test.dart
test/pre_booked_establishment_integration_test.dart
test/pre_booked_reservation_test.dart
test/pre_booked_reservations_page_test.dart
test/supabase_tourism_circuit_repository_test.dart
test/system_generated_cars_workflow_integration_test.dart
test/system_generated_draft_builder_test.dart
test/system_generated_draft_review_page_test.dart
test/system_generated_planning_page_test.dart
test/tourism_circuit_management_page_test.dart
test/tourism_circuit_repository_test.dart
```

### Format, analysis, whitespace

- **Dart format check — Passed**, exit `0`: `dart --suppress-analytics format --set-exit-if-changed $files`, where `$files` was the 75 Dart files matching CARS, OSRM, System-Generated, Manual, Circuit, Pre-Booked, or itinerary-draft scope and explicitly excluding MO-GA. `Formatted 75 files (0 changed)`.
- **Flutter analysis — Completed with informational findings**, exit `1`: `flutter --suppress-analytics analyze --no-pub`. Nine `info`-level `curly_braces_in_flow_control_structures` lints remain in `lib/models/transport_catalog.dart:474`, four locations in `lib/screens/establishment_owner_screens/establishment_dashboard.dart`, and four locations in `lib/services/establishment_dashboard.dart`. There were zero warnings and zero errors; no CARS/workflow file was reported.
- **Whitespace — Passed**, exit `0`: `git diff --check`. Git printed line-ending normalization notices for existing modified files; no whitespace errors were reported.

### Validation scope note

An initial broad formatter selector unintentionally included the otherwise clean `lib/algorithms/moga_engine.dart` and `test/moga_engine_test.dart`. I restored only those two tool-generated formatting changes because both were clean at the start of this task; final `git status` contains no changes to either. I reran format with MO-GA explicitly excluded, reran the full suite against the final tree, reran analysis after restoration, and reran `git diff --check`. No MO-GA change remains.

## 10. Consolidated production activation checklist

Task 98/99 values below are historical owner-supplied MAIN evidence as summarized in Task 99; they were not retrieved or revalidated during this task. Every item blocks production activation only; none prevents local development or the local closure above.

| Area / requirement | Current evidence and implementation support | Remaining action and authority | Effect |
|---|---|---|---|
| **A. Tourist preference evidence** — protected confirmation, canonical preference UUIDs, explicit no-preference, preserve legacy values | Local profile/source code preserves preference confirmation and distinguishes explicit confirmed no-preference from missing/unconfirmed. Task 99 reports seven rows, six empty arrays, one legacy non-UUID array, all confirmations false, no UUID matches. Task 101B reports selected-preference confirmation is not currently available through the protected no-preference RPC path. | Establish secure owner-approved selected-preference confirmation; verify canonical UUID catalog and preference records; preserve legacy strings without conversion. Requires database/security owner and application owner. | Production-only block. |
| **B. Destination/activity evidence** — category coverage, crosswalk, publication, complete retrieval, eligibility | Injected versioned crosswalk and paginated activity-source interfaces enforce exact identity, explicit approval, active/published state, destination relationship, and retrieval completeness. Task 99 reports 31 destinations (7 with category UUIDs, 24 without), 20 active activities across six observed codes, and no publication evidence. | Verify deployed catalog/relationships, approve concrete crosswalk pairs, establish authoritative publication fields and complete pagination under application role, and approve hard eligibility status values/source. No similar-label inference. Requires data owner and relevant researcher/owner approval. | Production-only block. |
| **C. Rating evidence** — source, verification, scale, provenance, freshness | Runtime requires one configured source, verified `[0,5]` data, provenance, and ≤90-day age. Task 99 reports 14 reviews across seven destinations; their stored values are zero despite 4.0–5.0 review averages, while 24 other ratings 4.1–4.8 have no review rows; source/verification/freshness fields absent. | Identify and configure one authoritative, comparable public source; resolve stored rating semantics and zero/default distinction; establish service credentials and evidence refresh. Researcher/adviser academic validation remains separate. | Production-only block. |
| **D. Budget evidence** — mandatory completeness, PHP, pricing basis, packages, per-person budget | Typed evidence assessor/scorer checks mandatory cost coverage, PHP compatibility, explicit cost units and group allocation terms, package inclusion, verification, source and freshness. | Add a qualified source for mandatory destination costs and explicit per-person visit-budget input; verify all component coverage and package terms. Do not reinterpret whole-trip total/group budgets or missing zero as free. Requires data/product owner. | Production-only block. |
| **E. Weather evidence** — activity-specific requirements, forecast configuration/coverage/freshness, safety | Adapter requires a destination forecast, explicit visit window, complete published activities, approved current activity-specific requirements, and injected location/window/freshness/classification policies. Test OpenWeatherMap credentials are synthetic and test-scoped. | Establish governed activity-weather requirement catalog, source and freshness/forecast qualification policy; configure and secure production OpenWeatherMap access; define separate severe-weather evidence. Requires data provider and owner authorization. | Production-only block. |
| **F. Routing evidence** — OSRM endpoint/profile, freshness, Dmax, failure, ferry | OSRM adapter checks source/provider, endpoint/profile, mode, origin/destination, candidate/date, units, freshness and provenance; shares one qualified route across distance/time. No geometry fallback exists. | Approve/host the endpoint; map supported travel modes to profiles; choose route freshness policy and explicit positive tourist `DmaxKm`; verify error handling, origin/mode invalidation, maritime/ferry crossing evidence. No public demo endpoint or fabricated crossing. Requires provider/owner authorization. | Production-only block. |
| **G. Available time** — visit duration, day assignment, route duration, explicit allowance | Scorer requires explicit day-bound allocation, qualified route duration, and qualified visit duration, with minute conversion and the owner formula. | Establish authoritative visit-duration source/provenance and explicit visit-day/time input in the production evidence source. Keep multi-day boundaries explicit; do not divide trip time or infer carryover. Requires data/product owner. | Production-only block. |
| **H. Deployment/security** — migrations, database/API compatibility, auth/runtime config, production evidence/policy, activation, post-deploy, backup/rollback | Task 98/99 report MAIN is PostgreSQL 17.11 and owner-supplied security/catalog concerns; Task 100E integration SQL/migration/tests are local non-production artifacts only. Task 99 reports effective role/profile/security concerns and migration-history uncertainty. The default provider is unavailable. | Resolve the Task 99/100E security and migration prerequisites against owner-approved evidence; verify exact target PostgreSQL/PostgREST compatibility, auth/RLS/runtime configuration, production source qualification and policy assembly; prepare backup/rollback and a separately authorized post-deployment verification. Do not replay migration 007 or repair migration history without separate authorization. | Production-only block. No deployment/database work was done here. |

## 11. Consolidated unresolved decision register

These entries do not undo Task 65 owner-approved operational rules. They capture open academic validation, authoritative production evidence, or deployment authorization. Task 44 remains an unanswered adviser sheet.

| ID | Unresolved decision or evidence | Authority needed | Blocks local closure? | Blocks production activation? |
|---|---|---|---:|---:|
| 101F-D1 | Academic validation of the reported survey weight derivation/sample and the manuscript’s alignment with the operational `[0,1]` weighted-sum model. The operational vector and scale are owner-approved; no adviser/researcher sign-off is recorded. | Adviser/researcher; later manuscript task if changes are approved. | No | Does not alone block operational deployment once separate policy approval is accepted; academic publication claims remain blocked. |
| 101F-D2 | Selected preference confirmation security contract and canonical category/preference UUID mapping, including verified destination category coverage. Preserve legacy values. | Data/security owner and application owner; mapping review authority. | No | Yes |
| 101F-D3 | Authoritative published activity catalog and complete retrieval/pagination behavior; approve actual crosswalk entries (none are inferred by the implementation). | Deployed data owner and mapping approver. | No | Yes |
| 101F-D4 | Single authoritative rating source and interpretation of historical zeros, with scale/provenance/refresh contract. Operational `/5` and 90-day age rule are owner-approved, not adviser-approved. | Rating data owner/provider; adviser/researcher for academic method. | No | Yes |
| 101F-D5 | Approved activity-weather requirement catalog and production location/time coverage, freshness and forecast configuration. The owner score categories/formula are established; authoritative requirements/data are not. | Weather/activity data owner and service owner. | No | Yes |
| 101F-D6 | Complete verified mandatory-price evidence and explicit per-person destination-visit budget input, with PHP and package/group basis support. The operational formula is owner-approved; production source/input is not present. | Cost data owner and product owner. | No | Yes |
| 101F-D7 | Production OSRM endpoint, supported profiles, route freshness policy, and user-supplied `DmaxKm` capture; maritime crossing evidence is not supplied by road OSRM. | Routing provider and product owner. | No | Yes |
| 101F-D8 | Verified production visit-duration source and explicit per-day time allocation. The Task 65 formula is implemented; evidence is not production-qualified. | Duration data owner and product owner. | No | Yes |
| 101F-D9 | Deployment/security closure and explicit authorization to assemble/activate a production provider after evidence prerequisites pass. | Database/security and deployment owners; explicit activation authority. | No | Yes |

The open MO-GA scalar/Pareto and Equation (4) academic-intent questions, Dynamic Self-Healing weather risk equation and boundary, and Pre-Booked optimizer constraints remain outside this CARS register and should remain separate. This report does not resolve them.

## 12. Files and operations

**File created:** `docs/TASK_101F_CARS_FINAL_INTEGRATION_VALIDATION_AND_CLOSURE_REPORT.md`.

No source, test, manuscript, schema, migration, configuration, production data, or other documentation file was changed for Task 101F. No remote Supabase/MAIN access, production write, deployment, `db push`, migration-history repair, migration 007 rerun, credential setup, provider activation, branch change, reset, clean, stash, stage, commit, or push occurred. Existing modifications and untracked files were preserved; `.mvn/` was not recreated.

**Proceed to Task 102:** Yes, the local CARS phase is closed and the next planned development phase may address reservation-aware MO-GA under its own authorization and constraints. Do not infer production readiness from this closure or the synthetic fixtures.
