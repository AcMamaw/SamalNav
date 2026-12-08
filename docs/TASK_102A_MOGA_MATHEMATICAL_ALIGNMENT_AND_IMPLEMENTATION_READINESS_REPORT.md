# Task 102A — MO-GA Mathematical Alignment and Implementation Readiness

**Project:** SAMAL NAV
**Date:** 8 December 2026 (Asia/Manila)
**Status:** Current implementation and decision evidence reconciled. No MO-GA mathematical intent is newly approved. No application source was changed.
**Scope:** Current MO-GA implementation, original manuscript equations, planning handoffs, qualified routing, Pre-Booked constraints, output gaps, synthetic acceptance examples, decisions, implementation plan, and focused validation.

## 1. Findings and decision boundary

The current implementation is an **NSGA-II-style, permutation-based genetic search**, not a scalar-fitness optimizer. It minimizes three engine-specific objectives and selects the minimum-distance member of the resulting first Pareto front. It does not evaluate the manuscript's Equation (3) or (4), use its normalization or budget penalty, or require road-network evidence. Its calculated route values are Haversine distance multiplied by 1.3 and divided by a configurable average speed.

The manuscript itself presents a scalar fitness model and describes selecting the highest-fitness feasible candidate. Equation (4) is visibly recovered as printed; its academic intent remains unresolved. The current engine and manuscript therefore remain mathematically misaligned. This report does not select a replacement model or change a formula.

Reservation-bearing drafts remain blocked from optimization. The shared draft retains those records, and the reservation-free optimizer handoff remains available for Manual Selection, Circuit-Based Planning, and System-Generated Planning. The existing approved preservation and unknown-evidence rules must remain invariants in later work.

## 2. Sources inspected and evidence limitations

Inspected the current repository copy of the original manuscript `manuscript/SAMAL NAV  (1).docx`, including Equation (3), Equation (4), normalization and penalty sections, variable definitions, and Tables 14–15. Equation (4) was checked in the editable Office Math Markup Language object and against Task 43's original-formula verification. Tables 14–15 were read from the manuscript's actual table cells.

Also inspected the present MO-GA engine, manual-selection adapter, itinerary model, Pre-Booked model, three planning draft builders/pages, MO-GA and planning tests, Task 42, Task 43, Task 44, Task 09B-D, Task 26, Task 31A transportation/MO-GA records, Task 32B, and Task 101D/101F evidence.

The following requested historical records were not present in the current `docs/` tree under the referenced task identifiers: Task 41, Task 47, Task 90, Task 91 report, and Task 92–97 implementation reports. Task 101E has no separate report; its integration evidence is consolidated in Task 101F. The reusable Task 91 routing implementation is present as source (`osrm_travel_routing_provider.dart`). No separate professor-feedback record was found in the current MO-GA decision documents searched. Accordingly, no professor comments beyond the manuscript structures and existing project decisions are attributed here. Historical audit claims are not treated as current facts unless verified in the checked-in source.

Older Task 38B and Task 40 statements that Equation (4) could not be reconstructed from extracted text are superseded by Task 43's visual/OMML verification. Their other historical observations are not treated as current source verification.

## 3. Current MO-GA architecture and algorithm

Primary implementation: [`moga_engine.dart`](../lib/algorithms/moga_engine.dart). Draft boundary: [`manual_selection_moga_adapter.dart`](../lib/algorithms/manual_selection_moga_adapter.dart). Main engine tests: [`moga_engine_test.dart`](../test/moga_engine_test.dart) and [`manual_selection_moga_adapter_test.dart`](../test/manual_selection_moga_adapter_test.dart).

| Component | Current implementation |
|---|---|
| Chromosome | `RouteChromosome.order`: a permutation of unique integer indexes into the selected destination list. Starting point is separate, not a gene. |
| Destination gene data | Name, location, coordinates, visit duration in hours, category. The adapter maps selected database UUIDs to indexes and maps results back to UUIDs. |
| Initial population | `populationSize` independently shuffled copies of the same assigned index set. The engine does not select or drop destination genes. Duplicate chromosomes are not explicitly deduplicated. |
| Objectives | Three minimization values described in Section 4 below. They are a vector, not a scalar fitness. |
| Pareto sort | Pairwise dominance ranking; every objective is minimized. Non-dominated fronts are built by domination counts. |
| Diversity | Crowding distance is computed per front after sorting each objective and normalizing each interior-neighbor gap by that objective's range. Boundary candidates receive infinity. |
| Parent selection | Two-member tournament: lower Pareto rank wins; equal rank compares crowding distance. Exact equal crowding uses the first sampled candidate. |
| Crossover | Order-preserving segment crossover: copies a randomly selected inclusive segment from parent 1 and fills remaining positions in parent 2's cyclic order. The code calls `_crossover`; this is not the manuscript's described one-point operator. |
| Mutation | Random two-position swap; no mutation for routes of length 0 or 1. |
| Elitism | Each generation combines parents and offspring, ranks the combined population, then fills the next population front by front; a partial final front is cut by descending crowding distance. This is elitist survivor selection. |
| Termination | Fixed `generations` loop; defaults are population 50 and 100 generations. No convergence/no-improvement condition or early stop is implemented. |
| Reproducibility | Optional `randomSeed`; a fixed seed makes separate engine instances reproducible under current tests. An omitted seed uses `Random()` and is nondeterministic. |
| Final selection | The minimum total-distance chromosome in the first Pareto front. Strictly smaller distance replaces the current choice; equal distance keeps whichever member occurs first. This is an additional distance-first presentation policy, not a Pareto-dominance result. |

