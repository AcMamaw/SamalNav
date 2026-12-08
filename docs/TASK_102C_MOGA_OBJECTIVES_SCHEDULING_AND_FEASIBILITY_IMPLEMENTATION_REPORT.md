# Task 102C — MO-GA Objectives, Scheduling and Feasibility Implementation Report

**Project:** SAMAL NAV

**Status:** Local qualified optimizer implemented; production workflow not activated.

## 1. Decision basis

This implementation follows the project-owner-approved target decisions recorded in [Task 102](TASK_102_MOGA_APPROVED_MATHEMATICAL_AND_TECHNICAL_DECISIONS.md) and the qualified route-input contracts and synthetic route verification in [Task 102B](TASK_102B_MOGA_QUALIFIED_ROUTING_AND_OPTIMIZATION_INPUT_REPORT.md). The target model remains subject to academic review. No adviser approval is claimed.

## 2. Existing implementation reused

The new path consumes `PreparedMogaOptimizationInput`, `PreparedRouteMatrix`, and `PreparedRouteEvaluator` from `prepared_moga_route_input.dart`. It reuses the existing qualified visit-duration evidence and `CarsBudgetAssessmentService` cost qualification. Route preparation remains outside the optimizer; synchronous candidate evaluation has no route provider, HTTP client, or network dependency. The existing `MogaEngine` and planning adapters remain unchanged.

## 3. Objectives and applicability

`qualified_moga_optimizer.dart` implements minimization of:

- `f1 = Σ qualified directed leg distance (km)`;
- `f2 = Σ qualified directed leg duration (minutes)`;
- where applicable for multi-day plans, `f3 = population variance of daily utilization`, with `L_k = travel + visits + required waiting`, `U_k = L_k / H_k`, and `f3 = Σ(U_k − mean(U))² / m`.

Single-day runs use two objectives. Multi-day runs use three only when within-day order can change daily utilization; the applicable day set and objective dimensionality are fixed before evaluation. Empty applicable days are retained. Missing required objective evidence makes the vector incomplete; incomplete vectors are not passed to ordinary numeric Pareto comparisons. Negative and non-finite objective inputs are rejected. Zero remains a valid value. Internal values retain double precision; no rounding is used to hide a constraint violation.

The vector contains no CARS score, popularity, budget objective, stop-count objective, arbitrary scalar fitness, or Equation (4) penalty. Budget and daily time are constraints.

## 4. Scheduling input and evaluation

`QualifiedMogaScheduleInputs` carries assessment time, explicit daily capacity, optional local start time, per-day/per-destination operating-hour evidence, and nullable destination-eligibility outcomes. Capacity and clock time are separate: capacity does not create a start time. Operating-hour records include status and source/freshness metadata. Daily capacity is validated as a finite, nonnegative value in the day-length bound; eligibility is represented as established eligible, established ineligible, or unknown. Those two caller-supplied values do not yet carry their own provenance/status objects, so the caller must supply only already-qualified capacity and eligibility; a missing value remains diagnostic/unknown. Schedule dates and local minute coordinates use Asia/Manila semantics.

Per-day chromosome membership and explicit day assignment are preserved. Search changes stop order only; it never adds, drops, or reassigns selected destination IDs. A supplied origin and start time permit absolute timestamps only when qualified route and visit evidence support them. Without clock inputs, qualified relative duration totals may still be computed, but the result does not claim full absolute schedule feasibility or fabricate clock times.

For ordinary flexible stops, the deterministic earliest-feasible-start rule uses qualified operating intervals. Arrival is previous departure plus qualified travel duration; visit start is no earlier than arrival and must fit its interval. Waiting is counted only when required by an applicable interval. An interval that cannot fit the visit establishes a violation; missing hours or visit duration remains unknown. Cross-midnight timing is not inferred. The implementation does not invent return legs, overnight origins, daily origins, opening hours, meal breaks, buffers, or cross-day transfers.

## 5. Daily workload and time constraint

