# Task 103 — Dynamic Self-Healing Approved Mathematical and Technical Decisions

**Project:** SAMAL NAV
**Recorded:** 12 December 2026
**Decision authority:** Project-owner approval was explicitly supplied in Task 103B. No adviser/researcher approval is represented here.
**Academic status:** Pending adviser/researcher review.
**Scope:** The decisions authorize pure mathematical assessment components. They do not authorize a complete Dynamic Self-Healing runtime, automatic recovery, or production deployment.

Task 103B explicitly approves all thirteen DSH-01–DSH-13 project decisions proposed in Task 103A, without exceptions or additional requirements. The entries below record that owner authorization. Historical manuscript equations and contradictions remain preserved; this record does not revise the manuscript or claim academic validation.

## Approved project decisions

| ID | Project-owner-approved decision | Academic approval |
|---|---|---|
| DSH-01 — Delay timing and provenance | Use actual and planned elapsed travel times measured from the same accepted-itinerary reference point. Remaining planned travel time excludes activity stays and unrelated waiting. Preserve tourist-reported provenance. Do not infer actual travel time from GPS proximity. | Pending |
| DSH-02 — Delay score and exceptional inputs | Calculate `DS = (T_actual − T_planned) / T_remaining` for valid nonnegative delay and positive remaining travel time. No delay yields zero. Early arrival is separate and requires no delay-related recovery. Zero remaining travel time makes DS unavailable; schedule impact is assessed separately. Negative time inputs are invalid. Missing inputs are insufficient evidence. Do not cap DS at one. | Pending |
| DSH-03 — Weather Risk Score | Adopt `WRS = sum(W_i × R_i) / n` over an explicitly defined scope of remaining uncompleted destination occurrences. Missing required evidence must not reduce the denominator. | Pending |
| DSH-04 — Weather-risk bands and action | Low: `0 ≤ WRS < 0.50`. Moderate: `0.50 ≤ WRS < 0.75`. High: `0.75 ≤ WRS ≤ 1`. High risk initiates recovery assessment, not automatic itinerary replacement. The action classification is exclusive at `0.75`. | Pending |
| DSH-05 — Weather qualification boundary | Reuse existing weather-provider provenance through a separate DSH qualification policy. Require matching destination, scheduled visit interval, forecast coverage and authoritative exposure. No invented hourly forecasts, exposure assumptions or arbitrary freshness limits. | Pending |
| DSH-06 — Activity sensitivity and threshold | Preserve manuscript activity sensitivity values. Require authoritative activity classification and an explicitly configured threshold. The manuscript's `0.50` threshold is permitted in synthetic tests but is not a universal production default. | Pending |
| DSH-07 — Alternative ranking | Preserve the documented alternative-score structure but defer automatic weighted ranking until component functions and weights are approved. Qualified eligible alternatives may be presented for tourist selection in a later task. | Pending |
| DSH-08 — Restoration gate | Preserve weather duration and severity-change formulas. Restoration requires qualified suitable weather, individual activity suitability, sufficient schedule capacity and explicit tourist approval. Improvement alone is insufficient. | Pending |
| DSH-09 — Trigger scope | Include tourist-reported delay, qualified weather changes and existing Pre-Booked extension reassessment. Availability and authorized event changes require authoritative services. Defer live incident feeds. | Pending |
| DSH-10 — Versioning and duplicate protection | Use versioned disruption records, revision-bound proposals, duplicate protection and superseded-proposal rejection. Do not invent a combined disruption score. | Pending |
| DSH-11 — Algorithmic feasibility vocabulary | Formally supersede AP-25's algorithmic feasibility classification with `Feasible`, `Infeasible` and `Indeterminate`. Preserve separate disruption severity, proposal status and feasibility concepts. Partial recovery options are not confirmed feasible itineraries. This supersession applies to algorithmic classification; it does not remove AP-25's commitment-protection and conflict-explanation requirements. | Pending |
| DSH-12 — Protected schedule changes | Protect completed stops, actual history, external arrangements and accommodation. Future flexible order and duration may be proposed for adjustment. Alternative selection and removal require explicit approval. Day reassignment requires explicit authorization. Missed external commitments remain conflicts, not automatic cancellations. | Pending |
| DSH-13 — Monitoring and delivery scope | Begin with tourist-initiated reassessment and supported active-app refresh. Stage notification center, authorized event updates and optional PWA push separately. Do not claim background monitoring, automatic synchronization or delivery without actual services. | Pending |

The project decision status for DSH-01–DSH-13 is **Approved by project owner**. Academic status remains **Pending** for every item. No adviser name, academic approval date, or academic rationale was supplied.

## Implementation boundary recorded by Task 103B

The pure math implementation is limited to delay score/band/action assessment, complete-scope WRS and band/action assessment, activity impact plus optional explicit-threshold evaluation, weather-interval duration classification, and normalized severity change. Results preserve provenance and distinguish genuine numeric zero from missing/invalid evidence. These are mathematical assessments, not itinerary feasibility or recovery actions.

No automatic alternative ranking is configured. Alternative component functions and weights remain unresolved. No trigger ingestion, live weather/routing request, availability service, itinerary mutation, proposal persistence, monitoring, notification, background execution, or synchronization is authorized by this record.

## Traceability

- Task 103A: historical manuscript/source assessment and proposed DSH-01–DSH-13.
- Task 103B: explicit project-owner approval and pure mathematical implementation authorization.
- Task 102 approved MO-GA decisions: unchanged MO-GA objectives and tri-state algorithmic feasibility.
- Task 09B-D: continuing external-arrangement protection and tourist approval rules, except that its four feasibility labels are superseded for algorithmic classification as stated in DSH-11.

