# TrialPulse Phase 4 Entity Relationship Diagram

This diagram reflects the local Salesforce DX metadata. Relationship labels distinguish Master-Detail from Lookup fields and note requiredness, reparenting, and delete behavior where relevant.

## TrialPulseDev deployment status - 2026-11-24

The latest successful deployment (`0Af7100000HNeSnCAL`) submitted 90 components successfully with rollback enabled. The five pre-existing conflicted core object definitions were preserved and were not included in the deployment package. Post-deployment Metadata API retrieval returned the Phase 4 package with exactly four requested components absent:

- `Site__c.Enrolled_Count__c` - filtered COUNT of `Participant__c` where `Counts_Toward_Enrollment__c = true`.
- `Site__c.PI_Count__c` - filtered COUNT of `Site_Investigator__c` where `Role__c = Principal`.
- `Site__c.Enrollment_Pct__c` - formula depending on `Enrolled_Count__c`.
- `Site__c.Activated_Site_Requires_Activation_Date` - validation rule depending on `PI_Count__c`.

`Site__c.Screened_Count__c` is deployed. The remaining two filtered summaries are still rejected by check-only validation with `Invalid Field` errors, although Metadata API retrieval and a Tooling API query confirm the filter fields exist on their expected child objects. Their root cause is unresolved, so the diagram below describes the intended local model and does not imply that those four pending components are live in TrialPulseDev.

```mermaid
erDiagram
    Trial__c ||--o{ Site__c : "Master-Detail"
    Site__c ||--o{ Participant__c : "Master-Detail; reparenting allowed"
    Site__c ||--o{ Site_Investigator__c : "Primary Master-Detail"
    Investigator__c ||--o{ Site_Investigator__c : "Secondary Master-Detail"
    Site__c ||--o{ Protocol_Deviation__c : "Required Lookup; deletion restricted"
    Participant__c o|--o{ Protocol_Deviation__c : "Optional Lookup; delete clears relationship"

    Trial__c {
        Text Name "Record Name: Trial Name"
        Text Protocol_Number__c "Length 30; required; unique External ID"
        Picklist Status__c "Planned; Recruiting; Active - Not Recruiting; Completed; Terminated"
        Text Sponsor_Name__c "Length 80"
        Number Target_Enrollment__c "Precision 6, scale 0; required"
        Date Enrollment_Start_Date__c "Required"
        Date Enrollment_End_Date__c "Required"
        Checkbox Enforce_Enrollment_Cap__c "Default true"
        Picklist Phase__c "Retained field"
        Number Enrollment_Window_days__c "Precision 18, scale 0; retained field"
    }

    Site__c {
        Text Name "Record Name: Site Name"
        MasterDetail Trial__c "To Trial__c; reparenting disabled"
        Text Site_Code__c "Length 10; required; unique External ID"
        Text City__c "Length 60"
        Text Country__c "Length 60"
        Picklist Status__c "Identified (default); Selected; Activated; Closed"
        Date Activation_Date__c
        Number Enrollment_Target__c "Precision 5, scale 0; required"
        Summary Screened_Count__c "COUNT Participant__c.Site__c; no filter"
        Summary Enrolled_Count__c "COUNT Participant__c.Site__c; Counts_Toward_Enrollment__c = true"
        Picklist Risk_Status__c "Not Evaluated (default); On Track; At Risk"
        Number Expected_Enrolled__c "Precision 8, scale 2"
        DateTime Risk_Evaluated_On__c
        Summary PI_Count__c "COUNT Site_Investigator__c.Site__c; Role__c = Principal"
        Percent Enrollment_Pct__c "Formula: IF(Enrollment_Target__c > 0, Enrolled_Count__c / Enrollment_Target__c, 0); precision 18, scale 2"
        Currency Budget_Allocation__c "Precision 18, scale 0; retained field"
        Lookup Assigned_Monitor__c "User; retained field"
    }

    Investigator__c {
        Text Name "Record Name: Investigator Name"
        Text Investigator_Code__c "Length 10; required; unique External ID"
        Text Specialty__c "Length 60"
        Email Email__c
        Checkbox Active__c "Default true"
    }

    Site_Investigator__c {
        Text Name "Record Name: Site Investigator Name"
        MasterDetail Site__c "Primary; relationship order 0; reparenting disabled"
        MasterDetail Investigator__c "Secondary; relationship order 1; reparenting disabled"
        Picklist Role__c "Required; Principal; Sub-Investigator"
        Text External_Id__c "Length 30; unique External ID"
    }

    Participant__c {
        AutoNumber Name "Record Name: Participant ID; format SUBJ-{000000}"
        MasterDetail Site__c "To Site__c; reparenting allowed"
        Text External_Id__c "Length 20; unique External ID"
        Text Participant_ID__c "Length 50; required; unique External ID; retained legacy field"
        Picklist Status__c "Required; default Screening; Screening; Enrolled; Screen Failed; Withdrawn; Completed"
        Date Screening_Date__c "Required"
        Date Enrollment_Date__c "Optional"
        Date Consent_Date__c "Optional"
        Picklist Screen_Fail_Reason__c "Inclusion criteria not met; Exclusion criteria met; Abnormal lab result; Withdrew consent; Unable to follow visit schedule; Other"
        Picklist Age_Band__c "18-29; 30-44; 45-59; 60-74; 75+"
        Checkbox Counts_Toward_Enrollment__c "Derived by Apex; field-level read-only access is handled separately"
        Checkbox Consent_Obtained__c "Default false; retained legacy field"
    }

    Protocol_Deviation__c {
        AutoNumber Name "Record Name: Deviation ID; format DEV-{000000}"
        Lookup Site__c "Required Lookup to Site__c; delete Restrict"
        Lookup Participant__c "Optional Lookup to Participant__c; delete SetNull"
        Text External_Id__c "Length 20; unique External ID"
        Picklist Severity__c "Minor; Major; Critical"
        Picklist Status__c "Open; Under Review; Closed"
        Date Date_Identified__c "Required"
        Picklist Category__c "Informed Consent; Eligibility; Safety; Protocol Compliance; Data Quality; Other"
        LongTextArea Description__c "Length 32768"
        Picklist Approval_Status__c "Not Required; Pending; Approved; Rejected"
    }

    Error_Log__c {
        AutoNumber Name "Record Name: Log ID; format ELOG-{000000}"
        Text Source__c "Length 120; class and method"
        Picklist Level__c "Error; Warning; Info"
        LongTextArea Message__c "Length 5000"
        Text Record_Id__c "Length 18"
        Text Job_Id__c "Length 18"
        DateTime Occurred_On__c "Default NOW()"
    }
```

