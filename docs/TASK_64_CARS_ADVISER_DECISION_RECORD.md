# Task 64 â€” CARS Adviser Decision Record

**Project:** SAMAL NAV
**Purpose:** Capture actual adviser/researcher answers to unresolved CARS mathematical and evidence-policy questions.
**Record status:** D64-01?D64-10 are **Approved as project-level operational system-design decisions** under Task 65. Adviser/researcher academic validation remains unrecorded and is not implied. This record does not authorize implementation.

## How to use this record

For subsequent adviser/researcher review or owner policy updates:

1. Record the answer in the decision field using the adviser's actual wording or an attached approved reference.
2. Record rationale, conditions, and any cited evidence separately; do not infer them from an option label.
3. Mark an academic decision `Approved` only when the responsible adviser/researcher explicitly confirms it. A project owner may separately record an operational system-design decision; that status does not establish academic validation. Use `Rejected` for an explicitly rejected proposal, `Needs Clarification` for an incomplete or ambiguous answer, and `Not Applicable` only when explicitly determined to be inapplicable.
4. Leave unanswered or unconfirmed items `Pending`.
5. Update the corresponding Task 42 entry after the decision authority confirms the policy; label whether it is a project operational decision or adviser/researcher academic validation. Update Task 44 only when its question wording or answer record needs to change.
6. Revise implementation specifications only after the relevant decisions are confirmed by the appropriate authority. A decision record entry is not coding authorization.

## Decision register

### D64-01 â€” Common scoring scale and normalization

- **Related Task 42:** CARS-02; also CARS-09 and CARS-06 where runtime conversion is discussed.
- **Question requiring decision:** What common scale shall be used for all six criterion scores and the weighted recommendation score: the manuscript/Task 06 target `[0,1]`, the current application contract `[0,100]`, or another explicitly specified scale? State every conversion boundary and display interpretation. Confirm whether the manuscriptâ€™s sample total `.8661` is a normalized score (equivalent display `86.61%`) or whether the applicationâ€™s runtime scale is intended to govern the research result.
- **Manuscript:** Equation (1) and Tables 12â€“13 use normalized criterion examples and a total of `.8661` on `[0,1]`. Task 06 D-02 calls `[0,1]` the finalized target and notes a coordinated migration is required. Task 42 documents the current mismatch.
- **Current application:** `CarsScoreContract` and the ranker accept `[0,100]` scores and produce a weighted result on that scale.
- **Options already evidenced:** Retain `[0,1]` end-to-end; retain `[0,100]` end-to-end with explicit conversion; or specify another common scale and conversions. These are alternatives for confirmation, not preselected answers.
- **Project owner / system-design decision:** Use [0,1] for all six criterion scores and the weighted CARS result; convert the current application [0,100] contract to [0,1]. Display percentages only as presentation formatting. The manuscript example .8661 is not a threshold.
- **Rationale:** The project owner adopts this operational scale to align the application contract with the documented normalized-score target. This is a system-design decision, not adviser approval or independent academic validation.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-02 â€” Survey-derived criterion weights

- **Related Task 42:** CARS-01.
- **Question requiring decision:** Are the manuscriptâ€™s six normalized survey weights authoritative for the research and final ranking as reported (`.1548, .1718, .1695, .1785, .1627, .1627` in the manuscriptâ€™s criterion order), or must their derivation/validity be reviewed or corrected before final use? Identify the supporting sample, instrument, aggregation, and approved source record. Do not change weights without an evidenced decision.
- **Manuscript:** Table 12 lists survey means and normalized weights; the listed weights sum to 1. Table 13â€™s weighted-score example reports `.8661`.
- **Current application:** The engine accepts supplied six-weight maps and validates finite, nonnegative values and a sum approximately equal to 1. It does not derive or establish the survey weights; the profile is explicitly provisional.
- **Options already evidenced:** Retain the published vector pending methods confirmation; review/recalculate only from documented study data; or explicitly label the vector provisional pending validation. Task 42 records these alternatives but does not approve one.
- **Project owner / system-design decision:** Retain the reported normalized survey weights: Interest and Activity Match 0.1548; Public Destination Rating 0.1718; Weather Suitability 0.1695; Budget Compatibility 0.1785; Travel Distance Suitability 0.1627; Available Travel-Time Compatibility 0.1627. They must sum to 1.0. Preserve their reported survey-derived origin; do not claim independent revalidation of underlying research data.
- **Rationale:** The owner adopts the reported vector for the operational ranking configuration while preserving the limits of available research evidence.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-03 â€” Interest and Activity Match

