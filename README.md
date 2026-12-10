# TrialPulse

**Salesforce Clinical Trial Enrollment Risk Console**

TrialPulse is a Salesforce portfolio project focused on preventing invalid clinical trial enrollments and helping clinical operations teams identify sites that are falling behind. All project data is synthetic; no real patient or clinical data is used.

## Current project status

### Phase 4 - Data Model

Provisionally closed. Deployment 0Af7100000HOBADCA5 succeeded with 99 components and zero errors.

- Seven custom objects configured.
- Two custom metadata types configured.
- One platform event configured.
- Enrollment percentage formula verified.
- Site activation validation rule verified.

Comprehensive functional testing remains pending.

### Phase 5 - Security Design

Platform security configuration completed.

- Organization-wide defaults configured.
- Three persona-based permission sets configured.
- Restricted field permissions configured.
- Platform event read access configured.
- Local OWD metadata synchronized and verified.

Phase 8 implements Apex security. Persistent persona-based tests remain planned for Phase 10.

### Phase 6 - Repository and Tooling

Core repository and tooling configuration completed.

- Development tools and local quality checks verified.
- Salesforce metadata and OWD configurations audited.
- Development conventions documented in AGENTS.md.
- Scratch org setup automation implemented.
- Fresh-clone setup verified.
- GitHub Actions lint and Jest workflow configured.

Apex CI validation remains planned for Phase 11.

### Phase 7 - Synthetic Data and Loading

Data generation, loading and integrity verification completed.

- Deterministic Python generator with small and volume profiles.
- Small dataset: 358 synthetic records.
- Volume dataset: 56,251 synthetic records.
- Bulk API loading through eight ordered upsert stages.
- Single-command scratch org setup and small dataset loading.
- Idempotent small dataset verification without unnecessary writes.
- Clean-checkout setup and repeatability verified.
- Permanent demo deployment deferred to Phase 13.

#### Verified data-loading results

| Metric                                        | Observed result |
| --------------------------------------------- | --------------: |
| Small dataset records                         |             358 |
| Volume dataset records                        |          56,251 |
| Volume participant records                    |          50,000 |
| Volume participants counted toward enrollment |          35,000 |
| Volume site roll-ups verified                 |         500/500 |
| Volume business-rule checks passed            |             8/8 |
| Trial enrollment cap checks passed            |           11/11 |
| Small dataset record identity differences     |               0 |
| Volume data storage consumed                  |          109 MB |
| Volume storage utilization                    |           21.8% |

These results establish data-loading and integrity evidence,
not Apex enforcement or application performance benchmarks.

### Phase 8 - Apex Architecture

The API 67.0 baseline contains 15 core Apex classes, four DTOs and one Participant trigger. Topic 8.11 verification includes an actual 200-Site batch scope, isolated persona checks and a passing stale-record partial-failure test. Topic 8.12 is closed at 5/5 and the Phase 8 implementation and verification checklist is 60/60. The [closure audit](docs/phase-8-closure.md) records measured limits, remaining verification and Phase 9 contracts. Repository publication is pending approval.

## The problem

Clinical operations managers can lose weeks before noticing that a trial site is falling behind on enrollment. Without safeguards, a trial can also be over-enrolled, or a participant can be added at a site that has not been activated.

## What TrialPulse does

_Planned capabilities — these features have not yet been implemented._

- **Blocks invalid enrollments:** prevents participants from being added at inactive sites, prevents enrollment beyond a trial's cap, and rejects illegal participant status changes.
- **Flags at-risk sites:** evaluates site enrollment risk every night and pushes live alerts to open dashboards.
- **Supports site coordination:** gives coordinators one place to review site progress and log new participants.

**Success at a glance:** TrialPulse aims to reject 100% of invalid enrollments, detect site risk within an assumed 24-hour window, deliver dashboard responses within an assumed 2 seconds, and complete batch evaluation of 500 activated sites within an assumed 5 minutes. Additional measures cover Apex and Jest quality, governor headroom, green CI status, and enrollment-cap safety under concurrency.