`Site__c` and `Investigator__c` form a many-to-many relationship through `Site_Investigator__c`. Each junction record has a primary Master-Detail relationship to `Site__c` and a secondary Master-Detail relationship to `Investigator__c`.

`Error_Log__c` is standalone and has no parent relationships.

## Platform Event

`Site_Risk_Alert__e` is a Platform Event, not a record object in the ER diagram. Its local metadata uses `HighVolume` and `PublishAfterCommit`.

| Field                  | Type and configuration |
| ---------------------- | ---------------------- |
| `Site_Id__c`           | Text(18)               |
| `Site_Code__c`         | Text(10)               |
| `Site_Name__c`         | Text(80)               |
| `Previous_Status__c`   | Text(20)               |
| `New_Status__c`        | Text(20)               |
| `Enrolled_Count__c`    | Number(6,0)            |
| `Expected_Enrolled__c` | Number(8,2)            |
| `Evaluated_On__c`      | DateTime               |

## Custom Metadata Types

Custom Metadata Types and their records are configuration metadata, not parent-child record relationships, so they are documented separately from the ER diagram.

### Risk_Config__mdt

Label: `Risk Config`; plural label: `Risk Configs`; visibility: `Public`.

| Field                          | Type        | Default record value |
| ------------------------------ | ----------- | -------------------: |
| `Behind_Pace_Threshold_Pct__c` | Number(5,2) |                   70 |
| `Min_Days_Active__c`           | Number(3,0) |                   14 |

### Status_Transition__mdt

Label: `Status Transition`; plural label: `Status Transitions`; visibility: `Public`.

| Developer Name               | From Status | To Status     |
| ---------------------------- | ----------- | ------------- |
| `Screening_to_Enrolled`      | Screening   | Enrolled      |
| `Screening_to_Screen_Failed` | Screening   | Screen Failed |
| `Enrolled_to_Withdrawn`      | Enrolled    | Withdrawn     |
| `Enrolled_to_Completed`      | Enrolled    | Completed     |

## Implementation note

The blueprint calls for a Standard Volume `Site_Risk_Alert__e`, while the local event metadata uses `HighVolume`. Standard Volume is deprecated in Salesforce Metadata API and cannot be used to create a new event; High Volume is the deployable configuration.