- **Related Task 42:** CARS-03 and CARS-11.
- **Question requiring decision:** Which authoritative, versioned mapping connects tourist interest/preference identifiers to destination activity records? Define a match, and determine how multiple preferences/activities, partial matches, no preference, a supported no-match, and incomplete/unavailable activity evidence affect score availability, numeric score, and destination eligibility. Specify the normalized scoring function and evidence/provenance requirements without equating labels, UUIDs, or activity-category strings absent an approved crosswalk.
- **Manuscript:** Table 6 describes matching tourist interests/preferred activities to destination offerings. Equation (1) includes `P(d)`; Table 13â€™s `S_p = 0.90` is illustrative. No numeric match function, identifier crosswalk, partial-match rule, or no-match result is defined.
- **Current application:** The matcher supports exact identifier overlap only with an explicitly supplied mapping marked authoritative; it preserves match states and provenance information. The scorer requires an injected rule and supplies no default formula. Existing repository data do not establish a canonical crosswalk or complete destination activity relationships.
- **Options already evidenced:** Keep results non-scoreable until mapping and rule are approved; define an explicit authoritative exact-ID mapping and then approve a numeric aggregation; or specify another evidenced mapping/scoring policy. No current numeric option is approved.
- **Project owner / system-design decision:** Use matchedDistinctPreferences / totalDistinctPreferences. Use canonical category identifiers and a controlled, versioned mapping; count each distinct preference once and support partial matches. A verified no-match scores 0.0. No preference scores neutral 1.0. Incomplete or unavailable activity/mapping evidence is insufficient evidence. Do not equate labels or identifiers without an authoritative mapping.
- **Rationale:** The owner selects this operational match rule and neutral no-preference behavior. The mapping must be controlled/versioned; actual category records and crosswalk entries are not supplied by this decision.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-04 â€” Public Destination Rating

- **Related Task 42:** CARS-03 and CARS-09.
- **Question requiring decision:** What public-rating source, raw scale, verification, retrieval-time, freshness, and cross-source comparability requirements qualify a rating? Does a raw zero mean an observed rating or missing/default/unrated data? Is `S_R(d)=rating/5` on `[0,1]` approved, conditional on a verified common `[0,5]` source scale, or should another documented normalization be used?
- **Manuscript:** Table 6 refers to publicly available ratings. Equation (1) includes `R(d)`; Table 13â€™s `.85` is illustrative. The manuscript does not specify the raw scale, zero semantics, or normalization.
- **Current application:** The preparer requires database-sourced, verified, current rating evidence with source and retrieval/freshness timestamps. The isolated provisional scorer accepts `[0,5]` and computes `rating/5 Ã— 100`; this does not approve the scale or rule. Historical zero-default semantics remain uncertain.
- **Options already evidenced:** Keep rating unscored pending source/scale evidence; conditionally approve linear normalization after source and zero semantics are established; or provide another researcher-approved normalization. Do not invent sample-size or confidence adjustments.
- **Project owner / system-design decision:** Use rating / 5. Require one consistently configured public-rating source and a verified rating in [0,5], with an initial freshness limit of 90 days. Preserve source/retrieval metadata. A source-confirmed zero is valid; missing, default, stale, or unverified ratings are unavailable. Do not add review-count or confidence adjustments.
- **Rationale:** The owner adopts this operational normalization and initial freshness limit. The source must be configured consistently; no provider credentials, rating data, or external integration are established here.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-05 â€” Weather Suitability

