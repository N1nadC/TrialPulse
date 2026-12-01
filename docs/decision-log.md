# TrialPulse Phase 4 Architecture Decision Log

This log records the Phase 4 architecture decisions and implementation deviation. References use the local Salesforce DX API names.

## DEC-01 — Participant relationship

- **Decision:** `Participant__c.Site__c` is a Master-Detail relationship to `Site__c`, with reparenting allowed.
- **Alternative rejected:** Lookup from Participant to Site.
- **Rationale and trade-off:** Master-Detail enables Site roll-up counts and inherited access. The trade-off is that Participant DML locks the parent Site.
- **Relevant objects and fields:** `Participant__c.Site__c`; `Site__c.Screened_Count__c`; `Site__c.Enrolled_Count__c`.

## DEC-02 — Investigator relationship

- **Decision:** Investigators connect to Sites through the `Site_Investigator__c` junction object.
- **Alternative rejected:** A lookup directly on `Investigator__c`.
- **Rationale and trade-off:** The junction adds one object, but correctly models the many-to-many relationship between Sites and Investigators.
- **Relevant objects and fields:** `Site_Investigator__c.Site__c`; `Site_Investigator__c.Investigator__c`; `Site__c.PI_Count__c`.

## DEC-03 — Enrollment cap count

- **Decision:** Enrollment cap checks use a live aggregate count.
- **Alternative rejected:** A stored counter on `Trial__c`.
- **Rationale and trade-off:** Each cap check requires a count query, but avoids counter drift and a reconciliation job.
- **Relevant objects:** `Trial__c`, `Site__c`, `Participant__c`.

## DEC-04 — Enrollment contribution

- **Decision:** `Participant__c.Counts_Toward_Enrollment__c` is a stored checkbox set by Apex.
- **Alternative rejected:** A formula checkbox.
- **Rationale and trade-off:** A stored derived field can be used consistently by the enrollment roll-up filter and covered by tests.
- **Relevant objects and fields:** `Participant__c.Counts_Toward_Enrollment__c`; `Site__c.Enrolled_Count__c`.

## DEC-05 — Protocol Deviation relationship

- **Decision:** `Protocol_Deviation__c.Site__c` is a Lookup relationship to `Site__c`.
- **Alternative rejected:** Master-Detail to Site.
- **Rationale and trade-off:** A deviation has its own lifecycle and may exist without a Participant. The Participant relationship is optional.
- **Relevant objects and fields:** `Protocol_Deviation__c.Site__c`; `Protocol_Deviation__c.Participant__c`.

## DEC-06 — Risk fields

- **Decision:** Risk fields are written only by system code.
- **Alternative rejected:** User-editable risk fields.
- **Rationale and trade-off:** Users must not overwrite values calculated by the system; updates therefore depend on the system calculation path.
- **Relevant object and fields:** `Site__c`, including `Risk_Status__c`, `Risk_Evaluated_On__c`, and calculated fields such as `Enrollment_Pct__c`.

## DEC-07 — Configuration

- **Decision:** Risk thresholds and allowed status transitions are stored in Custom Metadata.
- **Alternative rejected:** Constants in Apex.
- **Rationale and trade-off:** Configuration changes can be delivered as data instead of code changes.
- **Relevant types and fields:** `Risk_Config__mdt.Behind_Pace_Threshold_Pct__c`; `Risk_Config__mdt.Min_Days_Active__c`; `Status_Transition__mdt.From_Status__c`; `Status_Transition__mdt.To_Status__c`.

## DEC-08 — Participant ID

- **Decision:** `Participant__c.Name` is an anonymous Auto Number. Loaded data carries a separate random External ID.
- **Alternative rejected:** A randomly generated Participant Name.
- **Rationale and trade-off:** Participant Name values are sequential; external loaded identifiers are kept separate from the display name.
- **Relevant object and fields:** `Participant__c.Name` (`SUBJ-{000000}`); `Participant__c.External_Id__c`.

## DEC-09 — Enrollment cap implementation

- **Decision:** Enrollment cap logic lives in Apex.
- **Alternative rejected:** Record-triggered Flow.
- **Rationale and trade-off:** The logic requires a cross-site aggregate, row locking, and bulk-tested behavior.
- **Relevant objects:** `Trial__c`, `Site__c`, `Participant__c`.

## DEC-10 — Error logging

- **Decision:** `Error_Log__c` is a custom object.
- **Alternative rejected:** Logging only to debug logs.
- **Rationale and trade-off:** Error records are queryable and reportable.
- **Relevant object and fields:** `Error_Log__c`, including `Source__c`, `Level__c`, `Message__c`, `Record_Id__c`, `Job_Id__c`, and `Occurred_On__c`.

## Additional documented limitation — Site Investigator uniqueness

The `Site_Investigator__c` pair is unique only for loaded data through the composite `External_Id__c`, formed from `Site__c.Site_Code__c` and `Investigator__c.Investigator_Code__c`. A user can still create a duplicate Site–Investigator pair through the user interface because the pair itself is not independently constrained as unique.

## Implementation deviation — Site Risk Alert volume

The blueprint specifies Standard Volume for `Site_Risk_Alert__e`. The implementation uses `HighVolume` with `PublishAfterCommit` because Standard Volume is deprecated and unsupported for new event creation. The implemented setting is `HighVolume`.

## Deployment reconciliation - 2026-11-24

### Preserved CustomObject definitions

