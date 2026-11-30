# TrialPulse Phase 4 Field Dictionary

This dictionary is generated from the local Salesforce DX field metadata. It records the definition and the verified TrialPulseDev deployment state as of 2026-11-24. It contains synthetic-project metadata only; no patient data is used.

The initial deployment 0Af7100000HNeSnCAL succeeded for 90/90 components. Subsequent configuration resolved the outstanding Site roll-up fields, enrollment percentage formula, and activation validation rule. These components are now present in TrialPulseDev. Comprehensive functional testing remains outstanding.

A field-by-field comparison of the 68 deployed fields found matching API names, data types, relationships, formulas, picklist values, and descriptions. The retrieved org XML serializes explicit false values that local XML omits on 23 field definitions; four Custom Metadata fields also return `fieldManageability=DeveloperControlled`, which local XML does not specify. Platform Event retrieval omits locally explicit `trackTrending=false`. These serialization differences are recorded without changing the underlying definitions.

`Name` is configured as an object record-name field rather than a standalone `CustomField` component, so it is listed separately. Object-level record-name definitions:

| Object                  | Field API name | Definition                                              |
| ----------------------- | -------------- | ------------------------------------------------------- |
| `Error_Log__c`          | `Name`         | Log ID; AutoNumber; displayFormat=ELOG-{000000}         |
| `Investigator__c`       | `Name`         | Investigator Name; Text                                 |
| `Participant__c`        | `Name`         | Participant ID; AutoNumber; displayFormat=SUBJ-{000000} |
| `Protocol_Deviation__c` | `Name`         | Deviation ID; AutoNumber; displayFormat=DEV-{000000}    |
| `Site__c`               | `Name`         | Site Name; Text                                         |
| `Site_Investigator__c`  | `Name`         | Site Investigator Name; Text                            |
| `Trial__c`              | `Name`         | Trial Name; Text                                        |

### `Error_Log__c`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `Job_Id__c` | Job ID | Text | length=18 | Salesforce job ID associated with the log entry. | Deployed to TrialPulseDev |

| `Level__c` | Level | Picklist | values=Error, Warning, Info | Level of the log entry. | Deployed to TrialPulseDev |

| `Message__c` | Message | LongTextArea | length=5000; visibleLines=6 | Detailed message recorded for the log entry. | Deployed to TrialPulseDev |

| `Occurred_On__c` | Occurred On | DateTime | defaultValue=NOW() | Date and time the log entry occurred. | Deployed to TrialPulseDev |

| `Record_Id__c` | Record ID | Text | length=18 | Salesforce record ID associated with the log entry. | Deployed to TrialPulseDev |

| `Source__c` | Source | Text | length=120 | Class and method that produced the log entry. | Deployed to TrialPulseDev |

### `Investigator__c`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `Active__c` | Active | Checkbox | defaultValue=true | Indicates whether the investigator is active. | Deployed to TrialPulseDev |

| `Email__c` | Email | Email | required=false; externalId=false; unique=false | Email address for the investigator. | Deployed to TrialPulseDev |

| `Investigator_Code__c` | Investigator Code | Text | length=10; required=true; externalId=true; unique=true | Unique code used to identify the investigator. | Deployed to TrialPulseDev |

| `Specialty__c` | Specialty | Text | length=60; required=false; externalId=false; unique=false | Investigator's specialty. | Deployed to TrialPulseDev |

### `Participant__c`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `Age_Band__c` | Age Band | Picklist | required=false; restricted=true; values=18-29, 30-44, 45-59, 60-74, 75+ | Participant age band; no date of birth is stored. | Deployed to TrialPulseDev |

| `Consent_Date__c` | Consent Date | Date | required=false | Date on which participant consent was recorded. | Deployed to TrialPulseDev |

| `Consent_Obtained__c` | Consent Obtained | Checkbox | defaultValue=false | Indicates whether participant consent was recorded; retained from the existing model. | Deployed to TrialPulseDev |

| `Counts_Toward_Enrollment__c` | Counts Toward Enrollment | Checkbox | defaultValue=false | Apex-derived indicator of whether this participant counts toward enrollment. | Deployed to TrialPulseDev |