- **Related Task 42:** CARS-03 and CARS-10.
- **Question requiring decision:** What construct is CARS Weather Suitability measuring (destination/activity suitability, comfort, safety, or a defined combination)? Specify authoritative activity-weather requirements, forecast location and visit-time coverage, freshness, mixed/partial forecast aggregation, missingness, normalization, and the score function. Confirm that the self-healing WRS model and its thresholds are separate and are not implicitly the CARS criterion rule.
- **Manuscript:** Table 6 qualitatively describes suitability under current or forecast weather. Equation (1) includes `W(d)`; Table 13â€™s `S_w = 1.00` is illustrative. No CARS weather formula or activity requirements are defined.
- **Current application:** Forecast service exposes conditions, timestamps, location, and coverage. The provisional scorer validates forecast and caller-supplied activity-specific requirement evidence, then requires an injected policy. No complete authoritative activity-weather mapping or default score function exists.
- **Options already evidenced:** Keep the criterion unavailable until requirements and a scoring policy are approved; or approve an explicit source-backed mapping, time/location coverage rule, aggregation, and formula. WRS reuse is not established by the CARS evidence.
- **Project owner / system-design decision:** Use activity-specific compatibility values: Suitable 1.0, Caution/partially suitable 0.5, Unsuitable 0.0; average over relevant published destination activities. Maintain explicit activity weather requirements and evaluate destination forecast evidence for intended visit date/time. Missing requirements or forecast coverage is insufficient evidence. Keep severe-weather warnings separate from numeric scoring; do not reuse self-healing WRS formulas or thresholds. Select activities matching tourist preferences when present; otherwise use all active published destination activities. Incomplete activity records or weather requirements are insufficient evidence.
- **Rationale:** The owner adopts this operational classification and activity selection rule. The model remains dependent on maintained activity requirements and qualified forecast coverage; this does not establish that those data/integrations exist.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-06 â€” Budget Compatibility

- **Related Task 42:** CARS-03 and CARS-07.
- **Question requiring decision:** Define the destination-level budget comparison: budget horizon and basis (per person/group), applicable cost components, cost units and quantities, package overlap, currency compatibility/conversion authority, source verification/freshness, and treatment of missing or partial prices. Specify the normalized CARS function and whether budget incompatibility affects ranking only or eligibility. Do not use MO-GA Equation (8) as the CARS score without an explicit methodology decision.
- **Manuscript:** Table 6 describes compatibility between estimated destination cost and tourist budget. Equation (1) includes `B(d)`; Table 13â€™s `.80` is illustrative. No destination-level budget formula is given. Equation (8) is a separate itinerary budget penalty.
- **Current application:** A budget evidence assessor validates cost completeness, unit/basis, currency match, source and freshness; it performs no currency conversion. The provisional scorer requires a caller-supplied currency allow-list and scoring policy and has no default formula. Existing raw destination entrance fee data lack a verified source/unit/freshness contract.
- **Options already evidenced:** Keep unscored until scope and formula are approved; or approve a destination cost model and scoring rule with explicit supported units/currency policy. No free-price or missing-as-zero option is supported by existing policy.
- **Project owner / system-design decision:** Use a per-person destination-visit budget and verified mandatory destination cost. If cost is zero and verified_free is true, score 1.0. Otherwise for positive cost, score = min(1.0, perPersonBudget / perPersonCost). Use PHP initially. Include mandatory admission and activity/package fees; exclude optional purchases, transport, accommodation, and meals unless explicitly represented as mandatory destination charges. Divide group/package costs only when terms and group size support it. No automatic currency conversion. Missing, unverified, incomplete, or incompatible cost is unavailable, not free. Keep whole-itinerary budget handling separate in MO-GA.
- **Rationale:** The owner adopts this operational cost scope and formula. Existing total-trip budget fields must not be silently reinterpreted as the per-person destination-visit input.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-07 â€” Travel Distance Suitability

