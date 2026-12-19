<#
    test_deploy.ps1 - Tools/deploy.ps1 leaves exactly the files the TOC lists,
    however -AddOnsPath is written (#151, Wildly #94): a relative path, or one holding "..",
    made its purge delete the Family/ files it had just copied, with exit 0.

    Every deploy goes to a new temporary folder, never to the client:
    -AddOnsPath is always passed. run.ps1 runs this with the libraries it tested.
#>

param(
    [Parameter(Mandatory)][string]$Lua,
    [Parameter(Mandatory)][string]$Library,
    [Parameter(Mandatory)][string]$LibGlass
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$deploy = Join-Path $RepoRoot "Tools\deploy.ps1"
# Absolute before the Push-Location below: a caller's relative path would
# otherwise be looked for in the temporary folder.
$Lua = (Resolve-Path -LiteralPath $Lua).Path
$Library = (Resolve-Path -LiteralPath $Library).Path
$LibGlass = (Resolve-Path -LiteralPath $LibGlass).Path

# Priestly's own files, as the TOC lists them. Libs/ is the libraries' to check.
$expected = @("Priestly.toc") + @(Get-Content -LiteralPath (Join-Path $RepoRoot "Priestly.toc") |
    ForEach-Object { $_.Trim() } |
    Where-Object { $_ -and -not $_.StartsWith("#") -and $_ -like "*.lua" } |
    ForEach-Object { $_.Replace('\', '/') }) | Sort-Object

$script:passed = 0
$script:failed = 0
function Check {
    param([bool]$Ok, [string]$What)
    if ($Ok) { $script:passed++ } else { $script:failed++; Write-Host "  FAIL: $What" -ForegroundColor Red }
}

$temp = Join-Path ([System.IO.Path]::GetTempPath()) ("priestly-deploy-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path (Join-Path $temp "other") -Force | Out-Null
Push-Location -LiteralPath $temp
try {
    $cases = [ordered]@{
        absolute = Join-Path $temp "absolute"
        relative = ".\relative"
        dots     = "$temp\other\..\dots"
        slash    = "$temp\slash\"
    }
    foreach ($name in $cases.Keys) {
        $dest = Join-Path $temp "$name\Priestly"
        # What an older deploy left: the purge must still take these away.
        New-Item -ItemType Directory -Path (Join-Path $dest "Family\old") -Force | Out-Null
        foreach ($stale in "Stale.lua", "Family\Stale.lua", "Family\old\Stale.lua") {
            Set-Content -LiteralPath (Join-Path $dest $stale) -Value "-- stale"
        }

        $out = & pwsh -NoProfile -File $deploy -AddOnsPath $cases[$name] -Lua $Lua -Library $Library -LibGlass $LibGlass 2>&1
        $code = $LASTEXITCODE
        Check ($code -eq 0) "$name path: the deploy exits 0 (got $code): $(@($out)[-1])"

        $got = @(Get-ChildItem -LiteralPath $dest -File -Recurse |
            ForEach-Object { [System.IO.Path]::GetRelativePath($dest, $_.FullName).Replace('\', '/') } |
            Where-Object { $_ -notlike "Libs/*" } | Sort-Object)
        $missing = @($expected | Where-Object { $got -notcontains $_ })
        $extra = @($got | Where-Object { $expected -notcontains $_ })
        Check ($missing.Count -eq 0) "$name path: missing from the deploy: $($missing -join ', ')"
        Check ($extra.Count -eq 0) "$name path: stale files left: $($extra -join ', ')"
        Check (Test-Path -LiteralPath (Join-Path $dest "Libs\LibGroupBuffs-1.0\LibGroupBuffs.lua")) "$name path: LibGroupBuffs is there"
        Check (Test-Path -LiteralPath (Join-Path $dest "Libs\LibGlass-1.0\LibGlass-1.0.xml")) "$name path: LibGlass is there"
    }
} finally {
    Pop-Location
    Remove-Item -LiteralPath $temp -Recurse -Force
}

Write-Host "-- test_deploy.ps1 test_deploy: $script:passed passed, $script:failed failed"
if ($script:failed -gt 0) { exit 1 }
exit 0
