# Task 40 — Proposed Mathematical Validation Scenarios

**Purpose:** Reproducible hand-calculation and boundary-test plan for a future adviser-approved mathematical specification. All values below are synthetic test inputs, not empirical observations or calibrated thresholds. Existing manuscript thresholds are preserved where used. No tests were executed.

## 1. Validation rules

- Keep manuscript-stated rules distinct from proposed scenarios.
- Do not fill missing scores with zero, invent weights, or treat unknown route/weather/price evidence as a favorable value.
- Every numerical input must include units, domain, source status and the formula version being tested.
- Expected results below are arithmetic/logic checks only; they do not validate predictive performance.

## 2. Existing numerical examples and arithmetic checks

| Example | Inputs in manuscript extraction | Check | Result / caveat |
|---|---|---|---|
| CARS Eq. (1), Table 12–13 | Weights `.1548,.1718,.1695,.1785,.1627,.1627`; scores `.90,.85,1,.80,.75,.90`. | Sum weights and multiply each pair. | Weights sum `1.0000`; score is `0.866105`, rounds to `0.8661`. Correct arithmetic on the example's 0–1 scale. |
| Distance suitability Eq. (2) | `d≤D_max`; formula `1−d/D_max`. | Test `d=0`, half of max, max and above max for positive max. | Algebra gives 1, .5, 0, then 0 per branch. No test resolves max=0 or unknown distance. |
| MO-GA route Table 16 | Distances 5,10,12,8 km; times 12,22,26,20 min. | Sum segments. | 35 km and 80 min. Manuscript labels route values illustrative until OSRM; not empirical route accuracy. |
| DS example Eqs. (10–12) | Actual 210, planned 180, remaining 120 (same time unit). | Difference 30; ratio `30/120`. | `.25`, hence Moderate under the printed intervals. |
| MO-GA sample Tables 18–22 | Fitness A=5.34, C=4.89, B=4.45, D=3.93; A declared best. | Full independent recomputation requires complete per-row data and unambiguous fitness variants. | Values and ordering are reported, but Equation (4), daily allocations and feasibility inputs prevent a complete audit of all computations from the extracted material. |
| WRS example | Text says worked example uses `mean(W_iR_i)`. | Check individual weather/exposure pairs against the primary original table/example. | Cannot independently recalculate here; equation's written variable mismatch must be resolved first. |

## 3. CARS scenario matrix

The five undefined CARS functions must not be assigned expected numerical scores until approved. Use symbolic or fixed approved fixture scores to validate aggregation.

| Scenario | Input construction | Expected validation outcome |
|---|---|---|
| Complete baseline | Use the manuscript Table 13 scores and weights at full precision. | RS exactly `0.866105` within defined decimal tolerance; display rounding documented. |
| Criterion boundaries | For each approved function, test minimum, maximum, just below/above cutoffs, and invalid values. | Scores remain within approved scale; direction matches definition. |
| One missing criterion | Set one score absent while preserving other five. | Must produce the approved typed missing/insufficient outcome; do not silently renormalize or impute. |
| Unverified rating/weather/route | Evidence has stale/unverified status but plausible numeric value. | Numeric value is not treated as verified unless approved evidence policy explicitly allows an estimated state. |
| Candidate comparability | Two candidates have different missing criteria. | No ranking unless approved missingness rule ensures comparable scoring. |
| Zero/invalid budget | Budget zero, negative, or absent; candidate cost known/unknown. | No division by zero and no fabricated favorable score; explicit eligibility/unknown result. |
| Weight perturbation | Approved weight vector changes within an approved sensitivity range. | Report rank changes and sensitivity; do not claim robustness without criteria. |
| Survey-weight validation | Recalculate means, total and percentages from original survey response data. | Validate arithmetic and report sample uncertainty; current manuscript only provides means/weights, not raw data. |

## 4. MO-GA scenarios

Run only after the author approves scalar versus Pareto objective, constraints, operators and reproducibility settings.

