# Task 38B Rev 2 — Three Planning Methods Implementation Reconciliation

**Project:** SAMAL NAV
**Review type:** Read-only source and documentation audit
**Coding authorization:** **Not granted**
**Evidence basis:** Latest Task 38B manuscript analysis and application gap analysis, roadmap, and the current Flutter source tree. No tests/builds or database operations were performed.

## 1. Executive finding

The authoritative target is three distinct planning methods: **Manual Selection** (no CARS), **Circuit-Based Planning** (no CARS), and **System-Generated Planning** (CARS required). All three are intended to use MO-GA, support one-day and multi-day trips, and retain tourist-entered pre-booked reservations as commitments.

The source does not currently implement all three end to end:

- Manual destination selection, draft review/reordering, and MO-GA optimization exist. Activity choice and pre-booked reservation handling as protected itinerary commitments do not.
- System-generated planning has a CARS provider boundary, review/selection UI, draft builder, and MO-GA review action. The default provider is intentionally unavailable, and no production provider supplies approved six-criterion formulas, scores, and weights. Thus the method is wired as a workflow but cannot generate recommendations under its default application configuration.
- Circuit planning has an enum value, a `CircuitReference` value type, provenance, and local serialization fields. The current planner does not browse/select Tourism Office circuits, circuit lifecycle transitions reject the method, the local draft store is manual-only, and the MO-GA adapter explicitly rejects circuit drafts. This is not a usable third workflow.

The common MO-GA engine can process an ordered set of destinations for one-day or multi-day optimization, but method-specific draft validation and the lack of commitment/route-evidence inputs prevent a common supported contract. Existing geometric distance and average-speed calculations are estimates; they do not establish mode-specific route or reservation feasibility.

## 2. Desired architecture versus verified implementation

| Method | Authoritative system requirement | Current repository behavior | Overall status |
|---|---|---|---|
| Manual Selection | Browse destination directory; select/remove destinations; select activities; set trip/travel requirements; review/reorder; submit to MO-GA; no CARS; one/multi-day; preserve pre-booked commitments. | `plan_page.dart` loads destination records, supports selection toggles and day grouping, trip configuration, review/reorder, and calls `ManualSelectionMogaAdapter`. `ManualSelectionDraftBuilder` creates `manualSelection` drafts. Activity IDs can exist on `DraftStop` and survive rebuilding, but the inspected planner does not offer activity selection. Reservation commitments are not modeled in its workflow. | **PARTIAL** — core destination workflow and MO-GA path exist; activity and commitment requirements are missing; route-time results are estimates. |
| Circuit-Based Planning | Browse Tourism Office circuits as geographic groupings; tourists may add/remove destinations before optimization; no CARS; submit approved destination set to MO-GA; one/multi-day; preserve commitments. A circuit is not a mandatory sequence. | `PlanningMethod.circuitBased`, `CircuitReference`, and circuit provenance exist. No circuit catalogue/repository/service/screen was found in the inspected Flutter source. No circuit draft builder/adapter exists. `ItineraryDraft.transitionTo` throws for circuit drafts; `ManualSelectionMogaAdapter` rejects them; `LocalItineraryDraftStore.saveDraft` accepts manual drafts only. | **MISSING as a workflow** — types are placeholders; no tourist circuit selection or supported optimization path. |
| System-Generated Planning | CARS ranks candidates; tourist reviews/selects results; resulting itinerary draft is submitted to MO-GA; one/multi-day; preserve commitments. | Provider interface, explicit unavailable default, injectable prepared provider, six-criterion review UI, `SystemGeneratedDraftBuilder`, and a system-draft review page exist. That page invokes the existing manual adapter for MO-GA. Default provider throws an unavailable error; application wiring does not supply production evidence/scoring configuration. | **PARTIAL / unavailable by default** — downstream UI and MO-GA path exist, but live recommendation generation is intentionally blocked absent approved provider and score policy. |

“Implemented” here means an observed application execution path exists, not that all owner-selected requirements or production evidence are satisfied.

## 3. Manual Selection audit

