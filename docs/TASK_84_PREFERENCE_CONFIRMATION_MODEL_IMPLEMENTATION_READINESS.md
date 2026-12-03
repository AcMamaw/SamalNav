# Task 84 — Preference Confirmation Model and Persistence Readiness

## Status

The application currently treats all planning preferences as unconfirmed and has no persistent confirmation state or timestamp. User-supplied MAIN-project evidence also found no explicit confirmation field in the inspected profile tables. Task 80 Decision D remains satisfied only as an approved design decision, not as an implemented or verified database contract.

No database owner authorization was obtained. Full implementation is not safe without it because the confirmation fields are absent from the current application contract and the deployed table must be verified before any migration or write is added.

## 1. Authoritative application persistence path

The implementation-ready application path is [`TouristPlanningProfileService`](../lib/services/tourist_planning_profile_service.dart):

- It defines `_table = 'tourist_details'`.
- `fetchCurrent()` calls `public.tourist_details` through Supabase using the authenticated `user_id`.
- `createIfMissing()` inserts only `user_id` into `public.tourist_details`.
- `updateCurrent()` patches `public.tourist_details` using the authenticated `user_id` filter.
- Existing code and tests assert `/rest/v1/tourist_details`.

This makes `tourist_details` the authoritative planning-profile table for the current application, independently of the repository backup and migration alternatives:

- `tourist_profiles` exists in local schema/migration evidence but is not read or written by this service.
- `profiles` is the identity table referenced by profile foreign keys, not the planning-preference record itself.
- Main-project evidence supplied for Task 83 reported `tourist_profiles` has 0 rows and `tourist_details` has 7 rows.

## 2. Existing model and service behavior

[`TouristPlanningProfile`](../lib/models/tourist_planning_profile.dart) stores `preferredCategories` as `List<String>?`, with a nullable array and `travelMode` serialization behavior. It has no confirmation state or timestamp.

The profile JSON parser:

- Parses `preferred_categories` as null or a list of strings.
- Preserves stored values, including unknown values, as text.
- Emits `preferred_categories` during editable-profile serialization.
- Does not distinguish missing, null, empty, selected, or confirmed preference arrays.

[`TouristPlanningProfileSnapshot`](../lib/services/tourist_planning_profile_service.dart) contains a separate `preferencesConfirmed: false` field. The service currently:

- Sets false in `fetchCurrent()`.
- Sets false in `createIfMissing()`.
- Sets false after `updateCurrent()`, regardless of the returned row.
- Never reads or writes confirmation data.

There is therefore no persisted confirmation timestamp and no traceable confirmation version.

## 3. Existing UI and save behavior

[`PlanningPreferencesPage`](../lib/screens/tourist_screens/planning_preferences_page.dart) loads or creates the profile, then opens a review dialog before saving.

Current behavior:

- The destination-interest category selector is disabled.
- Existing category values are preserved unchanged and displayed as unverified.
- The review dialog calls the action `Confirm and save`, but this is currently only a generic save confirmation.
- Saving explicitly says that the profile remains unconfirmed.
- The UI has no selection control for explicit no-preference.
- It has no persisted confirmation indicator beyond a hard-coded false snapshot.

[`TouristPlanningProfileTripAdapter`](../lib/services/tourist_planning_profile_trip_adapter.dart) already gates profile-derived trip defaults on `preferencesConfirmed`. That is reusable behavior, but it cannot be evidence of real confirmation until the snapshot comes from persisted fields.

The system-generated planning screen also consumes the snapshot and may continue to treat category preferences as unconfirmed, without production CARS activation being affected.

## 4. Existing tests

Current tests cover loading, creating, updating, network/storage failures, authentication, null travel mode, and hard-coded unconfirmed snapshots.

Relevant files:

- [`tourist_planning_profile_service_test.dart`](../test/tourist_planning_profile_service_test.dart)
- [`planning_preferences_page_test.dart`](../test/planning_preferences_page_test.dart)
- [`system_generated_planning_page_test.dart`](../test/system_generated_planning_page_test.dart)
- [`cars_assessment_input_preparer_test.dart`](../test/cars_assessment_input_preparer_test.dart)

