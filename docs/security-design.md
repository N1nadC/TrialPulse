# TrialPulse Security Architecture

## 1. Purpose

This document defines the record-level, object-level, field-level, and Apex security architecture for TrialPulse.

The objective is to enforce three distinct user personas through Salesforce platform security and secure Apex execution.

This is a portfolio application using synthetic data. Apex security implementation and automated security tests are scheduled for later project phases.

## 2. Security Personas

### TP Coordinator

Responsible for participant coordination and protocol deviation reporting.

- Read access to Trials, Sites, Investigators, and Site Investigators.
- Create, Read, and Edit access to Participants.
- Create, Read, and Edit access to Protocol Deviations.
- No access to Error Logs.
- No delete access to Participants or Protocol Deviations.

### TP Site Manager

Responsible for site-level operations and oversight.

- Read and Edit access to Trials.
- Create, Read, and Edit access to Sites, Investigators, Site Investigators, and Participants.
- Create, Read, Edit, and Delete access to Protocol Deviations.
- Read access to Error Logs at the object-permission level.
- No View All or Modify All permissions.

### TP Read Only

Responsible for viewing project information without modifying records.

- Read-only access to Trials, Sites, Investigators, Site Investigators, Participants, and Protocol Deviations.
- No access to Error Logs.
- No create, edit, or delete permissions.
- No View All or Modify All permissions.

## 3. Organization-Wide Defaults

The following OWD settings define the baseline record access:

| Object                | OWD                  |
| --------------------- | -------------------- |
| Trial__c              | Public Read Only     |
| Site__c               | Controlled by Parent |
| Investigator__c       | Public Read Only     |
| Site_Investigator__c  | Controlled by Parent |
| Participant__c        | Controlled by Parent |
| Protocol_Deviation__c | Public Read/Write    |
| Error_Log__c          | Private              |

### Master-Detail Sharing

- Trial → Site: Master-Detail.
- Site → Participant: Master-Detail.
- Site → Site Investigator: Master-Detail.

Participant-to-Site relationship configuration:

- Sharing Setting: Read Only.
- Allow Reparenting: Enabled.

Record-level access inherited through master-detail relationships remains subject to the parent record's access.

## 4. Permission Sets

The application uses three permission sets:

- TP_Coordinator
- TP_Site_Manager
- TP_Read_Only

Object permissions are configured according to the persona matrix above.

The permission sets do not grant View All or Modify All.

### Platform Event Access

All three permission sets have Read access to:

`Site_Risk_Alert__e`

### Apex Class Access

Planned Apex class access:

| Apex Class                | Coordinator | Site Manager | Read Only |
| ------------------------- | ----------- | ------------ | --------- |
| SiteDashboardController   | Yes         | Yes          | Yes       |
| ParticipantFormController | Yes         | Yes          | No        |

## 5. Field-Level Security

The following fields are read-only for all three personas:

| Object         | Field API Name              |
| -------------- | --------------------------- |
| Site__c        | Expected_Enrolled__c        |
| Site__c        | Risk_Evaluated_On__c        |
| Site__c        | Risk_Status__c              |
| Participant__c | Counts_Toward_Enrollment__c |

For each field:

- Read Access: Enabled.
- Edit Access: Disabled.

These fields are system-managed and must not be directly modified by users.

## 6. Apex Security Architecture

### Default Execution Model

Every Apex class must use `with sharing` unless a documented exception is required.

Controllers and selectors must:

- Enforce record-level sharing.
- Use `WITH USER_MODE` for user-facing SOQL queries.
- Use user-mode DML for user-facing writes.
- Respect object permissions and field-level security.

No hard-coded profile-name checks are permitted.

### Documented System-Mode Exceptions

Only the following three classes are permitted to use `without sharing`.

#### EnrollmentCapGuard

Purpose:

- Enforce Trial-level enrollment caps.
- Lock the relevant Trial record.
- Perform aggregate participant counts across sites.

Justification:
The enrollment cap must account for all relevant participants, regardless of the initiating user's record visibility. The operation requires controlled system-level access and row locking.

Scope:

- Lock query and aggregate-count operations only.
- No general-purpose system-mode data access.

#### EnrollmentRiskBatch

Purpose:

- Evaluate Site enrollment risk during scheduled batch processing.
- Update system-calculated risk fields.

Justification:
The scheduled process must evaluate all relevant Sites, independently of the running user's record visibility.

Scope:

- Evaluate all relevant Sites.
- Update only designated risk fields.

#### ErrorLogger

Purpose:

- Insert Error_Log__c records when normal user permissions do not allow the initiating user to create error logs.

Justification:
Application-level error logging must continue even when the initiating user does not have Error Log creation access.

Scope:

- Insert Error_Log__c records only.
- No general-purpose elevated access.

## 7. Security Testing Strategy

Security tests are scheduled for Phase 10.

Planned test coverage:

- Coordinator permissions match the defined matrix.
- Site Manager permissions match the defined matrix.
- Read Only cannot create, edit, or delete records.
- Read Only cannot create a Participant through Apex.
- Restricted fields cannot be modified by any persona.
- User-facing controllers respect sharing and user-mode access.
- System-mode exceptions perform only their documented operations.
- Error logging works without granting ordinary users Error Log creation access.

Tests will use dedicated users, assigned permission sets, and `System.runAs`.

User creation and permission-set assignment must be handled separately from business-record DML to avoid mixed-DML issues.

## 8. Implementation Status

### Completed in Phase 5

- Organization-Wide Defaults configured.
- Master-Detail sharing settings configured.
- Three permission sets created.
- Object permissions configured.
- Field-Level Security configured.
- Platform Event Read access configured.
- Permission-set metadata retrieved and verified.

### Planned for Later Phases

- Apex sharing enforcement and user-mode queries: Phase 8.
- System-mode exception implementation: Phase 8.
- Apex class access implementation: Phase 8.
- Automated persona and security tests: Phase 10.

The architecture is documented separately from implementation status. No unimplemented Apex security behavior is claimed as complete.

## 2026-11-30 - Field-Level Security Reconciliation

The Phase 6 audit identified incomplete business-field
permissions in the three persona permission sets.

### Corrections

- Audited 59 custom fields across seven objects.
- Identified 40 FLS-configurable fields.
- Excluded 19 non-permissionable fields.
- Expanded explicit FLS entries from 12 to 108.
- Preserved existing object-level CRUD permissions.
- Preserved read-only access to system-managed and calculated fields.

### Final field permission counts

| Permission Set  | Readable | Editable | Read Only |
| --------------- | -------- | -------- | --------- |
| TP_Coordinator  | 34       | 13       | 21        |
| TP_Site_Manager | 40       | 26       | 14        |
| TP_Read_Only    | 34       | 0        | 34        |

### Deployment and verification

- Dry-run ID: 0Af7100000HPjeTCAT
- Deployment ID: 0Af7100000HPjg5CAD
- Target org: TrialPulseDev
- Components deployed: 3/3
- Live-to-local FLS comparison: 108/108 matched.
- Effective persona access testing remains pending for Phase 10.