### 3.1 Verified support

- **Directory browsing:** `PlanPage` obtains destination records through `DestinationService.getAll()` and displays searchable/selectable records. Offline fallback records are visibly identified; the UI says they lack database IDs and cannot be optimized.
- **Destination add/remove:** selection controls add/remove destination IDs from the selection set. Removing a destination also clears its local time selection where applicable.
- **One-day/multi-day:** Day Escape selects one day; Itinerary Escape uses configured trip days and maintains separate destination buckets. `ManualSelectionDraftBuilder` requires one bucket per trip day and persists assigned day/order.
- **Trip requirements:** the trip configuration captures duration, available hours/day, date, group details, origin, one nullable trip-wide legacy travel mode, and required-transfer metadata. It does not represent a mode per leg.
- **Draft review/reordering:** draft review groups stops by day and exposes reorder/edit flows. `ManualSelectionDraftBuilder` retains existing stop provenance, selected activity IDs, and include state for retained destinations.
- **MO-GA submission:** the manual optimize action transitions a draft and calls `ManualSelectionMogaAdapter`, then maps the result to the existing results page.
- **CARS separation:** this path builds a manual draft and calls MO-GA directly; it does not require CARS.

### 3.2 Gaps and limits

- **Activities:** `DraftStop.selectedActivityIds` is data support only. `plan_page.dart` and `ManualSelectionDraftBuilder` do not establish a tourist activity picker or per-activity duration/scheduling flow. Current destination visit duration is a destination snapshot field.
- **Pre-booked reservations:** `TripConfiguration.requiredTransfers` holds only directed from/to destination IDs and `ferry`/`boat` kind. It has no tourist-entered schedule, timezone, status, provider evidence, or protected commitment behavior. MO-GA does not receive it. No manual reservation editor or commitment confirmation was found.
- **Transportation:** one trip-wide `PreferredTravelMode` is used; no independent leg representation exists. The assessor/optimizer path cannot prove actual availability for every mode.
- **Travel-time calculation:** `MogaEngine` estimates distances using geographic coordinates (Haversine with an adjustment factor) and calculates time from configured/default average speed (commonly 30 km/h). It has no road-routing provider, mode-specific route duration, schedule, fare, service-availability or provenance input. Results must not be described as verified travel times.
- **Commitment invariants:** destination ordering is optimized; no fixed/pre-booked segment is passed to the engine. Existing transfer metadata can persist in drafts but does not constrain optimization.

## 4. Circuit-Based Planning audit

### 4.1 What exists

- `PlanningMethod.circuitBased` is an enum member in `lib/models/itinerary_draft.dart`.
- `CircuitReference` has only `id`, `name`, and optional `officialSource`.
- `StopProvenanceKind.circuit` can identify circuit provenance.
- `ItineraryDraft` carries `selectedCircuits`, and `LocalItineraryDraftStore` has serialization code for circuit references.
- Tests prove construction of circuit references and provenance values; these do not demonstrate a workflow.

### 4.2 What is missing or incompatible

- No circuit domain model beyond the small reference, Tourism Office circuit repository/service, circuit data fetcher, directory screen, or circuit administration flow was found by source search.
- No UI creates a circuit-based draft, loads a circuit, presents its geographically grouped destinations, or lets the tourist add/remove destinations.
- No circuit draft builder converts a selected circuit plus tourist edits to the same destination snapshot list used by MO-GA.
- `ItineraryDraft.transitionTo` throws `UnsupportedError` for `circuitBased`.
- `ManualSelectionMogaAdapter._validate` returns an explicit “Circuit-based drafts are not supported by this adapter” validation error.
- `LocalItineraryDraftStore.saveDraft` currently restricts stored drafts to `PlanningMethod.manualSelection`; its circuit serialization fields are not evidence that circuit drafts can be saved.
- The transport catalog currently sets `circuitPlanning` capability false for every entry. This is a transport capability flag; it does not disable geographic circuit grouping, but it also does not provide transport evaluation.

### 4.3 Required circuit architecture

