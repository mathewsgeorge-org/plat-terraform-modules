# Deploy the unchanged example from a temporary wrapper, verify names and idempotency, then destroy it.
# Persist private state and exact-group ledgers so failed example cleanup can be recovered safely.

[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('virtual-network', 'storage-account', 'resource-group')][string] $Module)

. (Join-Path $PSScriptRoot 'Common.ps1')
$identity = Get-CiRunIdentity
if ($env:CI_CHECKOUT_REF -notmatch '^[a-fA-F0-9]{40}$') { throw 'CI_CHECKOUT_REF must identify the exact tested commit.' }
$directory = Join-Path (Get-CiTemporaryRoot) "examples\$Module"
New-CiExampleWrapper -Module $Module -Directory $directory
$stateKey = "$($env:GITHUB_REPOSITORY)/examples/$identity/$Module.tfstate"
Invoke-CiCommand terraform @(
    "-chdir=$directory", 'init', '-input=false', '-no-color',
    "-backend-config=storage_account_name=$($env:CI_STATE_ACCOUNT)",
    "-backend-config=container_name=$($env:CI_STATE_CONTAINER)",
    "-backend-config=key=$stateKey", '-backend-config=use_oidc=true', '-backend-config=use_azuread_auth=true'
)
Invoke-CiCommand terraform @("-chdir=$directory", 'validate', '-no-color')

# Read a saved plan as JSON from the temporary example directory and return it as hashtable data.
# Reject failed Terraform show commands before deployment safety checks inspect the plan.
function Read-ExamplePlan {
    param([string] $Path)
    $json = & terraform "-chdir=$directory" show -json $Path
    if ($LASTEXITCODE -ne 0) { throw 'Could not read the private Terraform plan.' }
    ($json -join "`n") | ConvertFrom-Json -AsHashtable
}

