# Task 65 — CARS Approved Implementation Specification

**Project:** SAMAL NAV  
**Policy basis:** Project owner / system-design decisions D64-01–D64-10, dated 2026-11-29  
**Status:** Operational policy approved; implementation and academic validation remain separate.  
**Implementation authorization:** Not granted by this specification.

## 1. Purpose and authority

This specification translates the owner-approved operational policy recorded in Task 64 and Task 42 into an implementation target. It does not claim that the manuscript already contains formulas that it does not contain, that an adviser/researcher has approved the academic methodology, or that required providers/catalogs are deployed. The source-aligned status below reflects read-only inspection of the current worktree. No code, tests, schema, manuscript, or live recommendation path was changed or run for this document.

CARS remains the six-criterion destination ranking step for System-Generated Planning only. Manual Selection and Circuit-Based Planning bypass CARS. CARS scores eligible destinations; MO-GA remains responsible for itinerary-level optimization and scheduling.

## 2. Approved scale and weights

All six criterion scores and the weighted CARS result use `[0,1]`. Convert the current application `[0,100]` contract to `[0,1]`; percentage is presentation formatting only. The manuscript example `.8661` is illustrative and is not a threshold.

Use the reported normalized weights, in fixed criterion order:

| Criterion | Weight |
|---|---:|
| Interest and Activity Match | 0.1548 |
| Public Destination Rating | 0.1718 |
| Weather Suitability | 0.1695 |
| Budget Compatibility | 0.1785 |
| Travel Distance Suitability | 0.1627 |
| Available Travel-Time Compatibility | 0.1627 |

The weights must sum to `1.0`. Preserve their reported survey-derived origin. This policy does not independently revalidate the underlying study data. Weighted result:

`RS(d) = Σ_i w_i × S_i(d)`

where every required `S_i(d)` is a valid `[0,1]` result. Do not rank a candidate by a partial sum, reweight remaining criteria, or convert missing evidence to zero.

## 3. Criterion policies and evidence contracts

### 3.1 Interest and Activity Match

**Approved score:**

`score = matchedDistinctPreferences / totalDistinctPreferences`

Each distinct tourist preference is counted once. Use canonical category identifiers through a controlled, versioned mapping. Matching is assessed against the destination’s relevant published activities. Support partial match by the fraction of distinct preferences matched. A verified no-match is `0.0`; no selected preference is neutral `1.0`, not missing evidence. If the mapping, activity set, or relationship completeness is unavailable or incomplete, return `insufficientData` rather than a numeric score. Do not equate labels, UUIDs, or category strings without the authoritative mapping.

**Current source boundary:** `CarsInterestActivityMatcher` can assess exact identifier overlap with an injected mapping and tracks mapping/activity provenance when supplied. It currently reports no numeric score. There is no bundled canonical mapping or complete Flutter activity repository. The approved fraction and neutral `1.0` behavior therefore still require a source-backed mapping, complete activity records, scorer integration, and tests.

### 3.2 Public Destination Rating

**Approved score:** `score = rating / 5`.

Use one consistently configured public-rating source and a verified rating in `[0,5]`. Initial freshness limit is 90 days. Preserve source and retrieval metadata. A zero is valid only when source-confirmed as an observed zero. Missing, default/unrated, stale, or unverified ratings are unavailable. Do not add review-count or confidence adjustments.

**Current source boundary:** the provisional scorer accepts `[0,5]` and currently returns `[0,100]`; it validates database source, verification, provenance, and supplied freshness bounds. It does not enforce the owner’s 90-day maximum itself, and no configured external source/integration is established. The `[0,1]` output and explicit source configuration remain to implement.

### 3.3 Weather Suitability

For each relevant published destination activity, evaluate activity-specific weather compatibility:

- Suitable: `1.0`
- Caution / partially suitable: `0.5`
- Unsuitable: `0.0`

Average the scores of the relevant published activities. If the tourist has preferences, use destination activities matching those preferences through the controlled canonical mapping. If the tourist has no preferences, use all active published destination activities for the destination. If required activity records, weather requirements, or forecast coverage are incomplete or unavailable, return `insufficientData`. An empty relevant activity set has no defined average; preserve it as insufficient pending an explicit evidence interpretation, not as an invented score.

Evaluate destination forecast evidence for the intended visit date/time. Keep severe-weather warnings separate from ordinary numeric scoring. Do not reuse the self-healing WRS formula, values, thresholds, or action rule as CARS scoring.