## Success measures

No success target has been measured yet. The targets below are project goals, not claims of achieved performance. Assumption-based targets are identified in the Notes column.

| ID        | Measure                      | How it is measured                                                                       | Target                                                                                 | Notes                                                                                        |
| --------- | ---------------------------- | ---------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| **SM-01** | Invalid enrollments blocked  | Test results for cap, inactive-site, and status-transition cases                         | 100% of invalid cases rejected, with exact error messages                              |                                                                                              |
| **SM-02** | Time to detect a risk        | A test showing a site flagged by the next nightly run                                    | Within 24 hours of the job running                                                     | The 24-hour target is an assumption. The weekly manual-check baseline is also an assumption. |
| **SM-03** | Dashboard response time      | Server time for the first page of 25 sites with 500 sites and 50,000 participants loaded | 2 seconds or less                                                                      | Assumption; record the actual measured figure.                                               |
| **SM-04** | Batch duration               | Apex Jobs page, with 500 Activated sites                                                 | 5 minutes or less                                                                      | Assumption; record the actual measured figure.                                               |
| **SM-05** | Test quality                 | Apex coverage report and Jest results                                                    | At least 90% overall Apex coverage, at least 85% per class, and all Jest tests passing | All three conditions must be met.                                                            |
| **SM-06** | Governor headroom            | Limits snapshot for the heaviest operations                                              | Below 50% of each governor limit used                                                  |                                                                                              |
| **SM-07** | CI health                    | GitHub Actions status on `main`                                                          | Green                                                                                  | Lint and Jest workflow configured; full Apex CI validation pending.                          |
| **SM-08** | Cap safety under concurrency | Manual race experiment, repeated runs                                                    | Final enrolled count never above the target                                            | Nice tier. Only claim this as tested after running and recording the experiment.             |

## Project scope

### In scope

- Trial, Site, Investigator, Participant, and Deviation data model.
- Apex trigger, batch job, and services.
- Three primary Lightning Web Component features, implemented through four components:
  - `tpSiteDashboard` — site dashboard.
  - `tpSiteRow` — child component for an individual site row.
  - `tpParticipantForm` — participant entry form.
  - `tpRiskAlertListener` — live risk-alert subscriber.
- Platform Event alerts.
- Permission sets.
- Continuous integration (CI).

The three primary LWC features are the site dashboard, participant entry, and live risk alerts. The detailed component design includes `tpSiteRow` as a child of the dashboard, making four components in total. The Phase 1 scope statement says three Lightning Web Components, while the detailed Phase 9 specification and resume guidance identify four components.

### Out of scope

- Experience Cloud.
- Approvals.
- External clinical systems.
- Real patient data.

### Potential future work

- Flow-based approvals.
- Agentforce actions.
- Integrations.

## Portfolio and data disclaimer

TrialPulse is a portfolio project, not a production clinical system. All data used in the project is synthetic. No real patient or clinical data is used or stored. The project does not make regulatory or compliance claims.

## Phase 0 — Environment and ground rules

### Ground rules

1. **Source control is the truth.** Orgs are disposable. Every piece of metadata is retrieved or written to the repository and committed.
2. **One change per branch and pull request**, with a short description.
3. **Measure before you claim.** No number goes in the README or on a resume unless it has been measured.
4. **Write and understand every class and component yourself.** If AI help is used for a first draft, rewrite it and be ready to explain every decision live.

### Phase 0 verification

All six Phase 0 checklist items in the project blueprint are complete:

1. Developer Edition org created and Dev Hub enabled.
2. Salesforce CLI installed and authorized to the Dev Hub with an alias.
3. The `TrialPulseDev` scratch org was created, opened, and verified as Active.
4. Node.js, Git, and Python are installed.
5. GitHub repository created and the `main` branch protected.
6. The blueprint ground rules are recorded in this README, including that all data is synthetic.

