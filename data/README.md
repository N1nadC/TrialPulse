# TrialPulse Synthetic Data

All records are fictional and intended exclusively for development,
testing and demonstration.

## Reproducibility

- Generator version: 1.0.0
- Random seed: 42
- As-of date: 2026-12-01

Generate the small dataset:

    python data/generate_data.py --profile small --seed 42 --as-of 2026-12-01

Generate the volume dataset:

    python data/generate_data.py --profile volume --seed 42 --as-of 2026-12-01

## Dataset sizes

| Object             | Small | Volume |
| ------------------ | ----: | -----: |
| Trial              |     2 |     11 |
| Site               |    10 |    500 |
| Investigator       |    12 |    120 |
| Site Investigator  |    14 |    620 |
| Participant        |   300 |  50000 |
| Protocol Deviation |    20 |   5000 |
| Total              |   358 |  56251 |

## Small dataset planted scenarios

| Scenario                | Identifier      | Expected result         |
| ----------------------- | --------------- | ----------------------- |
| Risk threshold boundary | T01-0002        | On Track at exactly 70% |
| Zero enrollment         | T02-0008        | At Risk                 |
| Behind pace             | T02-0008        | At Risk                 |
| Near-cap trial          | TP-2025-DIAB-02 | 97.65% utilization      |
| High deviation count    | T01-0005        | 8 deviations            |

## Loading strategy

The loaders use Salesforce Bulk API external ID upserts
in the following order:

1. Trials with enrollment caps disabled.
2. Sites in Selected status.
3. Investigators.
4. Site Investigator relationships.
5. Site activation.
6. Participants.
7. Protocol deviations.
8. Trial enrollment cap restoration.

Principal Investigators are loaded before site activation.

### Small dataset

Preview and verify without Salesforce writes:

    .\scripts\seed-small.ps1 -TargetOrg SCRATCH_ORG_ALIAS

Execute initial loading:

    .\scripts\seed-small.ps1 -TargetOrg SCRATCH_ORG_ALIAS -Execute

The loader verifies matching existing data without additional
writes and rejects partial or mismatched datasets.

### Volume dataset

Generate the volume dataset using the reproducibility command
above before running the loader.

Preview:

    .\scripts\seed-volume.ps1

Create a separate empty scratch org:

    .\scripts\setup.ps1 -DevHub YOUR_DEV_HUB_ALIAS -DurationDays 7 -SkipSeed

After verifying organization identity, empty objects and
available storage, execute:

    .\scripts\seed-volume.ps1 -TargetOrg SCRATCH_ORG_ALIAS -ExpectedOrgId FULL_18_CHARACTER_ORG_ID -Execute

The volume loader requires an empty scratch org and an exact
organization ID match. It stops on failed or incomplete
Bulk API operations and preserves job logs.

Never rerun a failed load without checking its database state
and enrollment cap flags.

## Verified results - 2026-12-01

| Verification                  | Small |  Volume |
| ----------------------------- | ----: | ------: |
| Unique records loaded         |   358 |  56,251 |
| Participants                  |   300 |  50,000 |
| Counted toward enrollment     |   210 |  35,000 |
| Site roll-up checks passed    | 10/10 | 500/500 |
| Bulk loading stages completed |   8/8 |     8/8 |

Additional volume verification:

- Eight business-rule integrity checks passed.
- Eleven trial enrollment cap checks passed.
- No count discrepancies or roll-up discrepancies.
- Actual data storage consumption: 109 MB of 500 MB.
- Remaining data storage: 391 MB.

Small dataset repeatability:

- All 358 seeded records matched expected business fields.
- All 358 original Salesforce record identities were preserved
  during the repeatability test.
- Clean-checkout setup and repeat execution passed.

## Current limitations

- The loaders still initialize `Counts_Toward_Enrollment__c` for the metadata-only seed path. On the full Apex baseline, the Participant trigger derives the saved value.
- Enrolled, Withdrawn and Completed count toward enrollment.
- Screening and Screen Failed do not count toward enrollment.
- Risk reference values are expected outcomes, not observed
  Apex risk evaluation results.
- Reference files must not be imported into Salesforce.
- Small and volume datasets require separate target orgs.
- Generated volume files are excluded from Git.
- The permanent Dev Hub must not receive synthetic data.
- Automatic volume reload and failure recovery are not enabled.
- Permanent demo deployment is deferred to Phase 13.
- Concurrent enrollment and post-Apex application performance benchmarking remain pending.

## Phase 8 seed reconciliation

`setup.ps1` deploys all of `force-app` before calling the small loader. Standalone loaders can also target a metadata-only scratch org. They currently prepare the enrollment checkbox from status. The generator and reference manifest use the same status grouping for expected counts, and the small loader compares stored field values for repeatability. Keep those expectations even if the upload column is removed.

Proposed script change for separate verification. Confirm the active `ParticipantTrigger` in the explicitly identified target before loading. With the full Apex baseline, omit the checkbox from Participant upsert CSVs in both loaders and keep an independent expected field in small-seed comparisons. Preserve the legacy initialization for a confirmed metadata-only target. An inconclusive deployment check should stop the load. Keep the existing ordering, temporary cap handling, restore step and identity checks.

The current scripts and dataset were retained. Clean-org load and no-write replay with full Apex remain outstanding. Test in a separately approved scratch org and compare all 358 rows, 210 slot consumers, roll-ups and restored caps. Do not reload the existing seeded org for this check.
