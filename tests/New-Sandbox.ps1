#!/usr/bin/env pwsh
<#
.SYNOPSIS
Builds a sandbox repository (pushing to a local bare remote) for exercising
the actions in this repository.

    feature/a -> main      (merged; remote branch already deleted, as GitHub's auto-delete would)
    feature/b -> main      (merged; remote branch still present)
    feature/c -> feature/b (not merged; after cleaning up feature/b it must depend on main)
    feature/untracked      (pushed with plain git; not in the dependency graph)
#>
Param(
    [Parameter(Mandatory)][string] $Path,
    [Parameter(Mandatory)][string] $RemotePath,
    [Parameter(Mandatory)][string] $ToolsPath
)

$ErrorActionPreference = 'Stop'

function Invoke-Git {
    git @args
    if ($LASTEXITCODE -ne 0) { throw "git $args failed with exit code $LASTEXITCODE" }
}

function Invoke-Tool([string] $name) {
    & (Join-Path $ToolsPath "git-$name.ps1") @args
    if ($LASTEXITCODE -ne 0) { throw "git $name $args failed with exit code $LASTEXITCODE" }
}

function Add-Commit([string] $file) {
    Set-Content -Path $file -Value $file
    Invoke-Git add $file
    Invoke-Git commit -q -m "Add $file"
    Invoke-Git push -q origin HEAD
}

Invoke-Git init -q --bare -b main $RemotePath
# init + remote (not clone) so $Path may already contain files, such as the
# checkout of the actions under test in CI. Only files added below are committed.
Invoke-Git init -q -b main $Path
Push-Location $Path
# The tools start some git processes via ProcessStartInfo, which uses the .NET
# current directory rather than PowerShell's location.
$previousDirectory = [Environment]::CurrentDirectory
[Environment]::CurrentDirectory = (Get-Location).Path
try {
    Invoke-Git remote add origin $RemotePath
    Invoke-Git config user.name 'Sandbox'
    Invoke-Git config user.email 'sandbox@example.com'
    Add-Commit 'README.md'
    # tool-config requires the service line to exist on the remote.
    Invoke-Tool tool-config -defaultServiceLine main

    Invoke-Tool new feature/a
    Add-Commit 'a.txt'

    Invoke-Git checkout -q main
    Invoke-Tool new feature/b
    Add-Commit 'b.txt'

    Invoke-Tool new feature/c -dependencyBranches feature/b
    Add-Commit 'c.txt'

    Invoke-Git checkout -q -b feature/untracked main
    Add-Commit 'untracked.txt'

    # Simulate pull requests merging with merge commits.
    Invoke-Git checkout -q main
    Invoke-Git merge -q --no-ff --no-edit origin/feature/a
    Invoke-Git merge -q --no-ff --no-edit origin/feature/b
    Invoke-Git push -q origin main

    # Simulate GitHub deleting the head branch on merge.
    Invoke-Git push -q origin --delete feature/a
} finally {
    [Environment]::CurrentDirectory = $previousDirectory
    Pop-Location
}
