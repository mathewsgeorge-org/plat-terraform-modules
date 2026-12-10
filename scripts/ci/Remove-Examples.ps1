# Recover only exact example resource groups recorded in validated private ledgers.
# Expired-ledger mode verifies run completion; native integration-test resources are excluded.

[CmdletBinding()]
param(
    [ValidatePattern('^\d+-\d+$')][string] $RunIdentity,
    [ValidateSet('virtual-network', 'storage-account', 'resource-group')][string] $Module,
    [switch] $Expired,
    [switch] $FailIfRecoveryNeeded
)

. (Join-Path $PSScriptRoot 'Common.ps1')
if ([bool]$RunIdentity -eq [bool]$Expired) { throw 'Select exactly one run identity or expired-ledger mode.' }
$prefix = "ledgers/$($env:GITHUB_REPOSITORY)/"
$listPrefix = if ($RunIdentity) { "$prefix$RunIdentity/" } else { $prefix }
$blobs = @(Invoke-CiAzureJson @(
    'storage', 'blob', 'list', '--account-name', $env:CI_STATE_ACCOUNT,
    '--container-name', $env:CI_STATE_CONTAINER, '--prefix', $listPrefix,
    # Keep the unlimited-results wildcard attached to its flag to avoid native filename globbing.
    '--num-results=*', '--auth-mode', 'login'
))
$recovered = 0
foreach ($blob in $blobs) {
    if ($RunIdentity -and -not $blob.name.StartsWith("$prefix$RunIdentity/")) { continue }
    if ($Module -and -not $blob.name.EndsWith("/$Module.json", [System.StringComparison]::Ordinal)) { continue }
    $path = Join-Path (Get-CiTemporaryRoot) "cleanup-$([guid]::NewGuid().ToString('N')).json"
    Invoke-CiCommand az @(
        'storage', 'blob', 'download', '--account-name', $env:CI_STATE_ACCOUNT,
        '--container-name', $env:CI_STATE_CONTAINER, '--name', $blob.name, '--file', $path,
        '--auth-mode', 'login', '--only-show-errors', '--output', 'none'
    )
    $ledger = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
    Assert-CiLedger $ledger $blob.name
    if ($Expired) {
        if ([datetimeoffset]::Parse($ledger.expires_at) -gt [datetimeoffset]::UtcNow) { continue }
        $run = ($ledger.run_identity -split '-')[0]
        if (-not $env:GH_TOKEN) { throw 'GH_TOKEN is required to verify that an expired deployment is not still active.' }
        $uri = "https://api.github.com/repos/$($env:GITHUB_REPOSITORY)/actions/runs/$run"
        $githubRun = Invoke-RestMethod -Uri $uri -Headers @{
            Authorization = "Bearer $env:GH_TOKEN"
            Accept        = 'application/vnd.github+json'
        }
        if ($githubRun.status -ne 'completed') {
            Write-CiSummary "Skipping active GitHub run $run."
            continue
        }
    }
    foreach ($id in $ledger.resource_groups) {
        $exists = Invoke-CiAzureJson @('group', 'exists', '--name', ($id -split '/')[-1], '--subscription', $env:ARM_SUBSCRIPTION_ID)
        if ($exists -eq $false) { continue }
        if ($ledger.phase -in @('destroyed', 'recovered')) {
            throw 'A previously deleted resource group now exists again; refusing to delete a potentially unrelated replacement.'
        }
        Write-CiSummary "Recovering the exact recorded example resource group: $id."
        Invoke-CiCommand az @(
            'group', 'delete', '--name', ($id -split '/')[-1], '--subscription', $env:ARM_SUBSCRIPTION_ID,
            '--yes', '--no-wait', '--only-show-errors'
        )
        $deadline = [datetimeoffset]::UtcNow.AddMinutes(20)
        do {
            Start-Sleep -Seconds 15
            $exists = Invoke-CiAzureJson @('group', 'exists', '--name', ($id -split '/')[-1], '--subscription', $env:ARM_SUBSCRIPTION_ID)
            if ($exists -eq $false) { break }
        } while ([datetimeoffset]::UtcNow -lt $deadline)
        if ($exists -ne $false) { throw "Timed out verifying deletion of $id." }
        $recovered++
    }
    if ($ledger.phase -notin @('destroyed', 'recovered')) {
        $ledger.phase = 'recovered'
        Write-CiLedger $ledger
    }
}
Write-CiSummary "Example cleanup verified; $recovered resource group(s) required recovery. Native integration-test resources are outside this cleanup scope."
if ($FailIfRecoveryNeeded -and $recovered -gt 0) { throw 'Resources required fallback cleanup; the normal teardown was not successful.' }
