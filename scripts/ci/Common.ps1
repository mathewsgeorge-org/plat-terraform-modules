# Shared helpers for module routing, strict command execution, sanitized reports and safe example ledgers.
# Dot-source this file; it does not deploy resources by itself.

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Run a command with the supplied arguments; reject exit codes outside the allowed list (default: zero).
function Invoke-CiCommand {
    param(
        [Parameter(Mandatory)][string] $File,
        [Parameter(Mandatory)][string[]] $Arguments,
        [int[]] $AllowedExitCodes = @(0)
    )
    & $File @Arguments
    if ($LASTEXITCODE -notin $AllowedExitCodes) {
        throw "$File failed with exit code $LASTEXITCODE."
    }
}

# Resolve the repository root two levels above this script, regardless of the current directory.
function Get-CiRepositoryRoot {
    (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
}

# Build the directory path for the selected supported Terraform module under the repository root.
function Get-CiModuleDirectory {
    param([ValidateSet('naming', 'virtual-network', 'storage-account', 'resource-group')][string] $Module)
    Join-Path (Get-CiRepositoryRoot) "modules\$Module"
}

# Choose module pipelines from changed Git paths, skipping Markdown files and documentation directories.
# Shared naming/CI/static-analysis changes or unfamiliar modules select all four; unrelated paths select none.
function Get-CiChangedModules {
    param([string[]] $Paths = @())
    $all = @('naming', 'virtual-network', 'storage-account', 'resource-group')
    $selected = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($path in $Paths) {
        if ($path -match '\.(md|markdown)$' -or $path -match '(^|/)docs/') { continue }
        if ($path -eq '.tflint.hcl' -or $path -match '^(modules/naming/|scripts/ci/|tests/|\.github/workflows/)' -or $path -match '^[^/]+\.tf$') {
            return $all
        }
        if ($path -match '^modules/(virtual-network|storage-account|resource-group)/') {
            [void]$selected.Add($Matches[1])
        } elseif ($path.StartsWith('modules/', [System.StringComparison]::Ordinal)) {
            return $all
        }
    }
    $all | Where-Object { $selected.Contains($_) }
}

# Require RUNNER_TEMP, then create and return its avm-ci subdirectory for temporary CI files.
function Get-CiTemporaryRoot {
    if (-not $env:RUNNER_TEMP) { throw 'RUNNER_TEMP must point to a private temporary directory.' }
    $directory = Join-Path $env:RUNNER_TEMP 'avm-ci'
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    $directory
}

# Write a Terraform wrapper with an AzureRM backend that calls the unchanged example with telemetry off.
# Reject destinations inside the checkout or on a different filesystem volume from the example.
function New-CiExampleWrapper {
    param(
        [ValidateSet('virtual-network', 'storage-account', 'resource-group')][string] $Module,
        [string] $Directory
    )
    $root = Get-CiRepositoryRoot
    $target = [System.IO.Path]::GetFullPath($Directory)
    if ($target.Equals($root, [System.StringComparison]::OrdinalIgnoreCase) -or
        $target.StartsWith("$root$([System.IO.Path]::DirectorySeparatorChar)", [System.StringComparison]::OrdinalIgnoreCase)) {
        throw 'Example wrappers must be generated outside the repository; existing Terraform must remain unchanged.'
    }
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    $source = Join-Path (Get-CiModuleDirectory $Module) 'examples\default'
    $relative = [System.IO.Path]::GetRelativePath($target, $source)
    if ([System.IO.Path]::IsPathRooted($relative)) { throw 'The temporary wrapper and checkout must share a filesystem volume.' }
    $relative = $relative.Replace('\', '/')
    if (-not $relative.StartsWith('.')) { $relative = "./$relative" }
    $sourceLiteral = ConvertTo-Json -InputObject $relative -Compress
    @"
terraform {
  backend "azurerm" {}
}
module "example" {
  source = $sourceLiteral
  enable_telemetry = false
}
"@ | Set-Content -LiteralPath (Join-Path $target 'main.tf')
}

# Print a message to the job log and append it to the GitHub step summary when that file is configured.
function Write-CiSummary {
    param([string] $Text)
    Write-Host $Text
    if ($env:GITHUB_STEP_SUMMARY) {
        Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Value $Text
    }
}

# Run Terraform tests in the selected directory and save their JUnit report under the runner temp folder.
# Pass the report and Terraform exit code to the shared sanitization and pass/fail checks.
function Invoke-CiTest {
    param(
        [string] $Directory,
        [string] $Name,
        [string[]] $TestArguments
    )
    $temporary = Get-CiTemporaryRoot
    $rawReport = Join-Path $temporary "$Name.xml"
    & terraform "-chdir=$Directory" test @TestArguments "-junit-xml=$rawReport" -no-color
    Write-CiTestReport -Name $Name -Path $rawReport -ExitCode $LASTEXITCODE
}

# Create sanitized JSON from JUnit without raw diagnostics, and log executed/failed test counts.
# Reject missing reports, nonzero exit codes, failed cases and suites with no executed tests.
function Write-CiTestReport {
    param(
        [Parameter(Mandatory)][string] $Name,
        [Parameter(Mandatory)][string] $Path,
        [Parameter(Mandatory)][int] $ExitCode
    )
    $reportDirectory = Join-Path $env:RUNNER_TEMP 'avm-reports'
    New-Item -ItemType Directory -Path $reportDirectory -Force | Out-Null
    if (-not (Test-Path -LiteralPath $Path)) {
        throw "Test suite $Name produced no JUnit report (exit $ExitCode)."
    }
    [xml] $report = Get-Content -LiteralPath $Path -Raw
    $cases = @($report.SelectNodes('//testcase'))
    $safeCases = @(
        foreach ($case in $cases) {
            $status = if ($case.SelectSingleNode('failure|error')) { 'failed' }
            elseif ($case.SelectSingleNode('skipped')) { 'skipped' }
            else { 'passed' }
            [ordered]@{
                name   = $case.GetAttribute('name')
                suite  = $case.GetAttribute('classname')
                status = $status
            }
        }
    )
    [ordered]@{ suite = $Name; tests = $safeCases; exit_code = $exitCode } |
        ConvertTo-Json -Depth 8 |
        Set-Content -LiteralPath (Join-Path $reportDirectory "$Name.json")
    $executed = @($safeCases | Where-Object status -ne 'skipped').Count
    $failed = @($safeCases | Where-Object status -eq 'failed').Count
    Write-CiSummary "$Name`: $executed executed, $failed failed."
    if ($exitCode -ne 0 -or $executed -eq 0 -or $failed -gt 0) {
        throw "Test suite $Name failed or executed zero tests (exit $exitCode)."
    }
}

# Return Azure CLI JSON as PowerShell data (objects as hashtables), throwing on nonzero exit codes.
function Invoke-CiAzureJson {
    param([string[]] $Arguments)
    $output = & az @Arguments --only-show-errors --output json
    if ($LASTEXITCODE -ne 0) { throw "Azure CLI command '$($Arguments[0])' failed." }
    ($output -join "`n") | ConvertFrom-Json -AsHashtable
}

# Require repository context plus numeric GitHub run ID/attempt, then return the run-attempt identifier.
function Get-CiRunIdentity {
    foreach ($name in @('GITHUB_REPOSITORY', 'GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT')) {
        if (-not [Environment]::GetEnvironmentVariable($name)) { throw "Missing run identity: $name." }
    }
    if ($env:GITHUB_RUN_ID -notmatch '^\d+$' -or $env:GITHUB_RUN_ATTEMPT -notmatch '^\d+$') {
        throw 'GitHub run ID and attempt must be numeric.'
    }
    "$($env:GITHUB_RUN_ID)-$($env:GITHUB_RUN_ATTEMPT)"
}

# Build the repository/run/module-specific blob path used to store and find a cleanup ledger.
function Get-CiLedgerBlob {
    param(
        [ValidatePattern('^\d+-\d+$')][string] $RunIdentity,
        [ValidateSet('virtual-network', 'storage-account', 'resource-group')][string] $Module
    )
    "ledgers/$($env:GITHUB_REPOSITORY)/$RunIdentity/$Module.json"
}

# Save the ledger as temporary JSON and overwrite its blob in the configured state container.
# Use Azure login authentication and the repository/run/module key so recovery finds this deployment.
function Write-CiLedger {
    param([hashtable] $Ledger)
    $path = Join-Path (Get-CiTemporaryRoot) "$($Ledger.module)-ledger.json"
    $Ledger | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $path
    $blob = Get-CiLedgerBlob -RunIdentity $Ledger.run_identity -Module $Ledger.module
    Invoke-CiCommand az @(
        'storage', 'blob', 'upload', '--account-name', $env:CI_STATE_ACCOUNT,
        '--container-name', $env:CI_STATE_CONTAINER, '--name', $blob,
        '--file', $path, '--overwrite', 'true', '--auth-mode', 'login', '--only-show-errors', '--output', 'none'
    )
}

# Reject malformed or mismatched ledgers: check ownership, commit format, blob/state paths and phase.
# Require a valid expiry timestamp, absent-before-deploy proof and unique group IDs in the CI subscription.
# Expiration and GitHub run-completion checks are handled by the cleanup caller.
function Assert-CiLedger {
    param([hashtable] $Ledger, [string] $ExpectedBlob)
    foreach ($field in @('repository', 'run_identity', 'module', 'subscription_id', 'commit', 'expires_at', 'resource_groups', 'phase', 'verified_absent', 'state_key')) {
        if (-not $Ledger.ContainsKey($field)) { throw "Cleanup ledger lacks $field." }
    }
    if ($Ledger.repository -ne $env:GITHUB_REPOSITORY -or $Ledger.subscription_id -ne $env:ARM_SUBSCRIPTION_ID) {
        throw 'Cleanup ledger belongs to a different repository or subscription.'
    }
    if ($Ledger.commit -notmatch '^[a-fA-F0-9]{40}$') { throw 'Cleanup ledger has an invalid source commit.' }
    if ($Ledger.verified_absent -isnot [bool] -or -not $Ledger.verified_absent) {
        throw 'Cleanup ledger does not prove that the planned groups were absent before deployment.'
    }
    if ($ExpectedBlob -cne (Get-CiLedgerBlob -RunIdentity $Ledger.run_identity -Module $Ledger.module)) {
        throw 'Cleanup ledger path does not match its run and module.'
    }
    $expectedState = "$($env:GITHUB_REPOSITORY)/examples/$($Ledger.run_identity)/$($Ledger.module).tfstate"
    if ($Ledger.state_key -cne $expectedState) { throw 'Cleanup ledger has an unexpected state key.' }
    $expiry = [datetimeoffset]::MinValue
    if (-not [datetimeoffset]::TryParse($Ledger.expires_at, [ref] $expiry)) { throw 'Invalid cleanup expiry.' }
    if ($Ledger.phase -notin @('planned', 'applying', 'destroyed', 'recovered')) { throw 'Unknown cleanup ledger phase.' }
    if ($Ledger.resource_groups -isnot [array] -or $Ledger.resource_groups.Count -eq 0) { throw 'Cleanup ledger has no resource-group array.' }
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($id in $Ledger.resource_groups) {
        $pattern = '^/subscriptions/' + [regex]::Escape($env:ARM_SUBSCRIPTION_ID) + '/resourceGroups/[^/]+$'
        if ($id -notmatch $pattern -or -not $seen.Add($id)) { throw 'Invalid or duplicate resource-group ID in cleanup ledger.' }
    }
}

# Extract full IDs of resource-group creations from a Terraform plan, supporting AzureRM and AzAPI.
# Reject unknown names, AzAPI parents outside the CI subscription and plans with no identifiable groups.
function Get-CiResourceGroupIds {
    param([hashtable] $Plan)
    $ids = @(
        foreach ($change in $Plan.resource_changes) {
            if ($change.mode -ne 'managed' -or $change.change.actions -notcontains 'create') { continue }
            $values = $change.change.after
            if ($change.type -eq 'azurerm_resource_group') {
                if (-not $values.name) { throw 'Resource-group name is unknown after helper initialization.' }
                "/subscriptions/$($env:ARM_SUBSCRIPTION_ID)/resourceGroups/$($values.name)"
            } elseif ($change.type -eq 'azapi_resource' -and $values.type -match '^Microsoft.Resources/resourceGroups@') {
                if (-not $values.name -or $values.parent_id -ine "/subscriptions/$($env:ARM_SUBSCRIPTION_ID)") {
                    throw 'Resource-group name is unknown or its parent is outside the CI subscription.'
                }
                "$($values.parent_id)/resourceGroups/$($values.name)"
            }
        }
    )
    if ($ids.Count -eq 0) { throw 'The example plan contains no identifiable resource-group creations.' }
    $ids
}

# Flatten resources from a Terraform state module and all nested child modules for live verification.
function Get-CiStateResources {
    param([hashtable] $Module)
    if ($Module.ContainsKey('resources')) { foreach ($resource in $Module.resources) { $resource } }
    if ($Module.ContainsKey('child_modules')) {
        foreach ($child in $Module.child_modules) { Get-CiStateResources $child }
    }
}