- **Related Task 42:** CARS-03 and CARS-06.
- **Question requiring decision:** Confirm whether manuscript Equation (2), `D(d)=1-d/D_max` for `dâ‰¤D_max`, otherwise `0`, is the intended score rule and specify operational inputs: authoritative road-distance source, origin policy, mode, endpoint identity, units, evidence freshness, and how the touristâ€™s `D_max` is supplied. Confirm whether a score of zero above `D_max` is ranking-only or also makes a destination ineligible.
- **Manuscript:** Section 2.3.2.1.1.4 and Equation (2) describe OSM/OSRM road-network distance from tourist location and preferred maximum distance. The equation returns zero above the maximum; it does not define that as ineligibility.
- **Current application:** Provisional scorer implements the piecewise formula on runtime `[0,100]`, requires explicit positive finite `D_max` in kilometers and a provider-backed route leg, and rejects straight-line geometry. No concrete OSRM provider or approved freshness threshold was found. The scorer cannot currently prove the selected leg is origin-to-candidate.
- **Options already evidenced:** Keep the scorer provisional until route source/input semantics and scale are confirmed; approve Equation (2) with specified evidence and zero-score semantics; or record an academically approved alternative. Do not substitute Haversine distance for road distance.
- **Project owner / system-design decision:** Use score = max(0.0, 1.0 - roadDistanceKm / DmaxKm). Require provider-backed road-network distance, tourist-selected trip origin and mode, and tourist-supplied positive DmaxKm. OSRM is the intended initial routing provider, consistent with the manuscript, but no public demo endpoint is assumed production-ready. No Haversine fallback. Recalculate after origin, destination, or mode changes. Zero score affects ranking only, not eligibility. Missing route evidence is unavailable.
- **Rationale:** The owner adopts the operational formula/input policy while routing remains gated on a qualified OSRM adapter/provider and evidence contract. The intended provider choice does not establish deployment readiness.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-08 â€” Available Travel-Time Compatibility

- **Related Task 42:** CARS-03 and CARS-08.
- **Question requiring decision:** What does this destination-level criterion compare: preferred travel duration, available daily time, total trip duration, or another defined allowance? Define how destination-required time is calculated, which route/visit/wait/meal/transfer components count, how single-day and multi-day allowances are represented without assuming even allocation or carryover, and the numeric scoring function and missingness rule.
- **Manuscript:** Table 6 uses â€œPreferred Travel Timeâ€ and describes compatibility with preferred/available duration; the criterion list calls it â€œAvailable Travel Time Compatibility.â€ Table 13â€™s `.90` is illustrative. No CARS time formula is specified. Task 06â€™s reciprocal formula is marked proposed, not approved.
- **Current application:** Trip configuration has duration days and available hours/day. Travel assessment has provider-backed route durations, but does not include visit/wait/meal/transfer time. The provisional scorer validates prepared daily evidence, preserves day boundaries, gates unsupported multi-day inputs, and requires an injected policy.
- **Options already evidenced:** Keep no numeric score until the time quantity/scope and formula are approved; or define a destination-level time model with explicit evidence and multi-day semantics. Do not treat preferred duration as available time absent an explicit decision.
- **Project owner / system-design decision:** Use score = min(1.0, availableMinutes / requiredMinutes), where requiredMinutes = oneWayRouteDurationMinutes + estimatedVisitDurationMinutes. Require positive, valid required duration and use availability for the intended visit day. Preserve day boundaries for multi-day trips. Do not assume even allocation, carryover, return time, meals, waiting, or transfers. Missing route or visit duration is unavailable. MO-GA handles itinerary-level scheduling.
- **Rationale:** The owner adopts this destination-level operational time rule and its stated exclusions. It does not replace MO-GA scheduling or define excluded durations implicitly.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-09 â€” Missing, stale, incomplete, or unavailable evidence

- **Related Task 42:** CARS-03 and CARS-04; criterion-specific evidence requirements in CARS-06â€“11.
- **Question requiring decision:** Should a candidate with any missing, stale, incomplete, invalid, unverified, or incompatible required criterion evidence remain `insufficientData` and be excluded from scored ranking, or is a different explicit policy approved? If different, specify separately for each criterion whether partial scoring, weight redistribution, imputation, or an unavailable result is allowed and how unknown differs from a genuine score of zero.
- **Manuscript:** No complete CARS missing-data formula or cross-criterion policy is specified. Unknown price/time/forecast/rating semantics are not resolved by the example scores.
- **Current application:** Preparer withholds non-scoreable evidence. Engine requires all six required scores; missing values produce `insufficientData`, with no zero-imputation or redistribution. Provisional scorers return no score when policy/evidence is unavailable.
- **Options already evidenced:** Retain current fail-closed behavior; or define and approve explicit criterion-specific partial/imputation rules with evidence justification. Existing project policy rejects treating unverified prices as free and unknown travel time as zero.
- **Project owner / system-design decision:** All six required criterion scores must be available for a weighted CARS result. Missing, stale, invalid, unverified, or incomplete evidence returns insufficientData. Do not impute zero or redistribute weights. A genuine evidence-supported zero remains valid. No preference for Interest and Activity Match is neutral 1.0, not missing evidence.
- **Rationale:** The owner adopts fail-closed missing-evidence handling, with the explicit neutral no-preference exception and distinction between valid zero and unavailable evidence.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

