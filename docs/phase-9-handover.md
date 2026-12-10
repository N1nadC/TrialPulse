# Phase 9 Apex handover

The Apex endpoints and event metadata are implemented at API 67.0. Client integration, Lightning endpoint authorization and subscriber delivery remain Phase 9 work. See the [architecture](apex-architecture.md) and [blueprint, pages 34–38](project-blueprint.pdf).

## Dashboard

Both methods are public static and `@AuraEnabled(cacheable=true)`.

- `SiteDashboardPage getSiteMetrics(Id trialId, String riskStatus, String searchTerm, Integer pageSize, Integer pageNumber)`
- `List<Map<String, String>> getTrialOptions()`

Metrics include visible Activated Sites. Trial ID is optional. Nonblank risk status is trimmed and matched by equality. Nonblank search is trimmed and applied to Name or Site Code with a bound contains-style SOQL LIKE pattern. The page and total share the filters. Open deviation counts exclude Closed and default to zero. Ordering is Name then Id. Page size defaults to 25 and clamps to 1–50. Page number defaults to 1 and clamps to 1 through `floor(2000 / pageSize) + 1`. An offset beyond the result set returns empty items with the filtered total. Trial options are user-visible Trials ordered by Name then Id, with string keys `value` (ID) and `label` (Name).

Page DTO types are `List<SiteDashboardRow> items`, `Integer total`, `Integer pageNumber`, `Integer pageSize`, `Datetime serverTime`. Row types are `Id siteId`, `String siteName`, `String siteCode`, `Id trialId`, `Decimal enrollmentTarget`, `Decimal enrolledCount`, `Decimal enrollmentPercentage`, `String riskStatus`, `Decimal expectedEnrollment`, `Datetime riskEvaluatedOn`, `Integer openDeviationCount`. The percentage is the Salesforce percent field value in percentage points, so 53.06 represents 53.06%. Risk evaluation values can be null before evaluation. Query errors return an AuraHandledException with “Unable to load site metrics with your current access.” or “Unable to load trial options with your current access.”

Example argument object and response, using placeholders for synthetic record IDs.

```json
{
  "trialId": null,
  "riskStatus": "Not Evaluated",
  "searchTerm": "DEMO",
  "pageSize": 25,
  "pageNumber": 1
}
```

```json
{
  "items": [
    {
      "siteId": "<siteId>",
      "siteName": "Demo Site",
      "siteCode": "DEMO",
      "trialId": "<trialId>",
      "enrollmentTarget": 49,
      "enrolledCount": 26,
      "enrollmentPercentage": 53.06,
      "riskStatus": "Not Evaluated",
      "expectedEnrollment": null,
      "riskEvaluatedOn": null,
      "openDeviationCount": 0
    }
  ],
  "total": 1,
  "pageNumber": 1,
  "pageSize": 25,
  "serverTime": "2026-12-04T08:30:00.000Z"
}
```

`getTrialOptions()` takes no arguments. Example response is `[{"value":"<trialId>","label":"Demo Trial"}]`.

## Participant form

`@AuraEnabled public static ParticipantCreationOutcome createParticipant(ParticipantCreationRequest request)` is an imperative method. Pass a named `request` object.

| Request property   | Apex type | Contract                                                                   |
| ------------------ | --------- | -------------------------------------------------------------------------- |
| `siteId`           | String    | Required Site record ID. User-mode save and the Activated Site rule apply. |
| `status`           | String    | Required, exactly Screening or Enrolled.                                   |
| `screeningDate`    | Date      | Required, pass an ISO date.                                                |
| `consentDate`      | Date      | Required for Enrolled by validation rule. Optional for Screening.          |
| `ageBand`          | String    | Optional. Use an allowed picklist value when supplied.                     |
| `screenFailReason` | String    | Included in the DTO. Leave blank for both supported starting statuses.     |

The controller generates the opaque Participant key. The trigger derives enrollment fields. Success returns `Boolean success` true and `Id participantId`. Outcome also exposes `List<String> messages` and `Map<String, String> fieldMessages`. Field errors use Salesforce field API names. Record-level errors go in `messages`, including approved validation text and a cap message when its Trial details are readable. Unrecognized DML failures return “Unable to create the participant. Check the form and your access.” A null request returns “Provide the participant form values.” Transport or endpoint errors must also be handled by the client.

