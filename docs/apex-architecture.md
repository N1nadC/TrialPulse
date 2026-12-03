# TrialPulse Apex architecture

Phase 8 implements 15 core classes, four transport DTOs and one trigger at API 67.0. The source is under `force-app/main/default`. The [blueprint](project-blueprint.pdf) defines the class map and algorithms on pages 27–34. The [Phase 9 handover](phase-9-handover.md) describes planned clients.

## Production interfaces

Signatures below are public. Static methods are identified explicitly.

| Class and sharing                         | Public methods                                                                                                                                                                                                                                                                                                                                                    | Responsibility and access                                                                                                                                                                                                             |
| ----------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `ParticipantTriggerHandler`, with sharing | `static void run(System.TriggerOperation operationType, List<Participant__c> newRecords, Map<Id, Participant__c> oldMap)`                                                                                                                                                                                                                                         | Dispatches to status and cap services. No direct SOQL or DML.                                                                                                                                                                         |
| `ParticipantStatusService`, with sharing  | `static void deriveEnrollmentFields(List<Participant__c> participants)`, `static void validateTransitions(List<Participant__c> participants, Map<Id, Participant__c> oldMap)`                                                                                                                                                                                     | Mutates before-save fields and attaches field errors for disallowed changes. Caches `Status_Transition__mdt.getAll()` per transaction. No SOQL or DML.                                                                                |
| `EnrollmentCapService`, with sharing      | `static void enforceCap(System.TriggerOperation operationType, List<Participant__c> newRecords, Map<Id, Participant__c> oldMap)`                                                                                                                                                                                                                                  | Resolves candidates, calls the guard, allocates slots in input order and applies row errors. No direct SOQL or DML.                                                                                                                   |
| `EnrollmentCapGuard`, without sharing     | `static Map<Id, Id> mapSitesToTrials(Set<Id> siteIds)`, `static Map<Id, Trial__c> lockTrials(Set<Id> trialIds)`, `static Map<Id, Integer> countConsumedSlots(Set<Id> trialIds, Set<Id> excludedParticipantIds)`                                                                                                                                                   | System-mode SOQL for Site mapping, Trial row locks and grouped Participant counts. No DML.                                                                                                                                            |
| `TrialSelector`, with sharing             | `static List<Trial__c> selectOptions()`                                                                                                                                                                                                                                                                                                                           | Visible Trial labels and IDs sorted by Name then Id. `WITH USER_MODE`.                                                                                                                                                                |
| `SiteSelector`, with sharing              | `static List<Site__c> selectPage(Id trialId, String riskStatus, String searchTerm, Integer pageSize, Integer pageNumber)`, `static Integer countMatching(Id trialId, String riskStatus, String searchTerm)`                                                                                                                                                       | Shared Activated Site filters. Dynamic queries use bind maps and `AccessLevel.USER_MODE`.                                                                                                                                             |
| `ParticipantSelector`, with sharing       | `static List<Participant__c> selectByIds(Set<Id> participantIds)`, `static List<Participant__c> selectBySiteIds(Set<Id> siteIds)`                                                                                                                                                                                                                                 | Visible Participant records by ID or Site. `WITH USER_MODE`.                                                                                                                                                                          |
| `DeviationSelector`, with sharing         | `static Map<Id, Integer> countOpenBySiteIds(Set<Id> siteIds)`                                                                                                                                                                                                                                                                                                     | Aggregates visible non-Closed deviations and initializes zero counts. `WITH USER_MODE`.                                                                                                                                               |
| `RiskEvaluator`, with sharing             | `static Result evaluate(Date activationDate, Date enrollmentEndDate, Decimal target, Decimal enrolled, Date asOfDate, Decimal thresholdPercent, Integer minimumDaysActive)`                                                                                                                                                                                       | Pure calculation. Nested `Result` exposes `status` and `expectedEnrolled`.                                                                                                                                                            |
| `SiteRiskService`, with sharing           | `static List<PreparedUpdate> prepareUpdates(List<Site__c> sites, Decimal thresholdPercent, Integer minimumDaysActive, Date asOfDate, Datetime evaluatedOn)`                                                                                                                                                                                                       | Calls evaluator and prepares field-limited updates and eligible alerts in input order. Nested `PreparedUpdate` exposes `siteUpdate`, `previousStatus`, `alert`. No SOQL or DML.                                                       |
| `EnrollmentRiskBatch`, without sharing    | Constructors `EnrollmentRiskBatch()`, `EnrollmentRiskBatch(Date asOfDate)`, `EnrollmentRiskBatch(Date asOfDate, Decimal thresholdPercent, Integer minimumDaysActive)`. `Database.QueryLocator start(Database.BatchableContext context)`, `void execute(Database.BatchableContext context, List<Site__c> scope)`, `void finish(Database.BatchableContext context)` | `Database.Stateful`. System-mode locator and partial-success Site update. Calls `SiteRiskService`, publishes events through `EventBus` and uses `ErrorLogger`. Reads configuration through `Risk_Config__mdt.getInstance('Default')`. |
| `EnrollmentRiskScheduler`, with sharing   | `void execute(SchedulableContext context)`, `static Id scheduleDaily()`                                                                                                                                                                                                                                                                                           | Starts the batch at scope 200 and registers the daily cron through `System.schedule`. No direct SOQL or DML.                                                                                                                          |
| `ErrorLogger`, without sharing            | `void add(String source, String level, String message, Id recordId, Id jobId)`, `List<InsertOutcome> flush()`                                                                                                                                                                                                                                                     | Instance buffer, partial system-mode insert of `Error_Log__c` only. Nested outcome exposes `entryIndex`, `success`, `logId`, `errorCodes`. No SOQL.                                                                                   |
| `SiteDashboardController`, with sharing   | `static SiteDashboardPage getSiteMetrics(Id trialId, String riskStatus, String searchTerm, Integer pageSize, Integer pageNumber)`, `static List<Map<String, String>> getTrialOptions()`                                                                                                                                                                           | Cacheable. Uses Site, Deviation and Trial selectors. No DML.                                                                                                                                                                          |
| `ParticipantFormController`, with sharing | `static ParticipantCreationOutcome createParticipant(ParticipantCreationRequest request)`                                                                                                                                                                                                                                                                         | Validates request, inserts with `AccessLevel.USER_MODE`, maps safe errors. User-mode Site/Trial query confirms cap details before disclosure.                                                                                         |

