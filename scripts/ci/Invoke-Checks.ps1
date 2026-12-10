# Optional local runner for credential-free module, naming/mock, unit and default-example checks.
# The workflow runs these Terraform checks directly.

[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('naming', 'virtual-network', 'storage-account', 'resource-group')][string] $Module)

. (Join-Path $PSScriptRoot 'Common.ps1')
$directory = Get-CiModuleDirectory $Module
Invoke-CiCommand terraform @("-chdir=$directory", 'init', '-backend=false', '-input=false', '-no-color')
Invoke-CiCommand terraform @("-chdir=$directory", 'fmt', '-check', '-recursive')
Invoke-CiCommand terraform @("-chdir=$directory", 'validate', '-no-color')
$files = @(Get-ChildItem -LiteralPath (Join-Path $directory 'tests') -File -Filter '*.tftest.hcl')
if ($files.Count -eq 0) { throw "No top-level test suites were found for $Module." }
foreach ($file in $files) {
    $filter = Join-Path 'tests' $file.Name
    Invoke-CiTest -Directory $directory -Name "$Module-$($file.BaseName)" -TestArguments @("-filter=$filter")
}
if ($Module -ne 'naming') {
    $unit = Join-Path 'tests' 'unit'
    Invoke-CiCommand terraform @("-chdir=$directory", 'init', '-backend=false', '-input=false', "-test-directory=$unit", '-no-color')
    Invoke-CiTest -Directory $directory -Name "$Module-unit" -TestArguments @("-test-directory=$unit")
    $example = Join-Path $directory 'examples\default'
    Invoke-CiCommand terraform @("-chdir=$example", 'init', '-backend=false', '-input=false', '-no-color')
    Invoke-CiCommand terraform @("-chdir=$example", 'validate', '-no-color')
}