The implementation labels itself “NSGA-II style.” Its non-dominated sorting, crowding-distance selection, and elitist combined-population survival are NSGA-II-like, but the project should not claim exact canonical NSGA-II without a method-by-method academic comparison. In particular, the manuscript calls for tournament selection, one-point crossover, swap mutation, and a stopping criterion; current crossover and stopping behavior differ, and the final distance-first choice is an extra policy.

## 4. Exact implemented objective definitions

`_fitnessForOrder` returns `[totalDistance, -attractionsFit, variance]`. All are minimized.

1. **Total modeled travel distance (km):** sum of each leg into the next stop, including the selected origin-to-first-stop leg only when an origin is supplied and `includeStartingPoint` is true. There is no return-to-origin leg.
2. **Negative count of stops reached within the daily time allowance:** `attractionsFit` increments for each stop whose cumulative modeled travel plus stay time is at most `tourHours`; the objective is its negative so minimization favors more stops within that limit. The count does not use a CARS score, destination popularity, or an independent attraction-fit value. Stops after the daily allowance are still retained in the chromosome and output.
3. **Population variance of per-stop modeled travel-plus-visit duration:** each observation is one leg's modeled travel time plus that destination's visit duration, measured in hours; variance is divided by the number of stops and therefore has squared-hour units. The first stop's travel contribution is zero if no origin leg is included.

There is no normalization of these three objectives in the engine. Distance in kilometers, a negative count, and variance in hours squared have different scales; Pareto dominance does not combine them into one weighted scalar. Crowding distance does normalize gaps within each objective's observed front range for diversity selection, but that does not normalize the objective definitions themselves.

## 5. Original manuscript mathematics

### Equation (3): System-Generated Planning

The original editable formula is:

`F = [Σ(i=1..n) RS_i] / [α·D_norm + β·T_norm] − P_budget − P_time`

It is a scalar expression with a CARS recommendation-score sum in the numerator and subtractive budget and time penalties. The manuscript says the candidate with the **highest fitness among feasible candidates** is selected. Equation (5) states `α + β = 1`. Equation (6) defines `D_norm = D_total / D_max`; Equation (7) defines `T_norm = T_travel / T_max`. The manuscript describes `D_total` as total road-route distance and `T_travel` as estimated road travel time. Reference maxima, zero-bound handling, and complete data qualification are not specified in these equations.

The source prose says CARS scores are supplied only for System-Generated Planning. It explicitly says Manual Selection and Circuit-Based Planning do not receive artificial CARS scores. This is consistent with the product boundary that CARS runs only before MO-GA in System-Generated Planning; it does not itself settle how (or whether) recommendation values enter the approved optimizer objective.

### Equation (4): Manual Selection and Circuit-Based Planning

The visually verified printed expression is:

`F = [1 / (α·D_norm + β·T_norm)] · P_budget · P_time`

The numerator is 1; the two penalty terms are multiplied. It is not Equation (3), and this report does not substitute Equation (3)'s numerator or subtraction. The expression is recovered; whether it is the author's intended mathematical model is unresolved (Task 42 MOGA-02, Task 43, Task 44 A1).

For a positive denominator, the literal consequences are:

- If both penalties are zero, `F = 0`.
- If either penalty alone is zero, `F = 0` regardless of the other finite penalty.
- If both penalties are positive, their product is scaled by the reciprocal denominator. For illustration only, denominator `0.5`, `P_budget = 0.4`, and `P_time = 0.25` yield `F = 0.2`.
- If `α·D_norm + β·T_norm = 0`, the reciprocal divides by zero. The expression defines no finite value; multiplying an undefined/infinite reciprocal by a zero penalty does not repair it. No epsilon, sentinel, or limiting convention is stated.

Equation (8) defines `P_budget = 0` when `C_total ≤ B`, otherwise `(C_total − B)/B`. Therefore, for positive B and a positive denominator, any within-budget case makes the literal Equation (4) fitness zero, even if its time penalty is positive. For `B = 0`, the over-budget branch divides by zero; the manuscript does not give a zero-budget convention. The literal zero result is not corrected here.

### Penalties, normalization and conflicts

Equation (8) describes total activities-and-accommodation cost against tourist budget. Equation (9)'s prose says daily planned duration sums road travel and destination stay duration, and daily overrun is considered per day. The checked manuscript document's Equation (9) formula area does not expose readable equation text in the extracted Word paragraph; Task 42 records the daily normalized-overrun model but the exact Equation (9) layout was not independently re-verified in Task 43. Do not treat a newly transcribed Eq. (9) formula as visually verified by this task.

Equation (3) and Equation (4) are structurally different: Eq. (3) includes `ΣRS_i` and subtracts penalties; Eq. (4) has numerator 1 and multiplies penalties. The printed text does not explain how to reconcile this difference. Neither formula may be silently converted into a Pareto vector.

## 6. Manuscript correspondence and present mismatches