**Deployment exit-gate note:** The Phase 0 deployment exit gate has not been demonstrated. `sf project deploy preview` completed with no conflicts, but reported no files to deploy. The `force-app/main/default` package directory contained no metadata, so an actual empty-project deployment could not be demonstrated. No placeholder metadata, Apex classes, or Lightning Web Components were added for this check.

## Technology stack

- Salesforce Platform
- Salesforce DX and Salesforce CLI
- Apex and SOQL
- Lightning Web Components (planned)
- Platform Events
- Custom Metadata Types
- Node.js and npm
- Python for synthetic data generation
- Git and GitHub
- ESLint, Prettier, Jest, Husky, and lint-staged

## Development prerequisites

| Tool                | Verified local version |
| ------------------- | ---------------------- |
| Salesforce CLI      | 2.154.4                |
| Node.js             | 22.18.0                |
| npm                 | 10.9.3                 |
| Git                 | 2.49.0                 |
| Python              | 3.12.6                 |
| Project API version | 67.0                   |

VS Code with Salesforce, ESLint, and Prettier extensions is recommended.

## Development quick-start

Clone the repository and install dependencies:

    git clone https://github.com/N1nadC/TrialPulse.git
    cd TrialPulse
    npm ci

Run local quality checks:

    npm run lint
    npm run prettier:verify
    npm run test:unit

Authorize a Dev Hub using Salesforce CLI before running the setup script.

Create and configure a fresh scratch org using PowerShell:

    .\scripts\setup.ps1 -DevHub YOUR_DEV_HUB_ALIAS -DurationDays 7

The setup script creates a unique scratch org, deploys
TrialPulse metadata, assigns TP_Site_Manager, loads the small
synthetic dataset and verifies the seeded business data.

The complete setup has been tested from an isolated clean Git
checkout containing the intended Phase 7 changes. Clean-org setup with the full Phase 8 Apex baseline remains outstanding. See the [seed reconciliation](data/README.md#phase-8-seed-reconciliation).

Create an empty scratch org without loading data:

    .\scripts\setup.ps1 -DevHub YOUR_DEV_HUB_ALIAS -DurationDays 7 -SkipSeed

Verify or load the small dataset in an eligible scratch org:

    .\scripts\seed-small.ps1 -TargetOrg SCRATCH_ORG_ALIAS -Execute

An existing matching small dataset is verified without writes.
Partial or mismatched datasets are rejected.

See [Synthetic data documentation](data/README.md) for volume
generation, loading instructions and safety restrictions.

Jest currently permits execution without tests.

## Repository structure

| Directory  | Purpose                                    |
| ---------- | ------------------------------------------ |
| force-app/ | Salesforce DX source metadata              |
| config/    | Scratch org configuration                  |
| docs/      | Technical documentation                    |
| manifest/  | Deployment manifests                       |
| scripts/   | Development and setup scripts              |
| data/      | Synthetic data generator and small dataset |
| .husky/    | Git hooks                                  |

## Technical documentation

- [Project blueprint](docs/project-blueprint.pdf)
- [Decision log](docs/decision-log.md)
- [ERD](docs/erd.md)
- [Field dictionary](docs/field-dictionary.md)
- [Security design](docs/security-design.md)
- [Apex architecture](docs/apex-architecture.md)
- [Phase 8 closure audit](docs/phase-8-closure.md)
- [Verification summary](docs/test-summary.md)
- [Governor measurements](docs/limits.md)
- [Phase 9 controller handover](docs/phase-9-handover.md)
- [Development conventions](AGENTS.md)

## Native analytics

Phase 8.5 adds seven Salesforce reports, an eight-widget dashboard with a fixed Site Manager runner, and a nightly enrollment-risk schedule for the synthetic portfolio dataset. The first 02:00 IST batch completed with zero errors on December 10, 2026. All 358 seeded records, seven report results and dashboard access controls were verified. Phase 8.5 is at 29/32. The 04:00 IST subscription lists two recipients, and scheduled refresh and email delivery evidence are pending. See the [reporting insights](docs/reporting-insights.md), [deployment procedure](docs/reporting-deployment.md), and [acceptance tracker](docs/phase-8-5-closure.md).
