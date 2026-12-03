# Task 44 — Adviser Mathematical Decision Sheet

**Project:** SAMAL NAV
**Purpose:** Record adviser decisions needed to make the mathematical methodology reproducible and guide later manuscript and implementation work.
**Status:** Questions are unresolved unless the adviser records an answer below. This sheet does not authorize implementation or amend owner decisions.

## Existing owner policies to preserve

These are constraints on any answer, not questions for re-approval here:

- **Pre-Booked** refers to information entered by the tourist about arrangements already made externally. SAMAL NAV stores this information locally with the itinerary; it does not create, confirm, cancel, pay for, or verify those external arrangements. The existing establishment-side `reservations` and `payments` features are separate and are not authorized for removal by this sheet.
- CARS has six approved criteria and is used before MO-GA only in System-Generated Planning. Manual Selection and Circuit-Based Planning remain distinct; circuits are geographic groupings, not required visit order.
- Tourists may review and edit selected destinations. Fixed Pre-Booked commitments and completed stops must not be silently removed, rearranged, or modified. The tourist must review and approve a proposed schedule change before it is applied.
- Unknown or unverified travel time is unknown, not zero, and cannot establish feasibility. Feasibility states are **Feasible**, **Infeasible**, and **Indeterminate**. An Indeterminate draft may be generated with a clear label; optional destinations whose feasibility is unknown are excluded from the verified subset.
- Missing or unverified prices are not zero. The selected trip starting point is not automatically live GPS.

The current application does **not** yet implement a complete Pre-Booked commitment model, local persistence/editing workflow, or MO-GA integration. The approved policies below describe requirements, not completed features.

These policies are recorded in the Task 31A owner-decision addenda and consolidated in Tasks 32B/33A. The questions below do not reopen them; they seek technical and research definitions needed to implement them faithfully.

## Part A — Original manuscript clarifications

### A1. MO-GA Equation (4): Manual Selection and Circuit-Based Planning

**Verified printed expression:**

`F = [1/(α·D_norm + β·T_norm)] · P_budget · P_time`

Under this literal expression, if both penalties are zero, fitness is zero. This is materially different from Equation (3), which uses a CARS-score numerator and subtracts the penalties.

**Adviser decision:** Is the literal multiplicative-penalty expression intentional, including zero fitness when both penalties are zero, or does Equation (4) require correction? If correction is intended, please provide or attach the authorized expression; do not infer it from Equation (3).

**Answer / exact approved expression:** _______________________________________________

### A2. Weather Risk Score Equation (13)

**Printed expression:** `Σ(X_i × X_i)/n`
**Worked example expression:** `Σ(W_i × R_i)/n`

Table 27 defines `W_i` as weather severity and `R_i` as destination exposure. The worked example uses their products and obtains `WRS = 0.5625`.

**Adviser decision:** Which expression represents the intended mathematical model? If neither is correct, provide the intended expression and definitions of its variables.

**Answer / exact approved expression:** _______________________________________________

### A3. Weather action at exactly `WRS = 0.75`

The embedded rule gives:

- Adjust: `0.50 ≤ WRS ≤ 0.75`
- Reopt: `WRS ≥ 0.75`

Both conditions include exactly `0.75`; elsewhere the manuscript classifies `WRS ≥ 0.75` as High Weather Risk.

**Adviser decision:** Which action applies at exactly `WRS = 0.75`? Please provide the mutually exclusive boundary rule to use consistently in the diagram and tables.

**Answer / approved boundary and action:** ____________________________________________

## Part B — Research methodology decisions

### B1. CARS: weights, scale, criterion functions, and missing data

**Manuscript currently states:** six criteria combined as `RS(d)=Σ_i w_i S_id`, with survey-derived weights `.1548, .1718, .1695, .1785, .1627, .1627`. The example uses 0–1 scores and reports `.8661` (86.61%). Only the distance criterion has an explicit score formula; the other five mappings and a complete missing-data rule are not specified.

**Current implementation:** the ranker accepts supplied six-criterion weights and scores on a 0–100 scale. It requires a score for each criterion to rank a candidate and returns insufficient data when scores are missing. Scoring is delegated to a policy interface; a complete approved production scoring policy for all six criteria is not established.

**Adviser decisions:**