| Manuscript item | Printed/reported method | Current source correspondence |
|---|---|---|
| MO-GA name and fitness prose | “Multi-Objective Genetic Algorithm”; scalar `F`, highest-fitness feasible candidate. | Current code is a three-objective Pareto search and picks a distance-first member of front 1. Not mathematically equivalent to scalar fitness. |
| Eq. (3) | CARS score sum over weighted normalized distance/time, minus budget/time penalties. | Engine does not consume CARS recommendation scores, `α/β`, `D_max/T_max`, cost, or either penalty. |
| Eq. (4) | Reciprocal weighted normalized distance/time multiplied by budget and time penalties. | No scalar fitness evaluator exists; no penalty inputs are accepted. Literal academic intent is unresolved. |
| Eqs. (5)–(7) | `α+β=1`; normalized total road distance and estimated travel time. | No objective weights or reference-bound normalization in the engine. Geometry and average speed replace provider route values. |
| Eq. (8) | Budget overrun penalty for activities plus accommodation costs. | No budget/cost fields or penalty in `MogaEngine` or its adapter. |
| Eq. (9) and prose | Daily travel-plus-stay duration compared per day with available time; a penalty is described. | `tourHours` is a daily capacity check; result is a boolean for the modeled route, with overrun figures. It is not a tri-state/evidence-aware penalty and is not the manuscript scalar term. |
| Chromosome and Tables 14–15 | Ordered destination genes; origin S is separate; sample population reorders the same selected genes. | Engine uses the same broad permutation/separate-start representation. Adapter preserves UUID identity while mapping indexes. Initial shuffles contain the same selected set. |
| Sample destination stay | Manuscript gives planned stays (90, 180, 120, 60 min in its example). | Current adapter uses the destination record's average stay minutes converted to hours. It does not carry Table 14's example values as policy or compare to them. |
| Feasible selection | Highest fitness among feasible candidates. | Engine returns `RouteFeasibility`; the adapter maps it, but `optimizeAssignedDay` selects from first front without filtering infeasible candidates first. A minimum-distance first-front member can be marked infeasible. |

## 7. Attraction fit and CARS independence

The engine's `category` field is not used by any objective. `attractionsFit` is a count of prefix stops whose cumulative modeled time remains within `tourHours`; it is neither a CARS score nor an independently qualified attraction-fit definition. No fallback/default attraction score is assigned.

The System-Generated provider and tourist review now pass selected recommendations through `SystemGeneratedDraftBuilder` into the common draft (Task 101F and its integration test). The draft preserves selected destination UUIDs and a `CarsRunReference`, but `DraftStop` does not contain the numeric CARS recommendation score. The MO-GA adapter maps destination snapshots and trip configuration into the same route engine; it does not import CARS score into objective evaluation. This keeps manual/circuit planning independent of CARS, but means the manuscript's Eq. (3) CARS numerator is not implemented for System-Generated optimization.

Task 09B-D states the current MO-GA objective baseline for reservation scheduling as minimizing route distance, maximizing stops reached within daily time, and minimizing travel-plus-visit duration variation; it also says not to add budget, weather, event popularity, or reservation data as new objectives. Treat this as an approved product/scheduling constraint on future work. It does not settle the separate adviser/researcher question in Task 42 MOGA-01 about whether the academic method should remain scalar or Pareto, nor does it approve the current code as a faithful manuscript implementation. Resolve that conflict without quietly expanding objectives or forcing CARS into the other two methods.

## 8. Routing and travel evidence

### Current engine behavior

`MogaEngine` calculates great-circle Haversine distance using Earth radius 6371 km, multiplies it by `1.3`, and treats the resulting number as kilometers. The pairwise matrix is symmetric (`matrix[i][j] = matrix[j][i]`). A supplied trip origin gets the same geometric multiplier to the first destination. Travel duration is distance divided by configurable average speed (engine default 30 km/h; adapter default 30 km/h). There is no traffic, road network, travel mode, ferry, transfer duration, route provenance, retrieval timestamp, freshness, or evidence invalidation in this calculation. The estimate must not be called OSRM or verified road evidence and cannot establish Feasible under the approved unknown-time policy.

The adapter reads trip origin and visit duration, but does not pass trip `travelMode`, `startDate`, required transfers, route source, or daily origin/end policies into the engine. Current CARS route evidence integration is a separate injected path; it does not make the MO-GA engine use qualified OSRM routes.

### Reusable qualified contract

`OsrmTravelRoutingProvider` and its `TravelRoutingProvider`/route estimate contracts provide an injectable route call, explicit endpoint and mode-to-profile capability map, directional origin/destination request, provider meters/seconds converted to km/minutes, retrieval time, and optional `freshUntil`. Task 101D's decorator validates candidate identity, origin, mode, date, endpoint/profile and freshness before sharing one route estimate between CARS distance and time criteria. It does not configure a production endpoint, implement a route cache, or create ferry legs.

Minimum later optimizer routing requirements:

1. Request each needed directed leg once per itinerary assessment/matrix preparation, outside chromosome scoring; no HTTP request per chromosome/evolution generation.
2. Include selected origin-to-stop and stop-to-stop legs, with explicit travel mode/profile, source, endpoint, units, retrieval/freshness, and exact endpoint identities.
3. Keep A→B distinct from B→A. Do not mirror route matrix values unless the qualified provider explicitly establishes symmetry, which ordinary routed travel does not.
4. Model an unavailable, stale, mismatched, unsupported-mode or failed leg as unknown; propagate Indeterminate when it is required. Do not substitute zero or Haversine.
5. Invalidate/retrieve again when origin, destination, mode/profile, date-sensitive route context, provider/endpoint, or freshness qualification changes. Reuse qualified estimates only within their qualified identity/context.
6. Keep water/ferry/boat transfer legs distinct and unverified until an approved source supplies direction, schedule, duration, endpoints and provenance. No transfer is inferred from road routing.
7. Choose a route-matrix/input representation that records per-leg evidence status and provenance, not only `double` distance/time values.

## 9. Scheduling, constraints and current gaps

