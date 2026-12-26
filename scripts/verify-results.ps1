[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '..')
Import-Module (Join-Path $PSScriptRoot 'SqlDemo.psm1') -Force
Import-DemoEnv

$results = @()
$tests = @(
    'VerifySchema.sql',
    'VerifySeedData.sql',
    'VerifyIndexDefinitions.sql',
    'VerifyQueryResults.sql'
)

foreach ($test in $tests) {
    $path = Join-Path $root "tests\$test"
    $out = Join-Path $root "artifacts\verification-results\$test.out.txt"
    try {
        Invoke-SqlFile -Database 'KeyLookupOptimizationDemo' -Path $path -OutputPath $out
        $results += [pscustomobject]@{ Test = $test; Status = 'PASS'; Detail = (Get-Content $out -Raw) }
        Write-Host "PASS $test"
    }
    catch {
        $results += [pscustomobject]@{ Test = $test; Status = 'FAIL'; Detail = $_.Exception.Message }
        Write-Host "FAIL $test : $($_.Exception.Message)"
    }
}

$results | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $root 'artifacts\verification-results\verify-results.json')
$failed = @($results | Where-Object { $_.Status -ne 'PASS' })
if ($failed.Count -gt 0) { throw "$($failed.Count) verification test(s) failed." }
Write-Host 'All verification tests passed.'