| `Enrollment_Date__c` | Enrollment Date | Date | required=false | Date enrollment begins; Apex sets this to today when Status__c becomes Enrolled and the field is blank. | Deployed to TrialPulseDev |

| `External_Id__c` | External ID | Text | length=20; required=false; externalId=true; unique=true; caseSensitive=false | Random unique external identifier used for loaded participant data. | Deployed to TrialPulseDev |

| `Participant_ID__c` | Participant ID | Text | length=50; required=true; externalId=true; unique=true; caseSensitive=false | Retained legacy identifier; the record Name is the anonymous SUBJ auto-number. | Deployed to TrialPulseDev |

| `Screen_Fail_Reason__c` | Screen-Fail Reason | Picklist | required=false; values=Inclusion criteria not met, Exclusion criteria met, Abnormal lab result, Withdrew consent, Unable to follow visit schedule, Other | Reason recorded when a participant does not pass screening. | Deployed to TrialPulseDev |

| `Screening_Date__c` | Screening Date | Date | required=true | Date on which participant screening occurred. | Deployed to TrialPulseDev |

| `Site__c` | Site | MasterDetail | reparentableMasterDetail=true; relationshipOrder=0; writeRequiresMasterRead=false; referenceTo=Site__c; relationshipName=Participants | Site to which this participant is assigned; participants can be reparented. | Deployed to TrialPulseDev |

| `Status__c` | Status | Picklist | required=true; restricted=true; values=Screening, Enrolled, Screen Failed, Withdrawn, Completed | Current participant status; the blueprint default is Screening. | Deployed to TrialPulseDev |

### `Protocol_Deviation__c`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `Approval_Status__c` | Approval Status | Picklist | required=false; restricted=true; values=Not Required, Pending, Approved, Rejected | Approval status recorded for a deviation; this existing addition does not create an approval process. | Deployed to TrialPulseDev |

| `Category__c` | Category | Picklist | required=false; restricted=true; values=Informed Consent, Eligibility, Safety, Protocol Compliance, Data Quality, Other | Category used to classify the protocol deviation. | Deployed to TrialPulseDev |

| `Date_Identified__c` | Date Identified | Date | required=true | Date on which the protocol deviation was identified. | Deployed to TrialPulseDev |

| `Description__c` | Description | LongTextArea | length=32768; visibleLines=3 | Detailed description of the protocol deviation. | Deployed to TrialPulseDev |

| `External_Id__c` | External ID | Text | length=20; externalId=true; unique=true | Unique external identifier used for imported protocol deviations. | Deployed to TrialPulseDev |

| `Participant__c` | Participant | Lookup | required=false; deleteConstraint=SetNull; referenceTo=Participant__c; relationshipName=Protocol_Deviations | Optional participant associated with the protocol deviation. | Deployed to TrialPulseDev |

| `Severity__c` | Severity | Picklist | required=false; restricted=true; values=Minor, Major, Critical | Severity level recorded for the protocol deviation. | Deployed to TrialPulseDev |

| `Site__c` | Site | Lookup | required=true; deleteConstraint=Restrict; referenceTo=Site__c; relationshipName=Protocol_Deviations | Required site associated with the protocol deviation. | Deployed to TrialPulseDev |

| `Status__c` | Status | Picklist | required=false; restricted=true; values=Open, Under Review, Closed | Current lifecycle status of the protocol deviation. | Deployed to TrialPulseDev |

### `Risk_Config__mdt`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `Behind_Pace_Threshold_Pct__c` | Behind Pace Threshold Pct | Number | precision=5; scale=2 | Enrollment pace threshold percentage used by site risk evaluation. | Deployed to TrialPulseDev |

| `Min_Days_Active__c` | Min Days Active | Number | precision=3; scale=0 | Minimum days a site must be active before site risk evaluation. | Deployed to TrialPulseDev |

### `Site_Investigator__c`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `External_Id__c` | External ID | Text | length=30; required=false; externalId=true; unique=true; caseSensitive=false | Unique identifier formed from the related Site Code and Investigator Code. | Deployed to TrialPulseDev |

