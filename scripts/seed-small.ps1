

param(
    [Parameter(Mandatory = $true)]
    [string]$TargetOrg,

    [switch]$Execute
)


$ErrorActionPreference = "Stop"

# Configure UTF-8 encoding for Salesforce CLI output.
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$RepoRoot = Split-Path $PSScriptRoot -Parent
$DataPath = Join-Path $RepoRoot "data\small"

Write-Host "===== TRIALPULSE SEED PREFLIGHT ====="

# Protect the permanent Dev Hub.
if ($TargetOrg -eq "MyDevOrg") {
    throw "Data loading into MyDevOrg is prohibited."
}

# Verify the target is a scratch org.
$orgJson = sf org list --json

if ($LASTEXITCODE -ne 0) {
    throw "Unable to verify Salesforce orgs."
}

$orgList = ($orgJson -join "`n") | ConvertFrom-Json

$target = @($orgList.result.scratchOrgs |
    Where-Object {
        $_.alias -eq $TargetOrg -or
        $_.username -eq $TargetOrg
    })

if ($target.Count -ne 1) {
    throw "Target must be an available scratch org."
}

Write-Host "PASS: Target scratch org verified"

# Verify required CSV files and row counts.
$ExpectedFiles = [ordered]@{
    "01_trials_cap_disabled.csv" = 2
    "02_sites_pass1_selected.csv" = 10
    "03_investigators.csv" = 12
    "04_site_investigators.csv" = 14
    "05_sites_pass2_activation.csv" = 10
    "06_participants.csv" = 300
    "07_protocol_deviations.csv" = 20
    "08_trials_cap_restored.csv" = 2
}

foreach ($file in $ExpectedFiles.Keys) {
    $path = Join-Path $DataPath $file

    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Missing CSV: $file"
    }

    $rows = @(Import-Csv -LiteralPath $path)

    if ($rows.Count -ne $ExpectedFiles[$file]) {
        throw "Unexpected record count: $file"
    }

    Write-Host "PASS: $file ($($rows.Count) rows)"
}

Write-Host "`nALL PREFLIGHT CHECKS PASSED"
Write-Host "No Salesforce records modified."


# ===== 01: TRIAL UPSERT =====

$TrialFile = Join-Path $DataPath "01_trials_cap_disabled.csv"
$TrialRows = @(Import-Csv -LiteralPath $TrialFile)

foreach ($row in $TrialRows) {
    if ($row.Enforce_Enrollment_Cap__c -ne "false") {
        throw "Enrollment cap must be disabled for initial loading."
    }
}

function New-SeedUpsertStep {
    param(
        [string]$Object,
        [string]$File,
        [string]$ExternalId
    )

    [PSCustomObject]@{
        Object     = $Object
        File       = Join-Path $DataPath $File
        ExternalId = $ExternalId
        Arguments  = @(
            "data", "upsert", "bulk",
            "--sobject", $Object,
            "--file", (Join-Path $DataPath $File),
            "--external-id", $ExternalId,
            "--target-org", $target[0].username,
            "--line-ending", "LF",
            "--wait", "10",
            "--json"
        )
    }
}