```json
{
  "request": {
    "siteId": "<siteId>",
    "status": "Screening",
    "screeningDate": "2026-12-04",
    "consentDate": null,
    "ageBand": null,
    "screenFailReason": null
  }
}
```

```json
{
  "success": true,
  "participantId": "<participantId>",
  "messages": [],
  "fieldMessages": {}
}
```

```json
{
  "success": false,
  "participantId": null,
  "messages": [],
  "fieldMessages": { "Screening_Date__c": "Enter a screening date." }
}
```

## Platform Event

Subscribe to `/event/Site_Risk_Alert__e`. The High Volume event uses Publish After Commit. Its fields are `Site_Id__c`, `Site_Code__c`, `Site_Name__c`, `Previous_Status__c`, `New_Status__c` (text), `Enrolled_Count__c` (Number 6,0), `Expected_Enrolled__c` (Number 8,2) and `Evaluated_On__c` (DateTime). Batch results establish enqueue acceptance. Publication is deferred until commit, and subscriber receipt requires end-to-end verification.

## Pending client work

- `tpSiteDashboard` wires metrics and trial options, retains the wired result for `refreshApex`, shows last refresh, filters and paginates, resets paging when filters change, and debounces search about 300 ms. Provide loading, empty and retryable error states, labelled controls and live count/refresh announcements.
- `tpSiteRow` renders enrolled versus target progress with accessible text, text risk badge, code, name and open deviations. Publish row selection through a keyboard-accessible button and custom event.
- `tpParticipantForm` receives the selected Site or a Site record-page `recordId`. Default screening date to today, load age bands using `getObjectInfo` and `getPicklistValues`, require consent when Enrolled, validate before submit and disable while saving. Map server field errors with `setCustomValidity`, focus the alert summary on errors, and toast, reset and request refresh on success.
- `tpRiskAlertListener` uses `lightning/empApi` with replay ID -1, handles errors, shows a warning toast with enrolled and expected counts, sends refresh and unsubscribes on disconnect.
- `TrialPulse_Events__c` carries `eventType` and `siteId`. Dashboard publishes `siteSelected`, form consumes it, and dashboard consumes `refresh` from form and listener.
- Create the TrialPulse Console two-region Lightning app page and TrialPulse app with the object tabs, set app/page exposure and access, and verify each persona end to end. Use SLDS, responsive layout, labelled controls, keyboard operation and 200% zoom. Clean up timers and subscriptions. Keep the blueprint JT-01–JT-14 acceptance cases for the Phase 10 verification register.

## Native reporting handover

### Completed Phase 8.5 development

The four report types, seven operational reports, eight-component management dashboard, and reporting permission-set changes are implemented. The final combined package passed Salesforce check-only validation, and all 29 publication files passed Git diff checks. The December 10 nightly batch completed successfully, updating all ten Activated Sites. Current reports show eight On Track and two At Risk, with 210 actual enrollments. The live API reverified the fixed Site Manager runner, disabled viewer selection, and both folder share lists. The owner confirmed that Lightning Experience opened under the TrialPulse Site Manager identity, all eight components rendered, and Subscribe was available in a fresh session. The temporary administrator login-as policy was restored to Off and Salesforce confirmed the save.

### Deferred Phase 8.5 verification and publication

The [closure ledger](phase-8-5-closure.md) records 29 of 32 tasks verified. The active daily 04:00 Asia/Kolkata dashboard subscription is administrator-owned and emails the administrator and Site Manager. Verify a persisted unconditional Site Manager subscription with Site Manager as the sole recipient, reconcile the administrator subscription to prevent duplicate sends, and capture the scheduled fire, component refresh timestamps, Salesforce email-delivery evidence, and receipt at a controlled mailbox. The current Site Manager address uses a reserved example domain.

Complete the outstanding fresh-session persona checks in the closure ledger, including Coordinator and Read Only report access and applicable denials. Git publication still requires inventory approval, a PR, green CI, and merge approval. See the [reporting reconciliation](reporting-insights.md).