`TripConfiguration` currently has trip start date, duration days, available hours per day, optional budget minimum/maximum, budget basis/currency, party counts, selected origin, preferred travel mode and required-transfer endpoint metadata. Destination snapshots carry UUID, coordinates, average visit duration, category, entrance-price information and verification/active flags. The optimizer adapter actually consumes the selected destination coordinates and visit minutes, available hours/day, duration-day assignments, and selected origin. It does not use budget, travel mode, trip start date, party composition, destination opening hours, price basis, group rates, transfer metadata, date-specific availability, or activity schedules.

| Concern | Current support | Status / implication |
|---|---|---|
| Selected destinations / UUIDs | All included destinations mapped to unique engine indexes then mapped back. | Implemented. Engine preserves all assigned genes. |
| Day assignment | Multi-day draft requires explicit `assignedDay`; adapter groups stops by that day and optimizes each group's order independently. | Implemented as tourist input. MO-GA does not choose day allocation. |
| Daily capacity | Sum of modeled travel and visit duration compared to `availableHoursPerDay`; overrun stops/amounts are reported. | Implemented with unverified geometric times; result boolean, not owner-required tri-state. Infeasible stops remain included. |
| Starting point | Optional tourist-selected origin used on the first nonempty assigned day; no start point means first stop has zero modeled incoming travel. | Implemented as coordinate geometry only. No implicit live GPS. No daily re-start locations are accepted. |
| Daily end / return | None. | Not implemented; do not infer return to origin. |
| Cross-day / overnight legs | Each assigned day is optimized independently; only first nonempty day uses origin. | Not implemented. No overnight base, accommodation continuity, or cross-day travel. |
| Budget / mandatory costs | No cost/budget input to engine. | Not implemented. Do not silently add Eq. (8) as a new hard filter or objective. |
| Trip dates / opening hours | Date retained in trip configuration but not used by MO-GA. Destination opening hours are not included in engine input. | Not implemented. No arrival-time feasibility calculation. |
| Travel mode / route evidence | Trip mode exists but engine uses average speed and geometric matrix. | Not implemented in MO-GA. Current CARS OSRM evidence is not an MO-GA input. |
| Required water transfers | Transfer endpoint metadata exists in trip configuration but is not passed to/used by engine. | Not implemented; no route/duration can be invented. |
| Eligibility vs route objective | Adapter validates active/verified database destination, usable coordinates/stay duration, IDs, provenance and assignments before engine call. | Structural evidence gate exists; it does not prove route feasibility. |
| Tri-state feasibility | Engine returns a boolean based on modeled duration and tolerance. | Owner-approved **Feasible/Infeasible/Indeterminate** and unknown-evidence aggregation are not represented by this result type. |
| Commitment constraints | Any draft with Pre-Booked entries is rejected before optimization. | Deliberate restriction; no optimizer commitment model is present. |

Important distinction: the engine's boolean time-capacity result describes only its geometric model. It must not be translated into verified Feasible when route durations are unverified. Proven time overrun under verified required legs may support Infeasible; missing/unknown required legs must support Indeterminate under D31A-15/22. The exact combined constraint precedence still needs a defined acceptance contract.

## 10. Three planning-method handoffs

All three methods use `ItineraryDraft` and preserve trip context, selected destination snapshots/UUIDs, method-specific provenance, assigned days, and the local Pre-Booked list:

| Method | Handoff verified in source | CARS boundary | MO-GA behavior |
|---|---|---|---|
| Manual Selection | `ManualSelectionWorkflow` creates/rebuilds manual drafts; `PlanPage` invokes the shared adapter after explicit review. | Bypasses CARS. | Reservation-free drafts optimize; UUIDs are restored in result. |
| Circuit-Based Planning | `CircuitPlanningDraftBuilder` combines geographic circuit sets with tourist selections and creates a common draft. Circuit membership does not prescribe visit order. | Bypasses CARS. | Reservation-free draft can use the shared adapter; reservation-bearing optimize action is disabled. Circuit test verifies the adapter supports the circuit method without CARS. |
| System-Generated Planning | Injected CARS provider → tourist review/selection → `SystemGeneratedDraftBuilder` → shared draft/review. UUID and trip context remain; CARS run is referenced. | Only method that runs CARS. | Reservation-free selected draft reaches existing adapter; no score is passed as MO-GA objective. Reservation-bearing draft is guarded. |

No fourth planning method was added. No planning method silently fabricates CARS scores. The shared adapter explicitly rejects a draft if `preBookedReservations` is nonempty and explains that reservation scheduling is not modeled.

## 11. Pre-Booked arrangement constraints

Task 26 A-06/A-10 places tourist-entered external-arrangement information locally with the itinerary; it is not SAMAL NAV booking, payment, cancellation, or provider confirmation. The existing model stores multiple arrangements, directory/off-directory identity and snapshots, tourist-entered location evidence, appointment timing, accommodation stay dates/times, notes, and created/updated timestamps. Drafts preserve them. They are not ordinary destination genes and receive no recommendation score.

Task 09B-D establishes start-only as incomplete for full feasibility; tourist-supplied start plus end or duration (retaining which field was supplied); half-open `[start,end)` overlap semantics; travel checked separately; no hidden arrival/parking/preparation/grace buffers; Asia/Manila time interpretation; continuous accommodation stays with date-only check-in/check-out and no default times; overnight location follows accommodation where applicable; and extension reassessment with retained tourist-reported history and tourist approval before applying schedule proposals. Completed stops and fixed commitments remain protected. The four event types in AP-03 are present in the reservation model, but Task 44 still records an unresolved scope-reconciliation question about whether every AP-03 type applies universally to Task 26 A-06's full Pre-Booked scope. Do not expand that type list or call the cross-document applicability settled.