Daily workload is the sum of each required qualified travel leg, each planned visit once, and required waiting once. The result exposes the known travel, visit, waiting, and total workload, supplied capacity, remaining capacity where known, and utilization where defined. Workload is not manufactured when a required part is unknown. Feasibility uses exact supported minute values and `L_k <= H_k`; equality is allowed and no tolerance excuses an overrun. A known valid nonnegative partial lower bound can prove overrun even if another component is unknown.

## 6. Budget constraint

The implementation evaluates the existing maximum-budget constraint through `CarsBudgetAssessmentService`, not as a fitness objective. It only accepts qualified mandatory cost evidence with compatible currency and pricing basis, complete required components, valid group basis, coverage, provenance and freshness. It does not add incomparable raw prices, double-count identified duplicate cost evidence, assume unverified costs are free, convert per-person to group without the existing explicit group data, or allocate budget across days. Missing maximum budget means no maximum constraint. Verified zero cost and zero maximum budget are valid; a missing cost with a zero maximum remains indeterminate. A proven cost overrun is infeasible.

## 7. Tri-state feasibility and diagnostics

Each candidate carries typed `Feasible`, `Infeasible`, or `Indeterminate` state and diagnostics identifying violated constraints and missing/unqualified evidence. Aggregation gives a proven violation precedence over unknown evidence; otherwise unknown required evidence yields Indeterminate, and only fully established constraints yield Feasible. All diagnostics and selected destination identities are retained. Incomplete candidates do not acquire artificial numeric penalties or enter numeric Pareto dominance as if their missing values were known.

## 8. Genetic search and final selection

The local engine provides shuffled permutation initialization, tournament parent selection, order-preserving crossover, swap mutation, nondominated sorting, crowding distance, and elitist parent/offspring survival. Population and generation settings remain configurable with the Task 102 defaults of 50 and 100; a supplied seed makes the run reproducible. Confirmed feasible candidates have search priority. Non-feasible candidates retain diagnostics and do not outrank feasible candidates by fabricated objective values.

The pure Pareto helper compares complete feasible vectors with all applicable objectives minimized. Final choice among the first feasible front uses the project-approved deterministic lexicographic rule: total travel time, then distance, then applicable workload variance, then stable itinerary identity. This is presentation selection, not a scalar fitness function. A finite genetic run that finds no feasible candidate reports that result and its search limitation; it does not prove that no feasible itinerary exists or that a global optimum was found.

## 9. Multi-day, planning-method and reservation boundaries

Multi-day candidates retain the input day map, including empty days. They do not automatically change day assignments. Origin-less or unsupported cross-day/overnight legs remain unknown; required transfer legs are guarded as unsupported/Indeterminate. The result retains planning-method and source-draft identity without changing Manual Selection, Circuit-Based Planning, or System-Generated Planning workflows. The optimizer is a local callable path and is not wired as a production default.

Reservation-bearing drafts remain guarded: no genetic optimization runs for them, and original Pre-Booked snapshots/identities are preserved in the result. This preserves the boundaries recorded in Tasks 09B-D, 26, 31A, 42, and 44: tourist-entered external arrangements are not SAMAL NAV bookings, and fixed commitments/completed stops are not silently relaxed. Protected commitment scheduling is not implemented here and remains Task 102D work. This task does not enable reservation-bearing optimization.

## 10. Independent synthetic calculations and results

The independent Task 102A/102B directed-route fixture was exercised for all six orders. The expected values below were supplied independently of the implementation; actual objective evaluations matched:

| Order | Distance (km) | Travel (min) | Visits (min) | Workload (min), no waiting |
|---|---:|---:|---:|---:|
| A-B-C | 9 | 45 | 135 | 180 |
| A-C-B | 14 | 80 | 135 | 215 |
| B-A-C | 17 | 100 | 135 | 235 |
| B-C-A | 14 | 85 | 135 | 220 |
| C-A-B | 14 | 80 | 135 | 215 |
| C-B-A | 12 | 60 | 135 | 195 |