1. Do the published survey weights remain authoritative as reported, or should their derivation/validity be reviewed before use? The six criteria remain fixed.
2. Should the common score scale be 0–1 or 0–100? Specify any conversion and displayed scale.
3. What is the exact scoring function, input evidence, direction, and range for each of the six criteria? Attach a continuation page if needed; do not add criteria without separate approval.
4. When a criterion is missing, incomplete, stale, or unverified, should the candidate remain unscored/insufficient-data, or is another explicit rule intended? Do not treat unknown as zero unless that is expressly justified and approved.

**Criterion-specific clarification prompts:**

- **Interest/activity:** Which authoritative, versioned mapping connects tourist preferences to destination activity records, and how should multiple or partial matches, no preference, no match, and incomplete activity evidence affect score availability, score, and eligibility?
- **Public rating:** What rating scale and source qualify; does zero represent an observed rating or an unrated/default value; and what verification and freshness rules apply?
- **Weather:** What activity-specific requirements, forecast coverage/freshness, and aggregation rule define suitability? Keep this separate from self-healing Weather Risk Score (WRS).
- **Budget:** What cost components, price units, currency and budget basis are comparable, and how do incomplete/unverified prices affect score availability and eligibility?
- **Distance:** Does Equation (2) use provider-backed road distance, what origin/mode and evidence qualify, and how is the tourist's `D_max` supplied? A score of zero above `D_max` is not automatically an eligibility rule.
- **Available travel time:** Does the criterion concern destination-level travel time, daily available time, preferred duration, or another defined quantity, and how are route-only versus visit/transfer time and multi-day evidence handled?

These prompts identify unresolved methodology details; they do not select answers or amend prior decisions.

**Answer / approved methodology or reference:** ________________________________________

________________________________________________________________________________

### B2. MO-GA: optimization model and final solution

**Manuscript currently states:** Equation (3) is a scalar fitness expression with normalized distance/time, CARS scores, and budget/time penalties; Equation (4) is shown in Part A. The text describes a highest-fitness feasible candidate and permutation-based genetic operations.

**Current implementation:** MO-GA uses Pareto ranking over three minimization objectives: route distance, negative attractions-fit, and variance of travel-plus-visit duration. It uses Pareto dominance/crowding in selection and ultimately selects the minimum-distance member of the first front. It does not use the manuscript’s CARS-score numerator or budget penalty.

**Adviser decisions:**

1. Is the intended research method scalar fitness (as the manuscript equations present) or Pareto multi-objective optimization (as the current engine does)?
2. Which objectives belong in the approved model, and which are hard constraints rather than soft penalties? State whether CARS score contributes only to System-Generated Planning.
3. How should the final solution be selected from feasible candidates or a Pareto front, including ties and the case where no candidate is Feasible?
4. Which genetic operators and stopping conditions are part of the approved method? Confirm whether the manuscript or implementation requires methodological revision after the model is selected.

**Answer / approved model and selection rule:** _________________________________________

________________________________________________________________________________

### B3. Routing and feasibility

**Manuscript currently states:** route distance/time use OSM/OSRM road-network paths and estimated travel times; normalized distance/time appear in Eqs. (6)–(7). A complete evidence-freshness and unknown-time rule is not given in the formulas.

**Current implementation:** the MO-GA engine estimates distance from coordinates using a Haversine calculation multiplied by `1.3`, then estimates time using an average speed (adapter default 30 km/h). This is a geometric heuristic, not an OSRM route result or verified duration. It cannot prove real route feasibility.

**Existing owner decision:** unknown, incomplete, stale, or unverified duration stays unknown; the system uses Feasible/Infeasible/Indeterminate and may generate a clearly labeled Indeterminate draft.

**Adviser decisions:**

1. What route evidence and provenance qualify as verified for distance/time calculations (source, mode, endpoints, retrieval/update time, and freshness)?
2. What exact predicate makes a route/itinerary Feasible or Infeasible, and when must it be Indeterminate? How should leg states aggregate into itinerary state while preserving the owner-selected tri-state policy?
3. May the existing geometric/average-speed estimate be used only as a clearly labeled non-verified heuristic, or should route feasibility remain Indeterminate until approved route evidence exists?
4. What are the approved distance/time reference bounds and units for normalization, including zero or unavailable bounds?

**Answer / approved evidence and feasibility rules:** ____________________________________

________________________________________________________________________________

### B4. Pre-Booked-aware and multi-day optimization

**Manuscript currently states:** daily travel plus stay time is compared with available time in Equation (9); a three-day example is included, but day assignment, daily start/end, overnight/cross-day travel, fixed-commitment time windows, and extension reassessment are not fully specified.

