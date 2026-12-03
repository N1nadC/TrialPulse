# TrialPulse verification summary

Phase 8 combines retained isolated scratch-org results, local replay procedures and source inspection. Persistent class-by-class counts, coverage, TC-01–TC-51 and LWC Jest results belong to Phase 10. See [measured limits](limits.md).

## Business rules

| Rule                                                    | Enforcement                                                                    | Available evidence                                                                                                                                                                                                                          |
| ------------------------------------------------------- | ------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| BR-01 — Activated Site for Participant creation or move | `Participant_Requires_Activated_Site`                                          | Topic 8.11 controller test rejected a Selected Site and accepted an Activated Site. The separate transfer scenario is pending.                                                                                                              |
| BR-02 — Enrolled, Withdrawn and Completed consume slots | `ParticipantStatusService` and trigger                                         | Topic 8.12 checked slot derivation for Enrolled and retained flags for Withdrawn and Completed, plus false for Screen Failed. The separate status integration procedure checks dates and roll-ups.                                          |
| BR-03 — Enforced Trial cap                              | Cap service and guard                                                          | Topics 8.11 and 8.12 checked exact overflow text. Topic 8.12 accepted the first 250 of 401 and rejected the remaining 151 across trigger chunks. Restore succeeded with available capacity and failed at the cap.                           |
| BR-04 — Consent and date ordering                       | `Enrollment_Requires_Valid_Consent` and `Enrollment_Date_After_Screening_Date` | Topic 8.11 rejected missing Enrolled consent and mapped it to `Consent_Date__c`. Topic 8.12 rejected a date before screening, rejected missing consent and saved the corrected row.                                                         |
| BR-05 — Screen Failed reason                            | `Require_Screen_Fail_Reason`                                                   | Topic 8.12 rejected missing reason with the exact validation message and then saved a Screen Failed row with a valid reason.                                                                                                                |
| BR-06 — Behind-pace risk                                | `RiskEvaluator`, `SiteRiskService`, batch                                      | Topic 8.12 replay of Topic 8.6 passed all 14 blueprint cases and 15 additional cases, plus 200 prepared updates and ten seed references. Topic 8.8 live jobs and Topic 8.11 isolated results establish persisted risk and enqueue outcomes. |
| BR-07 — Principal required for activation               | `Activated_Site_Requires_Activation_Date` and `PI_Count__c`                    | Topic 8.12 rejected activation without a Principal Investigator and accepted the same activation after adding the Principal link.                                                                                                           |
| BR-08 — Terminal statuses                               | `Status_Transition__mdt` and status service                                    | Topic 8.12 rejected attempts to change Screen Failed, Withdrawn and Completed to Enrolled and asserted exact errors on `Status__c`.                                                                                                         |

## Apex inventory and evidence

| Production scope                                                                        | Retained evidence or procedure                                                                                                                                                                                                                                                                                                      |
| --------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `TrialSelector`, `SiteSelector`, `ParticipantSelector`, `DeviationSelector`             | Topic 8.10 passing seeded metrics and options run. Visible rows, ordering, filters, pagination, non-Closed counts and bound search tested. Standalone selector replay scripts include empty inputs, ID and Site filtering, stable order and no DML.                                                                                 |
| `ParticipantTrigger`, `ParticipantTriggerHandler`, `ParticipantStatusService`           | Topic 8.11 controller saves exercise before insert. Trigger and status scripts cover before update, all four allowed changes, invalid changes, date default and preservation, terminal states and roll-ups. Topic 8.12 passed before insert, before update and after undelete scenarios, including rollback of an overflow restore. |
| `EnrollmentCapService`, `EnrollmentCapGuard`                                            | Last-slot controller check and the 401-row replay verify aggregate counting and partial allocation across chunks. The earlier cap procedure specifies standalone 200-row checks. Transfer cases and live lock contention remain deferred.                                                                                           |
| `RiskEvaluator`, `SiteRiskService`                                                      | Topic 8.6 replay uses the 14 cases below, additional null/invalid/rounding boundaries, 200 prepared updates and synthetic seed reference comparisons, with no evaluator or service SOQL/DML.                                                                                                                                        |
| `ErrorLogger`                                                                           | Topic 8.7 replay validates input, truncation to 120/5,000 characters, empty and independent buffers, 200-row flush, 2-of-3 partial insert with `INVALID_FIELD_FOR_INSERT_UPDATE`, consumed buffer and rollback. Topic 8.11 confirms real scope error and finish log writes.                                                         |
| `EnrollmentRiskBatch`                                                                   | Topic 8.8 first job completed one 10-row scope, 10 updates, one newly At Risk and one enqueue. Same-day rerun completed two five-row scopes, 10 total updates, zero newly At Risk, zero events and no job errors. Topic 8.11 adds an actual 200-Site scope and the stale failure below.                                             |
| `EnrollmentRiskScheduler`                                                               | Topic 8.9 recorded a WAITING schedule with `0 0 2 * * ?`, Asia/Kolkata and next fire at 20:30 UTC on the prior date. The test schedule was then aborted. This verifies registration, time zone and cleanup. Separate batch runs verify processing.                                                                                  |
| `SiteDashboardController`, `SiteDashboardPage`, `SiteDashboardRow`                      | Topic 8.10 proved ten default Sites, two trial options, exact row mappings and stable pages, filters, empty pages and offset clamping. Topic 8.11 proved safe missing-access behavior for a direct Apex call.                                                                                                                       |
| `ParticipantFormController`, `ParticipantCreationRequest`, `ParticipantCreationOutcome` | Topic 8.11 proved Coordinator and Site Manager saves, structured validation and cap errors and denied data access. The deployed top-level DTOs form the Phase 9 contract.                                                                                                                                                           |

