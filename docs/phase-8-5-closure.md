# Phase 8.5 native reporting closure

The December 10, 2026 checkpoint records **29 of 32 tasks verified (90.625%)**. All reporting uses synthetic portfolio data. The original task allocation below is the basis for the count.

## Completed development and verified results

- Implemented four custom report types, seven operational reports, the eight-component management dashboard, and the reporting permission-set changes. Live APIs verified the fixed Site Manager runner, disabled viewer selection, and folder shares.
- Verified the first nightly enrollment-risk Apex run and reconciled all 358 synthetic records and seven reports. The owner confirmed Site Manager Lightning access, session identity, all eight components rendering, and Subscribe availability in a fresh session. The original administrator login-as policy was restored and confirmed in Setup Audit Trail.
- Reviewed the 29-file publication inventory. The combined Salesforce check-only validation passed with 30 expanded components and zero component errors, and the Git diff checks passed.

## Deferred verification and publication

| Requirement                                     | Outstanding evidence or action                                                                                                                                                                                                                               |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Dashboard subscription (8.5.6.2)                | Salesforce shows an administrator-owned subscription with two recipients. Reconcile it to prevent duplicate sends and verify a persisted, unconditional daily 04:00 Asia/Kolkata subscription owned by Site Manager with Site Manager as the sole recipient. |
| Scheduled dashboard refresh and email (8.5.6.3) | After the correct schedule fires, capture its fire time, updated component refresh timestamps, Salesforce email-delivery evidence, and receipt at a controlled Site Manager mailbox.                                                                         |
| Fresh-session persona follow-up                 | Complete the remaining Site Manager, Coordinator, and Read Only browser checks below. These follow-up checks are tracked within the existing persona evidence and do not add another task to the 32-task allocation.                                         |
| Git publication (8.5.8.3)                       | Approve the inventory, publish the PR, obtain green CI, and merge with separate approval. The prepared commands are below.                                                                                                                                   |

## Evidence

**Prior owner observations.** The owner reported that all seven reports executed as Site Manager and confirmed the fixed runner, Viewer access, eight rendered widgets, exception metric of 1, enrollment-gap drill-through, Subscribe availability, edit restrictions, and management-dashboard denial for Coordinator and Read Only. The four fresh-session confirmations below address the reported Site Manager Classic rendering issue. Screenshots were unavailable for the previous pass.

**Independent Salesforce APIs.** Dashboard describe confirmed the fixed Site Manager ID, SpecifiedUser, disabled viewer selection, and all eight original widget IDs and seven report references. The initial folder API and metadata retrieval showed administrator Manage only. After verifying the runner, the prior authorized direct Site Manager Viewer share was added and confirmed by both APIs. Operational Viewer shares, base profiles, and persona assignments were preserved. The December 10 API read matched the retained dashboard widget definitions, layout, folder shares and permission assignments. All seven report definitions matched preflight.

**Metadata.** Final retrieval returned 19 selected assets and settings. A subsequent Metadata API folder read captured the persisted share. The portable dashboard reflects the final Lightning grouping sort for enrollment gap and the bar presentation for deviations, with both deviation groups and Record Count preserved. Direct shares, dashboard owner and runner identities were removed from source. The new check-only validation passed with 30 expanded components and zero component errors. The two unused variants remain outside publication.

**Local evidence.** The ignored `.sf/phase85/` folder contains the publication API snapshot (`publication-read.json`), the three retrieved permission-set XML files, and `final-preflight.json`, `final-verification.json`, `final-access.json`, `final-retrieve.json`, `final-schedule.json`, and `validation.json`. Prior object and field grants and record access are under `.sf/trialpulse-dashboard-completion/`. Restored risk run evidence is in `logs/phase-8-5/restoration/reconciliation.json`.

## Lightning Experience access and persona checklist

Salesforce check-only validation `0Af7100000HTpjhCAD` and deployment `0Af7100000HTplJCAT` each succeeded with three components and zero component errors in TrialPulse-Reporting. Retrieved metadata matches the repository for all three permission sets. A comparison with the pre-deployment retrieval found exactly one added grant per set, `LightningExperienceUser`. Live assignments and profile grants matched the pre-deployment state. The publication check compared the retrieved XML elements against the repository for all three permission sets and found an exact match after normalization. Live assignments grant Lightning Experience and Run Reports to all three personas and dashboard subscription to Site Manager only.

