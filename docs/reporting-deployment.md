# Deploy and configure native reporting

The Phase 8.5 manifest selects four custom report types, seven reports, two folders, one dashboard, three permission sets, one Platform profile, and Trial reporting. Deploy the existing TrialPulse schema, fields, Apex and security dependencies first or in the same approved release. Use a nonproduction target and synthetic records. Run a check-only deployment in the approved target before publication.

## Environment configuration

1. Resolve the destination org and its three persona users. Reuse users by the agreed destination usernames. Create only missing users with the appropriate available licenses. Use Minimum Access - Salesforce for Site Manager and TP Minimum Access Platform for Coordinator and Read Only. Assign each its matching permission set and verify there are no additional grants that bypass the intended access.
2. Verify the management folder has only approved administrator Managers before deploying or redeploying the portable dashboard. Salesforce can set the deploying user as running user when the username is omitted. In an existing shared environment, remove persona access before a redeploy that could change the runner, or inject the confirmed destination Site Manager username into the transient deployment artifact and validate it. Keep the checked-in dashboard free of environment identities.
3. Verify the Operational Reports folder retains an administrator Manager. Add missing direct Viewer shares for the designated Site Manager, Coordinator, and Read Only personas. Confirm that sharing, CRUD and field permissions provide the intended report scope.
4. In the administrator session, open Dashboards → TrialPulse Enrollment Risk Dashboard → Edit → Properties. Set **View Dashboard As** to **Another Person** and select the designated **TrialPulse Site Manager** by destination username. Clear the viewer-selection option if displayed. Save and reopen Properties. Verify the Analytics REST dashboard describe response has the intended `runningUser.id`, `dashboardType = SpecifiedUser`, and `canChangeRunningUser = false` and retains eight widgets.
5. Only after the runner check passes, append the Site Manager's direct Viewer share in TrialPulse Management Dashboards. Verify the administrator still has Manage and that Coordinator and Read Only have no direct or indirect access. Validate dashboard rendering and drill-through in the Site Manager session and denial in both other sessions.

Resolve Salesforce IDs and usernames from the destination. The checked-in folders contain names without direct shares, and the dashboard omits owner and runner settings that bind it to a specific identity. Neither unused live report is included in the manifest. [Salesforce dashboard metadata](https://developer.salesforce.com/docs/platform/api-metadata/references/meta-types/metadata-dashboard.html)

## Recurring automation

In the Phase 8.5 environment, the authenticated administrator registered the 02:00 job once. Both the administrator and designated Site Manager have `Asia/Kolkata` user timezones. The 02:00 Apex job corresponds to 20:30 UTC on the prior date, and the proposed 04:00 subscription corresponds to 22:30 UTC on the prior date. Confirm the saved subscription timezone or compare its next-run time to this conversion. Salesforce schedules the two operations independently, with a two-hour buffer.

After approval, query current CronTrigger records and inspect active Scheduled Apex entries for the same job or alternate names used for this class. Reuse an existing correct schedule. Investigate any conflicting schedule before making changes. Then run the following in PowerShell with the verified target alias. It uses the deployed scheduler's `scheduleDaily()` method, which submits `EnrollmentRiskBatch` at scope 200 when the scheduled job fires.

```powershell
$reportingOrg = 'TrialPulse-Reporting'
$expectedReportingOrgId = Read-Host 'Enter the independently verified destination org ID'
if ($expectedReportingOrgId -cnotmatch '^00D[A-Za-z0-9]{15}$') { throw 'Expected an 18-character Salesforce org ID.' }
sf data query --target-org $reportingOrg --query "SELECT Id, State, CronExpression, TimeZoneSidKey, NextFireTime, TimesTriggered, CronJobDetail.Name, CronJobDetail.JobType, OwnerId FROM CronTrigger"

$riskScheduleFile = Join-Path ([System.IO.Path]::GetTempPath()) ('trialpulse-risk-' + [guid]::NewGuid() + '.apex')
(@'
System.assertEquals((Id) '__EXPECTED_ORG_ID__', (Id) UserInfo.getOrganizationId());
System.assertEquals('Asia/Kolkata', UserInfo.getTimeZone().getID());
String jobName = EnrollmentRiskScheduler.JOB_NAME;
List<CronTrigger> existing = [
    SELECT Id, State, CronExpression, TimeZoneSidKey, OwnerId
    FROM CronTrigger
    WHERE CronJobDetail.Name = :jobName AND State NOT IN ('DELETED', 'COMPLETE')
];
if (existing.isEmpty()) {
    System.debug(EnrollmentRiskScheduler.scheduleDaily());
} else {
    System.assertEquals(1, existing.size());
    System.assertEquals(EnrollmentRiskScheduler.DAILY_CRON, existing[0].CronExpression);
    System.assertEquals(UserInfo.getTimeZone().getID(), existing[0].TimeZoneSidKey);
    System.assertEquals(UserInfo.getUserId(), existing[0].OwnerId);
    System.debug(existing[0].Id);
}
'@).Replace('__EXPECTED_ORG_ID__', $expectedReportingOrgId) | Set-Content -LiteralPath $riskScheduleFile -Encoding ascii
sf apex run --target-org $reportingOrg --file $riskScheduleFile
```

Verify the saved CronTrigger owner, timezone, cron `0 0 2 * * ?`, state, next fire, and trigger count. Confirm the first batch completion in Apex Jobs and compare risk results against the actual evaluation date. Salesforce documents up to 100 scheduled Apex jobs and a shared daily async execution allowance of 250,000 or 200 times qualifying licenses, whichever is higher. Actual job execution can be delayed. [Apex Scheduler](https://developer.salesforce.com/docs/atlas.en-us.apexcode.meta/apexref/apex_scheduler.htm)

The owner configures the subscription in Lightning as the Site Manager. Open **Subscribe** or **Edit Subscription**, set Daily at 04:00 in the verified timezone, keep the Site Manager as the sole recipient, and use on-schedule execution without additional conditions. Developer Edition supports seven dashboard subscriptions per user. A permitted administrator can verify configuration through the Analytics Notifications API for the Site Manager with `source=lightningDashboardSubscribe`. Record the saved subscription, first scheduled refresh, and email receipt separately. Use a deliverable mailbox controlled by the Site Manager when verifying receipt. [Subscribe to Dashboards](https://help.salesforce.com/s/articleView?id=sf.dashboards_subscribe_lex.htm&language=en_US&type=5), [Analytics Notifications API](https://developer.salesforce.com/docs/analytics/salesforce-analytics-rest-api/guide/analytics-api-notifications-reference-list.html)