Add a circuit data source/repository and browse/review UI; represent a circuit as an unordered geographic grouping with provenance/source metadata; convert its selected destination set to the shared MO-GA candidate representation. Tourists must be able to add/remove destinations before optimization. The conversion must not impose the source circuit's listed order as a fixed route sequence. One-day and multi-day assignments must use the same validated draft model as manual planning. Circuit planning must not invoke CARS. The adapter/store restrictions and lifecycle transition rejection must be deliberately removed or replaced only under a future authorized task.

## 5. System-Generated Planning and CARS

### 5.1 Existing path

The system-generated screen calls a `CarsRecommendationProvider`, sends its package to a recommendation review interface, lets tourists select ranked destinations and assign days, builds a `PlanningMethod.systemGenerated` draft, and opens a system draft review page. That page explicitly invokes MO-GA through `ManualSelectionMogaAdapter` when the tourist requests optimization. It therefore reuses the same destination-level route optimizer after CARS has made a candidate package.

The default provider in `lib/services/cars_recommendation_provider.dart` throws `CarsRecommendationUnavailableException` with a message that no verified provider for all six criteria and approved scoring/weight configuration is connected. The `PreparedCarsRecommendationProvider` is injectable and composes source records, input preparation, optional scoring policy, eligibility and the ranker. Without a scoring policy, criterion scores remain null and eligible candidates are returned as `insufficientData`; they do not rank.

### 5.2 Six criteria and formula boundary

`CarsCriterion` defines:

1. Interest/activity match
2. Public destination rating
3. Weather suitability
4. Budget compatibility
5. Travel distance suitability
6. Available travel-time compatibility

The ranker accepts caller-provided normalized criterion scores and weights; it validates that all six weights are finite/nonnegative and sum to 1 and that scores fit the runtime 0–100 scale. It calculates a weighted sum and deterministic tie-break. It does **not** calculate the six raw criterion functions or normalize raw evidence. Preparers/matchers provide typed evidence/eligibility for some domains, not a complete production scoring policy.

Task 38B gap analysis reports the manuscript does not specify five criterion formulas completely, and its example score scale (0–1) conflicts with current runtime contract (0–100). The manuscript presents survey weights, while the engine accepts configurable weights. The governing formula, scale, weight vector/version, rounding, missing-evidence rules and eligibility policy remain unresolved. Do not invent them.

### 5.3 Missing production inputs/evidence

- A production `CarsRecommendationAssessmentSource` that supplies real destination records and complete six-criterion evidence with source/status/freshness.
- Approved criterion-specific raw formulas and normalization, including missing/invalid/unverified handling.
- Approved score scale and conversion decision (manuscript 0–1 example vs runtime 0–100).
- Approved weights and versioning (manuscript survey vector vs configurable runtime policy).
- Verified destination ratings and freshness; approved weather input/criterion mapping; budget-price and group-cost semantics; travel distance/time evidence with route source and mode support.
- CARS eligibility/approval/accreditation source rules and destination/activity relationship freshness.
- A production provider registration/injection point that does not use fallbacks or fabricate values.

No scoring weights or formula are proposed by this audit.

## 6. Common MO-GA integration contract proposal

The proposed convergence is a **shared candidate input**, not a shared planning-method policy:

```text
PlanningInput {
  method: manualSelection | circuitBased | systemGenerated
  trip: date range, one/multi-day schedule limits, group, origin
  candidates: ordered destination snapshots with stable IDs, source/provenance,
              selected activities (if supported), assigned day (optional)
  selection policy: all tourist-selected | circuit set after edits | CARS-approved set
  commitments: fixed local reservations/transfers and protected boundaries
  travel evidence: per-leg mode, duration, source, verification/freshness state
}
```

The adapter should validate and convert each method's selected destination set to one engine representation: stable destination ID, verified source record, coordinates, visit duration and applicable activity metadata. Method remains provenance/context. Manual and circuit paths do not require CARS; system-generated candidates must reference a CARS run and reviewed candidate set. Circuit membership supplies a candidate grouping only, not a route order. Fixed commitments and unknown evidence must be explicit optimizer inputs; they cannot be omitted while claiming constraints were honored.