| Persona      | Effective Lightning before         | Effective Lightning after                    | Fresh-session browser checks still pending                                                                                                                                                                                                             |
| ------------ | ---------------------------------- | -------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Site Manager | No profile or permission-set grant | Assigned permission set                      | Confirm Viewer access, the exception count of 1 for the retained dataset, enrollment-gap drill-through, and denial of edits to shared assets. Run all seven operational reports. Prior owner observations and current API evidence are recorded above. |
| Coordinator  | Platform profile                   | Platform profile and assigned permission set | Open and run the shared operational reports within its existing record and field scope. Verify denial of the management folder and direct dashboard URL, shared-asset editing, and dashboard subscription.                                             |
| Read Only    | Platform profile                   | Platform profile and assigned permission set | Open and run the shared operational reports within its existing record and field scope. Verify denial of the management folder and direct dashboard URL, shared-asset editing, record writes, and dashboard subscription.                              |

**Owner-confirmed fresh-session Site Manager results (December 10, 2026).**

- Lightning Experience opened successfully.
- The active session identity was TrialPulse Site Manager.
- All eight dashboard components rendered.
- The Subscribe action was available.

**Independent dashboard security check.** The live Analytics API confirmed a fixed TrialPulse Site Manager runner (SpecifiedUser), viewer selection disabled, and eight components backed by seven reports. The management folder has only Site Manager Viewer and administrator Manage shares. The operational reports folder has all three personas as direct Viewers and the administrator as Manager.

**Login Access Policies.** Setup Audit Trail recorded the temporary change to **Administrators Can Log in as Any User** from Off to On at 10:49:09 IST. The policy was restored to Off in TrialPulse-Reporting. Salesforce displayed **Changes Saved** with the checkbox cleared, and Setup Audit Trail recorded On to Off at 13:15:36 IST.

Sign in as each persona in a fresh browser session. If the session opens in Classic, check for **Switch to Lightning Experience**, switch, and confirm the Lightning URL and page shell before recording the result. Capture the persona, timestamp, observed result, and any error for each check. The pre-existing Platform profile grants establish that the permission alone cannot explain the reported Classic behavior for Coordinator and Read Only.

## Automation

| Scheduled Apex evidence | December 10 observation                                                                                                                                                                                                                                                                                               |
| ----------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| CronTrigger             | TrialPulse Enrollment Risk Daily, `0 0 2 * * ?`, Asia/Kolkata, `WAITING`, `TimesTriggered = 1`                                                                                                                                                                                                                        |
| Previous fire           | December 10, 02:00:00.270 IST (December 9, 20:30:00.270 UTC)                                                                                                                                                                                                                                                          |
| Next fire               | December 11, 02:00 IST (December 10, 20:30 UTC)                                                                                                                                                                                                                                                                       |
| Scheduler execution     | The trigger fired and the batch was created in the same second. The recurring `ScheduledApex` row remained `Queued` with zero errors and no completion date.                                                                                                                                                          |
| Associated batch        | `EnrollmentRiskBatch`, `Completed` at 02:00:10 IST, 1/1 scope, `NumberOfErrors = 0`. The batch row exposes no direct CronTrigger or scheduler parent ID. The fire time, batch creation time and scheduler implementation establish the association.                                                                   |
| Site writes and logs    | All ten Activated Sites had `Risk_Evaluated_On__c` at 02:00:10 IST (December 9, 20:30:10 UTC). One linked `Error_Log__c` Info row reports 10 processed, 10 updated, 0 failed, 1 newly At Risk, 1 alert enqueue accepted, 0 enqueue failures and 0 skipped scopes. No run-associated Warning or Error rows were found. |

The December 10 publication check found one active dashboard subscription in the administrator's Notifications API list. It is owned by the administrator and sends to the administrator and TrialPulse Site Manager daily at 04:00 Asia/Kolkata without conditions. The Site Manager query filtered to this dashboard returned no subscriptions. The owner previously reported saving a subscription, and the fresh session confirmed the Subscribe action was available. The persisted owner and recipient configuration remains open.