**Current source boundary:** the weather service exposes forecast data and coverage metadata; the provisional scorer accepts caller-supplied activity-specific requirements and policy. No complete activity-weather requirement catalog, preference-based activity selection pipeline, production forecast binding, or `[0,1]` scoring integration exists.

### 3.4 Budget Compatibility

Compare the tourist’s **per-person destination-visit budget input** with verified mandatory destination cost. Do not silently reinterpret an existing total-trip budget field.

`score = 1.0`, if `cost == 0` and `verified_free == true`.

Otherwise, when cost is positive:

`score = min(1.0, perPersonBudget / perPersonCost)`

If the recorded cost is zero without verified-free evidence, return insufficient evidence; do not divide by zero or infer free entry. Initial scoring currency is PHP only. Include mandatory admission and activity/package fees. Exclude optional purchases, transport, accommodation, and meals unless explicitly represented as mandatory destination charges. Divide group/package cost only when package terms and group size support the conversion. Do not automatically convert currencies. Missing, unverified, stale, incomplete, or incompatible costs are unavailable, not free. Keep MO-GA whole-itinerary budget handling separate.

**Current source boundary:** `CarsBudgetAssessmentService` and the provisional budget scorer provide validation groundwork for trip cost evidence, but the existing `TripConfiguration` budget fields represent whole-trip min/max with basis/currency, not the approved per-person destination-visit input. Existing destination entrance-price fields lack a complete verification/unit/provenance contract. No production PHP-only allow-list or destination mandatory-cost aggregation is wired.

### 3.5 Travel Distance Suitability

`score = max(0.0, 1.0 - roadDistanceKm / DmaxKm)`

Require provider-backed road-network distance, tourist-selected trip origin, selected travel mode, and tourist-supplied positive `DmaxKm`. OSRM is the intended initial provider, consistent with the manuscript, but no public demo endpoint is presumed production-ready. Do not use Haversine fallback. Recalculate after origin, destination, or mode changes. A zero score affects ranking only and does not independently make a destination ineligible. Missing route evidence is unavailable.

**Current source boundary:** `TravelRoutingProvider` is an interface. The provisional distance scorer accepts a provider-backed route leg and explicit threshold, but returns runtime `[0,100]`, does not establish an OSRM integration, and cannot alone prove that its selected leg is from the tourist origin directly to the candidate destination. Route evidence identity/provenance and invalidation behavior must be completed.

### 3.6 Available Travel-Time Compatibility

`score = min(1.0, availableMinutes / requiredMinutes)`

`requiredMinutes = oneWayRouteDurationMinutes + estimatedVisitDurationMinutes`

Require a positive, valid `requiredMinutes`; use available time for the intended visit day. Preserve day boundaries for multi-day trips. Do not assume even allocation, carryover, return time, meals, waiting, or transfers. Missing route duration or visit duration is unavailable. MO-GA remains responsible for itinerary-level scheduling.

**Current source boundary:** `TripConfiguration` supplies available hours per day; travel assessment holds route-time evidence by day but excludes visit duration. Destination data may contain an average stay duration, but a qualified, provenance-bearing visit-duration contract and formula integration are not yet established. The provisional time scorer requires an injected policy and gates unsupported multi-day use.

## 4. Missing evidence, score validity, and eligibility

- Every one of the six criterion scores is required for a weighted result.
- Missing, stale, invalid, unverified, incomplete, or incompatible evidence yields `insufficientData`.
- Never impute zero or redistribute weights.
- A genuine, evidence-supported criterion score of `0.0` is valid and distinct from unavailable evidence.
- Interest and Activity Match with no preferences is explicitly neutral `1.0`; it is not missing evidence.
- Eligibility is evaluated separately from score. Only explicit hard eligibility predicates exclude a candidate. A zero criterion score alone does not exclude it, and criterion scorers must not create eligibility rules.

The existing ranker already separates eligibility and scoring, requires all six scores, and avoids missing-score zero imputation and weight redistribution. The current eligibility evaluator checks dataset presence, accepted destination approval status, required accreditation status, and declared suitability-code support. Confirm the operational source/values for those hard predicates as the evaluator is wired to production inputs. The ranker accepts `[0,100]`, so it does not yet implement this approved scale.

## 5. Data mapping and provenance requirements

