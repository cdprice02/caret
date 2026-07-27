#!/usr/bin/env fish
# tests/fish_test.fish — fixture and no-fork tests for caret.fish.
# Fish has no bats-equivalent in common use, so this is a small
# hand-rolled runner with the same fixtures and assertions as
# tests/zsh.bats / tests/bash.bats.

set -l script_dir (dirname (status filename))
set -g CARET_DIR (realpath "$script_dir/..")
set -g FIXDIR (bash $CARET_DIR/tests/gen-fixtures.sh)
set -g _fail_count 0
set -g _test_count 0

function _render
    set -l dir $argv[1]
    set -l exit_status 0
    if test (count $argv) -ge 2
        set exit_status $argv[2]
    end
    fish -C "
        source '$CARET_DIR/caret.fish'
        function _caret_fake_exit
            return $exit_status
        end
        _caret_fake_exit
        cd '$dir'
        fish_prompt
    "
end

function _assert_contains
    set -g _test_count (math $_test_count + 1)
    if string match -q "*$argv[2]*" -- $argv[3]
        echo "ok $_test_count $argv[1]"
    else
        echo "not ok $_test_count $argv[1]"
        echo "#   expected to contain: $argv[2]"
        echo "#   got: $argv[3]"
        set -g _fail_count (math $_fail_count + 1)
    end
end

function _assert_not_contains
    set -g _test_count (math $_test_count + 1)
    if string match -q "*$argv[2]*" -- $argv[3]
        echo "not ok $_test_count $argv[1]"
        echo "#   expected NOT to contain: $argv[2]"
        echo "#   got: $argv[3]"
        set -g _fail_count (math $_fail_count + 1)
    else
        echo "ok $_test_count $argv[1]"
    end
end

function _assert_eq
    set -g _test_count (math $_test_count + 1)
    if test "$argv[2]" = "$argv[3]"
        echo "ok $_test_count $argv[1]"
    else
        echo "not ok $_test_count $argv[1]"
        echo "#   expected: $argv[2]"
        echo "#   got:      $argv[3]"
        set -g _fail_count (math $_fail_count + 1)
    end
end

_assert_contains "clean repo shows branch main" "main" (_render "$FIXDIR/clean")
_assert_contains "linked worktree shows its own branch" "wt-branch" (_render "$FIXDIR/worktree")
_assert_contains "submodule shows main via gitdir: pointer" "main" (_render "$FIXDIR/submod-outer/sub")
_assert_contains "mid-rebase shows rebase indicator" "rebase" (_render "$FIXDIR/rebase-fixture")
_assert_not_contains "non-repo dir shows no branch" "main" (_render "$FIXDIR/nonrepo")

set -l detached_out (_render "$FIXDIR/detached")
_assert_not_contains "detached HEAD hides ref name" "refs/heads" "$detached_out"
if string match -qr '[0-9a-f]{7}' -- "$detached_out"
    _assert_contains "detached HEAD shows 7-char sha" "" "matched"
else
    _assert_contains "detached HEAD shows 7-char sha" "SHOULD_MATCH" "$detached_out"
end

# Zero-fork proof: render with PATH completely empty.
set -l with_path (_render "$FIXDIR/clean" 0)
set -l without_path (fish -C "
    set -e PATH
    source '$CARET_DIR/caret.fish'
    cd '$FIXDIR/clean'
    fish_prompt
" 2>&1)
_assert_eq "prompt renders identically with PATH empty (zero-fork proof)" "$with_path" "$without_path"

rm -rf "$FIXDIR"

echo "1..$_test_count"
if test $_fail_count -gt 0
    echo "# $_fail_count failing"
    exit 1
end
exit 0
