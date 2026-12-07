# Exercise module routing, sanitized reports and cleanup ownership safeguards without Azure deployments.

[CmdletBinding()]
param()

. (Join-Path $PSScriptRoot 'Common.ps1')
$names = @('GITHUB_REPOSITORY', 'ARM_SUBSCRIPTION_ID', 'RUNNER_TEMP', 'GITHUB_STEP_SUMMARY')
$saved = @{}
foreach ($name in $names) { $saved[$name] = [Environment]::GetEnvironmentVariable($name) }
$temporary = Join-Path ([System.IO.Path]::GetTempPath()) "avm-ci-helpers-$([guid]::NewGuid().ToString('N'))"

# Run an operation expected to throw; fail the named safety test if it completes without an error.
function Assert-Rejected {
    param([scriptblock] $Operation, [string] $Name)
    $rejected = $false
    try { & $Operation } catch { $rejected = $true }
    if (-not $rejected) { throw "Safety check did not reject $Name." }
}

try {
    New-Item -ItemType Directory -Path $temporary | Out-Null
    $env:RUNNER_TEMP = $temporary
    $env:GITHUB_STEP_SUMMARY = ''
    $reportPath = Join-Path $temporary 'test.xml'
    foreach ($case in @(
        @{ name = 'passed'; xml = '<testsuite><testcase name="example" classname="suite" /></testsuite>'; exit = 0; rejected = $false }
        @{ name = 'empty'; xml = '<testsuite />'; exit = 0; rejected = $true }
        @{ name = 'failed'; xml = '<testsuite><testcase name="example"><failure>private diagnostic</failure></testcase></testsuite>'; exit = 0; rejected = $true }
        @{ name = 'nonzero-exit'; xml = '<testsuite><testcase name="example" /></testsuite>'; exit = 1; rejected = $true }
    )) {
        Set-Content -LiteralPath $reportPath -Value $case.xml
        $operation = { Write-CiTestReport -Name $case.name -Path $reportPath -ExitCode $case.exit }
        if ($case.rejected) { Assert-Rejected $operation $case.name } else { & $operation }
        $json = Get-Content -LiteralPath (Join-Path $temporary "avm-reports\$($case.name).json") -Raw
        if ($json.Contains('private diagnostic')) { throw 'Sanitized test reports must not contain raw failure diagnostics.' }
    }
    Assert-Rejected {
        Write-CiTestReport -Name missing -Path (Join-Path $temporary 'missing.xml') -ExitCode 1
    } 'missing test report'
    Write-Host 'Test-report checks passed (five cases).'
    foreach ($case in @(
        @{ paths = @('modules/virtual-network/main.tf'); expected = @('virtual-network') }
        @{ paths = @('modules/storage-account/tests/unit/default.tftest.hcl'); expected = @('storage-account') }
        @{ paths = @('modules/virtual-network/main.tf', 'modules/storage-account/main.tf'); expected = @('virtual-network', 'storage-account') }
        @{ paths = @('modules/naming/main.tf'); expected = @('naming', 'virtual-network', 'storage-account') }
        @{ paths = @('scripts/ci/Common.ps1'); expected = @('naming', 'virtual-network', 'storage-account') }
        @{ paths = @('.github/workflows/validate.yml'); expected = @('naming', 'virtual-network', 'storage-account') }
        @{ paths = @('tests/shared.ps1', 'main.tf'); expected = @('naming', 'virtual-network', 'storage-account') }
        @{ paths = @('modules/new-module/main.tf'); expected = @('naming', 'virtual-network', 'storage-account') }
        @{ paths = @('docs/github-actions.md', 'modules/virtual-network/README.md', 'modules/storage-account/docs/usage.txt'); expected = @() }
        @{ paths = @('modules/virtual-network/main.tf', 'modules/storage-account/README.md'); expected = @('virtual-network') }
        @{ paths = @('modules/storage-account/deleted.tf', 'modules/virtual-network/moved.tf', 'modules/storage-account/main.tf'); expected = @('virtual-network', 'storage-account') }
        @{ paths = @(); expected = @() }
    )) {
        $actual = @(Get-CiChangedModules -Paths $case.paths)
        if (($actual -join ',') -cne ($case.expected -join ',')) {
            throw "Incorrect module selection for [$($case.paths -join ', ')]: [$($actual -join ', ')]."
        }
    }
    Write-Host 'Module change-selection tests passed (12 cases).'
    $env:GITHUB_REPOSITORY = 'example/terraform-library'
    $env:ARM_SUBSCRIPTION_ID = '00000000-0000-0000-0000-000000000001'
    $group = "/subscriptions/$env:ARM_SUBSCRIPTION_ID/resourceGroups/rg-example-123"
    $valid = @{
        repository      = $env:GITHUB_REPOSITORY
        subscription_id = $env:ARM_SUBSCRIPTION_ID
        run_identity    = '123-1'
        module          = 'virtual-network'
        commit          = ('a' * 40)
        expires_at      = [datetimeoffset]::UtcNow.AddHours(24).ToString('o')
        resource_groups = @($group)
        verified_absent = $true
        state_key       = "$env:GITHUB_REPOSITORY/examples/123-1/virtual-network.tfstate"
        phase           = 'planned'
    }
    $blob = Get-CiLedgerBlob -RunIdentity '123-1' -Module 'virtual-network'
    Assert-CiLedger $valid $blob
    foreach ($case in @(
        @{ field = 'repository'; value = 'other/repository' }
        @{ field = 'subscription_id'; value = '00000000-0000-0000-0000-000000000002' }
        @{ field = 'commit'; value = 'main' }
        @{ field = 'verified_absent'; value = $false }
        @{ field = 'verified_absent'; value = 'true' }
        @{ field = 'state_key'; value = 'another-state.tfstate' }
        @{ field = 'run_identity'; value = '../123' }
        @{ field = 'phase'; value = 'unknown' }
        @{ field = 'expires_at'; value = 'not-a-date' }
        @{ field = 'resource_groups'; value = @() }
        @{ field = 'resource_groups'; value = @($group, $group.ToUpperInvariant()) }
        @{ field = 'resource_groups'; value = @("$group/providers/Microsoft.Network/virtualNetworks/vnet") }
    )) {
        $invalid = $valid.Clone()
        $invalid[$case.field] = $case.value
        Assert-Rejected { Assert-CiLedger $invalid $blob } $case.field
    }
    Assert-Rejected { Assert-CiLedger $valid 'ledgers/other/run.json' } 'mismatched blob path'
    $missing = $valid.Clone()
    $missing.Remove('verified_absent')
    Assert-Rejected { Assert-CiLedger $missing $blob } 'missing ownership proof'

    $plan = @{
        resource_changes = @(
            @{ mode = 'managed'; type = 'azurerm_resource_group'; change = @{ actions = @('create'); after = @{ name = 'rg-example-123' } } }
            @{ mode = 'managed'; type = 'azapi_resource'; change = @{ actions = @('create'); after = @{ name = 'rg-storage'; type = 'Microsoft.Resources/resourceGroups@2025-04-01'; parent_id = "/subscriptions/$env:ARM_SUBSCRIPTION_ID" } } }
        )
    }
    $ids = @(Get-CiResourceGroupIds $plan)
    if ($ids.Count -ne 2 -or $ids[0] -ne $group) { throw 'Exact planned group-ID discovery failed.' }
    $plan.resource_changes[1].change.after.parent_id = '/subscriptions/other'
    Assert-Rejected { Get-CiResourceGroupIds $plan } 'cross-subscription group plan'
    $plan.resource_changes[0].change.after.name = $null
    Assert-Rejected { Get-CiResourceGroupIds $plan } 'unknown group name'
    Assert-Rejected { Get-CiResourceGroupIds @{ resource_changes = @() } } 'empty group plan'
    Assert-Rejected {
        New-CiExampleWrapper -Module virtual-network -Directory (Join-Path (Get-CiRepositoryRoot) 'wrapper-must-not-be-created')
    } 'wrapper inside the repository'
    Write-Host 'CI helper safety tests passed (no Terraform or Azure deployment executed).'
}
finally {
    foreach ($name in $names) { [Environment]::SetEnvironmentVariable($name, $saved[$name]) }
    if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Recurse -Force }
}
