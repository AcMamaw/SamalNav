# Task 101C — Rating, Budget and Available-Time Evidence Integration Report

**Project:** SAMAL NAV  
**Date:** 7 December 2026  
**Status:** Local injectable integration and synthetic provider validation complete. Production recommendations remain unavailable.

## Summary

Task 101C adds a supplemental evidence-source boundary and an explicitly injected operational scoring policy that reuses the existing six criterion scorers and Task 101A provider. Rating, budget, and available-time evidence can now flow through the same preparation, score validation, eligibility, weighted ranking, and contribution path. Task 101B interest/activity evidence is retained when the supplemental source decorates an existing assessment source.

The new path has no application default. It requires configured rating-source identity, candidate-specific cost/time/weather/route evidence, the existing activity policy, and an injected weather scoring policy. The `UnavailableCarsRecommendationProvider` remains the application default. No production recommendations were enabled.

The end-to-end example uses synthetic, provenance-labeled fixtures. It demonstrates local correctness only; it does not qualify any MAIN data or establish production readiness.

## Existing implementation reused

- `CarsRecommendationAssessmentSource`, `PreparedCarsRecommendationProvider`, `CarsRecommendationEvidenceAssembly`, the fixed six-key `[0,1]` score contract, and separate eligibility/ranking from `lib/services/cars_recommendation_provider.dart`.
- Task 101B's `CarsInterestActivityRecommendationAssessmentSource`, matcher, scorer, and its provenance-bearing match evidence.
- `CarsAssessmentInputPreparer` and `CarsCriterionScoringPolicyApplier` for fail-closed evidence states, contextual assessment time, missing-score handling, and score validation.
- Existing rating, budget, available-time, weather, distance, and interest/activity scorers.
- The Task 64/65 owner-approved operational score rules and the six Task 65 weights. These are operational project decisions, not adviser/researcher validation of the academic methodology.

## Implemented evidence adapters

### Rating

`CarsPublicRatingEvidenceAdapter` calls the existing rating scorer and returns the source `DestinationRecord` with destination ID, raw rating, exact source identifier, verification state, retrieval/freshness timestamps, assessment time, normalized score, and optional weighted contribution. The scorer now requires a caller-configured source name and accepts only an exact source match, a database-sourced explicitly verified value in `[0,5]`, and evidence within the approved 90-day maximum age and supplied freshness interval. The approved operational formula remains `rating / 5` on `[0,1]`.

A source-confirmed zero remains valid. Missing, fallback, stale, unverified, invalid, or wrong-source values remain unscored. No review average, count adjustment, or legacy-review merge was added.

The application model exposes `rating_is_verified`, `rating_source`, `rating_retrieved_at`, and `rating_fresh_until`; it does not currently expose a distinct source observation/verification timestamp. That provenance remains unavailable and is not fabricated.

### Budget suitability

`CarsBudgetVisitEvidenceInput` is the injected source contract for a destination-specific per-person visit budget. It carries the budget amount and currency, source/retrieval/freshness, itemized costs, component-coverage declarations, verified-free evidence, and destination identity. The supplemental recommendation source passes it to the existing budget assessor/scorer without translating the whole-trip budget into a destination budget.

Cost items now carry nullable mandatory/optional classification. Unknown classification blocks scoring; optional charges are excluded. The scorer retains PHP-only comparison, compatible pricing units, qualified quantity/group allocation, package inclusion checks, completeness, verification and freshness checks. A zero total scores `1.0` only with explicit verified-free evidence and a verified zero-cost line. A stored zero or missing row is not free. The score remains `1.0` for verified zero cost, otherwise `min(1, per-person budget / per-person mandatory cost)`.

### Available-time suitability

`CarsAvailableTimeEvidenceAdapter` delegates to the existing candidate-specific time scorer. Daily allocation evidence now retains a source reference and recorded timestamp; the intended day's allocation must include both and cannot be future-dated. The existing scorer still requires matching candidate identity, selected origin and mode, an explicit day/date, qualified provider route duration, and separately verified visit-duration evidence. It computes `min(1, available minutes / (one-way route minutes + visit minutes))` and rejects nonpositive total required duration.