Current compatibility:

| Conversion | Current outcome |
|---|---|
| Manual `DraftStop` set → adapter → `MogaEngine` | Supported for included, valid database destinations with usable coordinates/durations and manual provenance. |
| System-generated `DraftStop` set → same adapter → `MogaEngine` | Supported only when CARS run reference/provenance are present and draft passes validation. The review page invokes this adapter. |
| Circuit draft → same adapter | Rejected explicitly. |
| Trip/leg modes, fixed reservation, transfer schedule → engine | Not converted; engine has no corresponding inputs. |
| CARS candidate pool → MO-GA optional selection | Not implemented: tourist selects from ranked results before building draft; MO-GA optimizes selected stops and does not choose from the broader pool. |

Potentially incompatible conversion details include fallback/non-database destinations rejected by the adapter; unknown/unverified coordinate or visit-duration data; system-generated draft without a run reference; circuit method rejection; and mode/commitment metadata silently absent from engine inputs.

## 7. Cross-method support matrix

Statuses: **IMPLEMENTED** = direct source path verified for the specific capability; **PARTIAL** = some supporting UI/data exists but requirement is incomplete; **MISSING** = no implementation path found or explicit rejection; **UNVERIFIED** = cannot establish from repository source.

| Requirement | Manual | Circuit-based | System-generated | Evidence / interpretation |
|---|---|---|---|---|
| Method selection and entry | IMPLEMENTED | MISSING | IMPLEMENTED | Plan page manual workflow and CARS action; no circuit entry point. |
| Destination directory browsing | IMPLEMENTED | MISSING | PARTIAL | Manual planner browses directory. CARS provider must supply directory records; UI reviews provider results, not circuit directory. |
| Add/remove destinations before optimization | IMPLEMENTED | MISSING | IMPLEMENTED | Manual selection toggles; CARS review selects/deselects ranked candidates. Circuit editing UI absent. |
| Activity selection | MISSING | MISSING | MISSING | `selectedActivityIds` is model/persistence data, not evidence of picker flow in these planning screens. |
| Travel requirement configuration | PARTIAL | MISSING | PARTIAL | Trip-wide legacy mode and transfer metadata only; no per-leg catalog mode. |
| Draft review/reordering | IMPLEMENTED | MISSING | PARTIAL | Manual review/reordering exists; CARS review assigns/selects and system draft review exists, but circuit flow absent. |
| MO-GA submission | IMPLEMENTED | MISSING | PARTIAL | Manual direct call; system draft review calls same adapter once draft exists; provider default blocks reaching it. Circuit explicitly rejected. |
| CARS required | No (aligned) | No (aligned) | PARTIAL | System-generated method routes through CARS, but default provider unavailable. |
| One-day planning | IMPLEMENTED | MISSING | PARTIAL | Manual one-day path and shared adapter; system builder supports one day but blocked by provider default; circuit no path. |
| Multi-day planning | IMPLEMENTED | MISSING | PARTIAL | Manual day buckets and adapter; system review requires assigned day for multi-day selections; circuit no path. |
| Pre-booked reservation capture | MISSING | MISSING | MISSING | No itinerary reservation capture in any method. `ReservationRecord`/`BookingRecord` are establishment bookings, not itinerary commitments. |
| Fixed commitment preservation through optimizer | MISSING | MISSING | MISSING | RequiredTransfer metadata exists but adapter/engine do not consume it. |
| Reservation timing/schedule feasibility | MISSING | MISSING | MISSING | No itinerary reservation schedule model or optimizer constraints. |
| Same validated destination candidate representation | PARTIAL | MISSING | PARTIAL | Shared `DraftStop`/adapter can handle manual/system; circuit blocked and one-day/multi-day origins/schedules remain method-flow differences. |
| Route time is verified/mode-specific | MISSING | MISSING | MISSING | MO-GA computes geometric distance and average-speed time; no production route provider feeds it. |