### D64-10 â€” Destination eligibility versus ranking

- **Related Task 42:** CARS-05; cross-references CARS-06â€“11 where a criterion score may be mistaken for an eligibility gate.
- **Question requiring decision:** What are the exact hard eligibility predicates and evidence sources, and which conditions only affect numeric ranking? Confirm whether a low or zero criterion score (including distance above `D_max`, budget incompatibility, or a valid no-match) can make a destination ineligible, or whether only separately defined hard constraints do so. Should eligibility remain independent from the weighted score?
- **Manuscript:** Eligible destinations are distinguished from recommendation scoring, but the complete eligibility predicate and each criterionâ€™s eligibility effect are not defined.
- **Current application:** Eligibility is evaluated separately; ineligible candidates do not receive recommendation scores. The engine does not itself establish the complete approved eligibility predicate.
- **Options already evidenced:** Keep eligibility independent from score and enumerate hard predicates; or explicitly approve criterion conditions as eligibility constraints. No automatic ineligibility from a zero score is established.
- **Project owner / system-design decision:** Keep eligibility separate from weighted CARS scoring. Only explicit hard eligibility predicates exclude a destination. A zero criterion score does not independently make a destination ineligible. Do not create eligibility conditions inside criterion scorers.
- **Rationale:** The owner adopts separation between hard eligibility and ranking, preventing a criterion score from silently becoming an exclusion rule.
- **Approval status:** `Approved` (project-level operational policy; not adviser/researcher academic validation)
- **Decision date:** 2026-11-29  
  **Decision authority:** Project owner / system-design decision  
  **Approval basis:** Project owner's explicit direction in Task 65. No adviser name, signature, or approval is recorded.

## Dependency relationships

These decisions must be treated as linked where one determines the meaning of another:

1. **D64-01 scale** must be settled before criterion scorer outputs, weighted totals, displays, and thresholds can be finalized.
2. **D64-02 weights** must be confirmed before enabling the final weighted ranking; the vectorâ€™s sum validation alone does not establish research authority.
3. **D64-03 interest/activity** requires the authoritative mapping and destination activity completeness before an authoritative match score can be defined.
4. **D64-04 rating** requires source/scale/zero semantics before final normalization.
5. **D64-05 weather** requires activity requirements and forecast coverage/freshness rules before scoring.
6. **D64-06 budget** requires comparable cost and budget basis/currency policy before scoring.
7. **D64-07 distance** requires route source, origin, mode, endpoints, units, and `D_max` before finalizing the score inputs and eligibility relationship.
8. **D64-08 available time** requires a settled interpretation of the time quantity and multi-day evidence before a numeric rule can be implemented.
9. **D64-09 missing evidence** affects whether any partially evidenced candidate can rank and must be resolved before production integration.
10. **D64-10 eligibility** must remain distinguishable from ranking and be reconciled with any criterion-specific zero-score semantics.

These dependencies restate relationships in Tasks 42â€“63; they do not add approval or implementation authority.

## Approval summary

| Decision | Approval status | Decision authority | Date | Reference |
|---|---|---|---|---|
| D64-01 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-02 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-03 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-04 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-05 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-06 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-07 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-08 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-09 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |
| D64-10 | Approved (project-level operational policy) | Project owner / system-design decision | 2026-11-29 | Task 65 |

## References

- `docs/TASK_42_SAMALNAV_MATHEMATICAL_MODEL_DECISION_REGISTER.md`, CARS-01â€“11.
- `docs/TASK_44_ADVISER_MATHEMATICAL_DECISION_SHEET.md`, especially B1 and criterion-specific clarification prompts.
- `docs/TASK_63_CARS_CONSOLIDATED_POLICY_REVIEW.md`.
- `docs/TASK_06_CARS_FINAL_POLICY_DECISIONS_AND_IMPLEMENTATION_AUTHORIZATION.md`.
- Original manuscript: `manuscript/SAMAL NAV  (1).docx`, Equation (1), Equation (2), Tables 6, 8, 12, and 13.

**Implementation status:** No decision is approved by this record. Production CARS integration remains gated by the applicable unconfirmed policies and separate implementation authorization. The default recommendation provider remains unavailable.
