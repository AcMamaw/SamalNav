# Task 102B — MO-GA Qualified Routing and Optimization Input Report

**Project:** SAMAL NAV
**Date:** 8 December 2026 (Asia/Manila)
**Status:** Local route/input foundation implemented and regression-validated. The existing MO-GA engine remains unchanged; production routing and reservation-bearing optimization remain disabled/guarded.

## 1. Approved decision record

The 14 project-owner-approved target decisions are recorded in [`TASK_102_MOGA_APPROVED_MATHEMATICAL_AND_TECHNICAL_DECISIONS.md`](TASK_102_MOGA_APPROVED_MATHEMATICAL_AND_TECHNICAL_DECISIONS.md). Owner approval is explicitly distinguished from pending adviser/researcher academic review. Task 42 now links the historical MOGA/route/commitment recommendations to that target record without deleting prior evidence or treating the new math as academically approved.

Equation (4) remains historically recorded as visually recovered by Task 43:

`F = [1/(α·D_norm + β·T_norm)] · P_budget · P_time`

The target model replaces scalar Equations (3)/(4) with the approved Pareto approach, subject to academic review. The printed equation was not changed or silently corrected. Its original academic intent remains unresolved.

## 2. Existing routing reused

The implementation reuses [`TravelRoutingProvider`](../lib/algorithms/cars_travel_assessment.dart), `TravelRouteRequest`, `TravelRouteResult`, and `TravelRouteEstimate`, together with [`OsrmTravelRoutingProvider`](../lib/algorithms/osrm_travel_routing_provider.dart)'s explicit endpoint/profile configuration. Freshness uses the existing injected `CarsRouteFreshnessQualificationPolicy` from the Task 101D CARS/OSRM evidence adapter. No second HTTP client, OSRM implementation, endpoint, or travel-mode map was added.

The route foundation is isolated in [`prepared_moga_route_input.dart`](../lib/algorithms/prepared_moga_route_input.dart). It is not connected to `MogaEngine`, a planner default, CARS scoring, or a production route service.

## 3. Directed route matrix and qualification

Each matrix key is an ordered stable-identity pair plus itinerary date and travel mode, so identical endpoints on different days do not share date-dependent evidence. Its evidence stores both typed endpoints and coordinates, optional destination UUID, provider identity/endpoint/profile, distance in km, duration in minutes, retrieval and assessment timestamps, freshness-policy identity, source, status, and diagnostic reason. Off-directory, supplied-origin, and commitment endpoints use explicit caller-provided identities; the module invents no UUIDs.

Accepted values require an available provider result and exact ordered coordinate, destination, mode, date, provider, endpoint-base, profile, and source agreement. Numeric values must be finite and nonnegative; retrieval cannot be in the future; a freshness limit and the injected freshness policy must qualify the result. Zero is retained if qualified. Stale, invalid, mismatched, unsupported, missing, provider-failed, and unavailable-route states carry no numeric route values. A provider `NoRoute` result is not treated as proof of physical impossibility. A required transfer is represented as unsupported without making a land-route request for that segment; a separate transfer-evidence source is not implemented.

There is no geometry, Haversine, average-speed, return-leg, or symmetric-value fallback. The route contract uses typed units already established by `TravelRouteEstimate` and the existing OSRM adapter's meters-to-km and seconds-to-minutes conversion. The existing CARS routing consumer and its evidence tests were not changed.

## 4. Matrix preparation, reuse, and invalidation

`requiredRouteLegsForAssignedDays` prepares origin-to-each-candidate and all ordered destination-to-destination legs within each supplied day. It does not add a self-leg or return-to-origin leg and does not invent origins. Multi-day origins are supplied per day; absent origins remain absent and make a nonempty candidate evaluation indeterminate through diagnostics.

Requests are deduplicated by ordered endpoint identity. Preparation is outside genetic evaluation and uses a bounded batch size, defaulting to sequential requests; this is local concurrency control, not an asserted production rate limit. `PreparedRouteMatrix` is assessment-local; no persistent cache exists. Route keys/evidence retain endpoint identity and coordinates and the route context retains date, mode, provider endpoint, profile, and freshness policy. Evaluation verifies the present endpoint identity and coordinates. `PreparedRouteMatrixSession` rejects any late preparation superseded by a newer assessment. A caller must assign a new assessment-context identity when its route context changes.

The matrix can include explicitly requested commitment endpoints as evidence. It does not assign commitments to days or make them ordinary destination genes. Commitment scheduling and reservation-bearing optimization remain guarded.

## 5. Prepared optimizer input and evaluation boundary

