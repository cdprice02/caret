# tests/ps1_test.ps1 — fixture and no-fork tests for caret.ps1.
# Plain script rather than Pester: keeps the dependency footprint identical
# to the other three renderers (no test-framework install required beyond
# PowerShell itself) and keeps assertions symmetric with tests/*.bats and
# tests/fish_test.fish.

$ErrorActionPreference = 'Stop'
$CaretDir = Split-Path -Parent $PSScriptRoot
$FixDir = & bash "$CaretDir/tests/gen-fixtures.sh"

$script:TestCount = 0
$script:FailCount = 0

function Assert-Contains($Desc, $Needle, $Haystack) {
    $script:TestCount++
    if ($Haystack -like "*$Needle*") {
        Write-Output "ok $($script:TestCount) $Desc"
    } else {
        Write-Output "not ok $($script:TestCount) $Desc"
        Write-Output "#   expected to contain: $Needle"
        Write-Output "#   got: $Haystack"
        $script:FailCount++
    }
}

function Assert-NotContains($Desc, $Needle, $Haystack) {
    $script:TestCount++
    if ($Haystack -notlike "*$Needle*") {
        Write-Output "ok $($script:TestCount) $Desc"
    } else {
        Write-Output "not ok $($script:TestCount) $Desc"
        Write-Output "#   expected NOT to contain: $Needle"
        Write-Output "#   got: $Haystack"
        $script:FailCount++
    }
}

function Assert-Match($Desc, $Pattern, $Haystack) {
    $script:TestCount++
    if ($Haystack -match $Pattern) {
        Write-Output "ok $($script:TestCount) $Desc"
    } else {
        Write-Output "not ok $($script:TestCount) $Desc"
        Write-Output "#   expected to match: $Pattern"
        Write-Output "#   got: $Haystack"
        $script:FailCount++
    }
}

function Render($Dir, $ExitCode = 0) {
    $prevLoc = Get-Location
    try {
        Set-Location $Dir
        . "$CaretDir/caret.ps1"
        # Force cache recompute for this directory.
        $global:_caretGitDirChecked = $null
        # Simulate a native command's exit code — this is the signal
        # caret.ps1 actually reads (see caret.ps1 for why $? is unusable).
        $global:LASTEXITCODE = $ExitCode
        return (prompt)
    } finally {
        Set-Location $prevLoc
    }
}

Assert-Contains "clean repo shows branch main" "main" (Render "$FixDir/clean")
Assert-Contains "linked worktree shows its own branch" "wt-branch" (Render "$FixDir/worktree")
Assert-Contains "submodule shows main via gitdir: pointer" "main" (Render "$FixDir/submod-outer/sub")
Assert-Contains "mid-rebase shows rebase indicator" "rebase" (Render "$FixDir/rebase-fixture")
Assert-NotContains "non-repo dir shows no branch" "main" (Render "$FixDir/nonrepo")

$detached = Render "$FixDir/detached"
Assert-NotContains "detached HEAD hides ref name" "refs/heads" $detached
Assert-Match "detached HEAD shows 7-char sha" "[0-9a-f]{7}" $detached

$okRender = Render "$FixDir/nonrepo" 0
$errRender = Render "$FixDir/nonrepo" 1
$script:TestCount++
if ($okRender.Contains("$([char]27)[32m")) {
    Write-Output "ok $($script:TestCount) exit status 0 renders green (ESC[32m)"
} else {
    Write-Output "not ok $($script:TestCount) exit status 0 renders green (ESC[32m)"
    $script:FailCount++
}
$script:TestCount++
if ($errRender.Contains("$([char]27)[31m")) {
    Write-Output "ok $($script:TestCount) exit status nonzero renders red (ESC[31m)"
} else {
    Write-Output "not ok $($script:TestCount) exit status nonzero renders red (ESC[31m)"
    $script:FailCount++
}

# Zero-fork proof: render with PATH completely empty. All git/gitdir
# resolution in caret.ps1 uses Test-Path/Get-Content/Join-Path — .NET/cmdlet
# calls resolved in-process — never External Command invocation, so this
# must succeed identically with no PATH at all.
$withPath = Render "$FixDir/clean" 0
$prevPath = $env:PATH
try {
    $env:PATH = ''
    $withoutPath = Render "$FixDir/clean" 0
} finally {
    $env:PATH = $prevPath
}
$script:TestCount++
if ($withPath -eq $withoutPath) {
    Write-Output "ok $($script:TestCount) prompt renders identically with PATH completely empty (zero-fork proof)"
} else {
    Write-Output "not ok $($script:TestCount) prompt renders identically with PATH completely empty (zero-fork proof)"
    Write-Output "#   with PATH:    $withPath"
    Write-Output "#   without PATH: $withoutPath"
    $script:FailCount++
}

Remove-Item -Recurse -Force $FixDir

Write-Output "1..$($script:TestCount)"
if ($script:FailCount -gt 0) {
    Write-Output "# $($script:FailCount) failing"
    exit 1
}
exit 0
