# Task 40 — SAMAL NAV Complete Mathematical Audit

**Project:** SAMAL NAV
**Task type:** Academic mathematical audit
**Implementation authorization:** **Not granted**
**Manuscript modification:** **Not authorized**
**Evidence basis:** Read-only review of `manuscript/SAMAL NAV  (1).docx` as represented by the complete Task 38B manuscript extraction (equations, tables, Office Math, figures and captions), the Task 38B gap analysis and roadmap, and current application source for implementation comparison. No tests/builds or database operations were run.

## 1. Executive summary

The manuscript contains useful model components, but the full recommendation, optimization and self-healing mathematics are not yet reproducible from the specification. The strongest issues are:

1. **CARS:** Equation (1), its six survey weights, and its Table 13 illustrative inputs are arithmetically consistent: the weighted result is 0.866105, which rounds to the reported 0.8661. But only the distance suitability equation is explicit; five criterion functions, the missing-evidence rule, and the governing score scale are not. The example uses 0–1 while the current engine contract accepts 0–100.
2. **MO-GA:** It is called multi-objective but its displayed fitness is scalar and selects a highest-fitness solution. Equation (4) for manual/circuit planning is not reconstructable from extracted text. Feasibility penalties, normalization references, zero denominators, candidate subset selection, and multi-day encoding remain underspecified. The prose does not define a Pareto algorithm.
3. **Delay Severity (DS):** the example computes correctly, but the formula has no rule for zero/negative remaining time, negative delay, unavailable timestamps, or clamping. Its ratio can be negative or exceed one.
4. **Weather Risk (WRS):** Equation (13) is internally inconsistent (`X_i × X_i` in the equation body versus `W_i × R_i` in the variable definitions and worked calculation). The `.75` boundary conflicts between Table 30/Figure 13 and the embedded decision flow. The restoration comparison is incomplete.
5. **Alternative Score (AS):** the weighted-sum form is plausible, but the four component functions/weights and tie/no-candidate behavior are absent. It mixes what may be hard eligibility (available, suitable, not weather-affected) with ranking.
6. **Self-healing:** branch conditions and the boundary between “Find Similar,” postponement, and re-optimization are not deterministic. No complete state-transition model resolves conflicts among fixed commitments, availability loss, time limits, and weather recovery.

The current application has some type-level and computational structures, but this audit is about mathematical correctness and research reproducibility. The code does not supply the missing manuscript-approved equations. Proposed mathematical corrections below are candidate clarifications only; none is owner-, adviser-, or empirically approved.

## 2. Evidence boundary and distinction of authority

- **Manuscript rules:** the formulas, thresholds and examples reported below are transcribed from the manuscript audit/extraction. Where equation layout was embedded as an image or extraction was ambiguous, that limitation is stated.
- **Verified source facts:** implementation comparisons are based on local Dart code and the Task 38B source audit; they do not validate the research model.
- **Candidate corrections:** algebraically motivated options to make definitions total, bounded or reproducible. They are not replacements silently selected for the manuscript.
- **Empirical validity:** no dataset, calibration, outcome study, sensitivity analysis, or field validation was performed as part of this audit.

## 3. CARS mathematical audit

### 3.1 Criterion-by-criterion review

