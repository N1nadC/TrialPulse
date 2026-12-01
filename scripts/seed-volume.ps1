

param(
    [string]$TargetOrg,
    [string]$ExpectedOrgId,
    [switch]$Execute
)


$ErrorActionPreference = "Stop"

[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$OutputEncoding = [System.Text.UTF8Encoding]::new($false)

$RepoRoot = Split-Path $PSScriptRoot -Parent
$DataPath = Join-Path $RepoRoot "data\volume"

$RunDirectory = Join-Path $env:TEMP `
    ("TrialPulse-volume-" + [guid]::NewGuid().ToString("N"))

New-Item -ItemType Directory -Path $RunDirectory |
    Out-Null

Write-Host "===== VOLUME DATASET PREFLIGHT ====="

# Efficient CSV verification and enrollment initialization.

@'
import csv
import sys
from pathlib import Path

base = Path(sys.argv[1])
output = Path(sys.argv[2])

files = {
    "01_trials_cap_disabled.csv": 11,
    "02_sites_pass1_selected.csv": 500,
    "03_investigators.csv": 120,
    "04_site_investigators.csv": 620,
    "05_sites_pass2_activation.csv": 500,
    "06_participants.csv": 50000,
    "07_protocol_deviations.csv": 5000,
    "08_trials_cap_restored.csv": 11,
}

for name, expected in files.items():
    with (base / name).open(encoding="utf-8", newline="") as f:
        actual = sum(1 for _ in csv.DictReader(f))

    if actual != expected:
        raise ValueError(f"{name}: expected {expected}, got {actual}")

    print(f"PASS: {name} ({actual} rows)")

statuses = {"Enrolled", "Withdrawn", "Completed"}
counted = 0
total = 0

with (base / "06_participants.csv").open(
    encoding="utf-8", newline=""
) as source:
    reader = csv.DictReader(source)

    headers = reader.fieldnames + ["Counts_Toward_Enrollment__c"]

    with (output / "06_participants_prepared.csv").open(
        "w", encoding="utf-8", newline=""
    ) as destination:

        writer = csv.DictWriter(
            destination,
            fieldnames=headers,
            lineterminator="\n"
        )
        writer.writeheader()

        for row in reader:
            counts = row["Status__c"] in statuses
            row["Counts_Toward_Enrollment__c"] = str(counts).lower()

            total += 1
            counted += int(counts)

            writer.writerow(row)

if total != 50000 or counted != 35000:
    raise ValueError("Enrollment initialization failed.")

print(f"PASS: Participants prepared: {total}")
print(f"PASS: Enrollment flags initialized: {counted}")
'@ | python - $DataPath $RunDirectory

if ($LASTEXITCODE -ne 0) {
    throw "Volume dataset preflight failed."
}

function New-VolumeStep {
    param(
        [string]$Object,
        [string]$File,
        [string]$ExternalId,
        [int]$Rows
    )

    [PSCustomObject]@{
        Object     = $Object
        File       = $File
        ExternalId = $ExternalId
        Rows       = $Rows
    }
}

$UpsertPlan = @(
    New-VolumeStep "Trial__c" `
        (Join-Path $DataPath "01_trials_cap_disabled.csv") `
        "Protocol_Number__c" 11

    New-VolumeStep "Site__c" `
        (Join-Path $DataPath "02_sites_pass1_selected.csv") `
        "Site_Code__c" 500

    New-VolumeStep "Investigator__c" `
        (Join-Path $DataPath "03_investigators.csv") `
        "Investigator_Code__c" 120

    New-VolumeStep "Site_Investigator__c" `
        (Join-Path $DataPath "04_site_investigators.csv") `
        "External_Id__c" 620

    New-VolumeStep "Site__c" `
        (Join-Path $DataPath "05_sites_pass2_activation.csv") `
        "Site_Code__c" 500

    New-VolumeStep "Participant__c" `
        (Join-Path $RunDirectory "06_participants_prepared.csv") `
        "External_Id__c" 50000

    New-VolumeStep "Protocol_Deviation__c" `
        (Join-Path $DataPath "07_protocol_deviations.csv") `
        "External_Id__c" 5000

    New-VolumeStep "Trial__c" `
        (Join-Path $DataPath "08_trials_cap_restored.csv") `
        "Protocol_Number__c" 11
)

Write-Host "`n===== VOLUME UPSERT PLAN ====="

$UpsertPlan |
    Select-Object Object, ExternalId, Rows |
    Format-Table -AutoSize

Write-Host "Working directory: $RunDirectory"
Write-Host "ALL VOLUME PREFLIGHT CHECKS PASSED."

# ===== TARGET ORG PROTECTION =====

if (-not $Execute) {
    Write-Host "PREVIEW MODE."
    Write-Host "No Salesforce records modified."
    return
}

if (-not $TargetOrg -or -not $ExpectedOrgId) {
    throw "Execution requires TargetOrg and ExpectedOrgId."
}

if ($TargetOrg -eq "MyDevOrg") {
    throw "Deployment to the protected Dev Hub is prohibited."
}

$orgList = sf org list --json | ConvertFrom-Json

if ($LASTEXITCODE -ne 0 -or $orgList.status -ne 0) {
    throw "Unable to verify Salesforce organizations."
}

$target = @($orgList.result.scratchOrgs | Where-Object {
    $_.alias -eq $TargetOrg
})

if ($target.Count -ne 1) {
    throw "Target must be an explicitly identified scratch org."
}

if ($target[0].orgId -cne $ExpectedOrgId) {
    throw "Target organization ID mismatch."
}

if ($target[0].orgId -clike "00D9H000003qlPL*") {
    throw "The small dataset scratch org is protected."
}

$TargetUsername = $target[0].username

Write-Host "Verified scratch org: $TargetOrg"
Write-Host "Organization ID: $ExpectedOrgId"

# ===== EMPTY DATABASE PROTECTION =====

$Objects = @(
    "Trial__c",
    "Site__c",
    "Investigator__c",
    "Site_Investigator__c",
    "Participant__c",
    "Protocol_Deviation__c",
    "Error_Log__c"
)

foreach ($object in $Objects) {

    $response = sf data query `
        --query "SELECT Id FROM $object LIMIT 1" `
        --target-org $TargetUsername `
        --json | ConvertFrom-Json

    if ($LASTEXITCODE -ne 0 -or $response.status -ne 0) {
        throw "Preflight query failed: $object"
    }

    if ($response.result.totalSize -ne 0) {
        throw "Target is not empty: $object"
    }

    Write-Host "PASS: $object is empty."
}

# ===== BULK API EXECUTION =====

function Invoke-VolumeUpsertStep {
    param($Step)

    Write-Host "`nLoading $($Step.Object): $($Step.Rows) rows"

    $raw = sf data upsert bulk `
        --sobject $Step.Object `
        --file $Step.File `
        --external-id $Step.ExternalId `
        --target-org $TargetUsername `
        --line-ending LF `
        --wait 30 `
        --json

    $exitCode = $LASTEXITCODE

    $logFile = Join-Path $RunDirectory `
        ([IO.Path]::GetFileNameWithoutExtension($Step.File) + ".json")

    [IO.File]::WriteAllText(
        $logFile,
        ($raw -join "`n"),
        [System.Text.UTF8Encoding]::new($false)
    )

    if ($exitCode -ne 0) {
        throw "Bulk operation failed or did not finish. Inspect $logFile"
    }

    $response = ($raw -join "`n") | ConvertFrom-Json
    $job = $response.result

    if ($job.jobInfo) {
        $job = $job.jobInfo
    }

    if (
        $response.status -ne 0 -or
        $job.state -ne "JobComplete" -or
        $null -eq $job.numberRecordsFailed -or
        $null -eq $job.numberRecordsProcessed -or
        $job.numberRecordsFailed -ne 0 -or
        $job.numberRecordsProcessed -ne $Step.Rows
    ) {
        throw "Bulk job verification failed. Inspect $logFile"
    }

    Write-Host "PASS: $($Step.Rows) records processed."
}

Write-Host "`n===== VOLUME DATA LOADING ====="

try {
    foreach ($step in $UpsertPlan) {
        Invoke-VolumeUpsertStep -Step $step
    }

    Write-Host "ALL EIGHT VOLUME LOADING OPERATIONS COMPLETED."
    Write-Host "VOLUME SEED EXECUTION PASSED."
}
catch {
    Write-Warning "Volume loading stopped."
    Write-Warning "Inspect job results and enrollment cap flags."
    Write-Warning "Do not retry until the database state is verified."
    Write-Warning "Job logs: $RunDirectory"
    throw
}
