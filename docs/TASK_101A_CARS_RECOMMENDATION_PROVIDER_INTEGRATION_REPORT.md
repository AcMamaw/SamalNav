# Task 101A — CARS Recommendation Provider Integration Report

**Project:** SAMAL NAV  
**Date:** 7 December 2026  
**Status:** Local injectable integration implemented; production recommendations remain unavailable.

## Summary

The existing recommendation provider boundary now assembles all six prepared criterion inputs, applies only a caller-injected scoring policy, evaluates destination eligibility separately, and sends the fixed six-score map through the existing CARS engine. It returns ranking, exclusions, provenance, run status, and safe diagnostics. A failure while assessing one destination leaves that destination unscored and does not prevent other candidates from being evaluated.

The existing System-Generated Planning dependency-injection path is sufficient for local tests. Its default remains `UnavailableCarsRecommendationProvider`. No production evidence source or scoring policy was connected, and no recommendation was activated for ordinary users.

## Existing implementation reused

- `CarsRecommendationProvider`, `UnavailableCarsRecommendationProvider`, `CarsRecommendationAssessmentSource`, and the existing prepared-provider boundary in `lib/services/cars_recommendation_provider.dart`.
- `CarsAssessmentInputPreparer` and `CarsCriterionScoringPolicyApplier` for the six typed evidence inputs and injected score rules.
- `CarsRecommendationEngine`, the shared `[0,1]` `CarsScoreContract`, the operational `CarsWeightProfile`, and the separate eligibility evaluator.
- Existing criterion evidence types and provenance from the interest/activity matcher, rating, weather, budget, travel, and available-time assessment components.
- The existing System-Generated Planning injection point in `PlanPage` and `SystemGeneratedPlanningPage`. Manual Selection and Circuit-Based Planning continue to use their separate flows.

The six isolated criterion scorers remain provisional where their own policy or source requirements are unresolved. This provider does not silently connect those `[0,100]` components to the shared `[0,1]` engine contract.

## Integrated provider behavior

`PreparedCarsRecommendationProvider` now:

1. Validates the supplied `TripConfiguration`; invalid context raises a typed `missingConfiguration` exception.
2. Loads assessment records through the injected source. A source error raises a sanitized `providerFailure` exception.
3. Rejects blank or duplicate destination IDs.
4. Evaluates eligibility before invoking any score policy. Ineligible destinations remain excluded and their scores are not requested.
5. Prepares candidate-specific evidence for all six criteria and invokes only the explicitly injected `CarsApprovedCriterionScoringPolicy`.
6. Verifies one result exists for every criterion; a present score must have qualified evidence, a rule reference, an available score status, and a finite value in `[0,1]`.
7. Passes the six-key score map to the existing engine. Missing or invalid criteria remain null and cannot rank; weights are not redistributed.
8. Returns the existing engine ranking with criterion contributions, exclusions, per-destination assessment inputs and provenance, run status, and diagnostics.

An exception during one candidate's assessment is isolated. That candidate receives six null scores and is excluded; no substitute values are fabricated. Other candidates continue through the same pipeline.

The package distinguishes `recommendationsAvailable`, `partialEvidence`, `noEligibleDestinations`, `insufficientEvidence`, `unconfirmedPreferences`, and `missingConfiguration`. Source/configuration failures are typed exceptions with corresponding `providerFailure` or `missingConfiguration` status because no package exists for those failed runs.

Explicit no-preference is treated as usable evidence only when the preference assessment itself and the preparation input both confirm the empty preference state with a valid confirmation timestamp. The scorer still must be explicitly injected to assign a number; the preparer does not assign zero or any default score.

## Operational weights and score contract

The explicit `withOperationalWeights` factory uses the existing owner-approved operational profile:

| Criterion | Weight |
|---|---:|
| Interest and Activity Match | 0.1548 |
| Public Destination Rating | 0.1718 |
| Weather Suitability | 0.1695 |
| Budget Compatibility | 0.1785 |
| Travel Distance Suitability | 0.1627 |
| Available Travel-Time Compatibility | 0.1627 |
| **Total** | **1.0000** |

This factory configures weights only; callers must separately supply an eligibility policy, and a score policy is optional. No weight profile or score policy was made a system default. The existing validator requires exactly six finite, nonnegative weights whose sum is one within its configured tolerance; it does not silently normalize them.

## Synthetic end-to-end example

The provider tests use locally constructed synthetic evidence and a test-only injected policy. These are not production records or approved criterion formulas.

Candidate A's six synthetic scores are `(1.0, 0.5, 0.0, 0.8, 0.25, 0.5)`. Applying the operational weights gives:

```text
0.1548×1.0 + 0.1718×0.5 + 0.1695×0.0
+ 0.1785×0.8 + 0.1627×0.25 + 0.1627×0.5
= 0.505525
```

Candidate B's six synthetic scores are all `0.7`, giving `0.7`. The existing engine ranks B before A and preserves each destination UUID and A's six weighted contributions. A weather score of `0.0` remains a valid score and contributes zero; it is distinct from missing evidence, which leaves the candidate unranked.

## Eligibility and evidence limitations

