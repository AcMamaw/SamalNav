# Task 63 â€” CARS Consolidated Mathematical Model and Policy Review

**Project:** SAMAL NAV
**Review type:** Read-only source and decision review
**Status:** Policy reconciliation; no production scoring policy or implementation authorization is established here.

## 1. Executive conclusion

The repository contains the six-criterion weighted ranking engine, input/evidence preparation, separate eligibility evaluation, and provisional criterion components. It does **not** contain a complete, approved set of six numeric scoring policies or a production-ready evidence mapping for all criteria. The system-generated page defaults to `UnavailableCarsRecommendationProvider`; the provisional scorers are not wired into that provider. CARS is therefore **not ready for live recommendation integration**.

The manuscript defines the weighted-sum structure and supplies six survey-derived weights, but gives a numeric scoring function only for distance. The manuscriptâ€™s worked criterion scores are illustrative normalized values, not criterion formulas. Task 06 labels `[0,1]` as the finalized target scale, while current engine/scorer contracts use `[0,100]`; that mismatch remains a coordinated contract issue in Task 42. Do not treat the runtime scale or any provisional conversion as a change to the research model.

## 2. Evidence basis and boundaries

Inspected the original `manuscript/SAMAL NAV  (1).docx`, Task 06, Task 42 CARS-01â€“11, Task 44, Tasks 48â€“62, current CARS source, criterion components, default provider, and related tests. No tests or builds were run. No source, manuscript, schema, database, or configuration was changed.

The manuscriptâ€™s Equation (1) is `RS(d) = Î£_i w_i S_id`; its criterion terms are destination-level normalized values. Table 6 describes all six criteria qualitatively. Table 13 provides an example score for each criterion, but does not define the functions that produced those values. Equation (2) is the only explicit CARS criterion formula:

`D(d) = 1 - d / D_max`, when `d â‰¤ D_max`; otherwise `D(d) = 0`.

Table 12â€™s weight vector is `.1548, .1718, .1695, .1785, .1627, .1627` in the criterion order below. The manuscript presents survey means and their normalization by their sum; the vector sums to 1. This verifies the arithmetic represented in the document, not the underlying survey sample, instrument, or continuing methodological authority. Task 06 labels the six criteria/weights and `[0,1]` target as finalized, while requiring survey provenance confirmation and coordinated scale migration. Task 42 retains the weight authority and scale coordination questions. No newer adviser answer was found in the reviewed decision materials.

## 3. Six-criterion implementation matrix

