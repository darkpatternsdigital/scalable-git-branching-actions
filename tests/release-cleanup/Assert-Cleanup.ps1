#!/usr/bin/env pwsh
<#
.SYNOPSIS
Asserts the sandbox from New-Sandbox.ps1 after release-cleanup ran for
feature/a and feature/b.
#>
Param(
    [Parameter(Mandatory)][string] $Path,
    [Parameter(Mandatory)][string] $ToolsPath
)

$ErrorActionPreference = 'Stop'
$failures = @()

Push-Location $Path
# The tools start some git processes via ProcessStartInfo, which uses the .NET
# current directory rather than PowerShell's location.
$previousDirectory = [Environment]::CurrentDirectory
[Environment]::CurrentDirectory = (Get-Location).Path
try {
    git fetch -q --prune origin
    if ($LASTEXITCODE -ne 0) { throw 'git fetch failed' }

    $remoteBranches = @(git for-each-ref --format='%(refname:lstrip=3)' refs/remotes/origin)
    foreach ($gone in 'feature/a', 'feature/b') {
        if ($gone -in $remoteBranches) { $failures += "$gone should have been deleted from origin" }
    }
    if ('feature/c' -notin $remoteBranches) { $failures += 'feature/c should still exist on origin' }

    $tracked = @(git ls-tree -r --name-only 'origin/$dependencies')
    foreach ($gone in 'feature/a', 'feature/b') {
        if ($gone -in $tracked) { $failures += "$gone should no longer be tracked in `$dependencies" }
    }

    $cDeps = @(& (Join-Path $ToolsPath 'git-show-deps.ps1') -target feature/c -quiet | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if (($cDeps -join ',') -ne 'main') {
        $failures += "feature/c should depend on main; found '$($cDeps -join ',')'"
    }
} finally {
    [Environment]::CurrentDirectory = $previousDirectory
    Pop-Location
}

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { Write-Host "FAIL: $_" }
    exit 1
}
Write-Host 'release-cleanup assertions passed'