$initialPlan = Join-Path $directory 'initial.tfplan'
Invoke-CiCommand terraform @("-chdir=$directory", 'plan', '-input=false', '-no-color', "-out=$initialPlan")
$initial = Read-ExamplePlan $initialPlan
$randomAddresses = @($initial.resource_changes | Where-Object { $_.mode -eq 'managed' -and $_.type -like 'random_*' } | ForEach-Object address)
if ($randomAddresses.Count -gt 0) {
    # Resolve local naming helpers before recording exact group IDs; never bootstrap Azure resources.
    $bootstrap = Join-Path $directory 'helpers.tfplan'
    $targets = @($randomAddresses | ForEach-Object { "-target=$_" })
    Invoke-CiCommand terraform (@("-chdir=$directory", 'plan', '-input=false', '-no-color', "-out=$bootstrap") + $targets)
    $helperPlan = Read-ExamplePlan $bootstrap
    foreach ($change in $helperPlan.resource_changes) {
        if ($change.mode -eq 'managed' -and @($change.change.actions | Where-Object { $_ -ne 'no-op' }).Count -gt 0 -and $change.type -notlike 'random_*') {
            throw 'Naming helper bootstrap would modify a non-random resource; refusing deployment.'
        }
    }
    Invoke-CiCommand terraform @("-chdir=$directory", 'apply', '-input=false', '-no-color', $bootstrap)
}
$planPath = Join-Path $directory 'example.tfplan'
Invoke-CiCommand terraform @("-chdir=$directory", 'plan', '-input=false', '-no-color', "-out=$planPath")
$plan = Read-ExamplePlan $planPath
$groups = @(Get-CiResourceGroupIds $plan)
foreach ($group in $groups) {
    $name = ($group -split '/')[-1]
    $exists = Invoke-CiAzureJson @('group', 'exists', '--name', $name, '--subscription', $env:ARM_SUBSCRIPTION_ID)
    if ($exists -ne $false) { throw "The planned resource group already exists: $name. Refusing to take ownership." }
}
$ledger = @{
    repository       = $env:GITHUB_REPOSITORY
    run_identity     = $identity
    module           = $Module
    subscription_id  = $env:ARM_SUBSCRIPTION_ID
    commit           = $env:CI_CHECKOUT_REF
    expires_at       = [datetimeoffset]::UtcNow.AddHours(24).ToString('o')
    resource_groups  = $groups
    verified_absent  = $true
    state_key        = $stateKey
    phase            = 'planned'
}
Write-CiLedger $ledger
$deploymentError = $null
$cleanupError = $null
try {
    $ledger.phase = 'applying'
    Write-CiLedger $ledger
    Invoke-CiCommand terraform @("-chdir=$directory", 'apply', '-input=false', '-no-color', $planPath)
    $stateJson = & terraform "-chdir=$directory" show -json
    if ($LASTEXITCODE -ne 0) { throw 'Could not inspect deployed example state.' }
    $state = ($stateJson -join "`n") | ConvertFrom-Json -AsHashtable
    $resources = @(Get-CiStateResources $state.values.root_module)
    $primaryType = switch ($Module) {
        'virtual-network' { 'Microsoft.Network/virtualNetworks@' }
        'storage-account' { 'Microsoft.Storage/storageAccounts@' }
        'resource-group' { 'Microsoft.Resources/resourceGroups@' }
    }
    $primary = @($resources | Where-Object { $_.type -eq 'azapi_resource' -and $_.values.type.StartsWith($primaryType) })
    if ($primary.Count -ne 1) { throw 'Expected exactly one primary resource in the deployed example.' }
    foreach ($resource in $resources | Where-Object type -eq 'azapi_resource') {
        $id = $resource.values.id
        if (-not ($groups | Where-Object { $id.Equals($_, [System.StringComparison]::OrdinalIgnoreCase) -or $id.StartsWith("$_/", [System.StringComparison]::OrdinalIgnoreCase) })) {
            throw 'An example resource is outside its recorded resource groups.'
        }
        $apiVersion = ($resource.values.type -split '@', 2)[1]
        $live = if ($resource.values.type -match '^Microsoft.Resources/resourceGroups@') {
            Invoke-CiAzureJson @('group', 'show', '--name', $resource.values.name, '--subscription', $env:ARM_SUBSCRIPTION_ID)
        } else {
            Invoke-CiAzureJson @('resource', 'show', '--ids', $id, '--api-version', $apiVersion)
        }
        if (($live.name -split '/')[-1] -cne $resource.values.name) { throw 'Azure resource name differs from Terraform state.' }
    }
    if ($Module -eq 'virtual-network' -and $primary[0].values.name -notmatch '^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,62}[a-zA-Z0-9_]$') {
        throw 'Deployed VNet name is invalid.'
    }
    if ($Module -eq 'storage-account' -and $primary[0].values.name -notmatch '^[a-z0-9]{3,24}$') {
        throw 'Deployed storage account name is invalid.'
    }
    if ($Module -eq 'resource-group' -and $primary[0].values.name -notmatch '^[a-zA-Z0-9_().-]{0,89}[a-zA-Z0-9_()-]$') {
        throw 'Deployed resource group name is invalid.'
    }
    & terraform "-chdir=$directory" plan -input=false -no-color -detailed-exitcode
    if ($LASTEXITCODE -eq 2) { throw 'The second example plan contains changes; idempotency failed.' }
    if ($LASTEXITCODE -ne 0) { throw 'The example idempotency plan failed.' }
}
catch {
    $deploymentError = $_
    Write-Error -Message "Example execution failed: $_" -ErrorAction Continue
}
finally {
    try {
        Invoke-CiCommand terraform @("-chdir=$directory", 'destroy', '-auto-approve', '-input=false', '-no-color')
        $remaining = @(& terraform "-chdir=$directory" state list)
        if ($LASTEXITCODE -ne 0 -or $remaining.Count -gt 0) { throw 'Terraform state still contains example resources after destroy.' }
        foreach ($group in $groups) {
            $exists = Invoke-CiAzureJson @('group', 'exists', '--name', ($group -split '/')[-1], '--subscription', $env:ARM_SUBSCRIPTION_ID)
            if ($exists -ne $false) { throw "Example resource group remains after destroy: $group." }
        }
        $ledger.phase = 'destroyed'
        Write-CiLedger $ledger
    }
    catch {
        $cleanupError = $_
        Write-Error -Message "Example cleanup failed: $_" -ErrorAction Continue
    }
}
if ($deploymentError -or $cleanupError) { throw 'Example validation or destruction failed; inspect the errors and private cleanup ledger.' }
Write-CiSummary "$Module default example: deployed names verified, second plan unchanged, resources destroyed and deletion verified."