No total trip duration is divided across days. The default 60-minute stay value is not promoted into qualified visit evidence. Unknown routes, missing allocations, or unqualified visit durations remain unscored.

### Shared provider integration

`CarsRatingBudgetTimeRecommendationAssessmentSource` decorates an injected assessment source with candidate-specific supplemental budget, time, weather, and distance evidence. It preserves the existing destination, eligibility, trip configuration, and Task 101B interest/activity assessment. A source failure becomes missing evidence for that candidate; it does not create default values. `CarsOwnerOperationalScoringPolicy` explicitly invokes the existing criterion scorers and names the Task 64 owner-approved operational rules. The policy is injectable only and is not installed in `PlanPage` or any application default.

## Synthetic recommendation example

The integration test uses a synthetic confirmed preference-to-published-activity match, verified ratings, complete mandatory PHP cost evidence, explicit daily time allocations, an injected weather policy, and synthetic provider-route evidence.

| Candidate | Interest | Rating | Weather | Budget | Distance | Available time | Weighted result |
|---|---:|---:|---:|---:|---:|---:|---:|
| A | 1.0 | 0.8 | 0.0 | 0.5 | 0.5 | 0.5 | **0.54419** |
| B | 1.0 | 1.0 | 1.0 | 1.0 | 0.8 | 1.0 | **0.96746** |

For A the criterion contributions are `0.1548`, `0.13744`, `0`, `0.08925`, `0.08135`, and `0.08135`. For B they are `0.1548`, `0.1718`, `0.1695`, `0.1785`, `0.13016`, and `0.1627`. The existing provider ranks B before A. The genuine zero weather score is retained with a zero contribution. A third synthetic candidate with no rating remains `insufficientData` and does not prevent A or B from ranking.

These values are calculated from synthetic inputs and the approved operational weights; they are not research results or production records.

## Production evidence qualification and outstanding requirements

The prior Task 98/99 MAIN reports remain the qualification baseline:

| Evidence | Available implementation contract | Production gap |
|---|---|---|
| Rating | A configured single source, verified `[0,5]`, retrieved/freshness timestamps, exact 90-day age check. | Historical destination values lack source, verification and freshness provenance. Seven destinations with current reviews had stored zero; other nonzero ratings had no associated review rows. No automatic recomputation or review merge is allowed. A distinct observation/verification timestamp is also absent. |
| Mandatory visit cost | Typed amount, PHP currency, pricing unit, quantity, mandatory status, package inclusion, source, verification, retrieval/freshness and completeness. Explicit per-person budget has its own source/freshness. | MAIN price values lack currency, pricing basis, mandatory/optional classification, completeness, verification and provenance. Existing zero defaults do not establish free admission. The application has no authoritative repository/source for the new per-person visit-budget input. |
| Visit duration and daily time | Candidate/day-bound minutes with source, recorded time, route provider/provenance, and independently qualified visit duration. | MAIN duration values include defaults and lack source/verification timestamps. No deployed per-candidate intended-day allocation source is established. |
| Route duration/distance | Existing provider-backed route and candidate evidence contracts; this task uses synthetic route fixtures. | No production OSRM endpoint/mode configuration or approved route freshness/invalidation interval is established. Distance evidence still requires provider, endpoint, origin, mode, destination and `Dmax` qualification under Task 101D. Haversine is not promoted. |
| Interest/activity | Task 101B source, controlled mapping and complete activity evidence contract are preserved. | Task 101B's separate production category/crosswalk, publication, identity and activity-retrieval prerequisites remain open; no mapping was activated here. |

No candidate migration was prepared. Although the owner-approved evidence requirements are clear, Task 98/99 do not establish authoritative rating, pricing, duration or allocation sources, and the exact relation, lifecycle, and access contract for those data have not been verified. Designing tables or columns now would be speculative. No disposable database test was applicable because no SQL changed.

### Decisions still needed for production qualification

These are source and operations prerequisites, not newly invented scoring questions:

1. Configure and verify the one authoritative public-rating source and the distinction between source-confirmed zero and database default. Add a distinct source observation/verification timestamp only through a separately reviewed, evidence-backed persistence contract.
2. Establish a maintained source for the per-person destination-visit budget and complete itemized mandatory-cost evidence, including package coverage, currency, pricing basis, and verified-free authority.
3. Establish the source/authority and update process for destination visit duration and explicit per-candidate intended-day availability allocations.
4. Complete Task 101D's maintained OSRM endpoint, supported-mode map, candidate/origin identity binding, route freshness and invalidation, and explicit tourist `Dmax` input.
5. Keep Task 101B category mapping/activity publication prerequisites tracked separately. This task makes no claim that MAIN activity evidence is production-scoreable.

No adviser answer or new academic approval is recorded. Task 64/65's owner-approved operational formulas remain distinct from academic validation.

## Files added or changed by Task 101C

- Added `lib/algorithms/cars_rating_budget_time_recommendation_adapter.dart`.
- Added `test/cars_rating_budget_time_recommendation_adapter_test.dart`.
- Updated `lib/algorithms/cars_assessment_input_preparer.dart`, `cars_available_time_evidence.dart`, `cars_budget_assessment.dart`, and the rating, budget, and available-time scorers to carry and validate the required evidence contracts.
- Updated the directly related rating, budget, available-time, assessment-preparer, and route tests. Existing provider/Task 101B source/test files were formatted as part of the scoped CARS validation; no Task 101B behavior or mapping policy was changed.
- Added this report.

All other pre-existing modified and untracked files were preserved. No SQL, schema, migration, production data, manuscript, MO-GA, or unrelated feature change was made for Task 101C.

## Validation

| Check | Result |
|---|---|
| Focused rating, budget, available-time, and integrated recommendation tests | **Passed** — 52 tests, exit code 0. |
| CARS/provider/Task 101B/routing focused regression | **Passed** — 110 tests, exit code 0. This run preceded the final shared rating/time adapter wrapper additions; the focused 52-test run above covers the resulting scorer and adapter path. |
| Complete Flutter suite, earlier run | **Passed at that point** — 578 tests, 0 failures, exit code 0. This was before the final shared adapter wrapper additions and is not a full-suite result for the final tree. The Task 101B report recorded a 513-test baseline. |
| Complete Flutter suite, final-tree rerun | **Not completed** — `flutter --suppress-analytics test --reporter json` emitted no output for over six minutes. The Dart runner remained responsive but idle; the command was interrupted (exit code 1) and only Dart processes started by that run were stopped. No test result is claimed for this attempt. |
| Dart format check | **Passed before the last small adapter adjustment** — 17 relevant implementation/test files, 0 changed. A final-tree check on the 15 changed/relevant files stalled without output for over 90 seconds and was interrupted; it did not report formatting changes. |
| Flutter analysis | **Previous completed run: exit code 1 with 9 pre-existing informational findings** (`curly_braces_in_flow_control_structures` in `transport_catalog.dart`, establishment dashboard UI, and establishment dashboard service), no warnings or errors. The final-tree rerun stalled without output for over 60 seconds and was interrupted; no final analyzer result is claimed. |
| `git diff --check` | **Passed** — no whitespace errors; Git printed only its existing LF/CRLF notices. |
| Disposable database tests | **Not applicable** — no database migration or SQL was introduced. |

An initial full-suite attempt exited 1 because a newly added available-time test called a nonexistent test helper; it was corrected to use the existing `calculate` helper. The subsequent 578-test run passed before the final adapter wrappers. Final-state full-suite, format, and analysis validation remains outstanding because the SDK processes stalled without emitting output. `git diff --check` completed successfully after the final changes.

## Production and security boundary

- No remote Supabase/MAIN connection, production database write, migration deployment, or `db push` occurred.
- No production CARS provider or scoring policy was configured. `UnavailableCarsRecommendationProvider` remains the default.
- Manual Selection and Circuit-Based Planning remain separate from CARS.
- Task 101B's local integration is preserved, with its production qualification prerequisites tracked separately.
- Synthetic success does not establish production evidence readiness.

## Final-tree validation — 7 December 2026 (Task 101C-V)

This section records validation against the current Task 101C tree. Earlier outcomes above remain historical; the final-tree results below supersede their incomplete status without deleting that history.

### Flutter execution diagnostics