Reservation-aware optimization must preserve the accepted input records and distinguish policy from open implementation details:

| Case | Established handling | Open implementation/math detail |
|---|---|---|
| Fixed start with complete end/duration | Keep the supplied interval; do not rearrange or change the external arrangement. | Compute route-to-location arrival against the interval using qualified directional travel evidence and approved daily start. |
| Start-only or incomplete time | Keep it; no complete feasibility claim. | Define partial/unknown status propagation without inferring a duration. |
| Two overlapping half-open intervals | Boundary-touching intervals do not overlap; true overlap is a conflict to surface. | Define itinerary-level aggregation/reporting and proposal behavior. |
| Insufficient travel between commitments | Travel is evaluated separately; no hidden buffer. | Use qualified travel duration; decide conflict/Indeterminate presentation and flexible stop reassessment. |
| Unknown/off-directory location or route | Preserve tourist-entered snapshots; do not fabricate a UUID or route. | A required unknown leg cannot be Feasible; choose a reviewable Indeterminate draft behavior under D31A-22. |
| Out-of-trip commitment | Never drop it silently. | Define date-conflict diagnosis/proposal and tourist edit path; no automatic date change. |
| Accommodation across multiple days | One continuous stay; preserve date-only semantics and supplied times; overnight location continuity is relevant. | Derive daily starts/ends and activity legs only from supplied/verified data; do not invent check-in/out times. |
| Reservation extension | Retain original and updated tourist-reported information; external arrangement itself is unchanged. | Append-only vs revision history, retained fields, affected-day/leg recomputation, and proposal rendering remain open. |
| Any infeasible combination | Preserve fixed/completed entries and report conflict; do not relax constraints to improve score. | Define whether flexible items can be proposed in a different location/order/day and how infeasibility aggregates. |

Optimizer representation should use protected commitment blocks/anchors and eligible flexible destinations separately. Genetic operations must never delete, mutate, duplicate, reverse a protected transfer, or relocate completed/fixed entries. Exact segment boundaries and conflict repair remain open; the existing guard stays until those constraints are specified and tested.

## 12. Professor feedback and itinerary presentation alignment

The manuscript's Table 14 separates start point `S` from destination genes and provides destination, associated activities, and planned stay duration. Table 15 starts each example at S and permutes the same G1–G4 selected destinations. This maps conceptually to the engine's separate origin and permutation, but the current engine has only numeric indexes and does not include the table's activity associations in its genes.

Current optimizer result types expose: day number; ordered destination UUIDs; route total distance; total modeled time; per-leg distance and travel minutes; time-capacity result; daily overrun violations; first-front objective vectors; and a selection-policy string for the one-day route. Destination snapshots separately carry destination name and visit duration. The shared draft retains trip origin, date, travel mode, budget, group data, and Pre-Booked entries.

The result does **not** currently represent per-leg origin/destination names/IDs as a paired segment record, arrival time, visit start/end, departure time, road provider/source, freshness/qualification, per-leg unknown state, daily estimated costs, total itinerary cost, accommodation continuity, or commitment constraint evaluation. Multi-day plan result omits a top-level total time and selection policy; it includes distance/day/day-level totals. The manual-selection screen has a separate tourist-entered time schedule UI, but those arrival/departure choices are not supplied as constraints to `MogaEngine`.

Therefore the professor-feedback detail about start location, planned stay, distance and travel time is only partially represented; the manuscript Table 14/15 structure is present conceptually, while a transparent route-segment schedule output remains a follow-up requirement. This report does not claim a professor's exact feedback wording because no separate feedback record was found in the checkout.

## 13. Independently calculated synthetic examples

These are deterministic illustrative acceptance fixtures, not actual Samal route/cost data and not evidence of current reservation-aware behavior.

### Example A — Reservation-free, three-destination route totals

Illustrative one-day limit: 240 minutes. Illustrative mandatory costs: A=10, B=20, C=15 budget units (total 45 against 50 units). Stays: A=60, B=45, C=30 minutes (total 135). These units and values are synthetic. No currency, real destination, road provider, or production threshold is implied.

Directed distance matrix (km) and duration matrix (minutes):

| From → to | A | B | C |
|---|---:|---:|---:|
| Origin O — distance | 4 | 6 | 5 |
| Origin O — duration | 20 | 35 | 25 |
| A — distance | — | 3 | 7 |
| A — duration | — | 15 | 45 |
| B — distance | 4 | — | 2 |
| B — duration | 20 | — | 10 |
| C — distance | 6 | 3 | — |
| C — duration | 40 | 15 | — |

Independent calculation includes the origin leg, each directed stop-to-stop leg, and all three stays:

| Order | Distance total (km) | Travel (min) | Stay (min) | Total modeled duration (min) | Within 240 min? |
|---|---:|---:|---:|---:|---|
| A → B → C | 4+3+2 = **9** | 20+15+10 = **45** | 135 | **180** | Yes |
| A → C → B | 4+7+3 = **14** | 20+45+15 = **80** | 135 | **215** | Yes |
| B → A → C | 6+4+7 = **17** | 35+20+45 = **100** | 135 | **235** | Yes |
| B → C → A | 6+2+6 = **14** | 35+10+40 = **85** | 135 | **220** | Yes |
| C → A → B | 5+6+3 = **14** | 25+40+15 = **80** | 135 | **215** | Yes |
| C → B → A | 5+3+4 = **12** | 25+15+20 = **60** | 135 | **195** | Yes |