| `Investigator__c` | Investigator | MasterDetail | reparentableMasterDetail=false; relationshipOrder=1; writeRequiresMasterRead=false; referenceTo=Investigator__c; relationshipName=Site_Investigators | Investigator associated with this Site Investigator junction record. | Deployed to TrialPulseDev |

| `Role__c` | Role | Picklist | required=true; restricted=true; values=Principal, Sub-Investigator | Investigator's role at the site. | Deployed to TrialPulseDev |

| `Site__c` | Site | MasterDetail | reparentableMasterDetail=false; relationshipOrder=0; writeRequiresMasterRead=false; referenceTo=Site__c; relationshipName=Site_Investigators | Site associated with this Site Investigator junction record. | Deployed to TrialPulseDev |

### `Site_Risk_Alert__e`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `Enrolled_Count__c` | Enrolled Count | Number | precision=6; scale=0 | Enrolled participant count included in the site risk alert. | Deployed to TrialPulseDev |

| `Evaluated_On__c` | Evaluated On | DateTime | - | Date and time when the site risk evaluation ran. | Deployed to TrialPulseDev |

| `Expected_Enrolled__c` | Expected Enrolled | Number | precision=8; scale=2 | Expected enrolled participant count included in the site risk alert. | Deployed to TrialPulseDev |

| `New_Status__c` | New Status | Text | length=20 | New risk status included in the site risk alert. | Deployed to TrialPulseDev |

| `Previous_Status__c` | Previous Status | Text | length=20 | Previous risk status included in the site risk alert. | Deployed to TrialPulseDev |

| `Site_Code__c` | Site Code | Text | length=10 | Site code included in the site risk alert. | Deployed to TrialPulseDev |

| `Site_Id__c` | Site ID | Text | length=18 | Salesforce record ID of the site included in the alert. | Deployed to TrialPulseDev |

| `Site_Name__c` | Site Name | Text | length=80 | Site name included in the site risk alert. | Deployed to TrialPulseDev |

### `Site__c`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `Activation_Date__c` | Activation Date | Date | required=false | Date the site was activated. | Deployed to TrialPulseDev |

| `Assigned_Monitor__c` | Assigned Monitor | Lookup | required=false; deleteConstraint=SetNull; referenceTo=User; relationshipName=Sites | User assigned to monitor this site; retained from the existing model. | Deployed to TrialPulseDev |

| `Budget_Allocation__c` | Budget Allocation | Currency | precision=18; scale=0; required=false | Budget allocation recorded for this site; retained from the existing model. | Deployed to TrialPulseDev |

| `City__c` | City | Text | length=60; required=false | City where the site is located. | Deployed to TrialPulseDev |

| `Country__c` | Country | Text | length=60; required=false | Country where the site is located. | Deployed to TrialPulseDev |

| `Enrolled_Count__c` | Enrolled Count | Summary | summaryOperation=count; summaryForeignKey=Participant__c.Site__c; summaryFilter=Counts_Toward_Enrollment__c equals true | Count of Participant records that count toward enrollment. | Present in TrialPulseDev; functional testing outstanding |

| `Enrollment_Pct__c` | Enrollment % | Percent | precision=18; scale=2; formula=IF(Enrollment_Target__c > 0, Enrolled_Count__c / Enrollment_Target__c, 0); formulaTreatBlanksAs=BlankAsZero | Percentage of the site's enrollment target that has been enrolled. | Present in TrialPulseDev; functional testing outstanding |

| `Enrollment_Target__c` | Enrollment Target | Number | precision=5; scale=0; required=true; externalId=false; unique=false | Target number of participants to enroll at the site. | Deployed to TrialPulseDev |

| `Expected_Enrolled__c` | Expected Enrolled | Number | precision=8; scale=2; required=false | Expected enrolled participant count for the site. | Deployed to TrialPulseDev |