| Criterion | Mathematical purpose and stated inputs | Manuscript formula / range | Direction and rankability | Main issue |
|---|---|---|---|---|
| Interest and Activity Match, `P(d)` | Match declared tourist interests/preferences to activities offered at destination; activity identifiers and preferences are implied inputs. | No complete score function or normalization formula stated; Table 13 example gives `0.90`. | Presumably higher is better. Cannot reproduce ranking from categories without an approved mapping and normalization. | Exact match/partial match, denominator, duplicate activity handling, unconfirmed preferences and missing relationships undefined. |
| Public Destination Rating, `R(d)` | Represent public destination rating; source/rating data implied. | No formula or normalization; example `0.85`. | Presumably higher is better. Not reproducible from raw ratings. | Rating scale, sample count, recency, attribution, confidence and missing-rating behavior absent. |
| Weather Suitability, `W(d)` | Suitability for current/forecast weather during visit. | No CARS criterion formula; example `1.00`. Separate self-healing WRS is not itself a CARS score formula. | Presumably higher suitability is better. | Weather severity, exposure, activity sensitivity, temporal aggregation, and data coverage are not defined for CARS. Risk and suitability directions must not be confused. |
| Budget Compatibility, `B(d)` | Compare estimated destination/trip cost to tourist budget. | No formula; example `0.80`. | Presumably higher compatibility is better. | Cost components, group multiplication, budget basis, equality, zero budget, missing prices, and partial cost evidence unspecified. |
| Travel Distance Suitability, `D(d)` | Compare route distance `d` with preferred maximum `D_max`. | Eq. (2): `D(d)=1−d/D_max` when `d≤D_max`, otherwise `0`. Example `0.75`. Intended interval appears 0–1. | Higher score means closer/within maximum. It can rank only when route distance and `D_max` are known and positive. | `D_max=0`, negative values, route source/mode, origin, return trip, and unknown route handling unspecified. The name varies (“sustainability” versus “suitability”). Straight-line distance is not the specified road distance. |
| Available/Preferred Travel Time Compatibility, `T(d)` | Compare expected travel time against tourist available or preferred time. | No formula; example `0.90`. Criterion name differs across sections. | Presumably higher is better. Cannot rank without exact time relation. | “Available” versus “preferred” has distinct semantics; origin/stop time, visit time, daily versus trip total and missing duration are undefined. |

For a meaningful weighted ranking, all criterion outputs must be on a common cardinal scale with a declared direction, bound, missingness rule, and evidence contract. A 0–1 normalized score is used in the example, but the manuscript does not fully define five of the six mappings.

### 3.2 Equation (1), weights, and example arithmetic

The manuscript gives:

`RS(d) = Σ_i w_i S_id`, subject to `Σ_i w_i = 1`.

The expanded terms are `P, R, W, B, D, T`. Table 12 weights are `.1548, .1718, .1695, .1785, .1627, .1627`, which sum to exactly `1.0000`. Table 13 example scores are `.90, .85, 1.00, .80, .75, .90`.

Direct multiplication yields:

`0.1548(.90)+0.1718(.85)+0.1695(1)+0.1785(.80)+0.1627(.75)+0.1627(.90) = 0.866105`.

Rounded to four decimal places this is `0.8661`, consistent with the manuscript's reported value. `86.61%` is a presentation conversion if the underlying scale is 0–1. It should not be mixed with 0–100 criterion values without an explicit conversion.

Survey means appear to be normalized by their total: for example, `3.1860 / 20.5814 ≈ .1548`. This explains the presented weights but does not establish that Likert means are interval-scale cardinal importance weights, representative, stable, or appropriate across tourist subgroups. Sample size, instrument validity, uncertainty and sensitivity analysis are not provided here. Do not invent alternative weights.

### 3.3 Criteria overlap and missing-data concern

Distance and time are correlated but not identical: traffic, mode, schedule and service availability can cause different times for similar distances. Budget and destination rating may be correlated through price/popularity but should not be collapsed without evidence. Weather suitability and alternative weather impact could double-count weather if both enter recommendation ranking or subsequent re-ranking. Interest/activity match and activity suitability can overlap. The manuscript does not state whether these dependencies are intended or how double-counting is evaluated.

The weighted sum has no defined behavior when an input score is missing. Reweighting the remaining criteria changes the effective weight vector by candidate and can make candidates incomparable; assigning zero treats unknown as worst. Neither policy is stated. The defensible current conclusion is that candidates without all required criteria cannot receive a fully specified RS under the manuscript as written.

## 4. MO-GA audit

### 4.1 Chromosome, candidate set, and operators

The chromosome is an ordered permutation of approved destination genes; each gene carries destination ID, associated activities, and planned stay duration, with the start point separate. Initialization changes order over a fixed gene set. Tournament selection and swap mutation are described. One-point crossover is described as permutation-preserving but its repair is explicitly left to be finalized. The manuscript names stopping at maximum generations or a no-improvement count.