These totals are independently calculable from the supplied matrix. **The current engine cannot ingest this road matrix or the cost/budget values**, so there is no honest engine-output comparison for these inputs. Its present geometric/speed model is a different input model; do not substitute its values and call them equivalent. Under Eq. (8), the synthetic total is within budget so `P_budget=0`; applying literal Eq. (4) with a positive denominator would make every such candidate's fitness zero. That consequence is included to expose the printed-formula issue, not to endorse it.

### Example B — Reservation-bearing fixed appointment: expected future acceptance case

Synthetic arrangement: one mandatory Activity at off-directory location R with fixed interval `[10:00, 11:00)` Asia/Manila, known for this synthetic case. No external booking/verification is claimed. Synthetic planning display horizon is 09:00–12:00 solely for this example. No buffer is added.

Synthetic directed travel durations: O→X 20 min; X→R 10 min; R→Y 15 min; O→Y 25 min; Y→R 20 min. Flexible visit stays X=25 min and Y=30 min. All are synthetic qualified inputs only for the acceptance example.

- **Feasible order:** Start O at 09:00 → X (arrive 09:20; visit until 09:45) → R (arrive 09:55, before 10:00) → mandatory arrangement remains fixed 10:00–11:00 → Y (arrive 11:15; visit until 11:45). All entries and the fixed arrangement are retained.
- **Infeasible order:** Start O at 09:00 → Y (arrive 09:25; visit until 09:55) → R (arrive 10:15). This misses the mandatory 10:00 start; it is not repaired by deleting or shifting the arrangement. A future optimizer must report the conflict or select a feasible flexible-stop order.

The current adapter rejects any reservation-bearing draft before MO-GA conversion. Example B is therefore an **expected future acceptance example**, not a test pass or implemented feature.

### Example C — Literal Equation (4) discrepancy

For an illustrative positive denominator `αD_norm + βT_norm = 0.5`:

| `P_budget` | `P_time` | Literal Eq. (4) result |
|---:|---:|---:|
| 0 | 0 | `(1/0.5)×0×0 = 0` |
| 0 | 0.25 | `(1/0.5)×0×0.25 = 0` |
| 0.4 | 0 | `(1/0.5)×0.4×0 = 0` |
| 0.4 | 0.25 | `(1/0.5)×0.4×0.25 = 0.2` |

At denominator zero, the reciprocal is undefined; the printed equation provides no finite result or special case. Values are mathematical illustrations, not manuscript test data. No alternative equation is proposed.

## 14. Existing implementation and test coverage

The focused regression commands covered the current MO-GA engine/adapter, manual/circuit/system-generated draft handoffs and pages, common/local draft model and storage, Pre-Booked models/workflows/guard, and OSRM/CARS route/time evidence components. The main command ended `All tests passed!`: **172 visible tests passed, 0 failed**, exit code 0. The two remaining Manual Selection page test files added **3 passed, 0 failed**, exit code 0. Combined focused result: **175 passed, 0 failed**.

Coverage verifies seeded engine reproducibility; Pareto front non-dominance; route index/UUID mapping; first-origin handling; assigned day preservation; empty days and overrun reporting; preservation of all selected destinations; explicit CARS-only system-generated gate; circuit planning without CARS; common draft/UUID handoffs; local Pre-Booked retention; and rejection of reservation-bearing drafts. Route-provider tests cover injected OSRM response parsing and evidence qualification in the separate CARS path. None implements or claims reservation-aware optimization.

The full unfiltered baseline from Task 101F remains **526 visible passing tests, 63 hidden runner `testDone` events, 0 failures**. This task changed documentation only, so no new full-suite run was required by the task. The 172 focused pass count is separate and should not be added to that full-suite baseline.

## 15. Consolidated unresolved mathematical and implementation decisions