| Scenario | Setup | Required check |
|---|---|---|
| Objective direction | Two routes: one shorter, one faster, with equal candidate scores. | Confirm approved direction and exact tradeoff; do not infer from current malformed Eq. (4). |
| Zero normalization maximum | `D_max=0`, `T_max=0`, or no usable route evidence. | Return defined validation/unknown state; never divide by zero. |
| Zero budget | `B=0` with zero and positive route costs. | No undefined budget penalty; verify approved hard/soft feasibility policy. |
| Daily boundary | For each day, test `T_d=T_available`, just below and just above. | Exact equality is assigned consistently; hard/soft treatment is explicit. |
| Unknown travel duration | One leg is missing, stale or unsupported. | It cannot be treated as zero/verified; outcome follows approved Indeterminate policy. |
| Candidate subset | Approved candidate set includes optional destinations. | Verify whether chromosome preserves full set or can select a subset; manuscript operators currently specify permutations of fixed genes. |
| Permutation invariant | Crossover/mutation over uniquely identified destinations. | Every approved gene appears once, no duplicate/lost gene; repaired permutation is deterministic for a fixed seed. |
| No feasible chromosome | All routes violate a hard constraint. | Explicit no-feasible result; never return an infeasible route as feasible due to a penalty. |
| Pareto versus scalar | Candidate set contains tradeoffs in time, distance and score. | If Pareto is approved, test nondominance/crowding; if scalar is approved, test weight/denominator and tie policy. |
| Multi-day feasibility | Several days with distinct available hours, visit durations and route start semantics. | Validate day assignment, start/end/overnight policy, no revisit, daily totals and global constraints. |
| Circuit grouping | Same unordered circuit destinations in different source list orders. | Route result must not change solely because source circuit order changed, unless tie-breaking has a documented stable-ID basis. |
| Fixed commitment | Tourist-entered reservation/transfer with fixed endpoints/time. | Protected segment remains exact; impossible schedule reported, never relaxed. |

## 5. Delay Severity scenarios

Printed thresholds are preserved: `<.20` Minor; `[.20,.40)` Moderate; `≥.40` Severe.

| Scenario | Inputs | Expected under written rule / open issue |
|---|---|---|
| Normal baseline | Actual 210, planned 180, remaining 120. | DS=.25, Moderate (existing example). |
| Just below .20 | Positive same-unit values yielding `.199…`. | Minor. Verify exact decimal/binary tolerance policy. |
| Exactly .20 | Ratio `.20`. | Moderate under printed inclusive lower bound. |
| Just below .40 | Ratio `.399…`. | Moderate. |
| Exactly .40 | Ratio `.40`. | Severe under printed inclusive threshold. |
| Early arrival | `T_actual<T_planned`. | Formula yields negative DS and thus Minor; whether early means zero delay is unresolved. |
| No remaining schedule | `T_remaining=0`. | Formula undefined; expected state must be decided, not guessed. |
| Negative remaining | `T_remaining<0`. | Invalid time state; must not produce severity by formula. |
| Very large delay ratio | Positive delay, small positive remaining time, DS>1. | Severe by threshold; do not clamp without approval. |
| Missing/corrected report | Missing timestamp or tourist corrects prior input. | Preserve source/input revision and recalculate; exact policy unresolved. |

## 6. Weather and activity scenarios

Do not resolve WRS equation or `.75` conflict within tests; first require an approved formula version. Existing stated severity/exposure values are used only as categorical fixtures.

| Scenario | Setup | Required check |
|---|---|---|
| Equation identity | Compare literal `X_iX_i` with `W_iR_i` definition/example. | Approved source notation must match table variables and example arithmetic. |
| Single destination | One `W,R` pair. | Result matches approved aggregator; stays within [0,1] if that is approved domain. |
| Multiple mixed exposures | Severe weather at one exposed stop and safe indoor stops elsewhere. | Compare mean/max/per-stop alternatives; confirm aggregation does not conceal a critical local exposure. |
| Indoor destination | `R=0` under Table 29. | Under product interpretation, risk contribution is zero; verify this is intended even under severe weather. |
| Threshold boundaries | WRS immediately below/equal/above .50 and .75. | Exactly one band/action for every value; resolve `.75` conflict beforehand. |
| Activity sensitivity | Test each Table 31 class: 0, .25, .75, 1. | IA range and exact `IA≥θ` behavior; approved source for `W_a` and `θ_a` required. |
| Multiple conditions | Rain plus wind or other simultaneous weather conditions. | Approved aggregation, forecast time window and severity mapping; no arbitrary maximum/mean. |
| Forecast missing/stale | No coverage for one remaining destination/time. | Risk is unknown, not safe/zero. No automatic restoration or feasibility claim. |
| Short weather event | Duration exactly 60 min and 61 min. | Written boundary says 60 is short; 61 is prolonged. Verify action after all other rules are approved. |
| Restoration | New evidence improves WRS, with/without time capacity. | Require comparable updated evidence and schedule fit; missing restoration inequality resolved first. |

