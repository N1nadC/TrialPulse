# TrialPulse native reporting

All results below are synthetic portfolio data. The management dashboard summarizes the operational reports. Salesforce runs individual reports using the report viewer's access. Dashboard viewers see the fixed running user's dashboard data, so management folder access must remain restricted.

## Custom report types

| Report type API name                    | Relationship                                    |
| --------------------------------------- | ----------------------------------------------- |
| TrialPulse_Sites                        | Site base with Trial lookup fields              |
| TrialPulse_Sites_with_Participants      | Site base with required Participants child rows |
| TrialPulse_Deviations_with_Site_Details | Protocol Deviation base with Site lookup fields |
| TrialPulse_Trials_with_or_without_Sites | Trial base with optional Sites child rows       |

## Reports and dashboard widgets

| Operational report              | Business question and definition                                                                                                           | Dashboard widget                               |
| ------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------- |
| Site Risk Distribution          | How many Activated Sites are in each risk status? Group by Site Risk Status and count Sites.                                               | Risk distribution chart                        |
| At-Risk Enrollment Gap          | Which Activated, At Risk Sites are behind pace? Group by Site Code and compare actual with expected enrollment.                            | Enrollment gap table                           |
| Trial Enrollment Capacity       | How much of each Trial's capacity is used? Group Site rows by Trial protocol number.                                                       | Capacity utilization chart                     |
| Participant Status Distribution | How are participants distributed across statuses? Group by Participant Status, then Site Status.                                           | Participant status chart                       |
| Screen-Fail Reasons             | Which reasons recur among Screen Failed participants? Group by Screen Fail Reason.                                                         | Screen-fail reasons chart                      |
| Open Deviation Burden           | Where are unresolved deviations concentrated? Exclude Closed and group by Site Code and Severity.                                          | Deviation bar chart                            |
| Activated Site Exceptions       | Which Activated Sites have zero enrolled participants or zero PIs? Apply filter logic `1 AND (2 OR 3)` and group by Trial protocol number. | Exception detail table and Record Count metric |

The enrollment gap is SUM(Expected Enrolled) minus SUM(Enrolled Count). At the Trial grouping, cap utilization is SUM(Enrolled Count) divided by MAX(Trial Target Enrollment). Remaining capacity is MAX(Trial Target Enrollment) minus SUM(Enrolled Count). MAX selects the Trial-level target once across its Site rows. The exception metric uses Salesforce `RowCount`.

**Accepted RP-03 limitation.** Trials without Sites are excluded from the capacity report because it uses TrialPulse_Sites. The optional Sites report type is available as a separate artifact.

## Reconciled baseline

The retained run used December 1, 2026 as its risk evaluation date and persisted its results at 19:14:06 UTC on December 7, 2026. The December 10 API reconciliation confirmed those values before the first nightly trigger. The owner confirmed the exception widget and gap drill-through in the Site Manager's Lightning session.

| Metric                    | Observed                                                                                                                      |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| Business records          | 2 Trials, 10 Sites, 12 Investigators, 14 Site Investigator links, 300 Participants, 20 Protocol Deviations. Total 358.        |
| Site risk                 | 9 On Track, 1 At Risk                                                                                                         |
| Recruitment gap           | T02-0008, 0 actual, 8.47 expected, 8.47 gap                                                                                   |
| Trial capacity            | NEPH 127/144, 88.19%, 17 remaining. DIAB 83/85, 97.65%, 2 remaining.                                                          |
| Participant statuses      | 120 Enrolled, 66 Completed, 66 Screen Failed, 24 Screening, 24 Withdrawn                                                      |
| Screen failures           | 66. Leading reported reasons were exclusion criteria met (17), inclusion criteria not met (14), and abnormal lab result (13). |
| Unresolved deviations     | 3 Critical, 4 Major, 6 Minor. Total 13.                                                                                       |
| Activated Site Exceptions | Record Count 1                                                                                                                |

## December 10 scheduled evaluation

The 02:00 IST batch evaluated all ten Activated Sites as of December 10, 2026. The live default configuration uses a 14-day minimum and a 70% threshold. Expected enrollment is the Site target multiplied by elapsed days divided by the enrollment window, capped at the Site target and rounded half up to two decimals for storage and reporting. The risk comparison uses the unrounded expected value.

| Site     | Actual | December 1 expected | December 10 expected | December 10 risk |
| -------- | -----: | ------------------: | -------------------: | ---------------- |
| T01-0001 |     23 |               20.15 |                20.74 | On Track         |
| T01-0002 |     35 |               50.00 |                53.00 | At Risk          |
| T01-0003 |     27 |               30.81 |                32.44 | On Track         |
| T01-0004 |     16 |               15.63 |                16.79 | On Track         |
| T01-0005 |     26 |               30.49 |                31.60 | On Track         |
| T02-0006 |     17 |               18.14 |                18.99 | On Track         |
| T02-0007 |     20 |               20.12 |                20.67 | On Track         |
| T02-0008 |      0 |                8.47 |                10.16 | At Risk          |
| T02-0009 |     22 |               27.31 |                28.52 | On Track         |
| T02-0010 |     24 |               26.89 |                28.20 | On Track         |

Risk distribution moved from 9 On Track and 1 At Risk to 8 On Track and 2 At Risk. Total expected enrollment increased from 248.01 to 261.11. The two At Risk gaps are 18.00 at T01-0002 and 10.16 at T02-0008, for a combined 28.16. Actual enrolled remained 210 and all 358 seeded records matched the retained keys and IDs. All seven reports returned complete results. The other five reports matched the retained aggregates, including Record Count 1 for Activated Site Exceptions.

The live reports include the new risk values. The dashboard status still shows its pre-batch refresh. The next scheduled refresh is December 11 at 04:00 IST. Successful refresh and email delivery remain unverified.

## Management insights

1. **Two Sites are behind recruitment pace.** T01-0002 moved to At Risk with 35 actual against 53.00 expected, below the 37.10 threshold. T02-0008 remains At Risk with zero actual against 10.16 expected.
2. **DIAB is approaching capacity.** It has two slots remaining at 97.65% utilization. NEPH has 17 slots remaining at 88.19%.
3. **Review unresolved deviations by severity and Site.** Three of 13 unresolved deviations are Critical. The matrix report identifies which Sites and severities contribute to that total.

See the [closure and evidence ledger](phase-8-5-closure.md) and the [deployment procedure](reporting-deployment.md).