| Top-level DTO                | Constructor and role                                                                                                                        |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| `SiteDashboardPage`          | `SiteDashboardPage(List<SiteDashboardRow> items, Integer total, Integer pageNumber, Integer pageSize, Datetime serverTime)`. Page envelope. |
| `SiteDashboardRow`           | `SiteDashboardRow(Site__c site, Integer openDeviationCount)`. Maps Site fields and the open deviation count.                                |
| `ParticipantCreationRequest` | Implicit no-argument constructor. Form inputs.                                                                                              |
| `ParticipantCreationOutcome` | `ParticipantCreationOutcome()`. Initializes failure with empty message collections.                                                         |

DTOs have no explicit sharing declaration and perform no data access. Their transport properties are `@AuraEnabled` and enumerated in the handover. `ParticipantTrigger` has no sharing declaration and delegates `before insert`, `before update` and `after undelete` to the handler through `Trigger.operationType`, `Trigger.new` and `Trigger.oldMap`.

## Participant creation and validation

```mermaid
flowchart TD
  A[ParticipantFormController] --> B[User-mode Participant insert]
  B --> C[ParticipantTrigger before insert]
  U[Participant update] --> D[ParticipantTrigger before update]
  C --> H[Handler derives flag and enrollment date]
  D --> H
  H --> E{Update?}
  E -->|Yes| F[Validate status transition against custom metadata]
  E -->|No| G[Check candidate capacity]
  F --> G
  G --> I[Validation rules and save results]
  I --> J[Controller maps safe form errors or returns ID]
```

Enrolled, Withdrawn and Completed consume slots. A blank enrollment date defaults to today only for Enrolled records in the before-save path. A transition error attaches to `Status__c` and removes the row from cap allocation. The trigger performs no Participant DML of its own.

## Cap allocation and locking

```mermaid
flowchart TD
  A[Before save or after undelete] --> B{Potential slot consumers?}
  B -->|No| X[Return]
  B -->|Yes| C[Resolve Site to Trial in system mode]
  C --> D{New slot in destination Trial?}
  D -->|No| X
  D -->|Yes| E[Lock destination Trial rows FOR UPDATE]
  E --> F[Aggregate current slots excluding restored candidate IDs]
  F --> H[Allocate per enforced Trial in input order]
  H --> I[Attach row errors on overflow]
```

Same-Trial site changes can use the mapping query and then exit before locking. The guard acquires destination Trial locks before counting, without `ORDER BY`. Candidate allocation sees committed state and writes from earlier chunks in the transaction. Capacity is conservative within a chunk because pending outbound transfers and removals do not release capacity before they save. Restores already contribute to the query view, so candidate IDs are excluded before reallocation. A lock error can surface to the caller. Live contention is deferred.

## Scheduled risk processing

```mermaid
flowchart LR
  A[02:00 in scheduling user time zone] --> B[EnrollmentRiskScheduler]
  B --> C[EnrollmentRiskBatch scope 200]
  C --> D[System-mode Activated Site locator]
  D --> E[Read Default risk metadata per scope]
  E --> F[SiteRiskService and RiskEvaluator]
  F --> G[Execute scope and accumulate counters]
  G --> H[Finish writes one Info log]
```

The evaluator compares the Decimal values by cross-multiplication. Equality is On Track. It rounds only the stored expected enrollment to two decimals, half up.

## Partial success and logging

```mermaid
flowchart TD
  A[Prepared Site updates] --> B[System-mode update with allOrNone=false]
  B --> C{Per-row SaveResult}
  C -->|Succeeded| D[Increment updated and consider alert]
  C -->|Failed| E[Buffer Error or lock Warning]
  D --> F[Check event enqueue results]
  F --> E
  E --> G[Flush ErrorLogger once for the scope]
  G --> H[Indexed log insert results]
```

## Platform Event publication

```mermaid
flowchart LR
  A[Transition from On Track or Not Evaluated to At Risk] --> B{Site update succeeded?}
  B -->|Yes| C[EventBus.publish eligible rows]
  C --> D[Record enqueue results]
  D --> E[Publish After Commit]
  E -.-> F[Planned Phase 9 subscriber]
```

A same-day rerun with unchanged inputs keeps the stored risk status and enqueues no duplicate transition alert. The evaluation timestamp can still change. Enqueue acceptance and subscriber delivery are separate observations.

## LWC communication

```mermaid
flowchart LR
  A[Planned tpSiteDashboard] -. Cacheable wire .-> B[Implemented SiteDashboardController]
  C[Planned tpParticipantForm] -. Imperative Apex .-> D[Implemented ParticipantFormController]
  A -.-> E[Planned tpSiteRow]
  A -. siteSelected .-> F[Planned TrialPulse_Events__c]
  F -.-> C
  C -. refresh .-> F
  G[Planned tpRiskAlertListener] -. refresh .-> F
  F -. refresh .-> A
```