“MISSING” for reservations is limited to **pre-booked itinerary commitments**. Establishment reservations/bookings exist elsewhere in the app, but are separate operational records and do not satisfy the planning-method requirement.

## 8. Reservation and duration support matrix

| Capability | Source representation | Manual | Circuit | System-generated |
|---|---|---:|---:|---:|
| Tourist-entered pre-booked reservation/commitment | No commitment entity attached to a draft. `RequiredTransfer` only has water-transfer kind/from/to IDs. | Missing | Missing | Missing |
| Existing establishment reservation/booking records | `ReservationRecord` and `BookingRecord` contain establishment/tourist/service, pax/guest counts, status and ETA/scheduled date. | Not connected to planner | Not connected | Not connected |
| Fixed reservation start/end/timezone/duration | Not present in draft commitment model | Missing | Missing | Missing |
| Preserve exact commitment during optimization | No adapter/engine input or invariant | Missing | Missing | Missing |
| One day duration | `durationDays == 1`, one day bucket | Implemented | Missing | Partial (builder/review only if CARS package supplied) |
| Multiple days | `durationDays`, `availableHoursPerDay`, assigned day | Implemented | Missing | Partial (selection requires day assignment) |
| Visit duration | `DestinationDisplaySnapshot.visitDurationMinutes` and adapter input | Partial | Missing | Partial |
| Travel duration | geometric distance and average speed | Estimate only | Missing | Estimate only if system draft passes adapter |
| Reservation/transfer time feasibility | No scheduling input | Missing | Missing | Missing |

## 9. Exact missing components and dependencies

### Shared planner/domain layer

- Add a common input contract and method-specific builder/adapter for manual, circuit and CARS-selected candidate sources.
- Introduce activity selection with explicit activity duration/selection semantics if required by the authoritative method specification.
- Introduce itinerary-level pre-booked commitment records distinct from establishment reservations, including exact schedule/timezone, endpoints, mode, tourist-entered/unverified source, and protected edit semantics.
- Integrate per-leg transportation and provenance-aware travel-time evidence; catalog mode alone cannot support duration feasibility.
- Ensure one-day and multi-day limits are applied consistently for all methods.

### Circuit-specific

- Tourism Office circuit model/data source/repository/service and access/approval rules.
- Tourist circuit browser/selection/review UI.
- Editable destination grouping where adding/removing entries does not turn grouping into a fixed order.
- Circuit-to-shared-candidate builder with provenance.
- Circuit-safe draft lifecycle, local storage policy, and MO-GA adapter path; remove explicit rejection only after invariants are implemented.

### CARS-specific

- Six approved criterion functions and normalization policy; approved weights/scale and eligibility rules.
- Evidence source adapters with provenance, freshness and missingness.
- Production provider composition/registration.
- Acceptance fixtures reproducing approved methodology examples without invented scores.

### MO-GA / persistence

- Update adapter to accept shared candidate input independent of planning method while validating method-specific provenance.
- Add fixed/planned/optional and protected-segment semantics, reservation conflict/infeasibility reporting, and unknown travel-time classification before claiming commitment-aware optimization.
- Define local storage for generated and circuit drafts. Current Hive draft store is manual-only; future conversion requires authorized versioned recoverable migration.
- Preserve current manual path and CARS review behavior while adding circuit path.

## 10. Recommended implementation sequence

1. **Freeze cross-method domain contract:** candidate IDs/snapshots, activity representation, circuit grouping semantics, reservation commitment fields, one/multi-day scheduling, and provenance.
2. **Define evidence and feasibility semantics:** route/time provider, supported modes, unknown/unverified states, reservation conflict rules; no invented numeric time.
3. **Close CARS methodology:** all six formulas, score scale, normalization, weights/version, eligibility and missing-data behavior against manuscript examples.
4. **Build shared pure candidate adapters/tests:** retain manual and system-generated parity; add a circuit builder that treats circuits as unordered geographic groupings and permits tourist edits.
5. **Extend MO-GA with constraint-aware representation:** protected blocks, planned entries, optional policy, duration evidence and infeasibility; keep current optimizer results labeled estimates until evidence policy is complete.
6. **Add circuit source and UI:** Tourism Office governance/security and authorized data source first; then browse/edit/submit without CARS.
7. **Add commitment capture/edit flows and storage:** local-only status unless separate scope authorizes server booking; preserve schedule and prevent optimizer mutation.
8. **Integrate all methods and regressions:** same destination representation, distinct provenance, one/multi-day, CARS only for system-generated, no silent commitment relaxation.