The provider preserves eligibility as a gate separate from preference ranking. Ineligible destinations are reported as such. Eligible destinations without all six qualified scores remain insufficient-evidence exclusions rather than recommendations. A mixture of ranked and evidence-excluded destinations is reported as partial evidence.

Tasks 98 and 99 document why an authoritative production assessment source and numeric scoring policy are still unavailable. Outstanding evidence gaps include destination category UUID mapping and an approved activity crosswalk; activity publication evidence; qualified public rating source, scale, verification and freshness; complete cost provenance and compatible currency/basis; activity-specific weather requirements and qualified forecast coverage; qualified OSRM route evidence/configuration and distance bounds; and verified visit-duration provenance. This integration does not fill those gaps with application guesses, Haversine distance, default visit time, or synthetic production values.

Criterion scorers that require unresolved numeric rules remain behind the explicit scoring-policy interface. The provided pipeline supports synthetic integration tests but, with no scoring policy, cannot create qualified numeric rankings. Missing, stale, unsupported, incompatible, or invalid evidence remains unscored.

## System-Generated Planning and planning-method boundaries

`PlanPage` already accepts an injectable recommendation provider and otherwise supplies `UnavailableCarsRecommendationProvider`; `SystemGeneratedPlanningPage` also defaults to the unavailable provider. The new provider can be injected for local integration tests through this existing boundary. No synthetic source was installed in either production default.

Manual Selection and Circuit-Based Planning remain independent of CARS. The full regression suite includes the existing manual workflow and circuit-planning tests that exercise those paths without CARS. MO-GA, common-draft behavior, and Pre-Booked arrangements were not changed.

## Files changed for Task 101A

- `lib/algorithms/cars_assessment_input_preparer.dart` — accepts explicitly confirmed no-preference evidence for a caller-injected scoring policy; unconfirmed empty preference states remain insufficient.
- `lib/services/cars_recommendation_provider.dart` — completes run status and diagnostic reporting, candidate failure isolation, typed configuration/provider failures, explicit operational-weight injection, and safe default package status inference.
- `test/cars_assessment_input_preparer_test.dart` — covers the confirmed no-preference evidence gate.
- `test/cars_recommendation_provider_test.dart` — covers weighted synthetic ranking and contributions, valid zero, preference confirmation, incomplete evidence, candidate failure isolation, eligibility, and provider/configuration failures; asserts the production default remains unavailable.
- `docs/TASK_101A_CARS_RECOMMENDATION_PROVIDER_INTEGRATION_REPORT.md` — this report.

No production security, database, Supabase, manuscript, MO-GA, routing, or recommendation-default changes were made. Pre-existing Task 100E worktree changes and untracked files were preserved.

## Validation

Flutter commands used analytics suppression and the previously successful elevated SDK access workflow. A first sandbox test attempt remained silent for several minutes; only that test command was stopped. The elevated retry completed, and no unrelated Dart/IDE processes were terminated.

| Check | Result |
|---|---|
| Focused provider + input preparer tests | **Passed** — 33 tests, exit code 0 |
| Focused provider tests after final lint cleanup | **Passed** — 18 tests, exit code 0 |
| Complete Flutter test suite | **Passed** — 495 tests, exit code 0; 8 more passing tests than the Task 100E baseline of 487 |
| Dart format on four changed Dart files | **Passed** — 0 files changed |
| `flutter --suppress-analytics analyze --no-pub` | **Completed with informational findings** — exit code 1 for nine `info` lints; zero errors or warnings. All nine are in pre-existing files outside this task's implementation. |
| `git diff --check` | **Passed** — exit code 0; Git printed line-ending notices for modified files, not whitespace errors. |

The nine analyzer infos concern curly-brace style in `transport_catalog.dart`, two establishment dashboard files, and `establishment_dashboard.dart`. The initial analyzer run also flagged one constructor-style info in this change; it was corrected, then analysis was rerun with only the nine existing infos remaining.

The complete 495-test run preceded that constructor-only style cleanup. The focused 18-test provider suite, formatting check, analyzer, and whitespace check were rerun after the cleanup.

## Remaining requirements before production readiness

- Implement and qualify source adapters for all six criteria against authoritative, current data.
- Resolve the documented category/activity crosswalk and preference evidence semantics.
- Obtain approved numeric scoring policies for each criterion and verify that outputs use `[0,1]` without changing the established formulas.
- Establish qualified freshness, completeness, provenance, unit and source requirements for ratings, weather, costs, routes and visit durations.
- Supply and validate the destination eligibility policy and runtime configuration for an actual deployment.
- Perform separately authorized production integration and review; this task does not authorize deployment or enable recommendations.

The operational weight vector is owner-approved for the operational profile, while its academic validation remains pending in the existing model. No new adviser decisions were made in this task. No production readiness claim is made.

## Recommended next milestone

Implement an injectable, test-only evidence source contract that maps the authoritative destination/activity, rating, weather, cost, route and visit-duration records into the six assessment evidence models. Start by closing the documented activity/preference and destination eligibility evidence mappings. Keep production wiring disabled until every required evidence source and scoring rule is qualified.