### Risk cases

The Topic 8.6 procedure reran successfully in Topic 8.12, asserting status and expected enrollment for every case. Defaults are a 70% threshold, minimum 14 days, target 364 and a 364-day window.

| Scenario                                 | Expected enrollment | Expected status |
| ---------------------------------------- | ------------------: | --------------- |
| 9 active days                            |                   0 | Not Evaluated   |
| 14 days, 9 enrolled                      |                  14 | At Risk         |
| 14 days, 10 enrolled                     |                  14 | On Track        |
| 100 days, 70 enrolled                    |                 100 | On Track        |
| 100 days, 69 enrolled                    |                 100 | At Risk         |
| After window, 254 enrolled               |                 364 | At Risk         |
| After window, 255 enrolled               |                 364 | On Track        |
| Before activation                        |                   0 | Not Evaluated   |
| No activation                            |                   0 | Not Evaluated   |
| Zero-day window, target 100, 69 enrolled |                 100 | At Risk         |
| Zero-day window, target 100, 70 enrolled |                 100 | On Track        |
| 100 days, 500 enrolled                   |                 100 | On Track        |
| Threshold 90%, 100 days, 89 enrolled     |                 100 | At Risk         |
| Minimum zero, zero days, zero enrolled   |                   0 | On Track        |

### Topic 8.11 result history

- Initial suite ran eight methods, six passed and two failed. The rerun passed the isolated Read Only and Coordinator denial method. The original invalid-Site batch fixture still failed and remains in the evidence as a failed attempt.
- The replacement stale-record test passed 1/1. The scope staged three Sites and deleted one before updating the captured scope. Two Sites updated and one returned `ENTITY_IS_DELETED`. The failed Site got one Error Log row with “Site risk update failed: ENTITY_IS_DELETED.” Finish wrote one Info summary. Counters were processed 3, updated 2, failed 1, newly at risk 2, eligible 2, enqueued 2, enqueue failed 0 and skipped scopes 0.
- The actual 200-Site asynchronous scope reported processed 200, updated 200, failed 0, newly at risk 200, eligible 200, enqueued 200, enqueue failed 0 and skipped scopes 0.
- Persona verification used isolated `System.runAs` and deployed permissions evidence. Coordinator and Site Manager created Participants. Read Only write attempts and Coordinator Site creation were denied. Site Manager edits to system-managed risk fields were denied. The no-permission-set dashboard returned a safe error. Live Lightning class authorization remains outstanding.

## Reproduction

The following paths refer to retained local evidence outside the proposed commit. Keep raw CLI and trace outputs private.

- Topic 8.11 harnesses and snapshots are under `logs/topic-8.11`. Use the original batch and persona runner and the replacement runner in `stale-record`. Read `Deploy-Verification.ps1`, `Run-Verification.ps1` and `Cleanup-Verification.ps1` together. They deploy temporary metadata, create traces or remove artifacts, and therefore require separately approved scratch-org use. Verify the expected org ID, use synthetic fixtures, and compare pre/post snapshots. The cap procedure is `scripts/apex/verify-topic-811-cap.apex` and rolls back its fixtures.
- Topic 8.12 retained `node_modules/.trialpulse-topic-812-closure.apex`. It checks the org ID, builds an isolated Trial and Site, checks exact validation and transition messages, submits 401 candidate rows against a 250-slot cap, and checks undelete with and without capacity. It always rolls back and asserts fixture removal. This uses synthetic DML and requires a separately approved target.
- Earlier local procedures include `node_modules/.trialpulse-topic-86.apex` and `node_modules/.trialpulse-topic-87.apex`. Topic 8.8 uses the first and second Apex drivers and retained `.trialpulse-topic-88-live` summaries. Topic 8.9 uses `.trialpulse-topic-89-evidence`. Topic 8.10 uses `.trialpulse-topic-810-seeded.apex` and its retained output.
- The local temporary directory contains `TrialPulse-*-verify.apex` procedures for selector, status and trigger checks and `TrialPulse-StatusIntegration-verify.apex`. These are procedure sources. Where run output is missing, execution is unconfirmed.
- In Phase 10 use persistent tests with isolated synthetic fixtures, exact assertions and measured coverage. Preserve the distinction between actual asynchronous scopes and the stale-record wrapper, which invokes batch methods with an isolated fixture.