This is planning only. Every implementation batch requires its own authorization and prerequisite security/schema approvals.

## 11. Acceptance tests for future authorized implementation

### Manual

- Browse verified directory; select/deselect stops and supported activities; preserve IDs, day assignments and provenance on draft edit/reopen.
- One-day and N-day drafts have correct day assignment and schedule-limit validation.
- MO-GA receives the approved shared destination shape without requiring CARS.
- Fixed reservation and transfer boundaries remain unchanged; infeasible schedule is surfaced, not relaxed.
- Unsupported/fallback destination records do not enter verified optimization silently; travel-time estimate is not labeled verified.

### Circuit

- Circuit source returns approved active geographic group; circuit order is not treated as route sequence or adjacency.
- Tourist adds/removes destinations; builder retains circuit provenance and submits the edited set to shared adapter without CARS.
- One-day and multi-day assignment and save/load work.
- Circuit drafts pass lifecycle transitions and MO-GA validation; no circuit-specific rejection.
- Fixed commitments remain protected and route feasibility unknown remains distinct from infeasible.

### System-generated / CARS

- Default provider reports unavailable with no score fabrication.
- Approved provider computes all six criteria at approved scale/weights and reproduces owner-approved reference examples.
- Missing, stale, unconfirmed or unsupported evidence excludes/marks insufficient rather than scoring zero/favorable.
- Tourist review selects ranked eligible destinations and day assignment; builder preserves CARS run/provenance.
- Submitted selected candidates use same MO-GA destination contract as manual/circuit; CARS remains required only for this method.

### Cross-method

- The three builders yield the same stable candidate DTO with method provenance differences only.
- Method-specific invalid data produces explicit validation errors; no conversion to another method or silent fallback.
- One-day and multi-day plan time limits and destination visit durations are consistent.
- Tourist-entered reservations remain local and are not sent to booking/payment APIs; optimizer cannot alter them.
- Reordering/editing/serialization preserve fixed reservation endpoints/times and commitments.
- Unknown route duration yields unknown/indeterminate feasibility, not zero or average-speed confirmation.

No tests were run for this audit.

## 12. Authorization boundaries

- This reconciliation does not authorize code, test, dependency, Hive, database, SQL, Supabase, manuscript, deployment or booking changes.
- No remote schema/provider was accessed; all availability and source claims are limited to local repository evidence.
- Existing establishment reservation/booking capabilities are not an authorization to bind those records to itineraries or create tourist bookings.
- Preserve current manual selection and system-generated review paths while developing any later circuit or shared optimizer work.
- No scoring formulas, weights, route durations, catalog-to-service support, or reservation confirmation were inferred.

## 13. Validation and closeout

- Reviewed the latest Task 38B roadmap, manuscript-to-application gap analysis and manuscript feature analysis against the current planner, draft model, builders, adapters, MOGA engine, CARS provider/review flow, circuit references, reservation records and related tests (source inspection only).
- Tests and builds: **not run**, as required.
- Database, SQL, Hive data, Supabase and network: **not accessed**.
- Application/test/manuscript files: **not modified**.
- `git diff --check`: **pending final validation result**.
- **Created:** `docs/TASK_38B_REV2_THREE_PLANNING_METHODS_IMPLEMENTATION_RECONCILIATION.md`.

**Conclusion:** The requested three-method architecture is not yet implemented end to end. Manual planning is the most complete; system-generated planning is conditionally wired but its production CARS provider is unavailable; circuit-based planning is currently a model placeholder with explicit lifecycle/optimizer rejection. No coding authorization is granted.