1. **Category/activity mapping:** establish canonical identifiers and a controlled, versioned crosswalk. Record mapping source/version, activity identifiers, active/published state, completeness, and retrieval/freshness where applicable. Do not create inferred crosswalk entries from labels.
2. **Ratings:** configure one approved source consistently; retain raw value, source, verified state, retrieval timestamp, and the 90-day freshness determination. Confirm source-level distinction between observed zero and default/unrated data.
3. **Weather:** retain forecast source, destination coordinates, requested date/time and coverage, retrieval/freshness state, and versioned activity requirements. Keep severe warnings as a separate signal.
4. **Costs:** retain mandatory component, amount, PHP currency, unit/basis, quantity, package terms, verified-free evidence, source, verification, retrieval/freshness, and completeness. Do not force incompatible package units into per-person amounts.
5. **Routing:** retain provider, route mode, origin/destination identifiers or coordinates, road distance, duration, units, retrieved/freshness times and route identity. OSRM is the intended initial provider; endpoint deployment, credentials/hosting, quotas, terms, availability and production suitability require separate technical review. Do not use the public demo endpoint as an assumed production service.
6. **Visit duration and time:** retain destination visit-duration value, unit, provenance, estimate status and intended day. Required time is one-way route duration plus visit estimate only; do not add excluded components implicitly.

## 6. Required implementation changes

This section describes work for a future authorized implementation task; it does not authorize it.

### Models and services

- Migrate `CarsScoreContract`, engine inputs/outputs, `CarsPreparedCriterionInput`, provider records, explanation formatting and downstream consumers from `[0,100]` to `[0,1]`; keep percentage formatting at presentation boundaries only.
- Preserve exact six-key weight validation and add/retain tests for sum `1.0`; label the approved operational profile distinctly from the historically provisional test profile without claiming survey revalidation.
- Implement an authoritative versioned preference/activity mapping and complete activity retrieval/published-active selection; update matcher to return match count/denominator evidence required by the approved fraction and distinct-preference semantics.
- Configure the single rating source and enforce maximum age 90 days from retrieval at assessment time.
- Add weather activity-requirement data and selection/coverage service, with the specified average and no-score path for incomplete evidence.
- Add a distinct per-person destination-visit budget input and mandatory destination-cost evidence model/aggregator; preserve existing whole-trip budget fields and MO-GA semantics.
- Implement a concrete OSRM-backed `TravelRoutingProvider` behind the interface, with provider/evidence provenance, route identity, request cancellation/error handling, freshness and recomputation after origin/destination/mode changes. Provider hosting/endpoint must be approved separately; no credentials or deployment are defined here.
- Add an explicit visit-duration evidence contract and combine it with one-way route duration for the specified daily CARS time score. Keep itinerary scheduling in MO-GA.
- Keep the unavailable provider as default until all six policies and evidence paths are wired and separately authorized.

### UI and input changes

- Define an explicit `[0,1]` score-display contract; display percentage only by multiplying for formatting.
- Add or verify tourist input for positive `DmaxKm`, selected origin/mode, and the per-person destination-visit budget. Do not reuse total-trip budget without an explicit presentation/data contract.
- Ensure the intended visit date/day is explicit for forecast and available-time assessment, and provide a governed maintenance path for published activity-weather requirements rather than inferring them in the tourist UI.
- Ensure the UI can present insufficient evidence and its reason distinctly from a valid zero; do not silently remove candidates or turn unavailable values into zero.
- Preserve confirmed tourist preference semantics and use no-preference neutral scoring only for Interest and Activity Match. Do not use that neutral value to assert a match exists.

## 7. Required tests

Add/update focused tests before integration:

| Area | Required cases |
|---|---|
| Scale/ranking | `[0,1]` bounds; exact six weights; weighted-sum arithmetic; score `0.0`; no `[0,100]` leakage; no missing-score imputation or redistribution; deterministic tie behavior preserved. |
| Interest/activity | Controlled mapping versions; distinct duplicate preference handling; full/partial/no-match; no preference = `1.0`; incomplete mapping/activity = insufficient; provenance/version and stale evidence. |
| Rating | Source configuration; ratings 0, 2.5, 5; source-confirmed zero vs default/unrated; age exactly at and beyond 90 days; invalid, missing and unverified values. |
| Weather | Preference-filtered activity set; no-preference all active published activities; suitable/caution/unsuitable mapping; arithmetic average; forecast intended-time coverage; missing/incomplete requirement or forecast = insufficient; severe warning remains separate; no WRS reuse. |
| Budget | PHP compatible mandatory costs; verified free versus unknown zero; formula capped at 1; package/group division only with terms and group size; exclusions; unsupported currency and no FX; incomplete/stale/unverified inputs = insufficient. |
| Distance | Route source/mode/origin/endpoint match; distance 0, at `Dmax`, above `Dmax`; positive `Dmax`; route invalidation on input change; no geometry fallback; unavailable route; zero score does not exclude. |
| Available time | Positive required duration; zero and adequate available minutes; cap at 1; intended-day evidence; route plus visit time; multi-day day separation; no carryover/return assumptions; missing route/visit duration = insufficient. |
| Eligibility/provider | Explicit hard eligibility separate from numeric score; zero scores remain rankable; incomplete evidence remains insufficient; default provider remains unavailable; no live integration without separate authorization. |

