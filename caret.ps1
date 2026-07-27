# caret.ps1 — zero-subprocess minimal prompt for PowerShell (Windows).
#
# Same contract as the POSIX renderers: every operation is a PowerShell
# cmdlet/operator resolved in-process (no External Command / no Start-Process,
# no calls to git.exe). No command is ever forked to render the prompt.

if (-not (Test-Path Variable:Global:CaretTruncLen))   { $global:CaretTruncLen = 3 }
if (-not (Test-Path Variable:Global:CaretShowGitOp))  { $global:CaretShowGitOp = $true }
if (-not (Test-Path Variable:Global:CaretColorOk))    { $global:CaretColorOk = 'Green' }
if (-not (Test-Path Variable:Global:CaretColorErr))   { $global:CaretColorErr = 'Red' }
if (-not (Test-Path Variable:Global:CaretColorDir))   { $global:CaretColorDir = 'Blue' }
if (-not (Test-Path Variable:Global:CaretColorGit))   { $global:CaretColorGit = 'Yellow' }
if (-not (Test-Path Variable:Global:CaretArrow))      { $global:CaretArrow = '❯' }

$global:_caretGitDir = $null
$global:_caretGitDirChecked = $null

function _CaretFindGitDir {
    param([string]$StartDir)
    $dir = $StartDir
    while ($dir) {
        $candidate = Join-Path $dir '.git'
        if (Test-Path -LiteralPath $candidate -PathType Container) {
            return $candidate
        } elseif (Test-Path -LiteralPath $candidate -PathType Leaf) {
            $line = Get-Content -LiteralPath $candidate -TotalCount 1
            $resolved = $line -replace '^gitdir: ', ''
            if (-not [System.IO.Path]::IsPathRooted($resolved)) {
                $resolved = Join-Path $dir $resolved
            }
            return $resolved
        }
        $parent = Split-Path -Path $dir -Parent
        if ($parent -eq $dir -or [string]::IsNullOrEmpty($parent)) { return $null }
        $dir = $parent
    }
    return $null
}

function _CaretRefresh {
    $cwd = (Get-Location).Path
    if ($global:_caretGitDirChecked -ne $cwd) {
        $global:_caretGitDirChecked = $cwd
        $global:_caretGitDir = _CaretFindGitDir -StartDir $cwd
    }
}

function _CaretBranch {
    _CaretRefresh
    if (-not $global:_caretGitDir) { return $null }
    $headFile = Join-Path $global:_caretGitDir 'HEAD'
    if (-not (Test-Path -LiteralPath $headFile)) { return $null }
    $line = Get-Content -LiteralPath $headFile -TotalCount 1
    if ($line -like 'ref: refs/heads/*') {
        return $line.Substring('ref: refs/heads/'.Length)
    } elseif ($line -match '^[0-9a-f]{40}$') {
        return $line.Substring(0, 7)
    } else {
        return $line
    }
}

function _CaretGitOp {
    if (-not $global:CaretShowGitOp) { return $null }
    if (-not $global:_caretGitDir) { return $null }
    $g = $global:_caretGitDir
    if ((Test-Path (Join-Path $g 'rebase-merge')) -or (Test-Path (Join-Path $g 'rebase-apply'))) {
        return 'rebase'
    } elseif (Test-Path (Join-Path $g 'MERGE_HEAD')) {
        return 'merge'
    } elseif (Test-Path (Join-Path $g 'CHERRY_PICK_HEAD')) {
        return 'cherry-pick'
    } elseif (Test-Path (Join-Path $g 'BISECT_LOG')) {
        return 'bisect'
    }
    return $null
}

function _CaretDir {
    $p = (Get-Location).Path -replace '\\', '/'
    $home_ = $env:USERPROFILE -replace '\\', '/'
    if ($home_ -and $p.StartsWith($home_)) {
        $p = '~' + $p.Substring($home_.Length)
    }
    if ($global:CaretTruncLen -gt 0) {
        $parts = $p -split '/' | Where-Object { $_ -ne '' }
        if ($parts.Count -gt $global:CaretTruncLen) {
            $tail = $parts[($parts.Count - $global:CaretTruncLen)..($parts.Count - 1)]
            return ($tail -join '/')
        }
    }
    return $p
}

# Precompute ANSI escapes once at load — PowerShell 7+ (pwsh, the only
# PowerShell that matters for new setups) honors ANSI escapes in the console
# natively, same as the POSIX renderers, so the whole prompt can be built as
# one string and returned, exactly like caret.zsh / caret.bash / caret.fish.
$script:_caretColorMap = @{
    Black   = 30; Red     = 31; Green   = 32; Yellow  = 33
    Blue    = 34; Magenta = 35; Cyan    = 36; White   = 37
}
function _CaretAnsi([string]$ColorName) {
    $code = $script:_caretColorMap[$ColorName]
    if (-not $code) { $code = 37 }
    return "$([char]27)[${code}m"
}
$global:_caretDirPre = _CaretAnsi $global:CaretColorDir
$global:_caretGitPre = _CaretAnsi $global:CaretColorGit
$global:_caretOkPre  = _CaretAnsi $global:CaretColorOk
$global:_caretErrPre = _CaretAnsi $global:CaretColorErr
$global:_caretReset  = "$([char]27)[0m"

function prompt {
    # PowerShell resets $? to True on *any* function call, including this
    # one, before its body runs — so $? cannot be read reliably inside a
    # prompt function (this is a documented PowerShell/starship-ecosystem
    # limitation, not something fixable at the script level; see
    # https://github.com/starship/starship/issues/3686). $LASTEXITCODE is
    # the reliable signal and is what actually matters day to day: it
    # reflects the exit code of the last *native* command (cargo, npm,
    # git, ...), which is what people care about in a prompt. Pure-cmdlet
    # failures (e.g. `Get-Item` on a missing path) are not reflected here —
    # know this limitation and check $Error[0] manually if you need it.
    $lastExit = $global:LASTEXITCODE

    $dirText = _CaretDir
    $branch = _CaretBranch

    $line = "$($global:_caretDirPre)$dirText$($global:_caretReset)"
    if ($branch) {
        $gitop = _CaretGitOp
        if ($gitop) {
            $line += " $($global:_caretGitPre)$branch|$gitop$($global:_caretReset)"
        } else {
            $line += " $($global:_caretGitPre)$branch$($global:_caretReset)"
        }
    }

    $arrowColor = $global:_caretOkPre
    if ($lastExit -and $lastExit -ne 0) { $arrowColor = $global:_caretErrPre }
    $line += " $arrowColor$($global:CaretArrow)$($global:_caretReset) "

    # Restore $LASTEXITCODE so downstream consumers still see the real value
    # (the cmdlet calls above may have touched it).
    $global:LASTEXITCODE = $lastExit
    return $line
}