Not specified: population size, tournament size, crossover/mutation probabilities, exact repair, random seed/reproducibility, elitism, the stagnation window and comparison tolerance, or how ties are handled. Initialization permutes all approved genes, while requirements imply candidate selection/subset choice in some workflows. No add/drop gene operator is defined. Tourism circuits are groups, not sequences; their destination ordering must not be encoded as a route constraint merely because of source order.

### 4.2 Fitness and objective direction

Equation (3), visually interpreted from Figure 12, is:

`F = [Σ_i RS_i] / [α D_norm + β T_norm] − P_budget − P_time`.

The accompanying prose chooses the highest fitness. This is a **scalar weighted/penalized objective**, not a Pareto multi-objective specification. If distance and time increase, the denominator increases, lowering `F`, assuming positive denominator and nonnegative scores/penalties. But Equation (5) only states `α+β=1`; individual bounds/positivity are not explicit. If `αD_norm+βT_norm=0`, division is undefined. If penalties are unbounded or based on undefined costs, the objective is not bounded by the shown rule.

Equation (4) for Manual Selection/Circuit-Based planning is extracted as malformed text (`F=1α*DNorm +β*TNorm * Pbudget *Ptime`) and cannot be faithfully reconstructed. Figure 12 only displays the system-generated case. It is not defensible to replace it with a guessed formula.

Equations (6–7) give `D_norm=D_total/D_max` and `T_norm=T_travel/T_max`. Reference maxima are not defined. If maxima are zero, missing, or route-context dependent, normalization fails or candidate comparisons change. Equation (8) gives a budget overrun penalty of zero if `C_total≤B`, otherwise `(C_total−B)/B`; at `B=0` the overrun expression divides by zero. It is also unbounded as costs grow. Equation (9) sums normalized daily overages where `T_d=T_travel,d+T_stay,d`; the time-limit boundary is sensible for positive `T_available,d`, but zero/negative availability and unknown travel times are not handled.

The text both describes time/budget overages as penalties and says select the highest-fitness **feasible** candidate. A soft penalty permits violations unless a separate hard filter rejects them. The feasibility predicate and ordering between hard constraints and fitness must be explicit. Accessibility/capability is identified as eligibility, but no full enforcement algorithm is given. No revisit is a constraint; how repairs maintain it is unstated.

### 4.3 Multi-day model and final selection

The illustrative example has a three-day trip but lists whole-sequence permutations and does not demonstrate day assignment, per-day route decomposition, day starts/overnights, return legs, daily feasibility, or how visits map to the three days. The final selection rule is highest-fitness feasible sequence, but no deterministic tie rule or “no feasible chromosome” outcome is given. The Manuscript does not define Pareto dominance, crowding distance or a Pareto front selection policy.

### 4.4 Current code comparison (not a manuscript correction)

Current `moga_engine.dart` uses permutation chromosomes, Pareto sorting/crowding, and a three-component objective reported in Task 38B as `[distance, -attractionsFit, variance]`; it computes geometric distance (Haversine with a factor) and travel time from average speed. This is a source implementation, not evidence that the manuscript's scalar formulas are implemented. Current CARS scores/cost/weather are not MO-GA fitness inputs. The adapter supports manual and system-generated drafts subject to validation, and rejects circuit drafts. It does not preserve fixed reservation constraints. No code changes are authorized by this audit.

## 5. Delay Severity Score audit

Manuscript Equations (10–11):

`DS = (T_actual − T_planned) / T_remaining`
`D = T_actual − T_planned`.

Table 25/Equation (12):

- `DS < .20`: minor, update ETA only.
- `.20 ≤ DS < .40`: moderate, propose activity-duration/schedule changes.
- `DS ≥ .40`: severe, propose MO-GA re-optimization.

Example: `210−180=30`; `30/120=.25`, correctly classified Moderate.

Issues: units are compatible only if all times use the same unit and interval; meaning of actual/planned/remaining clocks is not operationally defined. `T_remaining=0` divides by zero; negative remaining time is invalid; `D<0` produces negative severity and is classified minor despite being early; `DS>1` is possible; missing or uncertain delay reports have no state. A ratio can be intentionally unbounded, but thresholds then describe relative severity, not a 0–1 probability/percentage. Do not clamp without deciding whether long delays should saturate.

