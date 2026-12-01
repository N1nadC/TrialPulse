
param(
    [Parameter(Mandatory = $true)]
    [string]$DevHub,

    [ValidateRange(1, 30)]
    [int]$DurationDays = 7,

    [switch]$SkipSeed
)


$ErrorActionPreference = "Stop"

$alias = "TrialPulse-setup-" + ([guid]::NewGuid().ToString("N").Substring(0, 8))

Push-Location (Join-Path $PSScriptRoot "..")

try {
    Write-Host "Creating scratch org: $alias"

    sf org create scratch `
        --target-dev-hub $DevHub `
        --definition-file config/project-scratch-def.json `
        --alias $alias `
        --duration-days $DurationDays `
        --wait 30

    if ($LASTEXITCODE -ne 0) {
        throw "Scratch org creation failed."
    }

    $orgs = sf org list --all --json | ConvertFrom-Json

    if ($LASTEXITCODE -ne 0 -or $orgs.status -ne 0) {
        throw "Unable to verify scratch org."
    }

    $scratch = @($orgs.result.scratchOrgs |
        Where-Object {
            $_.alias -eq $alias -and $_.status -eq "Active"
        })

    if ($scratch.Count -ne 1 -or !$scratch[0].username) {
        throw "Scratch org verification failed."
    }

    $target = $scratch[0].username

    Write-Host "Deploying TrialPulse metadata..."

    $deployment = sf project deploy start `
        --source-dir force-app `
        --target-org $target `
        --wait 30 `
        --json | ConvertFrom-Json

    if ($LASTEXITCODE -ne 0 -or
        $deployment.result.status -ne "Succeeded") {
        throw "Metadata deployment failed or did not finish."
    }

    Write-Host "Assigning permission set..."

    sf org assign permset `
        --name TP_Site_Manager `
        --target-org $target

    if ($LASTEXITCODE -ne 0) {
        throw "Permission set assignment failed."
    }


Write-Host "Metadata setup completed."
Write-Host "Scratch org alias: $alias"

if ($SkipSeed) {
    Write-Host "Synthetic data loading: Skipped."
}
else {
    Write-Host "`nLoading small synthetic dataset..."

    & (Join-Path $PSScriptRoot "seed-small.ps1") `
        -TargetOrg $alias `
        -Execute

    Write-Host "Synthetic data loading completed."
}

Write-Host "`nTRIALPULSE SETUP COMPLETED SUCCESSFULLY."
Write-Host "Scratch org alias: $alias"

}
finally {
    Pop-Location
}