**Current implementation:** the engine can optimize per-day stop orders and compare modeled time with available hours. The inspected MO-GA input does not include fixed Pre-Booked time windows, protected commitment blocks, completed-stop state, or reported-extension events. The current itinerary model/store also lacks a general Pre-Booked record and editing workflow. It therefore does not implement the approved preservation rules as optimizer constraints.

**Existing owner decisions:** Pre-Booked entries describe tourist-entered information about external arrangements and are stored locally with the itinerary. Fixed commitments and completed stops must be preserved; fixed transfer endpoints/order remain protected; conflicts must be surfaced rather than silently relaxed; unknown travel time remains unknown; and proposed changes require tourist review and approval before application. Task 09B-D AP-03 lists Accommodation, Activity, Dining, and Other (description required) as its four reservation event types. Whether all four types apply to the full Pre-Booked scope established by Task 26 A-06 remains unreconciled; do not treat them as a universal classification. Other applicable Task 09B-D policies include timing/completeness rules, Asia/Manila schedule semantics, accommodation treatment, and retaining relevant tourist-reported extension information. The exact extension-history storage mechanism remains open. These established policies are not questions for re-approval here. The earlier Task 09B-D recommendation for server-persisted drafts is superseded by Task 26 A-06/A-10.

**Adviser decisions — mathematical and technical details still open:**

1. How should approved start/end or duration information be evaluated as intervals, including overlapping commitments and a start-only entry that lacks enough information to establish full feasibility? Keep the approved half-open interval rule and do not infer missing duration.
2. How should accommodation check-in/check-out dates and any supplied times affect overnight location and activities across multiple days? The approved Asia/Manila schedule semantics and prohibition on default times remain fixed.
3. How should daily feasibility states aggregate into an itinerary-level **Feasible**, **Infeasible**, or **Indeterminate** result, including when a required leg has unknown or unverified travel time? Unknown must not become zero or proof of feasibility.
4. When a tourist reports a planned or actual extension, which affected itinerary portions are reassessed and what reviewable schedule proposal is produced? The requirement to retain relevant tourist-reported extension information is established, but the technical details remain open: append-only snapshots versus revision-based history; which original and updated values are retained; how a change triggers reassessment of affected itinerary portions; and how the resulting proposal is presented for tourist review and approval. SAMAL NAV must not modify the external arrangement itself.
5. What optimizer representation and operator restrictions can preserve Pre-Booked commitments and completed stops while optimizing only eligible flexible destinations? Define how protected segments/boundaries participate in one-day and multi-day optimization without treating commitments as ordinary destination genes.

**Answer / approved mathematical or technical model:** __________________________________

________________________________________________________________________________

**Answer / approved constraint and schedule model:** ___________________________________

________________________________________________________________________________

## Adviser sign-off

**Adviser name:** _________________________________________________________________

**Date:** ______________________________

**Remarks / conditions / references attached:**

________________________________________________________________________________

________________________________________________________________________________

**Decisions recorded (IDs or sections):** _____________________________________________

**Unresolved items / follow-up required:** ____________________________________________

Adviser responses record research guidance for review and incorporation into the project decision process. They do not by themselves authorize source-code, manuscript, database, or deployment changes.

## Source references

- Original manuscript: `manuscript/SAMAL NAV  (1).docx`, including Equation (4), Equation (13), Table 27, the WRS worked example, and the weather action rule.
- `docs/TASK_42_SAMALNAV_MATHEMATICAL_MODEL_DECISION_REGISTER.md`
- `docs/TASK_43_ORIGINAL_FORMULA_VISUAL_VERIFICATION.md`
- Owner-policy summaries: `docs/TASK_31A_TRANSPORTATION_AND_PROFILE_CONTRACT_AUDIT.md` and `docs/TASK_32B_SAMALNAV_OWNER_DECISION_CONSOLIDATION_AND_FINAL_TECHNICAL_SPECIFICATION.md`
- `docs/TASK_26_SAMALNAV_CANONICAL_DATABASE_SCHEMA_FINALIZATION_AND_OWNER_DECISION_CLOSURE.md` (A-06/A-10 local-storage and external-arrangement boundary)
- `docs/TASK_09B_D_APPROVED_RESERVATION_ACTIVITY_POLICY_BASELINE.md` (applicable entry, timing, accommodation, extension, and deletion policies; its earlier server-draft recommendation is superseded by Task 26)

