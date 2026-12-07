# Resolve the tested commit and trust flags from GitHub event JSON and optional manual PR inputs.
# Manual PR runs must still match the exact reviewed head SHA before context outputs are emitted.

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$event = Get-Content -LiteralPath $env:GITHUB_EVENT_PATH -Raw | ConvertFrom-Json -AsHashtable
$repository = $env:GITHUB_REPOSITORY
$pr = $event['pull_request']
$sha = if ($pr) { $pr['head']['sha'] } else { $env:GITHUB_SHA }
$base = if ($pr) { $pr['base']['sha'] } else { $event['before'] }
$pullRequest = [bool]$pr
$prRepository = if ($pr) { $pr['head']['repo'] } else { $null }
$authorized = (-not $pr) -or (
    $prRepository -and $prRepository['full_name'] -ceq $repository -and
    $env:GITHUB_ACTOR -cne 'dependabot[bot]'
)
$publish = $authorized
if ($env:GITHUB_EVENT_NAME -ceq 'workflow_dispatch') {
    $number = [string]$env:REQUESTED_PR
    $expected = [string]$env:EXPECTED_SHA
    if (([bool]$number) -ne ([bool]$expected)) { throw 'Supply both pr_number and expected_sha.' }
    if ($number) {
        if ($number -notmatch '^[1-9][0-9]*$' -or $expected -notmatch '^[a-f0-9]{40}$') {
            throw 'Invalid PR number or immutable head SHA.'
        }
        if (-not $env:GH_TOKEN) { throw 'GH_TOKEN is required to verify the reviewed PR head.' }
        $headers = @{
            Authorization = "Bearer $env:GH_TOKEN"
            Accept        = 'application/vnd.github+json'
        }
        $uri = "$env:GITHUB_API_URL/repos/$repository/pulls/$number"
        $reviewed = Invoke-RestMethod -Method Get -Uri $uri -Headers $headers -ErrorAction Stop
        if ($reviewed.state -cne 'open' -or $reviewed.head.sha -cne $expected) {
            throw 'The PR must be open and still have the explicitly reviewed head SHA.'
        }
        $sha = $expected
        $base = $reviewed.base.sha
        $pullRequest = $true
    } else {
        $base = ''
    }
    $authorized = $true
    $publish = $true
}
$outputs = [ordered]@{
    checkout_ref     = $sha
    cloud_authorized = $authorized.ToString().ToLowerInvariant()
    publish          = $publish.ToString().ToLowerInvariant()
    base_ref         = if ($base -and $base -notmatch '^0+$') { $base } else { '' }
    pull_request     = $pullRequest.ToString().ToLowerInvariant()
}
foreach ($name in $outputs.Keys) {
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value "$name=$($outputs[$name])"
}