## 8. Integration sequence

1. Implement the common `[0,1]` migration and weight-profile semantics with engine/provider regression tests.
2. Establish the controlled category/activity data mapping and destination activity retrieval; implement the approved interest fraction and neutral no-preference case.
3. Configure one rating source and enforce the 90-day evidence window.
4. Add activity-specific weather requirement records and destination/visit-time forecast coverage.
5. Add the per-person destination-visit budget input and complete mandatory-cost evidence path.
6. Implement and validate the OSRM adapter and route provenance/recomputation policy; do not rely on a public demo endpoint for production.
7. Add visit-duration evidence and the approved daily time score.
8. Wire all six approved scorers through the assessment preparer/provider only after all missing-evidence and eligibility behavior passes tests; keep the unavailable provider as default until a separate activation authorization.

The dependencies in Tasks 42/64 remain relevant: scale before scorers; weights before final ranking; mapping before authoritative interest scoring; rating source before normalization; activity-weather requirements before weather scoring; budget basis/currency before budget scoring; route source/origin/mode/`DmaxKm` before distance scoring; time interpretation and visit duration before time scoring; and missing-evidence behavior before production integration.

## 9. External dependencies and implementation limitations

- No adviser/researcher academic validation is recorded by this owner policy. Manuscript updates, if needed, require academic review and a separate authorized editorial task.
- No actual category crosswalk, activity-weather requirement catalog, rating provider credentials, or production rating integration is supplied.
- No concrete OSRM adapter or production endpoint decision exists. Intended OSRM use is not evidence of a working or production-ready service.
- Existing destination data and database fields may lack the verified cost/activity provenance required; no database access, schema change, or data migration is authorized here.
- Current CARS model/engine/scorers use `[0,100]`; production source migration is pending and out of scope for this document task.
- MO-GA, weather self-healing, trip feasibility, reservations/Pre-Booked records, CARS eligibility predicates, and external provider availability are separate contracts and are not changed here.

## 10. Explicit non-goals

- Do not modify source, tests, schema, database data, manuscript, or provider configuration under this documentation task.
- Do not connect provisional scorers to live recommendations or replace `UnavailableCarsRecommendationProvider`.
- Do not invent category records, rating data, credentials, route results, public service endpoints, or provenance.
- Do not modify MO-GA, circuit/manual planning, self-healing, reservations, Supabase, or deployment.
- Do not claim adviser approval, independent statistical validation, or academic validation from the project owner operational decision.
- Do not treat the specification itself as implementation authorization.

## References

- `docs/TASK_64_CARS_ADVISER_DECISION_RECORD.md`, D64-01–D64-10.
- `docs/TASK_42_SAMALNAV_MATHEMATICAL_MODEL_DECISION_REGISTER.md`, CARS-01–11 and operational policy addendum.
- `docs/TASK_63_CARS_CONSOLIDATED_POLICY_REVIEW.md`.
- `docs/TASK_44_ADVISER_MATHEMATICAL_DECISION_SHEET.md`; academic questions remain unanswered.
- `lib/models/cars_models.dart`, `lib/models/destination_record.dart`, `lib/models/itinerary_draft.dart`.
- `lib/algorithms/cars_engine.dart`, `cars_assessment_input_preparer.dart`, `cars_interest_activity_matcher.dart`, `cars_interest_activity_scorer.dart`, `cars_travel_assessment.dart`, and `cars_provisional_*_scorer.dart`.
- `lib/services/cars_recommendation_provider.dart`, `lib/services/open_weather_map_service.dart`, `lib/screens/tourist_screens/system_generated_planning_page.dart`.

## Closeout

Task 65 records an owner-approved operational CARS baseline and a source-aligned future implementation specification. It does not change code, tests, manuscript, schema, or data; run tests/builds; grant implementation authorization; or represent adviser/researcher approval. The current CARS engine and scorers still require implementation changes, and live recommendations remain disabled.