| Decision | Evidence/current behavior | Exact unresolved question and supported options | Recommendation (not approval) | Approval / implementation effect |
|---|---|---|---|---|
| MOGA-01 — Scalar vs Pareto model | Manuscript scalar F and “highest fitness”; source Pareto vector. | Is approved research method scalar (then select explicit Eq. 3/4 scope and scalar constraints) or Pareto (then define approved objectives and reconcile manuscript)? | Do not hybridize. Require author/adviser selection before claiming academic alignment. Preserve Task 09B-D objective boundary meanwhile. | Adviser/research approval; blocks final objective/selection implementation, not injectable routing preparation. |
| MOGA-02 — Equation (4) intent | Exact printed expression is recovered; within-budget `P_budget=0` forces zero for positive denominator; denominator and budget-zero cases undefined. | Is literal multiplication intentional, including the zero result, or is there an authorized correction? | Keep the exact printed formula in evidence and request the authorized expression if correction is intended. Never infer Eq. 3. | Author/adviser approval; blocks scalar Eq. 4 implementation/research claim. |
| MOGA-03 — CARS contribution | Eq. 3 includes recommendation-score sum; current optimizer has no CARS score field/objective. | Does CARS contribute to optimizer fitness only in System-Generated Planning, or does selection before MO-GA suffice? | Keep CARS prior-stage and method-specific; encode any optimizer use explicitly so manual/circuit never need a fabricated score. | Adviser/research approval for Eq. 3 alignment; does not block shared route matrix work. |
| MOGA-04 — Distance/time normalization and weights | `α+β=1`, `D_total/D_max`, `T_travel/T_max`; no reference-bound values; source is unnormalized. | Which `D_max/T_max`, units, reference population, and zero/unavailable-bound handling? Keep scalar weighted sum or separate Pareto objectives? | Choose model first; bounds must be explicit and stable enough for reproducibility. | Adviser/research approval; blocks normalized scalar objective. |
| MOGA-05 — Budget and daily time: hard vs soft | Eq. 8 exists; Eq. 9 prose describes daily comparison; engine receives no cost and reports boolean time overrun. | Hard feasibility filter, soft penalty, or both with explicit ordering? Define zero budget/availability, cost completeness, per-person/group and daily schedule semantics. | Keep incomplete price/time unknown; separate feasibility from rank and preserve owner tri-state rule. | Adviser/research plus owner technical approval; blocks integrated budget and verified time feasibility. |
| MOGA-06 — Feasibility and unknown evidence | D31A-15/22 mandates Feasible/Infeasible/Indeterminate and allows clearly labeled Indeterminate drafts; source boolean on heuristic. | Exact predicates and aggregation across route, time, constraints, commitment conflicts, stale/missing required evidence? | Use three states; unknown required legs cannot yield Feasible; preserve mandatory entries. | Owner policy is fixed; exact aggregation blocks feasibility integration. |
| ROUTE-01 — Qualified route source | OSRM adapter exists but MO-GA does not use it; production endpoint/profile/freshness policy absent. | Which maintained provider, supported modes, freshness, matrix reuse/invalidation and unavailable-route behavior? | Build provider-injected directed evidence/matrix boundary; no default endpoint, Haversine proof, or inferred ferry. | Owner/operations approval of production source; technical adapter work can be synthetic/injected. |
| MOGA-07 — Reproducible operators/stopping/selection | Current OX crossover, swap mutation, Pareto/crowding, fixed generations, optional seed, distance-first tie behavior; differs from manuscript. | Which exact operators, parameters, repair/tie policy, stopping rule and final solution method are approved? | Document current algorithm accurately; choose based on selected academic model, then revise manuscript or implementation only under approval. | Adviser/research approval; blocks methods-alignment claim, not evidence-input preparation. |
| MOGA-08 — Multi-day route model | Adapter requires tourist day assignments and optimizes each day independently; no cross-day legs/overnight starts. | Are days fixed input or optimizer decision? Define start/end per day, overnight/accommodation state and cross-day travel. | Do not divide time or infer overnight location; use supplied day assignments until approved semantics. | Adviser/owner approval; blocks multi-day feasibility claim. |
| RES-01/02/03 — Protected commitments, timing, extensions | Approved preservation/timing requirements exist; optimizer refuses reservation-bearing draft and has no completion state. | Exact protected-segment representation, overlapping/unknown timing aggregation, accommodation transitions and extension reassessment. | Keep current guard until fixed anchors/commitments and completed stops can be enforced without mutation; make review proposal before application. | Preservation is approved; exact optimizer/operator implementation remains open. |
| RES-SCOPE — Event-type applicability | Task 09B-D AP-03 lists four types; Task 44 notes applicability to the full Task 26 Pre-Booked scope is not reconciled. | Do all four AP-03 event types govern the full Task 26 A-06 scope? | Preserve current model while leaving cross-document scope reconciliation open; do not add types or assert universal applicability. | Owner clarification if the two approved scopes cannot be reconciled from source records. |
| OUTPUT-01 — Route schedule presentation | Results contain order/day, distance/time, feasibility and objective vectors, but not arrival/departure/route evidence/commitment detail. | Which review fields are required for Tables 14/15 and professor feedback, especially explicit origin-to-stop and segment provenance? | Present each leg and planned stay distinctly with evidence status; keep unsupported times visibly unavailable. | Product owner/researcher approval of output specification; does not change math by itself. |

## 16. Minimum implementation plan for Tasks 102B–102F

Keep phases dependency-aware and combine work where its inputs are already stable. These are proposed tasks, not implementation authorization.

| Phase | Minimum work / reuse | Tests and completion evidence | Dependencies / approval gates |
|---|---|---|---|
| **102B — Qualified routing and optimizer input boundary** | Reuse `TravelRoutingProvider`, `OsrmTravelRoutingProvider`, Task 101D identity/freshness adapters. Add an injectable, directed route-matrix preparation contract keyed by ordered endpoints, mode/profile, date/context and provider identity. Prepare once per assessment, never inside chromosome evaluation. Keep endpoint unset by default. | Unit tests for directionality, matrix completeness, identity mismatch, freshness, failed/unsupported legs, invalidation/context change, no network-per-candidate behavior; integration fixture with synthetic route evidence. | Can proceed with injected fixtures. Production endpoint, mode map, freshness and ferry source require owner/service approval. Do not alter objectives. |
| **102C — Scheduling/feasibility contract** | Define typed daily starts/ends, visit durations, qualified route legs, `Feasible/Infeasible/Indeterminate`, aggregation and diagnostics. Keep trip configuration and explicit day assignment; no even split, implicit return, daily restart, buffers, or overnight inference. Preserve all selected/fixed stops. | Independent predicate tests for exact capacity boundaries, proven overrun, unknown required leg, missing visit duration, empty day and tri-state aggregation. | Exact academic/owner decisions MOGA-05/06/08 required before converting this into production feasibility. Synthetic contract can be tested meanwhile. |
| **102D — Pre-Booked-aware optimizer** | Only after 102B/C, introduce commitments/complete-stop state as protected schedule constraints, not destination genes. Preserve arrangement snapshots and exact supplied timing; optimize only eligible flexible stops around protected anchors. Continue using existing guard until all constraints are enforced. | Acceptance tests: exact interval boundary, overlap, start-only, travel-before-start, unreachable/off-directory, outside trip, accommodation continuity, completion state, all entries preserved in infeasible/indeterminate cases, extension history retained, proposal not applied without tourist approval. | Requires RES-01/02/03 and RES-SCOPE reconciliation plus approved daily start/overnight semantics. No bypass of existing restriction. |
| **102E — Three-method workflow and itinerary presentation** | Reuse the common `ItineraryDraft` and all builders. Add a typed schedule-result view for stop/commitment order, segment endpoints, route distance/time/provenance/status, planned stay and schedule estimates. Keep CARS provenance only for system-generated; no CARS use in manual/circuit. | Widget tests for the three handoffs, UUID preservation, CARS independence, pre-booked display, indeterminate labels, review/edit/approval, saved output. | Output fields and user wording require owner review. Does not enable production CARS or route endpoint. |
| **102F — Final MO-GA alignment and validation** | Reconcile implementation with signed mathematical decisions, update decision register and (separately authorized) manuscript, then freeze exact parameters/seed/stopping/selection. Retain no-reservation path and reservation guard tests. | Independent deterministic synthetic reference comparisons; full unfiltered Flutter suite, analysis, format and `git diff --check`; report visible test cases separately from hidden runner events. | Wait for MOGA-01/02/03/04/05/07 and scheduling/commitment decisions before claiming academic alignment or migrating the core fitness model. |

