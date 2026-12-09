# Exercise workflow trust/context, module routing, sanitized reports and cleanup ownership without deployments.

[CmdletBinding()]
param()

. (Join-Path $PSScriptRoot 'Common.ps1')
$names = @(
    'GITHUB_REPOSITORY', 'ARM_SUBSCRIPTION_ID', 'RUNNER_TEMP', 'GITHUB_STEP_SUMMARY',
    'GITHUB_EVENT_PATH', 'GITHUB_EVENT_NAME', 'GITHUB_SHA', 'GITHUB_ACTOR', 'GITHUB_API_URL',
    'GITHUB_OUTPUT', 'GH_TOKEN', 'REQUESTED_PR', 'EXPECTED_SHA'
)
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

# Return a fake reviewed PR for context tests; reject unexpected requests without contacting GitHub.
function Invoke-RestMethod {
    [CmdletBinding()]
    param([string] $Method, [string] $Uri, [hashtable] $Headers)
    if ($Method -cne 'Get' -or $Uri -cne "$env:GITHUB_API_URL/repos/$env:GITHUB_REPOSITORY/pulls/42" -or
        $Headers.Authorization -cne "Bearer $env:GH_TOKEN") {
        throw 'Unexpected GitHub API request in workflow-context test.'
    }
    $contextApi.requests++
    $contextApi.reviewed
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
        @{ paths = @('modules/resource-group/main.tf'); expected = @('resource-group') }
        @{ paths = @('modules/virtual-network/main.tf', 'modules/storage-account/main.tf'); expected = @('virtual-network', 'storage-account') }
        @{ paths = @('modules/storage-account/main.tf', 'modules/resource-group/UPSTREAM.json'); expected = @('storage-account', 'resource-group') }
        @{ paths = @('modules/naming/main.tf'); expected = @('naming', 'virtual-network', 'storage-account', 'resource-group') }
        @{ paths = @('scripts/ci/Common.ps1'); expected = @('naming', 'virtual-network', 'storage-account', 'resource-group') }
        @{ paths = @('.github/workflows/validate.yml'); expected = @('naming', 'virtual-network', 'storage-account', 'resource-group') }
        @{ paths = @('.tflint.hcl'); expected = @('naming', 'virtual-network', 'storage-account', 'resource-group') }
        @{ paths = @('tests/shared.ps1', 'main.tf'); expected = @('naming', 'virtual-network', 'storage-account', 'resource-group') }
        @{ paths = @('modules/new-module/main.tf'); expected = @('naming', 'virtual-network', 'storage-account', 'resource-group') }
        @{ paths = @('docs/github-actions.md', 'modules/virtual-network/README.md', 'modules/storage-account/docs/usage.txt', 'modules/resource-group/README.md'); expected = @() }
        @{ paths = @('modules/virtual-network/main.tf', 'modules/storage-account/README.md'); expected = @('virtual-network') }
        @{ paths = @('modules/storage-account/deleted.tf', 'modules/virtual-network/moved.tf', 'modules/storage-account/main.tf'); expected = @('virtual-network', 'storage-account') }
        @{ paths = @(); expected = @() }
    )) {
        $actual = @(Get-CiChangedModules -Paths $case.paths)
        if (($actual -join ',') -cne ($case.expected -join ',')) {
            throw "Incorrect module selection for [$($case.paths -join ', ')]: [$($actual -join ', ')]."
        }
    }
    Write-Host 'Module change-selection tests passed (15 cases).'
    $env:GITHUB_REPOSITORY = 'example/terraform-library'
    $env:GITHUB_API_URL = 'https://github.invalid'
    $env:GH_TOKEN = 'mock-github-token'
    $env:GITHUB_EVENT_PATH = Join-Path $temporary 'github-event.json'
    $env:GITHUB_OUTPUT = Join-Path $temporary 'context-output.txt'
    $headSha = 'a' * 40
    $baseSha = 'b' * 40
    $dispatchSha = 'c' * 40
    $env:GITHUB_SHA = $dispatchSha
    $contextScript = Join-Path $PSScriptRoot 'Resolve-WorkflowContext.ps1'
    $sameRepoPr = @{ head = @{ sha = $headSha; repo = @{ full_name = $env:GITHUB_REPOSITORY } }; base = @{ sha = $baseSha } }
    $forkPr = @{ head = @{ sha = $headSha; repo = @{ full_name = 'fork/terraform-library' } }; base = @{ sha = $baseSha } }
    $deletedRepoPr = @{ head = @{ sha = $headSha; repo = $null }; base = @{ sha = $baseSha } }
    $workflowCases = @(
        @{ name = 'same-repository-pr'; event = @{ pull_request = $sameRepoPr }; authorized = 'true' }
        @{ name = 'fork-pr'; event = @{ pull_request = $forkPr }; authorized = 'false' }
        @{ name = 'dependabot-pr'; event = @{ pull_request = $sameRepoPr }; actor = 'dependabot[bot]'; authorized = 'false' }
        @{ name = 'deleted-head-repository'; event = @{ pull_request = $deletedRepoPr }; authorized = 'false' }
        @{
            name = 'push'; event_name = 'push'; event = @{ before = $baseSha }; authorized = 'true'
            sha = $dispatchSha; pull_request = 'false'
        }
        @{
            name = 'first-push'; event_name = 'push'; event = @{ before = ('0' * 40) }; authorized = 'true'
            sha = $dispatchSha; base = ''; pull_request = 'false'
        }
        @{
            name = 'manual-all-modules'; event_name = 'workflow_dispatch'; event = @{}; authorized = 'true'
            sha = $dispatchSha; base = ''; pull_request = 'false'
        }
        @{
            name = 'manual-reviewed-fork'; event_name = 'workflow_dispatch'; event = @{}; authorized = 'true'
            number = '42'; expected = $headSha; requests = 1
        }
    )
    foreach ($case in $workflowCases) {
        $env:GITHUB_EVENT_NAME = if ($case.ContainsKey('event_name')) { $case.event_name } else { 'pull_request' }
        $env:GITHUB_ACTOR = if ($case.ContainsKey('actor')) { $case.actor } else { 'reviewer' }
        $env:REQUESTED_PR = [string]$case['number']
        $env:EXPECTED_SHA = [string]$case['expected']
        $case.event | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $env:GITHUB_EVENT_PATH
        Set-Content -LiteralPath $env:GITHUB_OUTPUT -Value '' -NoNewline
        $contextApi = @{ requests = 0; reviewed = @{ state = 'open'; head = @{ sha = $headSha }; base = @{ sha = $baseSha } } }
        & $contextScript
        $values = Get-Content -LiteralPath $env:GITHUB_OUTPUT -Raw | ConvertFrom-StringData
        $expectedOutputs = @{
            checkout_ref     = if ($case.ContainsKey('sha')) { $case.sha } else { $headSha }
            cloud_authorized = $case.authorized
            publish          = $case.authorized
            base_ref         = if ($case.ContainsKey('base')) { $case.base } else { $baseSha }
            pull_request     = if ($case.ContainsKey('pull_request')) { $case.pull_request } else { 'true' }
        }
        if ($values.Count -ne $expectedOutputs.Count) { throw "Unexpected context output shape for $($case.name)." }
        foreach ($name in $expectedOutputs.Keys) {
            if ($values[$name] -cne $expectedOutputs[$name]) { throw "Incorrect $name for context case $($case.name)." }
        }
        $expectedRequests = if ($case.ContainsKey('requests')) { $case.requests } else { 0 }
        if ($contextApi.requests -ne $expectedRequests) { throw "Unexpected API request count for $($case.name)." }
    }
    $invalidContexts = @(
        @{ name = 'missing-reviewed-sha'; number = '42'; expected = '' }
        @{ name = 'missing-pr-number'; number = ''; expected = $headSha }
        @{ name = 'invalid-pr-number'; number = '0'; expected = $headSha }
        @{ name = 'invalid-reviewed-sha'; number = '42'; expected = 'main' }
        @{ name = 'moved-pr-head'; number = '42'; expected = $headSha; head = ('d' * 40) }
        @{ name = 'closed-pr'; number = '42'; expected = $headSha; state = 'closed' }
    )
    $env:GITHUB_EVENT_NAME = 'workflow_dispatch'
    @{} | ConvertTo-Json | Set-Content -LiteralPath $env:GITHUB_EVENT_PATH
    foreach ($case in $invalidContexts) {
        $env:REQUESTED_PR = $case.number
        $env:EXPECTED_SHA = $case.expected
        Set-Content -LiteralPath $env:GITHUB_OUTPUT -Value '' -NoNewline
        $contextApi = @{
            requests = 0
            reviewed = @{
                state = if ($case.ContainsKey('state')) { $case.state } else { 'open' }
                head  = @{ sha = if ($case.ContainsKey('head')) { $case.head } else { $headSha } }
                base  = @{ sha = $baseSha }
            }
        }
        Assert-Rejected { & $contextScript } $case.name
        if (Get-Content -LiteralPath $env:GITHUB_OUTPUT -Raw) { throw "Rejected context $($case.name) emitted trusted outputs." }
    }
    Write-Host "Workflow context checks passed ($($workflowCases.Count) valid and $($invalidContexts.Count) rejected cases)."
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
    $resourceGroupLedger = $valid.Clone()
    $resourceGroupLedger.module = 'resource-group'
    $resourceGroupLedger.state_key = "$env:GITHUB_REPOSITORY/examples/123-1/resource-group.tfstate"
    $resourceGroupBlob = Get-CiLedgerBlob -RunIdentity '123-1' -Module 'resource-group'
    Assert-CiLedger $resourceGroupLedger $resourceGroupBlob
    Assert-Rejected { Assert-CiLedger $resourceGroupLedger $blob } 'cross-module resource-group ledger path'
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
    $plan.resource_changes[1].change.after.parent_id = "/subscriptions/$env:ARM_SUBSCRIPTION_ID"
    $plan.resource_changes[1].change.after.name = $null
    Assert-Rejected { Get-CiResourceGroupIds $plan } 'unknown AzAPI group name'
    $plan.resource_changes[1].change.after.name = 'rg-storage'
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