`PreparedMogaOptimizationInput.fromDraft` preserves draft ID, planning method, selected destination UUIDs, input selection order, explicit day assignment, trip configuration, selected trip origin, travel mode, required-transfer metadata, and Pre-Booked snapshots. It accepts caller-supplied daily and commitment endpoints and carries existing Task 101C `CarsCandidateVisitDurationEvidence` and `CarsBudgetVisitEvidenceInput` contracts by destination identity. Missing multi-day assignments are retained in the selected IDs and reported as unassigned diagnostics rather than assigned to a made-up day.

Visit duration is used by the pure evaluator only when its candidate identity, `available` status, `verified` qualification, source, retrieval time, freshness limit, unit conversion, and finite nonnegative value pass validation. A destination model's default visit duration is not promoted automatically. Cost evidence is carried for later evaluation; Task 102B does not calculate complete itinerary cost or budget feasibility, convert pricing bases, or treat a default zero as verified free evidence.

`PreparedRouteEvaluator` synchronously evaluates an explicit stop order using only the prepared matrix. It reports missing/mismatched evidence and returns no aggregate totals unless all required route and visit-duration evidence qualifies. It makes no provider call. This is the optimizer-consumable path for later work, but it does not alter the current genetic objective vector or replace the existing geometric workflow.

## 6. Synthetic acceptance fixture

The test uses Task 102A Example A's synthetic directed matrix and stay durations. Expected values below were independently supplied/calculated as the acceptance fixture, not generated from the evaluator:

| Order | Expected distance km | Expected travel min | Stay min | Expected travel + stay min | Evaluator |
|---|---:|---:|---:|---:|---|
| A-B-C | 9 | 45 | 135 | 180 | Matched |
| A-C-B | 14 | 80 | 135 | 215 | Matched |
| B-A-C | 17 | 100 | 135 | 235 | Matched |
| B-C-A | 14 | 85 | 135 | 220 | Matched |
| C-A-B | 14 | 80 | 135 | 215 | Matched |
| C-B-A | 12 | 60 | 135 | 195 | Matched |

Preparation produced the nine distinct directed legs (`O→A/B/C` and six ordered inter-destination legs). The same prepared matrix evaluated all six orders without additional provider requests. No return leg or self-leg was requested. These values are synthetic fixtures, not production route or feasibility claims.

## 7. Planning, CARS, and Pre-Booked boundaries

The prepared input has no CARS-score requirement and contains a planning-method field so later integration can preserve method provenance. Manual Selection and Circuit-Based Planning remain independent from CARS; System-Generated Planning retains its existing CARS handoff. The existing production recommendation provider remains unavailable.

Pre-Booked snapshots and required transfers are carried, never rewritten. Fixed commitments are not optimized as destination genes. Unknown transfer/route evidence remains unavailable, and no reservation-bearing optimizer guard was removed. The existing reservation-free workflow and geometric MO-GA engine remain unchanged.

## 8. Files changed for Task 102B

- Added `docs/TASK_102_MOGA_APPROVED_MATHEMATICAL_AND_TECHNICAL_DECISIONS.md`.
- Updated `docs/TASK_42_SAMALNAV_MATHEMATICAL_MODEL_DECISION_REGISTER.md` with target-decision status and cross-reference.
- Added `lib/algorithms/prepared_moga_route_input.dart`.
- Added `test/prepared_moga_route_input_test.dart`.
- Added this report.

No other existing file was intentionally modified for Task 102B. Pre-existing modifications and untracked files in the working tree were retained.

## 9. Validation results

Commands ran from the repository root with the installed Flutter/Dart SDK and the previously working normal SDK-lock access workflow:

- `dart --suppress-analytics format lib/algorithms/prepared_moga_route_input.dart test/prepared_moga_route_input_test.dart` — **Passed**, both files formatted.
- `flutter --suppress-analytics test test/prepared_moga_route_input_test.dart` — **Passed**, 9 tests, 0 failures.
- Focused routing/MO-GA/CARS routing/planning/draft/Pre-Booked command covering the new test and 22 existing test files — **Passed**, 181 visible tests, 0 failures.
- `flutter --suppress-analytics test --reporter=json` with no test-path or name filter — **Passed**, 535 visible successes, 0 visible failures, 0 skipped, 64 hidden successful runner events, 0 error events, successful `done` event, exit code 0. This is the exact final source tree.
- `dart --suppress-analytics format --set-exit-if-changed lib/algorithms/prepared_moga_route_input.dart test/prepared_moga_route_input_test.dart` — **Passed**, 0 files changed.
- `flutter --suppress-analytics analyze --no-pub` — **Completed with informational findings**, exit code 1 because of 9 `curly_braces_in_flow_control_structures` info lints in the pre-existing transport catalog and establishment dashboard files. No analyzer finding points to the new Task 102B files; the count matches Task 101F's recorded baseline.
- `git diff --check` — **Passed**, exit code 0. Git printed existing LF-to-CRLF working-copy notices; these are not whitespace errors. New Task 102B files also have no trailing whitespace.