Independent safe work is limited to injectable route-matrix/evidence contracts, output-schema sketches, and synthetic tests that do not select a formula, endpoint, mode default, buffer, daily allocation, or commitment relaxation. A scalar/Pareto replacement, objective change, or reservation-guard removal is not independent work and remains out of scope.

## 17. Validation

Focused command executed from the repository root using the previously successful Flutter SDK access workflow:

Main focused command:

```text
flutter --suppress-analytics test test/moga_engine_test.dart test/manual_selection_moga_adapter_test.dart test/manual_selection_workflow_test.dart test/circuit_planning_draft_builder_test.dart test/circuit_based_planning_page_test.dart test/tourism_circuit_repository_test.dart test/tourism_circuit_management_page_test.dart test/system_generated_draft_builder_test.dart test/system_generated_planning_page_test.dart test/system_generated_draft_review_page_test.dart test/system_generated_cars_workflow_integration_test.dart test/itinerary_draft_test.dart test/local_itinerary_draft_store_test.dart test/local_itinerary_draft_ui_test.dart test/pre_booked_reservation_test.dart test/pre_booked_reservations_page_test.dart test/pre_booked_establishment_integration_test.dart test/osrm_travel_routing_provider_test.dart test/cars_weather_osrm_evidence_adapter_test.dart test/cars_travel_assessment_test.dart test/cars_provisional_available_time_scorer_test.dart test/itinerary_draft_repository_test.dart
```

**Passed:** 172 visible tests, 0 failed; process completed successfully (exit code 0).

Additional Manual Selection page command:

```text
flutter --suppress-analytics test test/plan_page_reordering_test.dart test/plan_page_provenance_test.dart
```

**Passed:** 3 visible tests, 0 failed, exit code 0. Combined focused regression: **175 passed, 0 failed**.

Task 101F's final unfiltered suite remains the full-regression baseline: 526 visible successes, 63 hidden runner events, 0 failures, exit 0. No new full suite was run because this task changed only documentation. No formatting command was required for Markdown. `git diff --check` was run after this report was written; result is recorded in final verification below.

## 18. Files changed

Only this new documentation file is created by Task 102A:

- `docs/TASK_102A_MOGA_MATHEMATICAL_ALIGNMENT_AND_IMPLEMENTATION_READINESS_REPORT.md`

No source, test, manuscript, database, Supabase, migration, configuration, CARS, MO-GA, or existing report file was intentionally modified. The previously dirty and untracked working tree was preserved.

## 19. Remaining blockers

Academic alignment is blocked on explicit resolution of the scalar/Pareto research form, Equation (4)'s intent, objectives and CARS contribution, normalization references, budget/time feasibility semantics, reproducible operators/final selection, and multi-day scheduling. Qualified MO-GA route evidence additionally needs an approved source/mode/freshness contract. Reservation-aware optimization is blocked on those inputs plus protected-commitment representation and conflict aggregation. Production route service configuration is absent and was not added.

Historical task reports missing from this checkout limit cross-checking of their old findings; this report marks those absences rather than treating the claims as current. No professor feedback record was located. Current source and the available decision records provide enough evidence for the implementation plan but not to close the academic questions.

## 20. Final verification

- Current MO-GA implementation and route/objective behavior were read from the present source; the equations were checked against the original DOCX and Task 43.
- The literal Equation (4) is recorded as recovered printed content, with academic intent unresolved and zero/undefined cases stated explicitly.
- Manual, Circuit-Based and System-Generated handoffs preserve the common draft and planning-method boundaries; reservation-free optimization remains available and reservation-bearing optimization remains guarded.
- Reservation, unknown-time, interval, Asia/Manila, and tourist-review policies remain intact; unresolved math/optimizer details are marked separately.
- Focused tests: 175 passed, 0 failed across the main regression command and the additional Manual Selection page command. Full suite: Task 101F baseline only (526 visible pass, 63 hidden runner events, 0 failures).
- `git diff --check`: **Passed**, exit 0.
- No application implementation was changed; no production routing, database, Supabase, manuscript, migration, staging, commit, reset, clean, stash, revert or push operation occurred. Existing working-tree changes and untracked files were preserved; `.mvn/` was not recreated.
