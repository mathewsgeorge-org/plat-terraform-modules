# Use fake Terraform and Azure commands to check example deployment, idempotency and cleanup failures.

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$temporary = Join-Path ([System.IO.Path]::GetTempPath()) "avm-ci-lifecycle-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $temporary | Out-Null
$saved = @{}
$settings = @{
    RUNNER_TEMP          = $temporary
    ARM_CLIENT_ID        = 'mock-client'
    ARM_TENANT_ID        = 'mock-tenant'
    ARM_SUBSCRIPTION_ID  = '00000000-0000-0000-0000-000000000001'
    CI_STATE_ACCOUNT    = 'mockstate'
    CI_STATE_CONTAINER  = 'private'
    CI_CHECKOUT_REF      = ('a' * 40)
    GITHUB_REPOSITORY    = 'example/terraform-library'
    GITHUB_RUN_ID        = '123'
    GITHUB_RUN_ATTEMPT   = '1'
    GITHUB_STEP_SUMMARY  = ''
}
foreach ($key in $settings.Keys) {
    $saved[$key] = [Environment]::GetEnvironmentVariable($key)
    [Environment]::SetEnvironmentVariable($key, $settings[$key])
}
$group = "/subscriptions/$env:ARM_SUBSCRIPTION_ID/resourceGroups/rg-example-mock"
$randomChange = @{
    mode = 'managed'; type = 'random_string'; address = 'module.example.random_string.suffix'
    change = @{ actions = @('create'); after = @{ result = 'mock' } }
}

# Replace the real Terraform CLI with predictable plan/state JSON during lifecycle tests.
# Update fake flags and exit codes to simulate drift, apply/destroy failures and unsafe helper plans.
function terraform {
    $arguments = @($args)
    $global:LASTEXITCODE = 0
    switch ($arguments[1]) {
        { $_ -in @('init', 'validate') } { return }
        'plan' {
            if ($arguments -contains '-detailed-exitcode') {
                $fake.idempotency_checked = $true
                if ($fake.drift) { $global:LASTEXITCODE = 2 }
            }
            return
        }
        'show' {
            $path = $arguments[-1]
            if ($path -like '*initial.tfplan') { return (@{ resource_changes = @($randomChange, $groupChange) } | ConvertTo-Json -Depth 15) }
            if ($path -like '*helpers.tfplan') {
                $changes = if ($fake.unsafe_bootstrap) { @($randomChange, $groupChange) } else { @($randomChange) }
                return (@{ resource_changes = $changes } | ConvertTo-Json -Depth 15)
            }
            if ($path -like '*example.tfplan') { return (@{ resource_changes = @($groupChange) } | ConvertTo-Json -Depth 15) }
            $id = if ($fake.outside_recorded_group) { '/subscriptions/other/resourceGroups/unrecorded' } else { $primaryResource.id }
            return (@{ values = @{ root_module = @{ resources = @(
                @{ type = 'azapi_resource'; address = $groupChange.address; values = @{ id = $id; name = $primaryResource.name; type = $primaryResource.type } }
            ) } } } | ConvertTo-Json -Depth 15)
        }
        'apply' {
            if ($arguments[-1] -like '*helpers.tfplan') { $fake.helpers_applied = $true; return }
            if (-not $fake.ledger -or $fake.ledger.phase -ne 'applying') { throw 'Azure apply started without its private ledger.' }
            $fake.apply_started = $true
            $fake.exists = $true
            if ($fake.apply_failure) { $global:LASTEXITCODE = 1 }
            return
        }
        'destroy' {
            $fake.destroy_called = $true
            if ($fake.destroy_failure) { $global:LASTEXITCODE = 1 } else { $fake.exists = $false }
            return
        }
        'state' { return }
        default { throw "Unexpected Terraform command in lifecycle test: $($arguments[1])." }
    }
}