| Criterion | Manuscript model | Evidence and current implementation | Numeric rule/status | Remaining decision or gap |
|---|---|---|---|---|
| **Interest and Activity Match** | Table 6 describes matching tourist interests/preferred activities to destination offerings. Equation (1) calls the term `P(d)`; Table 13â€™s `.90` is illustrative. No match formula is given. | `CarsInterestActivityMatcher` supports exact identifier overlap only when a supplied mapping is marked authoritative; `CarsInterestActivityScorer` accepts an injected rule, preserves match assessment/provenance, distinguishes no preference, match/no-match and insufficient evidence. Repository data do not establish a canonical preference-to-activity crosswalk or complete activity repository. | **No built-in numeric formula.** Explicit scoring rule required. Matcher overlap is technical groundwork, not approved semantics. | Authoritative versioned crosswalk; match/partial/multiple aggregation; no-preference and no-match outcomes; evidence completeness/provenance; normalized function and eligibility relationship. |
| **Public Destination Rating** | Public ratings are described qualitatively. Equation (1) calls the term `R(d)`; Table 13â€™s `.85` is illustrative. No raw scale or normalization is stated. | The preparer/scorer requires database-source, verified rating status, nonempty source, retrieval/freshness timestamps, and current evidence. The isolated provisional scorer accepts finite `[0,5]` and computes `rating / 5 Ã— 100`. | **Provisional formula only.** `[0,5]` scale and zero semantics are not established by the manuscript; a historical zero default makes zero-versus-unrated uncertain. No production policy. | Authoritative comparable source and scale, zero meaning, freshness/verification rule, and adviser/research approval of normalization. |
| **Weather Suitability** | Suitability under current/forecast weather is qualitative. Table 13â€™s `1.00` is illustrative. No CARS weather formula appears. | Weather service exposes forecast conditions, timestamps, location and coverage status. Provisional scorer validates destination location, forecast coverage/freshness and caller-supplied activity-specific requirements, then requires an injected policy. No complete activity-weather requirement mapping was found. | **No default formula.** Policy-gated extension only. Missing forecast/requirements do not yield zero. | Construct (comfort/suitability/safety), activity taxonomy, destination/time coverage, freshness and partial-coverage treatment, aggregation and normalized scoring rule. Do not reuse self-healing WRS as CARS. |
| **Budget Compatibility** | Cost/budget compatibility is qualitative. Table 13â€™s `.80` is illustrative. The manuscript gives no CARS budget function. MO-GA Equation (8) is an itinerary overrun penalty and does not define this destination-level CARS score. | Existing budget assessor validates cost coverage, units, currency match, source/verification/freshness, and budget basis evidence. Provisional scorer requires explicit currency allow-list and injected scoring policy. No currency conversion or default score formula. | **No default formula.** Assessed evidence can be supplied to an injected policy; absent/unverified/incomplete/incompatible evidence remains unavailable. | Destination cost scope, budget horizon/basis, component and package rules, currency authority/conversion, source freshness, missingness, numeric score and eligibility effect. |
| **Travel Distance Suitability** | Equation (2) gives the piecewise linear rule using road distance `d` and preferred maximum `D_max`; Table 8 defines those concepts. It does not state that a zero score means ineligible. | Provisional scorer accepts a provider-backed route leg associated with a prepared travel assessment and explicit positive finite `D_max` in km; excludes straight-line geometry, validates route evidence, and scales the formula to runtime `[0,100]`. No concrete OSRM provider was found. | **Manuscript formula exists; implementation is provisional.** No production `D_max` or route source is selected. | Route source/mode/origin/destination/freshness and compatible units; ensure scorerâ€™s route leg is the intended origin-to-candidate leg; define `D_max` input and whether zero score affects eligibility. `[0,1]` remains the Task 06 research target. |
| **Available Travel-Time Compatibility** | Table 6 uses â€œPreferred Travel Timeâ€ and discusses preferred/available duration; the criterion list calls it available travel-time compatibility. Table 13â€™s `.90` is illustrative. No CARS formula is stated. | Provisional scorer exposes validated daily route-time evidence to an injected policy. It preserves day separation, does not evenly allocate trip time, rejects unsupported multi-day use unless policy opts in, and has no formula. Existing assessment is itinerary/day-level route evidence, not itself a destination score. | **No default formula.** Unknown route time remains unavailable; no score imputation. | Resolve preferred versus available time, destination versus itinerary scope, daily allocation/multi-day semantics, which time components count, evidence freshness and score rule. |

Across components, the criterion scorer outputs are not all represented by one six-criterion approved assessment. The common preparer and engine can carry nullable per-criterion scores and evidence statuses; missing required scores produce `insufficientData`, with no zero-imputation or weight redistribution. Provisional scorer outputs are deliberately not `CarsApprovedCriterionScoringPolicy` implementations. A numeric `0` returned under a validated policy remains different from a null/unavailable result.

## 4. Score scale and weights

- **Research target:** Task 06 D-02 records finite `[0,1]` criterion and total scores, using all six weighted terms, as finalized target; it also explicitly notes current `[0,100]` engine/UI mismatch and calls for coordinated migration. Task 42 CARS-02 retains scale/consumer reconciliation. This report does not silently resolve that conflict.
- **Runtime contract:** `CarsScoreContract` accepts finite `[0,100]`; `CarsRecommendationEngine` calculates `Î£(weight Ã— score)` on that same scale. `CarsWeightProfile` validates six weights as finite/nonnegative with sum approximately 1. The survey profile is explicitly provisional, not a production-default approval.
- **Equivalent scale conversion:** multiplying each `[0,1]` score and weighted total by 100 preserves ordering under the same normalized weights, but displayed totals and thresholds change. Until the contract is reconciled, do not describe the runtime output as the manuscriptâ€™s normalized `[0,1]` result.
- **Weight authority:** the manuscriptâ€™s listed means normalize arithmetically to the stated vector and sum to 1. The source data, questionnaire, sample and validation needed to establish research authority remain subject to confirmation. Do not re-estimate or alter the vector without documented methodology and approval.

## 5. Eligibility, missing evidence, and criterion boundaries

The engine separates eligibility from ranking. An ineligible candidate is not scored; an eligible candidate missing any required criterion score receives `insufficientData`. This matches the documented fail-closed policy and avoids treating unknown evidence as a zero, free price, unsuitable weather, or zero travel time. No weight redistribution is performed.

Do not conflate the following separate models:

- **CARS** ranks eligible destination candidates before MO-GA only for System-Generated Planning. Manual Selection and Circuit-Based Planning bypass CARS under the approved planning-method policy.
- **MO-GA** itinerary-level objectives, budget penalty (Equation 8), daily time penalty (Equation 9), and schedule feasibility do not define destination-level CARS criterion functions.
- **Self-healing weather risk** (WRS, weather severity/exposure and action thresholds) is a separate reassessment model. Its manuscript equation and boundary conflict do not provide CARS weather scoring rules.
- **Routing and feasibility** require qualified provider evidence. Coordinate/Haversine estimates are not road-route evidence; unknown time cannot establish feasibility.
- **Pre-Booked commitments** are protected itinerary constraints, not CARS destination scores or cost evidence. External tourist-entered arrangements are not SAMAL NAV reservations or confirmations.

## 6. Unresolved decisions and readiness

Before any production integration, resolve: (1) research-scale/runtime-scale contract and display conversion; (2) weight authority evidence; (3) authoritative input sources/mappings and reproducible function for each of the six criteria; (4) evidence freshness/completeness and missingness per criterion; (5) destination eligibility independent of scores; (6) route provider/provenance and `D_max`; and (7) interaction of incomplete criteria with ranking. For interest, rating, weather, budget and time, the current components intentionally leave the numeric policy injectable or provisional. Distance is the only criterion with a manuscript formula, but its route evidence and configuration remain technical and methodological gates.

**Readiness verdict: Not ready for live CARS recommendations.** A policy-gated assessment prototype can be exercised in isolation, but all six are not yet ready to participate as approved production scores. The unavailable provider remains the correct default until the full scoring and evidence policy set is approved and connected under separate authorization. No live recommendation activation occurred.

## 7. Task 44 coverage and next steps

Task 44 B1 already asks about weight authority, common scale, the exact function/input/direction/range of each criterion, and missing evidence. Its general questions did not explicitly surface several criterion-specific decisions in Task 42 CARS-07, CARS-09, and CARS-11. Task 44 was therefore narrowly expanded with prompts for interest crosswalk/aggregation, rating scale/zero/freshness, weather requirements, budget basis/currency, distance route evidence/`D_max`, and time semantics. Those prompts are questions only and select no answer.

Recommended order:

1. Adviser/researcher confirms the score-scale contract and weight-method evidence.
2. Close each criterionâ€™s input authority, mapping, and missingness rules; prioritize interest/activity crosswalk and destination activity completeness, then rating semantics and route evidence.
3. Record approved numeric functions for weather, budget and time and confirm the distance ruleâ€™s operating inputs and zero-score eligibility semantics.
4. Reconcile the approved functions to a common assessment contract and score scale; keep unsupported criteria unavailable.
5. Only after a complete policy/evidence set exists, prepare a separate bounded production-integration authorization and regression plan. Keep the default provider unavailable until then.

## Source references

- Original manuscript: `manuscript/SAMAL NAV  (1).docx`, Section 2.3.2.1.1, Equations (1)â€“(2), Tables 6, 8, 12 and 13.
- `docs/TASK_06_CARS_FINAL_POLICY_DECISIONS_AND_IMPLEMENTATION_AUTHORIZATION.md`.
- `docs/TASK_42_SAMALNAV_MATHEMATICAL_MODEL_DECISION_REGISTER.md`, CARS-01â€“11.
- `docs/TASK_44_ADVISER_MATHEMATICAL_DECISION_SHEET.md`, B1â€“B3.
- `lib/models/cars_models.dart`, `lib/algorithms/cars_engine.dart`, `lib/algorithms/cars_assessment_input_preparer.dart`.
- `lib/algorithms/cars_interest_activity_matcher.dart`, `lib/algorithms/cars_interest_activity_scorer.dart`, and the five `lib/algorithms/cars_provisional_*_scorer.dart` components.
- `lib/services/cars_recommendation_provider.dart`, `lib/screens/tourist_screens/system_generated_planning_page.dart`.
- Criterion tests: `test/cars_interest_activity_matcher_test.dart`, `test/cars_interest_activity_scorer_test.dart`, and `test/cars_provisional_*_scorer_test.dart`.

## Closeout

This is a documentation-only policy review. No tests, builds, database operations, source edits, manuscript changes, or live provider operations were performed. Existing working-tree changes were preserved. CARS remains unavailable for production recommendation ranking until the open research and evidence contracts are resolved.
