# Run the selected module's real-Azure integration suites with native Terraform teardown.
# Runner loss or teardown failure can require manual cleanup.

[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('virtual-network', 'storage-account', 'resource-group')][string] $Module)

. (Join-Path $PSScriptRoot 'Common.ps1')
$directory = Get-CiModuleDirectory $Module
$tests = Join-Path 'tests' 'integration'
if (@(Get-ChildItem -LiteralPath (Join-Path $directory $tests) -File -Filter '*.tftest.hcl').Count -eq 0) {
    throw "No Azure integration suites were found for $Module."
}
Invoke-CiCommand terraform @("-chdir=$directory", 'init', '-backend=false', '-input=false', "-test-directory=$tests", '-no-color')
Write-CiSummary 'Azure integration tests use native Terraform teardown. Hard runner loss can leave resources requiring manual cleanup; these fixtures are not modified or included in ledger-based deletion.'
Invoke-CiTest -Directory $directory -Name "$Module-integration" -TestArguments @("-test-directory=$tests")
