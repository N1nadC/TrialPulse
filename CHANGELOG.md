# Changelog

All notable changes to TrialPulse will be documented here.

## [Unreleased]

### Added

- Salesforce DX project structure and GitHub repository.
- Business requirements, scope, and success measures.
- Seven custom objects and their relationships.
- Two custom metadata types and one platform event.
- Roll-up summaries, formula fields, and validation rules.
- Three persona-based permission sets.
- Security design and data model documentation.
- Development conventions in AGENTS.md.
- Development prerequisites and provisional quick-start instructions.
- API 67.0 enrollment trigger and services, risk batch and scheduler, buffered logging and controller contracts.

- Deterministic synthetic data generator and reference manifests.
- Committed small dataset with 358 synthetic records.
- Local volume profile with 56,251 synthetic records.
- Automated small and volume Bulk API seed loaders.
- Single-command scratch org setup with optional SkipSeed.
- Git exclusion for generated volume data.
- GitHub Actions lint and Jest workflow.

### Fixed

- Synchronized three outdated local OWD values.
- Resolved 113 Prettier formatting warnings.
- Updated outdated project status in README.md.

- Salesforce CLI UTF-8 output decoding in seed verification.
- Seed loading safeguards for target orgs and partial datasets.
- Corrected Participant parent sharing and added persona controller grants.

### Verified

- Development tools and VS Code extensions.
- ESLint and Jest execution.
- Husky and lint-staged configuration.
- Prettier formatting compliance.
- XML syntax and normalized content of 102 metadata files.
- All seven local OWD configurations.

- Small dataset loading and verification of 358 records.
- Zero record identity differences during small dataset replay.
- Volume loading and verification of 56,251 records.
- All 500 volume site roll-ups verified.
- Eight volume business-rule checks and eleven cap checks passed.
- Volume storage measured at 109 MB.
- Automated Phase 7 setup and repeatability from a clean checkout.
- Phase 8 isolated persona checks, a 200-Site batch and stale-record partial failure, documented in the [test summary](docs/test-summary.md).

### Pending

- Comprehensive data model functional testing.
- Effective persona-based security testing.
- Phase 9 LWC implementation, endpoint authorization and subscriber verification.
- Apex and Jest application tests.
- Apex CI validation.
- Risk evaluation and application performance benchmarking.
- Permanent demo environment, deferred to Phase 13.

### Phase 8.5 native reporting

- Prepared four report types, seven operational reports, two folders, an eight-widget dashboard, and the associated persona metadata.
- Verified the retained synthetic aggregates, the fixed Site Manager dashboard runner, and persona folder shares.
- Added and verified Lightning Experience access in the three reporting persona permission sets.
- Registered the single nightly risk job at 02:00 IST. Subscription setup, first scheduled observations, and publication are tracked in the [closure ledger](docs/phase-8-5-closure.md).