# Replace Azure CLI calls with fake blob ledgers and resource existence/deletion responses.
# Reject unsafe listing arguments or unrecorded group deletion; no real Azure calls are made.
function az {
    $arguments = @($args)
    $global:LASTEXITCODE = 0
    $command = $arguments[0..1] -join ' '
    switch ($command) {
        'storage blob' {
            switch ($arguments[2]) {
                'upload' {
                    $file = $arguments[[array]::IndexOf($arguments, '--file') + 1]
                    $fake.ledger = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -AsHashtable
                    return
                }
                'list' {
                    if ($arguments -contains '*' -or $arguments -notcontains '--num-results=*') {
                        throw 'Blob listing must request all results without a standalone wildcard argument.'
                    }
                    return (ConvertTo-Json -InputObject @(@{ name = "ledgers/example/terraform-library/123-1/$($fake.module).json" }))
                }
                'download' {
                    $file = $arguments[[array]::IndexOf($arguments, '--file') + 1]
                    $fake.ledger | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $file
                    return
                }
                default { throw 'Unexpected blob operation in lifecycle test.' }
            }
        }
        'group exists' { return ($fake.exists | ConvertTo-Json) }
        'resource show' {
            $fake.live_verified = $true
            return (@{ name = $primaryResource.name } | ConvertTo-Json)
        }
        'group show' {
            $name = $arguments[[array]::IndexOf($arguments, '--name') + 1]
            $subscription = $arguments[[array]::IndexOf($arguments, '--subscription') + 1]
            if ("/subscriptions/$subscription/resourceGroups/$name" -ne $group) { throw 'Verification requested an unrecorded group.' }
            $fake.live_verified = $true
            $liveName = if ($fake.mismatched_live_name) { 'not-the-deployed-name' } else { $primaryResource.name }
            return (@{ name = $liveName } | ConvertTo-Json)
        }
        'group delete' {
            $name = $arguments[[array]::IndexOf($arguments, '--name') + 1]
            $subscription = $arguments[[array]::IndexOf($arguments, '--subscription') + 1]
            if ("/subscriptions/$subscription/resourceGroups/$name" -ne $group) { throw 'Recovery attempted an unrecorded group.' }
            $fake.delete_count++
            $fake.exists = $false
            return
        }
        default { throw "Unexpected Azure command in lifecycle test: $command." }
    }
}

# Skip cleanup polling delays so mocked recovery scenarios complete without waiting.
function Start-Sleep { }