Candidate correction (unapproved): define `D=max(0,T_actual−T_planned)` only if “delay” means lateness; require `T_remaining>0` for the ratio; if no time remains, route to an explicit “no remaining schedule” branch rather than divide; define missing timestamps as unknown; retain raw duration and DS rather than clamp unless the owner/adviser approves bounded scoring. This candidate changes the treatment of early arrivals and zero time and requires approval.

## 6. Weather Risk Score and activity impact audit

Equation (13) body states `WRS=Σ(X_i×X_i)/n`, whereas Table 27 defines weather severity `W_i` and destination exposure `R_i`, and the worked example uses `Σ(W_i×R_i)/n`. This is a substantive variable/product inconsistency, not mere typography unless the authors confirm it. Candidate formula `mean(W_iR_i)` is consistent with the variable table/example and lies in `[0,1]` if each input does, but it can hide a severe single destination among many low-risk destinations. A max, weighted mean, or per-activity rule would have different meanings. No aggregation choice is made here.

Tables 28–30 define weather severity values (Sunny 0, Cloudy .25, Light Rain .50, Heavy Rain .75, Storm 1), exposure (indoor/protected 0, partly sheltered .50, exposed/outdoor 1), and risk bands: Low `<.50`, Moderate `.50≤WRS<.75`, High `≥.75`. Figure 13 supports High at `.75`; an embedded action diagram puts `.75` into Moderate (`≤.75`). Equality is assigned inconsistently.

Activity sensitivity `S_a` is classified as 0, .25, .75 or 1; impact is `IA_a=W_a×S_a`; reassess if `IA_a≥θ_a` with `.50` as an example. The weather term in `IA_a` is not clearly linked to the weather severity, aggregate WRS, location-specific `W_i`, or forecast interval. Threshold scope and multiple weather phenomena are unspecified. A zero sensitivity yields zero impact, but no source rule defines sensitivity classification per activity.

The restoration prose prints `WRS 0.50` without an operator and parenthetically says `WRS≥.50` while describing improvement. This appears counterintuitive without a comparison to a previous score; a restoration trigger needs a direction/change rule and schedule-fit condition. No threshold is silently changed.

## 7. Alternative Destination Score audit

The manuscript defines an eligible candidate set as available, suitable and not weather-affected, then selects `arg max AS(a)` with:

`AS(a)=w1P(a)+w2D(a)+w3T(a)+w4W(a)`, `w_j≥0`, `Σ_j w_j=1`.

Candidate purpose is ranking alternatives using preference similarity, distance suitability, available-time compatibility, and weather suitability. The weighted-sum structure is mathematically valid only after all components are defined on comparable scales, higher-is-better directions are aligned, and eligibility is decided separately. The exact functions, weights, tie-break, missingness, and source freshness are absent. The weight conditions permit zero weights, but do not ensure any criterion matters. `arg max` over an empty eligible set is undefined; prose says postpone or re-optimize may occur, but no deterministic fallback is specified. Distance/time terms can duplicate MO-GA route objectives, and weather can overlap WRS; double-counting is unexamined.

Candidate correction (unapproved): define hard eligibility as a prior filter; evaluate AS only on candidates with all required verified component values; if none remain, return a typed `noEligibleAlternative` result, not a fabricated score. Define tie-break separately. Do not assign weights or component mappings in this audit.

## 8. Self-healing decision-model audit

### 8.1 Manuscript decision matrix reconstruction

This table preserves thresholds and actions as written. “Unspecified” means the manuscript lacks a deterministic rule.

