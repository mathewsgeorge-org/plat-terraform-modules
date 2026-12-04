#Requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $ExampleDirectory,

    [hashtable] $TerraformVariables = @{},

    [switch] $ApproveAzureDeployment
)

$ErrorActionPreference = 'Stop'
if (-not $ApproveAzureDeployment) {
    throw 'This suite creates chargeable Azure infrastructure. Supply -ApproveAzureDeployment only for an authorized, isolated test subscription.'
}

$directory = (Resolve-Path -LiteralPath $ExampleDirectory).Path
$allowedRoots = @('virtual-network', 'storage-account') | ForEach-Object {
    [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\..\modules\$_\examples")) + [System.IO.Path]::DirectorySeparatorChar
}
if (-not ($allowedRoots | Where-Object { $directory.StartsWith($_, [System.StringComparison]::OrdinalIgnoreCase) })) {
    throw 'ExampleDirectory must be a runnable example within a copied module, not an arbitrary Terraform root.'
}
if (-not (Test-Path -LiteralPath (Join-Path $directory 'main.tf'))) {
    throw 'The selected example must contain main.tf.'
}
if (Test-Path -LiteralPath (Join-Path $directory 'terraform.tfstate')) {
    throw 'An existing Terraform state was found. Use a fresh checkout; existing state must never be destroyed by this runner.'
}
if (($env:TF_WORKSPACE -and $env:TF_WORKSPACE -ne 'default') -or
    (Test-Path -LiteralPath (Join-Path $directory '.terraform\environment'))) {
    throw 'A non-default Terraform workspace may be selected. Use a fresh checkout and the default workspace.'
}

$variables = @(
    foreach ($entry in $TerraformVariables.GetEnumerator()) {
        "-var=$($entry.Key)=$($entry.Value)"
    }
)
$plan = Join-Path ([System.IO.Path]::GetTempPath()) "avm-acceptance-$([guid]::NewGuid().ToString('N')).tfplan"
& terraform "-chdir=$directory" init -backend=false -input=false -no-color
if ($LASTEXITCODE -ne 0) {
    throw "Initialization failed for $directory."
}

try {
    & terraform "-chdir=$directory" plan -input=false -no-color "-out=$plan" @variables
    if ($LASTEXITCODE -ne 0) {
        throw "Planning failed for $directory."
    }

    try {
        & terraform "-chdir=$directory" apply -input=false -no-color $plan
        if ($LASTEXITCODE -ne 0) {
            throw "Deployment failed for $directory; cleanup will be attempted."
        }

        & terraform "-chdir=$directory" plan -input=false -no-color -detailed-exitcode @variables
        if ($LASTEXITCODE -eq 2) {
            throw "Idempotency failed for ${directory}: the second plan contains changes."
        }
        if ($LASTEXITCODE -ne 0) {
            throw "Idempotency planning failed for $directory."
        }
    }
    finally {
        & terraform "-chdir=$directory" destroy -auto-approve -input=false -no-color @variables
        if ($LASTEXITCODE -ne 0) {
            throw "Cleanup failed for $directory. Inspect its Terraform state and remove remaining test infrastructure manually."
        }
    }
}
finally {
    if (Test-Path -LiteralPath $plan) {
        Remove-Item -LiteralPath $plan -Force
    }
}