## 7. Alternative-score scenarios

| Scenario | Setup | Required check |
|---|---|---|
| Hard eligibility filter | Candidate unavailable, unsuitable, or weather-affected. | Candidate excluded before weighted ranking, regardless of score. |
| Fully evidenced alternatives | Two or more eligible candidates with complete approved P/D/T/W values. | Compute AS from approved weights; verify higher-is-better orientation. |
| No eligible candidates | All alternatives fail hard eligibility. | Return a defined no-alternative state; never evaluate `arg max` on an empty set. |
| Missing component | One candidate lacks distance or weather score. | Apply approved missing-data policy; no default score. |
| Equal AS tie | Two eligible candidates equal within defined precision. | Deterministic approved tie policy or return tied alternatives. |
| Component overlap | Alternative is near and fast but repeats MO-GA distance/time objective. | Sensitivity analysis for double-counting; weights are not invented. |
| Stale availability/price | Record says available but is stale or source-unverified. | Must not pass hard availability eligibility as confirmed without approved freshness policy. |

## 8. Self-healing decision matrix test scenarios

| Event | DS/WRS/availability state | Commitment/planned state | Expected action to verify after approval |
|---|---|---|---|
| Minor delay only | DS below .20 | No fixed conflict | ETA-only proposal, with original itinerary retained until accepted if required by manuscript review flow. |
| Moderate delay only | DS in `[.20,.40)` | Planned activity remains | Proposed schedule adjustment; planned item not silently deleted. |
| Severe delay only | DS at/above .40 | Fixed reservation exists | MO-GA may arrange flexible entries around it; conflict produces infeasibility, never reservation mutation. |
| High weather only | WRS threshold boundary | Outdoor planned activity | Assess activity impact; preserve it or report conflict under approved policy; do not auto-remove. |
| Unavailable optional activity | Availability evidence is current | Optional entry | Eligible alternative may be proposed; empty alternatives has explicit outcome. |
| Unavailable fixed commitment | Provider/record says unavailable or status unknown | Tourist-entered prebooked commitment | Preserve commitment data; distinguish external availability from local intent; do not silently replace. |
| Simultaneous delay and weather | Both thresholds trigger | Fixed and planned entries present | Deterministic precedence/combined proposal; preserve original snapshot until tourist accepts. |
| Weather improves | ΔW<0 with refreshed evidence | Postponed activity and remaining time | Reassess risk and schedule; restoration only with approved threshold and tourist confirmation. |
| Tourist rejects | Any proposed change | Existing itinerary has fixed data | Active itinerary remains unchanged byte/value-wise except separate audit metadata if approved. |
| Proposal becomes stale | New schedule/weather/availability arrives after proposal | Protected commitment updated deliberately | Reject or refresh stale proposal; never apply against obsolete constraints silently. |

## 9. Evidence needed for empirical validation

The following are not present in the audited mathematical specification and cannot be fabricated:

- Survey raw responses, sample size, sampling method, instrument validation, confidence intervals and subgroup analysis for CARS weights.
- Gold-standard destination/activity match labels and rating-source provenance.
- Historical or controlled weather suitability outcomes and exposure/activity sensitivity evidence.
- Verified trip cost records and consistent group-price semantics.
- Route reference data across modes/dates and measured travel-time error against chosen providers.
- Optimization benchmark cases, reproducible seeds, expected solutions, runtime/population experiments and comparison baselines.
- Observed delay/weather/unavailability cases and outcome measures for self-healing recommendations.
- Alternative acceptance, no-alternative, disruption recovery and tourist-review outcome data.

## 10. Approval boundary

These scenarios are a future validation plan only. They do not approve revised formulas, thresholds, weights, source policies, application behavior, or implementation. Adviser/owner approval of the mathematical definitions and separate task-specific coding authorization are required before implementing or claiming these results.