$UpsertPlan = @(
    New-SeedUpsertStep `
        -Object "Trial__c" `
        -File "01_trials_cap_disabled.csv" `
        -ExternalId "Protocol_Number__c"
)

Write-Host "`n===== UPSERT PLAN ====="

$UpsertPlan | Select-Object Object, ExternalId, File |
    Format-Table -AutoSize

Write-Host "PASS: Trial upsert prepared."
Write-Host "No Salesforce records modified."


# ===== 02: SITE FIRST-PASS UPSERT =====

$SiteFile = Join-Path $DataPath "02_sites_pass1_selected.csv"
$SiteRows = @(Import-Csv -LiteralPath $SiteFile)

foreach ($row in $SiteRows) {
    if ($row.Status__c -ne "Selected") {
        throw "Sites must initially be loaded as Selected."
    }

    if (-not $row.'Trial__r.Protocol_Number__c') {
        throw "Missing parent Trial external ID."
    }
}

$UpsertPlan += New-SeedUpsertStep `
    -Object "Site__c" `
    -File "02_sites_pass1_selected.csv" `
    -ExternalId "Site_Code__c"

Write-Host "`n===== UPDATED UPSERT PLAN ====="

$UpsertPlan |
    Select-Object Object, ExternalId, File |
    Format-Table -AutoSize

Write-Host "PASS: Site first-pass upsert prepared."
Write-Host "No Salesforce records modified."


# ===== 03 & 04: INVESTIGATOR AND JUNCTION UPSERT =====

$InvestigatorFile = Join-Path $DataPath "03_investigators.csv"
$LinkFile = Join-Path $DataPath "04_site_investigators.csv"

$InvestigatorRows = @(Import-Csv -LiteralPath $InvestigatorFile)
$LinkRows = @(Import-Csv -LiteralPath $LinkFile)

$InvestigatorCodes = @($InvestigatorRows.Investigator_Code__c)
$SiteCodes = @($SiteRows.Site_Code__c)

foreach ($row in $LinkRows) {
    if ($row.'Site__r.Site_Code__c' -notin $SiteCodes) {
        throw "Invalid Site relationship."
    }

    if ($row.'Investigator__r.Investigator_Code__c' -notin $InvestigatorCodes) {
        throw "Invalid Investigator relationship."
    }
}

foreach ($code in $SiteCodes) {
    $principals = @($LinkRows | Where-Object {
        $_.'Site__r.Site_Code__c' -eq $code -and
        $_.Role__c -eq "Principal"
    })

    if ($principals.Count -ne 1) {
        throw "Site $code must have exactly one Principal Investigator in this dataset."
    }
}

$UpsertPlan += New-SeedUpsertStep `
    -Object "Investigator__c" `
    -File "03_investigators.csv" `
    -ExternalId "Investigator_Code__c"

$UpsertPlan += New-SeedUpsertStep `
    -Object "Site_Investigator__c" `
    -File "04_site_investigators.csv" `
    -ExternalId "External_Id__c"

Write-Host "`n===== UPDATED UPSERT PLAN ====="

$UpsertPlan |
    Select-Object Object, ExternalId, File |
    Format-Table -AutoSize

Write-Host "PASS: Investigator upsert prepared."
Write-Host "PASS: Junction upsert prepared."
Write-Host "PASS: All sites have one Principal Investigator."
Write-Host "No Salesforce records modified."


# ===== 05: SITE ACTIVATION UPSERT =====

$ActivationFile = Join-Path $DataPath "05_sites_pass2_activation.csv"
$ActivationRows = @(Import-Csv -LiteralPath $ActivationFile)

foreach ($row in $ActivationRows) {
    if ($row.Site_Code__c -notin $SiteCodes) {
        throw "Unknown Site external ID."
    }

    if ($row.Status__c -ne "Activated") {
        throw "Invalid Site activation status."
    }

    if (-not $row.Activation_Date__c) {
        throw "Missing activation date."
    }

    $principal = @($LinkRows | Where-Object {
        $_.'Site__r.Site_Code__c' -eq $row.Site_Code__c -and
        $_.Role__c -eq "Principal"
    })

    if ($principal.Count -ne 1) {
        throw "Site activation requires a Principal Investigator."
    }
}

$UpsertPlan += New-SeedUpsertStep `
    -Object "Site__c" `
    -File "05_sites_pass2_activation.csv" `
    -ExternalId "Site_Code__c"

Write-Host "`n===== UPDATED UPSERT PLAN ====="

$UpsertPlan |
    Select-Object Object, ExternalId, File |
    Format-Table -AutoSize

Write-Host "PASS: Site activation upsert prepared."
Write-Host "PASS: All activation prerequisites verified locally."
Write-Host "No Salesforce records modified."



# ===== 06: PARTICIPANT UPSERT =====

$ParticipantFile = Join-Path $DataPath "06_participants.csv"
$ParticipantRows = @(Import-Csv -LiteralPath $ParticipantFile)

$EnrollmentStatuses = @(
    "Enrolled",
    "Withdrawn",
    "Completed"
)

$EnrollmentCount = 0

foreach ($row in $ParticipantRows) {
    if ($row.'Site__r.Site_Code__c' -notin $SiteCodes) {
        throw "Invalid Participant Site relationship."
    }

    $counts = $row.Status__c -in $EnrollmentStatuses

    if ($counts) {
        $EnrollmentCount++
    }

    $row | Add-Member `
        -NotePropertyName "Counts_Toward_Enrollment__c" `
        -NotePropertyValue ($counts.ToString().ToLower()) `
        -Force
}

if ($EnrollmentCount -ne 210) {
    throw "Unexpected enrollment count: $EnrollmentCount"
}

$UpsertPlan += New-SeedUpsertStep `
    -Object "Participant__c" `
    -File "06_participants.csv" `
    -ExternalId "External_Id__c"

Write-Host "`n===== PARTICIPANT INITIALIZATION ====="

$ParticipantRows |
    Group-Object Status__c, Counts_Toward_Enrollment__c |
    Select-Object Name, Count |
    Format-Table -AutoSize

Write-Host "Total participants: $($ParticipantRows.Count)"
Write-Host "Counts toward enrollment: $EnrollmentCount"
Write-Host "PASS: Participant upsert prepared."
Write-Host "No Salesforce records modified."


# ===== 07: PROTOCOL DEVIATION UPSERT =====

$DeviationFile = Join-Path $DataPath "07_protocol_deviations.csv"
$DeviationRows = @(Import-Csv -LiteralPath $DeviationFile)

$ParticipantSiteMap = @{}

foreach ($row in $ParticipantRows) {
    $ParticipantSiteMap[$row.External_Id__c] = $row.'Site__r.Site_Code__c'
}

foreach ($row in $DeviationRows) {

    if ($row.'Site__r.Site_Code__c' -notin $SiteCodes) {
        throw "Invalid Protocol Deviation Site relationship."
    }

    $participantId = $row.'Participant__r.External_Id__c'

    if ($participantId) {

        if (-not $ParticipantSiteMap.ContainsKey($participantId)) {
            throw "Unknown Participant external ID."
        }

        if ($ParticipantSiteMap[$participantId] -ne $row.'Site__r.Site_Code__c') {
            throw "Participant and Deviation belong to different sites."
        }
    }

    if (
        $row.Severity__c -in @("Major", "Critical") -and
        $row.Status__c -eq "Closed" -and
        $row.Approval_Status__c -ne "Approved"
    ) {
        throw "Closed Major or Critical deviation requires approval."
    }
}

$UpsertPlan += New-SeedUpsertStep `
    -Object "Protocol_Deviation__c" `
    -File "07_protocol_deviations.csv" `
    -ExternalId "External_Id__c"

Write-Host "`n===== PROTOCOL DEVIATION VERIFICATION ====="

$DeviationRows |
    Group-Object Severity__c |
    Select-Object Name, Count |
    Format-Table -AutoSize

Write-Host "Total deviations: $($DeviationRows.Count)"
Write-Host "PASS: Deviation relationships verified."
Write-Host "PASS: Deviation approval rules verified."
Write-Host "PASS: Protocol Deviation upsert prepared."
Write-Host "No Salesforce records modified."


# ===== 08: ENROLLMENT CAP RESTORATION =====

$CapFile = Join-Path $DataPath "08_trials_cap_restored.csv"
$CapRows = @(Import-Csv -LiteralPath $CapFile)

foreach ($row in $CapRows) {
    if ($row.Enforce_Enrollment_Cap__c -ne "true") {
        throw "Enrollment cap must be restored."
    }
}

$InitialTrialIds = @($TrialRows.Protocol_Number__c | Sort-Object)
$RestoreTrialIds = @($CapRows.Protocol_Number__c | Sort-Object)

if (Compare-Object $InitialTrialIds $RestoreTrialIds) {
    throw "Cap restoration Trial IDs do not match."
}

$UpsertPlan += New-SeedUpsertStep `
    -Object "Trial__c" `
    -File "08_trials_cap_restored.csv" `
    -ExternalId "Protocol_Number__c"

# ===== TEMPORARY PARTICIPANT CSV =====

$RunDirectory = Join-Path $env:TEMP `
    ("TrialPulse-seed-" + [guid]::NewGuid().ToString("N"))

New-Item -ItemType Directory -Path $RunDirectory |
    Out-Null

$PreparedParticipantFile = Join-Path `
    $RunDirectory "06_participants_prepared.csv"

$CsvLines = @($ParticipantRows |
    ConvertTo-Csv -NoTypeInformation)

[System.IO.File]::WriteAllText(
    $PreparedParticipantFile,
    (($CsvLines -join "`n") + "`n"),
    [System.Text.UTF8Encoding]::new($false)
)

$PreparedRows = @(Import-Csv -LiteralPath $PreparedParticipantFile)

if (
    $PreparedRows.Count -ne 300 -or
    @($PreparedRows | Where-Object {
        $_.Counts_Toward_Enrollment__c -eq "true"
    }).Count -ne 210
) {
    throw "Prepared Participant CSV failed verification."
}

$ParticipantStep = $UpsertPlan |
    Where-Object { $_.Object -eq "Participant__c" }

$ParticipantStep.File = $PreparedParticipantFile

$FileIndex = [array]::IndexOf(
    $ParticipantStep.Arguments, "--file"
) + 1

$ParticipantStep.Arguments[$FileIndex] = $PreparedParticipantFile

# ===== BULK JOB EXECUTION FUNCTION =====

function Invoke-SeedUpsertStep {
    param($Step)

    $ExpectedCount = @(Import-Csv -LiteralPath $Step.File).Count
    $CliArgs = $Step.Arguments

    Write-Host "Loading $($Step.Object)..."

    $Raw = & sf @CliArgs
    $ExitCode = $LASTEXITCODE

    $LogFile = Join-Path $RunDirectory `
        ([IO.Path]::GetFileNameWithoutExtension($Step.File) + ".json")

    ($Raw -join "`n") |
        Set-Content -LiteralPath $LogFile -Encoding UTF8

    if ($ExitCode -ne 0) {
        throw "Bulk command failed. Inspect $LogFile"
    }

    $Response = ($Raw -join "`n") | ConvertFrom-Json
    $Job = $Response.result

    if ($Job.jobInfo) {
        $Job = $Job.jobInfo
    }

    if (
        $Response.status -ne 0 -or
        $Job.state -ne "JobComplete" -or
        $null -eq $Job.numberRecordsFailed -or
        $null -eq $Job.numberRecordsProcessed -or
        $Job.numberRecordsFailed -ne 0 -or
        $Job.numberRecordsProcessed -ne $ExpectedCount
    ) {
        throw "Bulk job not verified as successful. Inspect $LogFile"
    }

    Write-Host "PASS: $ExpectedCount records processed."
}

# ===== FINAL PREVIEW =====

if ($UpsertPlan.Count -ne 8) {
    throw "Incomplete loading plan."
}

Write-Host "`n===== FINAL LOADING PLAN ====="

$UpsertPlan |
    Select-Object Object, ExternalId, File |
    Format-Table -AutoSize

Write-Host "PASS: Participant loading CSV prepared."
Write-Host "PASS: Enrollment cap restoration prepared."
Write-Host "PASS: Bulk job failure handling configured."
Write-Host "Working directory: $RunDirectory"
Write-Host "ALL EIGHT LOADING STEPS PREPARED."
Write-Host "No Salesforce records modified."


# ===== DATABASE STATE VERIFICATION =====

$ExpectedObjects = [ordered]@{
    "Trial__c"              = 2
    "Site__c"               = 10
    "Investigator__c"       = 12
    "Site_Investigator__c"  = 14
    "Participant__c"        = 300
    "Protocol_Deviation__c" = 20
    "Error_Log__c"          = 0
}

$ActualCounts = [ordered]@{}

foreach ($object in $ExpectedObjects.Keys) {

    $response = sf data query `
        --query "SELECT COUNT(Id) RecordCount FROM $object" `
        --target-org $target[0].username `
        --json | ConvertFrom-Json

    if (
        $LASTEXITCODE -ne 0 -or
        $response.status -ne 0 -or
        $null -eq $response.result.records[0].RecordCount
    ) {
        throw "Database verification failed: $object"
    }

    $ActualCounts[$object] = [int]$response.result.records[0].RecordCount
}

$IsEmpty = $true
$CountsMatch = $true

foreach ($object in $ExpectedObjects.Keys) {

    if ($ActualCounts[$object] -ne 0) {
        $IsEmpty = $false
    }

    if ($ActualCounts[$object] -ne $ExpectedObjects[$object]) {
        $CountsMatch = $false
    }
}

Write-Host "`n===== DATABASE STATE ====="

if ($IsEmpty) {
    $SeedMode = "InitialLoad"
}
elseif ($CountsMatch) {
    $SeedMode = "VerifyExisting"
}
else {
    throw "Partial or unexpected dataset detected. Loading blocked."
}

Write-Host "Seed mode: $SeedMode"
Write-Host "Total records: $(($ActualCounts.Values | Measure-Object -Sum).Sum)"
Write-Host "PASS: Database state classified."
Write-Host "No Salesforce records modified."


# ===== BUSINESS DATA VERIFICATION =====

function Get-SeedFieldValue {
    param($Record, [string]$Field)

    $value = $Record

    foreach ($part in $Field.Split(".")) {
        if ($null -eq $value) {
            return $null
        }

        $property = $value.PSObject.Properties[$part]

        if ($null -eq $property) {
            throw "Missing queried field: $Field"
        }

        $value = $property.Value
    }

    return $value
}

function Test-SeedBusinessData {

    $ExpectedTrials = @(Import-Csv -LiteralPath $TrialFile -Encoding UTF8)
    $ExpectedSites = @(Import-Csv -LiteralPath $SiteFile -Encoding UTF8)

    foreach ($row in $ExpectedTrials) {
        $row.Enforce_Enrollment_Cap__c = "true"
    }

    foreach ($row in $ExpectedSites) {
        $activation = $ActivationRows | Where-Object {
            $_.Site_Code__c -eq $row.Site_Code__c
        }

        $row.Status__c = $activation.Status__c

        $row | Add-Member `
            -NotePropertyName "Activation_Date__c" `
            -NotePropertyValue $activation.Activation_Date__c `
            -Force
    }

    $datasets = @(
        @{ Object = "Trial__c"; Key = "Protocol_Number__c"; Rows = $ExpectedTrials }
        @{ Object = "Site__c"; Key = "Site_Code__c"; Rows = $ExpectedSites }
        @{ Object = "Investigator__c"; Key = "Investigator_Code__c"; Rows = $InvestigatorRows }
        @{ Object = "Site_Investigator__c"; Key = "External_Id__c"; Rows = $LinkRows }
        @{ Object = "Participant__c"; Key = "External_Id__c"; Rows = $ParticipantRows }
        @{ Object = "Protocol_Deviation__c"; Key = "External_Id__c"; Rows = $DeviationRows }
    )

    $NumericFields = @(
        "Target_Enrollment__c",
        "Enrollment_Target__c",
        "Enrollment_Window_days__c"
    )

    $BooleanFields = @(
        "Enforce_Enrollment_Cap__c",
        "Active__c",
        "Consent_Obtained__c",
        "Counts_Toward_Enrollment__c"
    )

    foreach ($dataset in $datasets) {

        $object = $dataset.Object
        $key = $dataset.Key
        $expected = @($dataset.Rows)

        $columns = @($expected[0].PSObject.Properties.Name)
        $fields = $columns -join ", "

        $response = sf data query `
            --query "SELECT $fields FROM $object ORDER BY $key" `
            --target-org $target[0].username `
            --json | ConvertFrom-Json

        if ($LASTEXITCODE -ne 0 -or
            $response.status -ne 0 -or
            -not $response.result.done) {
            throw "Business data query failed: $object"
        }

        $actual = @($response.result.records)

        if ($actual.Count -ne $expected.Count) {
            throw "Record count mismatch: $object"
        }

        $actualMap = @{}

        foreach ($record in $actual) {
            $actualMap[$record.$key] = $record
        }

        foreach ($row in $expected) {

            $id = $row.$key

            if (-not $actualMap.ContainsKey($id)) {
                throw "Missing external ID: $object / $id"
            }

            foreach ($column in $columns) {

                $want = [string]$row.$column
                $got = [string](Get-SeedFieldValue `
                    -Record $actualMap[$id] `
                    -Field $column)

                if ($want -eq "" -or $got -eq "") {
                    $equal = $want -ceq $got
                }
                elseif ($column -in $NumericFields) {
                    $equal = [decimal]$want -eq [decimal]$got
                }
                elseif ($column -in $BooleanFields) {
                    $equal = $want.ToLowerInvariant() -eq `
                             $got.ToLowerInvariant()
                }
                else {
                    $equal = $want -ceq $got
                }

                if (-not $equal) {
                    throw "Mismatch: $object / $id / $column. Expected '$want', actual '$got'."
                }
            }
        }

        Write-Host "PASS: $object - $($expected.Count) records match."
    }

    Write-Host "ALL BUSINESS DATA CHECKS PASSED"
}

if ($SeedMode -eq "VerifyExisting") {
    Test-SeedBusinessData
    Write-Host "No Salesforce records modified."
}


# ===== AUTOMATED SEED EXECUTION =====

if ($SeedMode -eq "VerifyExisting") {
    Write-Host "`nDATASET ALREADY EXISTS AND MATCHES."
    Write-Host "No upserts required."
    Write-Host "SEED VERIFICATION COMPLETED."
    return
}

if ($SeedMode -ne "InitialLoad") {
    throw "Unsupported seed mode."
}

if (-not $Execute) {
    Write-Host "Preview mode: use -Execute to load an empty scratch org."
    return
}

Write-Host "`n===== AUTOMATED DATA LOADING ====="

try {
    foreach ($step in $UpsertPlan) {
        Invoke-SeedUpsertStep -Step $step
    }

    Test-SeedBusinessData

    Write-Host "ALL EIGHT LOADING OPERATIONS COMPLETED."
    Write-Host "SEED EXECUTION COMPLETED SUCCESSFULLY."
}
catch {
    Write-Warning "Seed execution stopped."
    Write-Warning "Inspect Bulk API results before retrying."
    Write-Warning "Verify enrollment cap flags."
    Write-Warning "Job logs: $RunDirectory"
    throw
}