With all six feasible, A-B-C dominates the remaining orders on both objectives and is selected. A separate tradeoff fixture retains A `(10 km, 35 min)` and B `(13 km, 20 min)` on the front, excludes dominated C `(15 km, 40 min)`, and selects B by the time-first rule. Independent multi-day workload fixtures produce population variance `0.010416666666666666` for utilizations `(0.75, 0.50, 0.625)` and `0` for balanced utilizations `(0.625, 0.625, 0.625)`; no artificial waiting is introduced. Operating-hour fixture results match 09:20 arrival, 40 minutes required waiting, 10:00–11:00 visit, and 120 minutes total workload. Boundary tests cover exact daily capacity, zero budget/cost, and a positive budget overrun.

All these are synthetic test fixtures, not Samal Island production routes, prices, opening hours, or feasibility claims.

## 11. Provider calls and legacy boundary

The optimizer consumes the prepared route matrix and has no provider dependency, so route evaluation, genetic evolution, and final selection issue zero provider requests. Task 102B’s preparation test separately verifies nine distinct directed route requests during preparation and reuse of that matrix for all six orders without additional requests. No production route endpoint is configured or activated.

The old `MogaEngine` remains intact and retains its prior behavior for backward compatibility. Its geometric estimate is not represented as qualified road-network routing and is not replaced by this local qualified class. No production CARS recommendation provider was changed or enabled.

## 12. Files added

- `lib/algorithms/qualified_moga_optimizer.dart`
- `test/qualified_moga_optimizer_test.dart`
- `docs/TASK_102C_MOGA_OBJECTIVES_SCHEDULING_AND_FEASIBILITY_IMPLEMENTATION_REPORT.md`

No pre-existing Task 102B routing input, legacy engine, production provider, workflow, database, migration, manuscript, or unrelated working-tree file was modified for Task 102C.

## 13. Validation

- Focused command: `flutter --suppress-analytics test test/qualified_moga_optimizer_test.dart` — **17 passed, 0 failed**, exit code 0.
- Final unfiltered command: `flutter --suppress-analytics test --reporter=json` — **552 visible passed, 0 failed, 0 skipped; 65 hidden successful runner events; 61 test files; `done.success = true`; exit code 0**.
- Formatting command: `dart --suppress-analytics format --set-exit-if-changed lib/algorithms/qualified_moga_optimizer.dart test/qualified_moga_optimizer_test.dart` — **passed**, 0 files changed, exit code 0.
- Analysis command: `flutter --suppress-analytics analyze --no-pub` — **exit code 1** due to 9 existing informational `curly_braces_in_flow_control_structures` findings in `transport_catalog.dart`, `establishment_dashboard.dart` screen, and `establishment_dashboard.dart` service. It reported no errors or warnings and no findings in the new optimizer. These are the same existing informational lints recorded in the prior baseline; unrelated files were not changed to silence them.
- Whitespace command: `git diff --check` — **passed**, exit code 0. Git emitted existing LF-to-CRLF working-copy notices for modified files; these were not whitespace errors and no line-ending conversion was performed.

## 14. Remaining work and prerequisites

Task 102D must implement protected commitment and accommodation scheduling, fixed boundaries, extensions, and reservation-aware constraint evaluation before any reservation-bearing optimizer use. Task 102E must integrate and present the qualified result in the three planning workflows, with review/approval behavior and appropriate routing and error states. Neither activation is performed here.

Before production use, SAMAL NAV still needs separately authorized and configured production route evidence/provider, validated freshness and mode coverage, production scheduling/cost/eligibility evidence, integration review, and deployment authorization. Academic review remains required for the target research method. The independent synthetic tests validate arithmetic and code paths only; they do not establish academic approval or production feasibility.

No Supabase/MAIN access, database operation or migration deployment, manuscript edit, production route/CARS activation, or unauthorized Git operation occurred. Existing working-tree changes were preserved.