try {
    foreach ($module in @('virtual-network', 'storage-account', 'resource-group')) {
        $primaryResource = switch ($module) {
            'virtual-network' { @{ id = "$group/providers/Microsoft.Network/virtualNetworks/vnet-example-test"; name = 'vnet-example-test'; type = 'Microsoft.Network/virtualNetworks@2024-07-01' } }
            'storage-account' { @{ id = "$group/providers/Microsoft.Storage/storageAccounts/stexampletest"; name = 'stexampletest'; type = 'Microsoft.Storage/storageAccounts@2025-01-01' } }
            'resource-group' { @{ id = $group; name = 'rg-example-mock'; type = 'Microsoft.Resources/resourceGroups@2025-04-01' } }
        }
        $groupChange = @{
            mode = 'managed'; type = 'azurerm_resource_group'; address = 'module.example.azurerm_resource_group.this'
            change = @{ actions = @('create'); after = @{ name = 'rg-example-mock' } }
        }
        $scenarios = @('success', 'apply_failure', 'drift', 'destroy_failure', 'unsafe_bootstrap', 'existing_group')
        if ($module -eq 'resource-group') {
            $groupChange.type = 'azapi_resource'
            $groupChange.change.after.type = 'Microsoft.Resources/resourceGroups@2025-04-01'
            $groupChange.change.after.parent_id = "/subscriptions/$env:ARM_SUBSCRIPTION_ID"
            $scenarios += @('ignore_tag_changes', 'outside_recorded_group', 'mismatched_live_name')
        }
        foreach ($scenario in $scenarios) {
            if ($module -eq 'resource-group') {
                $label = if ($scenario -eq 'ignore_tag_changes') { 'this_ignore_tag_changes' } else { 'this' }
                $groupChange.address = "module.example.module.resource_group.azapi_resource.$label[0]"
            }
            $fake = @{
                module = $module; live_verified = $false; idempotency_checked = $false
                exists = ($scenario -eq 'existing_group'); ledger = $null; helpers_applied = $false
                apply_started = $false; destroy_called = $false; delete_count = 0
                apply_failure = ($scenario -eq 'apply_failure'); drift = ($scenario -eq 'drift')
                destroy_failure = ($scenario -eq 'destroy_failure'); unsafe_bootstrap = ($scenario -eq 'unsafe_bootstrap')
                outside_recorded_group = ($scenario -eq 'outside_recorded_group'); mismatched_live_name = ($scenario -eq 'mismatched_live_name')
            }
            $failure = $null
            try {
                & (Join-Path $PSScriptRoot 'Invoke-Example.ps1') -Module $module *> (Join-Path $temporary "$module-$scenario.log")
            } catch { $failure = $_ }
            if ($scenario -in @('success', 'ignore_tag_changes')) {
                if ($failure) { throw $failure }
                if (-not $fake.helpers_applied -or -not $fake.live_verified -or -not $fake.idempotency_checked -or
                    -not $fake.destroy_called -or $fake.ledger.phase -ne 'destroyed') {
                    throw 'Successful example lifecycle omitted helper initialization, live verification, idempotency, destruction or ledger completion.'
                }
            } elseif (-not $failure) { throw "Lifecycle scenario $scenario unexpectedly succeeded." }
            if ($scenario -in @('apply_failure', 'drift', 'destroy_failure', 'outside_recorded_group', 'mismatched_live_name') -and -not $fake.destroy_called) {
                throw "Lifecycle scenario $scenario did not attempt destruction."
            }
            if ($scenario -in @('unsafe_bootstrap', 'existing_group') -and $fake.apply_started) {
                throw "Lifecycle scenario $scenario started an unsafe Azure deployment."
            }
            if ($scenario -eq 'destroy_failure') {
                $otherModule = if ($module -eq 'storage-account') { 'virtual-network' } else { 'storage-account' }
                & (Join-Path $PSScriptRoot 'Remove-Examples.ps1') -RunIdentity '123-1' -Module $otherModule *> (Join-Path $temporary 'other-module.log')
                if (-not $fake.exists -or $fake.delete_count -ne 0 -or $fake.ledger.phase -ne 'applying') {
                    throw 'Module-scoped cleanup changed another module deployment.'
                }
                $recoveryFailed = $false
                try {
                    & (Join-Path $PSScriptRoot 'Remove-Examples.ps1') -RunIdentity '123-1' -Module $module -FailIfRecoveryNeeded *> (Join-Path $temporary 'recovery.log')
                } catch { $recoveryFailed = $true }
                if (-not $recoveryFailed -or $fake.exists -or $fake.delete_count -ne 1 -or $fake.ledger.phase -ne 'recovered') {
                    throw 'Fallback recovery did not delete exactly the recorded group and retain a failed validation result.'
                }
                $fake.exists = $true
                $replacementRejected = $false
                try {
                    & (Join-Path $PSScriptRoot 'Remove-Examples.ps1') -RunIdentity '123-1' *> (Join-Path $temporary 'replacement.log')
                } catch { $replacementRejected = $true }
                if (-not $replacementRejected -or $fake.delete_count -ne 1) { throw 'Recovery did not protect a replacement group.' }
            }
            Write-Host "Mocked $module example lifecycle: $scenario passed."
        }
    }
}
finally {
    foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key]) }
    Remove-Item -LiteralPath $temporary -Recurse -Force
}