The five source-tracking-conflicted definitions `Error_Log__c`, `Investigator__c`, `Protocol_Deviation__c`, `Site__c`, and `Trial__c` already exist in `TrialPulseDev`. They were excluded from the 90-component update package to avoid overwriting org-side object properties. No destructive changes were included. The other 90 submitted components succeeded in deployment `0Af7100000HNeSnCAL` (90/90, `rollbackOnError=true`).

Three explicit false values confirmed in the org-side conflict comparison are now represented locally: `Participant__c.External_Id__c.caseSensitive=false`, `Participant__c.Screen_Fail_Reason__c.required=false`, and `Site_Investigator__c.External_Id__c.caseSensitive=false`.

A post-deployment comparison of the 68 retrieved fields found matching API names, types, relationships, formulas, picklist values, and descriptions. The org response serializes explicit false values absent locally on 23 fields; four Custom Metadata fields return `fieldManageability=DeveloperControlled`; and Platform Event retrieval omits locally explicit `trackTrending=false`. These response differences were recorded rather than broadly rewriting existing field definitions.

### Unresolved filtered roll-up validation

`Site__c.Enrolled_Count__c` and `Site__c.PI_Count__c` remain absent from `TrialPulseDev`. Check-only Metadata API deployments continue to return `Invalid Field: Counts_Toward_Enrollment__c` and `Invalid Field: Role__c`. The child fields are present under `Participant__c` and `Site_Investigator__c`, respectively, as verified by retrieved object metadata and Tooling API records. A 4-component check-only package after the successful base deployment still failed on those two fields; the associated `Enrollment_Pct__c` formula and Site activation validation rule validated, but were not committed because the check-only package failed with rollback enabled. The full package was therefore split so the 90 independent components could deploy safely. No correction has been identified; these failures are not classified as source-tracking conflicts, and no unsupported workaround was applied.

The exact pending components are `Site__c.Enrolled_Count__c`, `Site__c.PI_Count__c`, `Site__c.Enrollment_Pct__c`, and `Site__c.Activated_Site_Requires_Activation_Date`. Post-deployment retrieval confirmed these are the only four requested Phase 4 components absent from the 99-component inventory.

### Retained Protocol Deviation additions

The local and deployed model retains `Protocol_Deviation__c.Category__c`, `Description__c`, and `Approval_Status__c`, together with `Protocol_Deviation__c.Major_Critical_Deviation_Requires_Approv`. These approval-related additions are not specified by the Phase 4 blueprint. They were preserved as existing project metadata; no approval process or later-phase feature was added. Their presence is a documented deviation, not a new blueprint requirement.

## 2026-11-30 - Metadata Reconciliation

During the Phase 6 repository audit, discrepancies were identified between the local metadata and TrialPulseDev.

### Security corrections

- Trial OWD synchronized to Read.
- Investigator OWD synchronized to Read.
- Error Log OWD synchronized to Private.
- All seven local OWD configurations verified against Salesforce.

### Enrollment percentage field

- Renamed Enrollment_Percentage__c to Enrollment_Pct__c in Salesforce to match the blueprint.
- Updated the field label to Enrollment %.
- Verified that the Site Layout dependency remained intact.
- Synchronized the local formula with Salesforce.
- Updated the ERD and field dictionary.

Final formula:
IF(Enrollment_Target__c > 0, Enrolled_Count__c / Enrollment_Target__c, 0)

### Verification status

- Enrolled_Count__c is present.
- PI_Count__c is present.
- Enrollment_Pct__c is present.
- Site activation validation rule is present.
- Comprehensive functional testing remains outstanding.
- Full repository-to-org metadata reconciliation remains pending.

## 2026-12-01 - Phase 7 Synthetic Data and Loading

### DEC-11 - Deterministic synthetic datasets

- Decision: Use Python generation with a fixed seed and as-of date.
- Rationale: Reproducible datasets and independently comparable
  reference values.
- The small dataset is committed. The generated volume dataset
  remains local and is excluded from Git.

### DEC-12 - Temporary enrollment initialization

- Decision: Seed loaders initialize Counts_Toward_Enrollment__c
  from participant status before Apex exists.
- Rationale: Verify filtered enrollment roll-ups during Phase 7.
- This is temporary loading behavior, not a replacement for
  the Apex ownership decision in DEC-04.
- Review loader behavior during Apex implementation.

### DEC-13 - Safe and repeatable loading

- Decision: Use ordered Bulk API external ID upserts.
- Disable trial caps during initial loading and restore afterward.
- Activate sites only after investigator relationships exist.
- Verify matching small datasets without additional writes.
- Reject partial or unexpected small datasets.
- Require an empty, separately identified scratch org for volume.
- Stop on failed jobs and retain logs for manual investigation.

### DEC-14 - Permanent demo environment deferral

- Decision: Defer Task 7.7.2 to Phase 13.
- Status: Approved on 2026-12-01.
- Rationale: Apex, LWC and application testing are not complete.
- The permanent Dev Hub remains protected from project data loading.
- Provision a separate permanent demo org during Phase 13.

### Phase 7 verification evidence

- Small dataset: 358 records.
- Volume dataset: 56,251 records.
- All 500 volume site roll-ups matched the reference dataset.
- Eight volume business-rule checks passed.
- All eleven trials remained within their enabled enrollment caps.
- Small dataset repeatability preserved all 358 record identities.
- Volume storage: 109 MB used, 391 MB remaining.
- Automated setup and repeat execution passed from an isolated
  clean Git checkout.

These checks do not establish Apex cap enforcement, risk
evaluation, concurrency safety or performance targets.