| `PI_Count__c` | Principal Investigator Count | Summary | summaryOperation=count; summaryForeignKey=Site_Investigator__c.Site__c; summaryFilter=Role__c equals Principal | Count of Site Investigator records with the Principal role. | Present in TrialPulseDev; functional testing outstanding |

| `Risk_Evaluated_On__c` | Risk Evaluated On | DateTime | required=false | Date and time the site's risk was evaluated. | Deployed to TrialPulseDev |

| `Risk_Status__c` | Risk Status | Picklist | required=false; restricted=true; values=Not Evaluated, On Track, At Risk | Risk evaluation status for the site. | Deployed to TrialPulseDev |

| `Screened_Count__c` | Screened Count | Summary | summaryOperation=count; summaryForeignKey=Participant__c.Site__c | Count of Participant records related to this site. | Deployed to TrialPulseDev |

| `Site_Code__c` | Site Code | Text | length=10; required=true; externalId=true; unique=true; caseSensitive=false | Unique code used to identify the site. | Deployed to TrialPulseDev |

| `Status__c` | Status | Picklist | required=true; restricted=true; values=Identified, Selected, Activated, Closed | Current status of the site. | Deployed to TrialPulseDev |

| `Trial__c` | Trial | MasterDetail | reparentableMasterDetail=false; relationshipOrder=0; writeRequiresMasterRead=false; referenceTo=Trial__c; relationshipName=Sites | Trial that owns this site; reparenting is disabled. | Deployed to TrialPulseDev |

### `Status_Transition__mdt`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `From_Status__c` | From Status | Text | length=40 | Participant status from which the configured transition is allowed. | Deployed to TrialPulseDev |

| `To_Status__c` | To Status | Text | length=40 | Participant status to which the configured transition is allowed. | Deployed to TrialPulseDev |

### `Trial__c`

| Field API name | Label | Type | Properties | Description | Org status |
| -------------- | ----- | ---- | ---------- | ----------- | ---------- |

| `Enforce_Enrollment_Cap__c` | Enforce Enrollment Cap | Checkbox | defaultValue=true | Indicates whether Apex enforces this trial enrollment cap; default is true. | Deployed to TrialPulseDev |

| `Enrollment_End_Date__c` | Enrollment End Date | Date | required=true | Last date of the trial enrollment period. | Deployed to TrialPulseDev |

| `Enrollment_Start_Date__c` | Enrollment Start Date | Date | required=true | First date of the trial enrollment period. | Deployed to TrialPulseDev |

| `Enrollment_Window_days__c` | Enrollment Window (days) | Number | precision=18; scale=0; required=true; externalId=false; unique=false | Retained legacy enrollment-window field from the existing TrialPulse model. | Deployed to TrialPulseDev |

| `Phase__c` | Phase | Picklist | required=false; values=Phase I, Phase II, Phase III, Phase IV, Not Applicable | Retained legacy trial phase field from the existing TrialPulse model. | Deployed to TrialPulseDev |

| `Protocol_Number__c` | Protocol Number | Text | length=30; required=true; externalId=true; unique=true; caseSensitive=false | Unique required external ID used to identify the trial for upsert. | Deployed to TrialPulseDev |

| `Sponsor_Name__c` | Sponsor Name | Text | length=80; required=false | Fictional sponsor name associated with the trial. | Deployed to TrialPulseDev |

| `Status__c` | Status | Picklist | required=false; restricted=true; values=Planned, Recruiting, Active - Not Recruiting, Completed, Terminated | Current trial lifecycle status. | Deployed to TrialPulseDev |

| `Target_Enrollment__c` | Target Enrollment | Number | precision=6; scale=0; required=true; externalId=false; unique=false | Maximum enrollment target used as the trial cap. | Deployed to TrialPulseDev |

## Additional validation rule

| Component API name                                | Metadata type  | Status                                                   | Dependency                                            |
| ------------------------------------------------- | -------------- | -------------------------------------------------------- | ----------------------------------------------------- |
| `Site__c.Activated_Site_Requires_Activation_Date` | ValidationRule | Present in TrialPulseDev; functional testing outstanding | Formula references PI_Count__c, which is now present. |