| Trigger/condition | Manuscript metric/condition | Stated response | Unresolved branch condition |
|---|---|---|---|
| Tourist reports delay; `DS<.20` | DS from actual/planned difference divided by remaining time | Update ETA only | Negative, missing, zero-denominator and exact clock interval. |
| `.20≤DS<.40` | Moderate delay | Propose schedule/activity-duration adjustment | Whether durations may be shortened below safe/selected minimum; feasibility/commitments. |
| `DS≥.40` | Severe delay | Propose MO-GA re-optimization | No feasible result, unknown route time, fixed reservation conflicts. |
| Weather risk `<.50` | Low WRS | Retain plan subject to activity fit | Forecast aggregation period and activity-level override. |
| `.50≤WRS<.75` | Table 30 Moderate | Reassess; propose temporary adjustment/alternative | Embedded image appears to include `.75`; exact equality conflict. |
| `WRS≥.75` | Table 30/Figure 13 High | Evaluate affected activities; may re-optimize | Conflicts with embedded action diagram at `.75`; “may/when needed” not deterministic. |
| Activity impact `IA_a≥θ_a` (example `.50`) | Weather severity × activity sensitivity | Reassess/postpone/alternative | Which severity/time window and approved θ. |
| Weather event duration `≤60 min` | Short adverse weather | Temporarily postpone outdoor activity; may offer indoor alternative and refresh | At exactly 60 minutes is short; duration forecast uncertainty not handled. |
| Duration `>60 min` | Prolonged weather | Reassess alternatives/re-optimization per general rules | Exact action and restoration path not fixed. |
| Destination/activity recorded unavailable | Availability condition | Select highest AS eligible alternative; otherwise may postpone/re-optimize | “Find Similar” replaces only the unavailable service; whole-plan reoptimization boundary unclear. |
| Weather improves | `ΔW=W_(t+1)−W_t<0` and restoration text | Reassess restoration if schedule allows; tourist acceptance | WRS comparison sign, threshold, and distinction between improving and safe. |
| Tourist accepts/rejects proposal | Explicit review | Apply accepted proposal; rejection retains old itinerary | Atomicity, stale proposal, repeated event, and fixed/planned entry preservation. |

### 8.2 Missing state and conflict rules

No complete transition system defines trigger precedence when delay and weather occur together, whether an unavailable fixed reservation may be replaced, how visited entries are locked, or when a proposal expires. The owner-selected D31A requirements add protected commitments and planned activities; the manuscript's broad re-optimization language must not override those constraints. Unknown information needs its own outcome rather than being treated as safe, infeasible, or zero. A future decision model should separate: (1) evidence state, (2) feasibility result, (3) proposed action, and (4) tourist acceptance/lifecycle.

## 9. Numerical validation and research status

Verified arithmetic in manuscript examples:

- **CARS Table 13:** weights sum to 1; weighted score is 0.866105 → 0.8661. The arithmetic is correct to four decimal places.
- **DS example:** 210−180=30; 30/120=.25 → Moderate under the stated thresholds.
- **Route Table 16:** listed distances 5+10+12+8=35 km; listed times 12+22+26+20=80 min. These totals are arithmetically consistent, but values are illustrative, not observed routing evidence.
- **MO-GA Tables 18–22:** reported sample fitness values A=5.34, C=4.89, B=4.45, D=3.93 and winner A are recorded in the manuscript extraction. The underlying table inputs and Equation (4) ambiguity prevent a complete independent recomputation for every variant. Do not call the sample empirically validated.
- **WRS example:** the manuscript extraction reports the example uses `Σ(W_i×R_i)/n`; individual values and complete arithmetic are not available in the text extraction reviewed here, and the formula itself is contested.

No numerical example validates empirical recommendation quality, predictive validity, route accuracy, weather risk or intervention effectiveness. Sensitivity/calibration and representative user/candidate data are absent from this review.

## 10. Current application comparison

The current CARS engine consumes six 0–100 criterion scores and a supplied weight map that sums to 1; it does not implement all six criterion scoring equations. The default provider is unavailable absent verified sources and an approved scoring policy. Current MO-GA uses a different Pareto-style objective and geometric/average-speed route estimates rather than the manuscript scalar fitness and OSRM road travel evidence. No DS/WRS/AS self-healing pipeline was found in production source per Task 38B gap analysis. These distinctions mean runtime behavior cannot be cited as manuscript formula validation.

## 11. Required adviser/owner decisions and approval boundary

Before mathematical implementation, obtain written resolution of:

1. CARS criterion names (`Available` versus `Preferred` travel time), five missing functions, output scale, missing evidence, eligibility, score rounding and whether survey weights govern.
2. Whether MO-GA is scalar weighted fitness or genuinely Pareto multi-objective; exact corrected Eq. (4); hard feasibility versus penalties; normalization maxima; zero-budget and zero-time behavior; operator parameters and final selection/ties.
3. One-/multi-day encoding, day starts, return legs, overnight behavior and whether destination membership is fixed or optimizer-selectable.
4. DS time definitions and zero/negative/missing rules; whether DS is clamped and how early completion behaves.
5. WRS Eq. (13) variables/product/aggregation, `.75` ownership, restoration inequality, forecast window and per-activity aggregation.
6. AS functions/weights, evidence requirements, empty candidate set and deterministic fallback.
7. Self-healing precedence, proposal validity, fixed reservation/planned activity protections, acceptance/rejection and recovery transitions.
8. Research evidence: sample sizes/instrument validity for survey weights; source freshness and calibration/validation datasets; empirical performance measures.

No adviser or owner approval is inferred. This report grants no implementation authorization and does not modify the manuscript.

## 12. Recommended mathematical revision sequence

1. Establish the authoritative manuscript/version and correct text, table, figure and equation references.
2. Freeze notation, units, scale, direction, domains and missing-data status for every variable.
3. Resolve CARS score definitions and reproduce Table 13 from full precision inputs; document survey-weight evidence and sensitivity.
4. Select scalar or Pareto MO-GA, then fully specify one-/multi-day representation, hard constraints, objective equations, operators, parameters, termination and tie/failure behavior.
5. Resolve DS and WRS domain/boundary cases; separately approve any candidate corrected equations.
6. Define AS eligibility and normalized component functions, then empty-set/tie behavior.
7. Specify a deterministic self-healing transition matrix that respects owner-selected commitments and tourist acceptance.
8. Build a reproducible numerical validation appendix with hand calculations and synthetic boundary cases, then conduct empirical validation separately before performance claims.

## 13. Deliverable cross-reference

- [Formula inconsistency and correction matrix](TASK_40_SAMALNAV_FORMULA_INCONSISTENCY_AND_CORRECTION_MATRIX.md)
- [Proposed mathematical validation scenarios](TASK_40_SAMALNAV_PROPOSED_MATHEMATICAL_VALIDATION_SCENARIOS.md)

## 14. Validation and closeout

- Manuscript mathematical content was reviewed using the prior complete extraction, which documents review of equations/Office Math, tables, captions and embedded diagrams; no Word pagination was inferred from extraction.
- Source comparison used Task 38B read-only repository audits and current source references; no tests/builds were run.
- No application, test, database, Hive, Supabase, dependency or manuscript files were changed.
- `git diff --check` and trailing-whitespace validation: **pending final command result**.

### Final conclusions

- **Most serious inconsistencies:** scalar versus multi-objective MO-GA terminology; unreconstructable Eq. (4); hard-feasibility/penalty conflict; CARS undefined criteria and 0–1/0–100 scale divergence; WRS Eq. (13) variable mismatch and `.75` conflict; DS denominator edge cases.
- **Retainable with minor clarification:** weighted CARS aggregation and survey-weight arithmetic, distance suitability for positive verified route inputs, DS example arithmetic, route segment sum example, AS as a weighted form after definitions.
- **Substantial redesign/specification required:** complete CARS criterion model; reproducible MO-GA and multi-day constraints; WRS aggregation/activity model; AS component scoring and eligibility; deterministic self-healing orchestration.
- **Missing empirical evidence:** representative validated inputs/outputs, rating/weather/route freshness, survey sampling and scale validity, score calibration, optimization benchmark and self-healing outcome evaluation.
- **Approval required:** all unresolved formulas, thresholds, domain policies, weights/scale and any deviation from manuscript/owner decisions require adviser/owner sign-off.
- **Recommended revision order:** source baseline → variables/domains → CARS → MO-GA → DS/WRS → AS → decision matrix → numerical and empirical validation.

**No proposed correction is approved or empirically validated.**