Existing tests assert that fetched, created, and updated profiles are unconfirmed. They do not cover persisted confirmation or timestamp parsing.

## 5. Missing fields and functionality

The deployed profile contract supplied for Task 83 has no confirmation field. The smallest persistence contract is:

- `preferences_confirmed` — explicit boolean state.
- `preferences_confirmed_at` — nullable timestamp.

Recommended representation:

- `false` / null: unconfirmed.
- `true` / valid timestamp: confirmed.
- `true` with missing or invalid timestamp: deserialize as unconfirmed and do not use for CARS.
- missing database fields: deserialize as unconfirmed.
- null or empty `preferred_categories`: never infer confirmation.

The timestamp should represent the confirmed profile version. Exact server/database timestamp authority must be verified after database-owner authorization; no fixed freshness duration is proposed.

Existing rows should migrate to `preferences_confirmed = false` and `preferences_confirmed_at = NULL`. This is a backward-compatibility assumption for existing rows, not an instruction to treat historical values as explicitly confirmed.

## 6. Proposed minimal implementation

Implementation should remain isolated to the profile model, profile service/UI, and directly related tests unless the deployed column names or migration contract require another necessary dependency change.

### Model

Add the following safe fields or equivalent typed values:

- `bool preferencesConfirmed`
- `DateTime? preferencesConfirmedAt`

Recommended snapshot behavior:

- Keep the existing `TouristPlanningProfileSnapshot.preferencesConfirmed` boolean, but derive it only from a valid persisted pair.
- Add `preferencesConfirmedAt` to the snapshot or profile evidence object so Task 80 Decision F can be retained.

The parser must:

- Treat missing fields as false/null.
- Treat null or malformed confirmation values as unconfirmed.
- Treat an invalid timestamp as unconfirmed.
- Require both `true` and a valid timestamp before the confirmed state is used.
- Preserve null arrays and empty arrays differently only for UI/evidence semantics, never as proof of confirmation.

### Persistence

The service should:

- Include the two columns in `fromJson` parsing.
- Add both fields to the update payload only after deployment supports them.
- On create, rely on database defaults or explicitly insert false/null.
- On ordinary profile edits, set false/null unless the user separately confirms the submitted profile.
- On explicit confirmation, set true and the server-authoritative or validated client timestamp in the same successful update as the preference array.
- Reload and return the persisted row after update rather than hard-coding false.
- Preserve existing storage/network exception handling and the last-saved profile on failure.

A separate confirmation action is safer than conflating any save with confirmation.

### UI

Add two explicit confirmation choices:

1. Confirm selected preferences, with a nonempty, valid preference selection.
2. Confirm no preferences, with an explicit action that sets `preferred_categories` to an empty array and a valid confirmation state/timestamp.

Do not allow the generic save button to establish confirmation.

Editing preference values after confirmation must cause the local and persisted state to become unconfirmed. Recommended behavior:

- Any preference-array edit sets confirmation false and timestamp null in the pending payload.
- Confirmation is restored only after a separate successful confirm-and-save operation.
- Do not preserve a prior timestamp while preference values change.

Until category IDs are verified, category selection may remain disabled, but the no-preference confirmation can be designed independently. Selected-category confirmation must wait for the verified UUID catalog or mapping owner decision.

### Migration requirement

Database-owner authorization is required to verify the deployed `tourist_details` relation and add:

- nullable or missing-state-safe confirmation fields,
- false/null defaults or explicit migration defaults,
- constraints that prevent true from existing without a timestamp if database constraints are approved,
- RLS behavior that still permits an authenticated owner to update the fields.

No migration SQL or deployed database change is proposed here.

## 7. Backward compatibility and failure handling

Backfill behavior must be conservative:

- Existing records remain unconfirmed.
- Missing or null arrays remain unconfirmed.
- Empty arrays remain unconfirmed.
- Existing nonempty arrays remain unconfirmed unless an explicit future confirmation record exists.
- A malformed timestamp or inconsistent true/null pair must be treated as unconfirmed.

Persistence failure behavior:

- A failed confirmation update must not change the UI snapshot to confirmed.
- The last persisted profile remains unchanged.
- Network/storage exceptions should retain the existing retryable error flow.
- A retry must re-send explicit confirmation as one atomic profile update.
- A stale local confirmation must never survive a preference edit or a returned conflicting row.

## 8. Required test cases

Model and service tests should add:

- Missing confirmation fields deserialize as false/null.
- Explicit false deserializes as unconfirmed.
- Null preference array with true/valid timestamp remains insufficient evidence.
- Empty array plus missing or false confirmation remains unconfirmed.
- Empty array plus explicit true and valid timestamp is confirmed no-preference.
- Nonempty array plus explicit true and valid timestamp is confirmed selected preferences.
- Confirmation timestamp serializes and deserializes as UTC ISO-8601.
- Missing timestamp or invalid timestamp downgrades to unconfirmed.
- Editing selected preferences clears confirmation and timestamp.
- Editing to no-preferences requires a separate explicit confirmation action.
- Confirmation update payload includes both fields and preference values.
- Fetch/update reloads the persisted confirmation state, not a hard-coded false.
- Storage failure leaves confirmation false/unconfirmed locally.
- Network failure leaves the last saved profile unchanged and exposes retry behavior.
- Authentication/unauthorized updates do not establish confirmation.

UI/widget tests should add:

- Existing null/empty profiles remain unconfirmed.
- Explicit no-preference action is distinct from an ordinary empty array.
- Confirmed and unconfirmed profile notices are distinguishable.
- Confirmation cannot be inferred from “Confirm and save” for unrelated fields.
- Editing preferences invalidates the prior confirmed state.
- Persistence failure does not display a success or confirmed state.

## 9. Can implementation proceed without database-owner authorization?

Not safely as end-to-end implementation.

The following small, read-only preparation is safe without authorization:

- Type and parser preparation.
- Snapshot-field design.
- Isolated unit-test specifications.
- UI wireframe changes that remain unpersisted.

Actual implementation requires database-owner authorization for:

- verifying that `public.tourist_details` is the deployed authoritative profile table,
- confirming that no confirmation fields already exist under another name,
- adding/authorizing the confirmation columns,
- verifying RLS and update behavior,
- applying an approved migration or deployed contract change.

No application implementation should proceed as a completed profile-confirmation feature until that deployed contract is established.

## Inspected files

- [`tourist_planning_profile.dart`](../lib/models/tourist_planning_profile.dart)
- [`tourist_planning_profile_service.dart`](../lib/services/tourist_planning_profile_service.dart)
- [`planning_preferences_page.dart`](../lib/screens/tourist_screens/planning_preferences_page.dart)
- [`tourist_planning_profile_trip_adapter.dart`](../lib/services/tourist_planning_profile_trip_adapter.dart)
- [`cars_assessment_input_preparer.dart`](../lib/algorithms/cars_assessment_input_preparer.dart)
- [`tourist_planning_profile_service_test.dart`](../test/tourist_planning_profile_service_test.dart)
- [`planning_preferences_page_test.dart`](../test/planning_preferences_page_test.dart)
- [`system_generated_planning_page_test.dart`](../test/system_generated_planning_page_test.dart)
- [`TASK_80_INTEREST_ACTIVITY_OWNER_DECISION_READINESS.md`](./TASK_80_INTEREST_ACTIVITY_OWNER_DECISION_READINESS.md)
- [`TASK_83_INTEREST_ACTIVITY_DEPLOYED_EVIDENCE_VERIFICATION.md`](./TASK_83_INTEREST_ACTIVITY_DEPLOYED_EVIDENCE_VERIFICATION.md)
- Repository backup and migration evidence for `tourist_details` and `tourist_profiles`