The administrator's dashboard schedule was waiting with zero triggers and no previous fire. Its first scheduled fire was listed for **December 11, 2026 at 04:00 IST** (December 10, 22:30 UTC). Dashboard status showed six components with refresh timestamps of December 10 at 10:50:08 IST and two at 01:06:18 IST. A scheduled dashboard refresh remains unverified.

- [ ] Confirm the persisted subscription in the Notifications API is owned by Site Manager, runs daily at 04:00 Asia/Kolkata without conditions, and lists Site Manager as the sole email recipient. Reconcile the existing administrator-owned subscription and verify there is no duplicate send.
- [ ] After the correct schedule fires, record its previous fire time and the updated dashboard refresh timestamps.
- [ ] Verify Salesforce email-delivery evidence for that run and confirm receipt at a controlled, deliverable Site Manager mailbox. The current synthetic `example.com` address cannot demonstrate mailbox receipt.

## December 10 reconciliation

All 358 seed business keys and Salesforce record IDs matched the retained inventory. Site enrollment rollups matched 210 slot-counting Participants. The seven live reports returned complete results. The two risk reports matched the recalculation for December 10 and the other five matched all retained aggregates and grouping results. Access checks matched the retained secured configuration. See the [site-level reconciliation](reporting-insights.md#december-10-scheduled-evaluation). The ignored `.sf/phase85/post-schedule.json` and `.sf/phase85/post-reconciliation.json` contain the current evidence.

## Original task allocation

| Task                                       | Status and evidence                                                                                                                                                                                         |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 8.5.1.1 · Environment and Data Preparation | Repository and scratch org identity and activity verified through Git and Organization.                                                                                                                     |
| 8.5.1.2                                    | Synthetic dataset restoration verified from retained seed evidence.                                                                                                                                         |
| 8.5.1.3                                    | December 1 risk evaluation provenance verified from the retained reconciliation and timestamps.                                                                                                             |
| 8.5.1.4                                    | Trial reporting prerequisite verified enabled through Metadata API.                                                                                                                                         |
| 8.5.2.1 · Custom Report Types              | Sites verified with Trial lookup fields.                                                                                                                                                                    |
| 8.5.2.2                                    | Sites with Participants verified with required child relationship.                                                                                                                                          |
| 8.5.2.3                                    | Deviations with Site Details verified with Site lookup fields.                                                                                                                                              |
| 8.5.2.4                                    | Trials with or without Sites verified with optional Sites relationship.                                                                                                                                     |
| 8.5.3.1 · Reports and Summary Formulas     | Site Risk Distribution filters Activated Sites and groups by risk status.                                                                                                                                   |
| 8.5.3.2                                    | At-Risk Enrollment Gap verifies Activated and At Risk filters, Site Code and gap formula.                                                                                                                   |
| 8.5.3.3                                    | Trial Enrollment Capacity verifies protocol groups and utilization and remaining-capacity formulas. RP-03 accepted.                                                                                         |
| 8.5.3.4                                    | Participant Status Distribution verifies Participant and Site status groups.                                                                                                                                |
| 8.5.3.5                                    | Screen-Fail Reasons verifies Screen Failed filter and reason groups.                                                                                                                                        |
| 8.5.3.6                                    | Open Deviation Burden verifies exclusion of Closed and Site Code and Severity matrix groups.                                                                                                                |
| 8.5.3.7                                    | Activated Site Exceptions verifies exception filter logic and Record Count.                                                                                                                                 |
| 8.5.4.1 · Dashboard Development            | Eight original widget IDs and seven source links verified through Analytics API.                                                                                                                            |
| 8.5.4.2                                    | Owner confirmed all eight components rendered in a fresh Lightning session. The prior owner pass confirmed the exception metric of 1.                                                                       |
| 8.5.4.3                                    | Owner confirmed enrollment-gap drill-through.                                                                                                                                                               |
| 8.5.4.4                                    | Final portable dashboard definition retrieved, sanitized and check-only validated.                                                                                                                          |
| 8.5.5.1 · Security and Folder Sharing      | Three active personas, base profiles, analytics grants and assignments verified.                                                                                                                            |
| 8.5.5.2                                    | Operational Reports has three direct Viewers and administrator Manage.                                                                                                                                      |
| 8.5.5.3                                    | Fixed Site Manager ID, SpecifiedUser and disabled viewer selection verified.                                                                                                                                |
| 8.5.5.4                                    | Management folder shares verified. Owner confirmed both denials and Site Manager edit restriction.                                                                                                          |
| 8.5.6.1 · Reporting Automation             | One nightly Apex job verified with cron, timezone, verified deployed scope and next fire.                                                                                                                   |
| 8.5.6.2                                    | **Pending.** Daily 04:00 IST and no conditions verified. Salesforce shows administrator ownership and two recipients. Verify a persisted Site Manager subscription with Site Manager as the sole recipient. |
| 8.5.6.3                                    | **Pending.** First scheduled Apex batch completed. Verify the first scheduled dashboard refresh and obtain email-delivery evidence. The Site Manager address is synthetic.                                  |
| 8.5.7.1 · Functional Verification          | Six live objects reconcile to all 358 synthetic business keys and retained Salesforce IDs.                                                                                                                  |
| 8.5.7.2                                    | Seven live reports reconcile to the December 10 calculation and retained December 1 non-risk aggregates.                                                                                                    |
| 8.5.7.3                                    | Owner confirmed all seven reports execute as Site Manager in Lightning.                                                                                                                                     |
| 8.5.8.1 · Documentation and Closure        | Reporting insights and accepted RP-03 limitation documented.                                                                                                                                                |
| 8.5.8.2                                    | Closure, deployment, security and Phase 9 handover evidence complete.                                                                                                                                       |
| 8.5.8.3                                    | **Pending.** Approve file inventory, publish PR, pass CI and merge with approval.                                                                                                                           |

## Publication inventory and commands

**Inventory review (December 10, 2026).** All 29 paths exist and are unique: nine Markdown files, 19 Salesforce source components, and one manifest. Each XML file parsed, the manifest resolved exactly the 19 listed components, and the inventory passed the whitespace and publication content checks. The Git index was empty on `feature/phase-8-5-native-reporting`.

The final combined package, including the three updated permission sets, passed Salesforce check-only validation `0Af7100000HTvkICAT` in TrialPulse-Reporting. Salesforce reported 30 expanded components and zero component errors. The current manifest rebuild matches the validated payload file for file.

The 29-file publication inventory is the PowerShell array below. It includes the three synchronized permission sets. Excluded from the inventory are local repository instructions, scratch JSON and Git output, the separate Topic 8.11 verification script, and ignored Salesforce evidence. Execute publication after approval of this list. Merge requires green CI and separate approval. GitHub CLI is unavailable in the current shell. The commands print a browser comparison URL and the PR body path when GitHub CLI is unavailable.

```powershell
$phase85Files = @(
    'CHANGELOG.md'
    'README.md'
    'docs/decision-log.md'
    'docs/phase-8-5-closure.md'
    'docs/phase-9-handover.md'
    'docs/reporting-deployment.md'
    'docs/reporting-insights.md'
    'docs/security-design.md'
    'docs/test-summary.md'
    'force-app/main/default/dashboards/TrialPulseManagementDashboards.dashboardFolder-meta.xml'
    'force-app/main/default/dashboards/TrialPulseManagementDashboards/ICiJNkvALxnIqEqLIQkgCutUekucuI.dashboard-meta.xml'
    'force-app/main/default/objects/Trial__c/Trial__c.object-meta.xml'
    'force-app/main/default/permissionsets/TP_Coordinator.permissionset-meta.xml'
    'force-app/main/default/permissionsets/TP_Read_Only.permissionset-meta.xml'
    'force-app/main/default/permissionsets/TP_Site_Manager.permissionset-meta.xml'
    'force-app/main/default/profiles/TP Minimum Access Platform.profile-meta.xml'
    'force-app/main/default/reportTypes/TrialPulse_Deviations_with_Site_Details.reportType-meta.xml'
    'force-app/main/default/reportTypes/TrialPulse_Sites.reportType-meta.xml'
    'force-app/main/default/reportTypes/TrialPulse_Sites_with_Participants.reportType-meta.xml'
    'force-app/main/default/reportTypes/TrialPulse_Trials_with_or_without_Sites.reportType-meta.xml'
    'force-app/main/default/reports/TrialPulseOperationalReports.reportFolder-meta.xml'
    'force-app/main/default/reports/TrialPulseOperationalReports/New_TrialPulse_Sites_Report_AAB.report-meta.xml'
    'force-app/main/default/reports/TrialPulseOperationalReports/Participant_Status_Distribution_m6A.report-meta.xml'
    'force-app/main/default/reports/TrialPulseOperationalReports/TrialPulse_Activated_Site_Exceptions_1A1.report-meta.xml'
    'force-app/main/default/reports/TrialPulseOperationalReports/TrialPulse_AtRisk_Enrollment_Gap_klv.report-meta.xml'
    'force-app/main/default/reports/TrialPulseOperationalReports/TrialPulse_Open_Deviation_Burden_Brq.report-meta.xml'
    'force-app/main/default/reports/TrialPulseOperationalReports/TrialPulse_ScreenFail_Reasons_S3s.report-meta.xml'
    'force-app/main/default/reports/TrialPulseOperationalReports/TrialPulse_Trial_Enrollment_Capacity_Pvr.report-meta.xml'
    'manifest/phase-8-5-reporting.xml'
)
$phase85Repo = 'N1nadC/TrialPulse'
$phase85Branch = 'feature/phase-8-5-native-reporting'
$phase85Title = 'Add TrialPulse Phase 8.5 native reporting'
if ((git branch --show-current) -ne $phase85Branch) { throw 'Unexpected branch.' }
if ((git remote get-url --push origin) -ne "https://github.com/$phase85Repo.git") { throw 'Unexpected origin push URL.' }
if (git diff --cached --name-only) { throw 'The index already contains staged changes.' }
if ($LASTEXITCODE) { throw 'Unable to inspect the Git index.' }
if ($phase85Files.Count -ne 29 -or @($phase85Files | Sort-Object -Unique).Count -ne 29) { throw 'Expected 29 unique publication paths.' }
foreach ($phase85File in $phase85Files) {
    if (-not (Test-Path -LiteralPath $phase85File -PathType Leaf)) { throw "Missing publication file: $phase85File" }
}
git add -- $phase85Files
if ($LASTEXITCODE) { throw 'Staging failed.' }
git diff --cached --check
if ($LASTEXITCODE) { throw 'Staged whitespace check failed.' }
$staged = @(git -c core.quotePath=false diff --cached --name-only)
if (Compare-Object ($phase85Files | Sort-Object) ($staged | Sort-Object)) { throw 'Staged inventory differs.' }
git commit -m 'feat: add Phase 8.5 native reporting metadata and evidence'
if ($LASTEXITCODE) { throw 'Commit failed.' }
git push -u origin $phase85Branch
if ($LASTEXITCODE) { throw 'Push failed.' }
$phase85PrBody = Join-Path ([System.IO.Path]::GetTempPath()) ('trialpulse-reporting-pr-' + [guid]::NewGuid() + '.md')
@'
## Summary

- Add four report types, seven reports, an eight-widget dashboard and least-privilege reporting access.
- Document the first scheduled batch, the verified 358-record reconciliation, and the outstanding subscription findings.

## Verification

- Verified live report results, fixed Site Manager runner and folder shares through Salesforce APIs.
- Owner confirmed Site Manager Lightning access, session identity, all eight components, and Subscribe availability in a fresh session.
- Salesforce check-only validation 0Af7100000HTvkICAT passed with 30 expanded components and zero component errors. The rebuilt package matches the validated payload, and Git diff checks passed for all 29 publication files.

## Remaining verification

- Confirm an unconditional daily 04:00 Asia/Kolkata subscription owned by Site Manager with Site Manager as sole recipient, and reconcile the administrator subscription to avoid duplicate sends.
- Capture scheduled dashboard refresh, Salesforce email-delivery evidence, and receipt at a controlled mailbox. Complete the remaining fresh-session persona checks listed in the closure ledger.
'@ | Set-Content -LiteralPath $phase85PrBody -Encoding ascii
if (Get-Command gh -ErrorAction SilentlyContinue) {
    gh pr create --repo $phase85Repo --base main --head $phase85Branch --title $phase85Title --body-file $phase85PrBody
    if ($LASTEXITCODE) { throw "PR creation failed. The PR body is saved at $phase85PrBody" }
} else {
    Write-Output "Open https://github.com/$phase85Repo/compare/main...${phase85Branch}?expand=1"
    Write-Output "PR title: $phase85Title"
    Write-Output "PR body file: $phase85PrBody"
}
```