- Working directory: `C:\Users\63910\Capstone_Project\SamalNav`.
- SDK paths: `C:\flutter\bin\flutter.bat` and `C:\flutter\bin\cache\dart-sdk\bin\dart.exe`; the Task 100E report records Flutter 3.41.9 stable and Dart 3.11.5.
- The Flutter/Dart executables, cache directory, `lockfile`, and `flutter.bat.lock` were readable. ACL metadata was readable. PowerShell and Git commands executed from the project root.
- A Dart process (PID 15632) was present during read-only inspection. Its origin was not established and it was left running. Readable lockfiles and the presence of a process do not prove lock contention.
- Ordinary Flutter/Dart execution had stalled in the preceding Task 101C attempt. The same ordinary commands were not repeatedly retried. The previously successful elevated SDK workflow was requested and allowed for this validation; elevated runs completed. This establishes that the execution context affected the outcome, but does not establish the original stall's specific root cause.
- No SDK, lockfile, telemetry file, package cache, dependency, or configuration was changed. No unrelated process was terminated.

### Final-tree commands and results

| Check | Command / result |
|---|---|
| Focused Task 101C scorers and adapter | `flutter --suppress-analytics test test/cars_rating_budget_time_recommendation_adapter_test.dart test/cars_provisional_public_rating_scorer_test.dart test/cars_provisional_budget_compatibility_scorer_test.dart test/cars_provisional_available_time_scorer_test.dart` — **Passed**, 52 tests, exit code 0. |
| Related CARS, Task 101B, provider, and routing regressions | `flutter --suppress-analytics test test/cars_assessment_input_preparer_test.dart test/cars_interest_activity_evidence_infrastructure_test.dart test/cars_interest_activity_matcher_test.dart test/cars_interest_activity_scorer_test.dart test/cars_interest_activity_recommendation_source_test.dart test/cars_recommendation_provider_test.dart test/osrm_travel_routing_provider_test.dart` — **Passed**, 108 tests, exit code 0. |
| Complete regression suite | `flutter --suppress-analytics test --reporter=json` — **Passed**, 578 test events, 0 failed, 0 skipped, successful `done` event, exit code 0. JSON output was captured in a temporary log. This matches the earlier Task 101C interim count of 578 and is 65 above Task 101B's 513-test milestone. |
| Non-mutating Dart formatting check | `dart --suppress-analytics format --output=none --set-exit-if-changed` on the 17 directly related Task 101C and Task 101B Dart files — **Passed**, 17 checked, 0 changed, exit code 0. |
| Flutter static analysis | `flutter --suppress-analytics analyze --no-pub` — **Completed with informational findings**, exit code 1 for the nine existing `curly_braces_in_flow_control_structures` infos in `transport_catalog.dart`, the establishment dashboard screen, and its service. No errors or warnings were reported. The nine-info baseline is preserved; no unrelated lint edits were made. |
| Whitespace validation | `git diff --check` — **Passed**, exit code 0. Git emitted only LF/CRLF working-copy notices. |

### Implementation-boundary verification

Inspection of the current source confirms:

- The six `CarsCriterion` values remain required; the operational weights remain `0.1548`, `0.1718`, `0.1695`, `0.1785`, `0.1627`, and `0.1627`, validated to sum to 1.0.
- The shared score contract remains finite `[0,1]`; the engine rejects invalid values, treats a real zero as valid, and returns `insufficientData` when any criterion is missing. It does not impute or redistribute weights.
- Eligibility is evaluated separately from scoring and ranking. Task 101B interest/activity evidence remains in the provider assessment path.
- `UnavailableCarsRecommendationProvider` remains the default constructed by `PlanPage`; no production scoring policy/provider was activated.
- System-Generated Planning, Manual Selection, and Circuit-Based Planning remain separate flows. Circuit planning uses its own draft builder and is not routed through CARS.

No application implementation files changed during Task 101C-V. The only file updated for this task is this report. Existing modified and untracked worktree files were preserved; no staging, reset, clean, stash, revert, commit, push, database, Supabase, or production operation occurred. `.mvn/` was not recreated.

**Task 101C local validation: complete.** This validates local code and synthetic tests only; production evidence qualification and recommendation activation remain out of scope and unresolved.