The full unfiltered suite was run after the final source changes. The JSON `testDone` event count is reported as 535 visible passing tests plus 64 hidden runner events, not as 599 visible test cases.

The exact focused regression command was:

```text
flutter --suppress-analytics test test/prepared_moga_route_input_test.dart test/moga_engine_test.dart test/manual_selection_moga_adapter_test.dart test/manual_selection_workflow_test.dart test/circuit_planning_draft_builder_test.dart test/circuit_based_planning_page_test.dart test/tourism_circuit_repository_test.dart test/tourism_circuit_management_page_test.dart test/system_generated_draft_builder_test.dart test/system_generated_planning_page_test.dart test/system_generated_draft_review_page_test.dart test/system_generated_cars_workflow_integration_test.dart test/itinerary_draft_test.dart test/local_itinerary_draft_store_test.dart test/local_itinerary_draft_ui_test.dart test/pre_booked_reservation_test.dart test/pre_booked_reservations_page_test.dart test/pre_booked_establishment_integration_test.dart test/osrm_travel_routing_provider_test.dart test/cars_weather_osrm_evidence_adapter_test.dart test/cars_travel_assessment_test.dart test/cars_provisional_available_time_scorer_test.dart test/itinerary_draft_repository_test.dart
```

The unfiltered command discovered all **60 Dart test files** in the final `test/` tree:

```text
test/admin_mfa_recovery_service_test.dart
test/admin_mfa_service_test.dart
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
test/destination_record_test.dart
test/destination_review_section_test.dart
test/email_verification_service_test.dart
test/establishment_directory_page_test.dart
test/establishment_directory_repository_test.dart
test/itinerary_draft_repository_test.dart
test/itinerary_draft_test.dart
test/local_itinerary_draft_store_test.dart
test/local_itinerary_draft_ui_test.dart
test/manual_selection_moga_adapter_test.dart
test/manual_selection_workflow_test.dart
test/moga_engine_test.dart
test/oauth_signin_service_test.dart
test/open_weather_map_service_test.dart
test/osrm_travel_routing_provider_test.dart
test/password_recovery_service_test.dart
test/plan_page_provenance_test.dart
test/plan_page_reordering_test.dart
test/planning_preferences_page_test.dart
test/pre_booked_establishment_integration_test.dart
test/pre_booked_reservation_test.dart
test/pre_booked_reservations_page_test.dart
test/prepared_moga_route_input_test.dart
test/price_info_test.dart
test/review_record_test.dart
test/supabase_tourism_circuit_repository_test.dart
test/system_generated_cars_workflow_integration_test.dart
test/system_generated_draft_builder_test.dart
test/system_generated_draft_review_page_test.dart
test/system_generated_planning_page_test.dart
test/task100_public_profile_projection_test.dart
test/tourism_circuit_management_page_test.dart
test/tourism_circuit_repository_test.dart
test/tourist_planning_profile_service_test.dart
test/transport_catalog_test.dart
test/username_signin_service_test.dart
test/widget_test.dart
```

## 10. Production prerequisites still open

No production endpoint/profile, mode capability, rate-limit or concurrency policy, provider availability agreement, freshness duration, qualified transfer source, production route verification, credentials, or network call was configured. These deployment decisions remain separate prerequisites. Tests use synthetic provider results only.

## 11. Task 102C requirements remaining

Task 102C must define consistent per-run objective dimensionality and applicable planning days; daily workload accounting for travel, visits, commitments and waiting without overlap; explicit positive daily capacities; required-origin and cross-day/overnight handling; hard budget/time constraint evidence and tri-state aggregation; transfer qualification; protected-segment constraints; Pareto objective evaluation and deterministic final selection; and independent reference cases. It must preserve the reservation-bearing guard until commitment constraints are implemented and must not use unqualified route evidence as feasible.

## 12. Operations and preservation

No production CARS or OSRM activation, network route request, Supabase/MAIN access, database write, migration deployment, `db push`, migration-ledger change, manuscript edit, objective-vector migration, reservation-guard removal, stage/commit/push, reset/clean/stash/revert, or `.mvn/` recreation occurred. Existing working-tree changes were preserved.
