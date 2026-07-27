#!/usr/bin/env bats
# tests/zsh.bats — fixture and no-fork tests for caret.zsh.

setup() {
  CARET_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  FIXDIR="$(bash "$CARET_DIR/tests/gen-fixtures.sh")"
}

teardown() {
  rm -rf "$FIXDIR"
}

# Renders the prompt for a given directory + exit status and echoes the
# raw PROMPT string. Sourced non-interactively — zsh still runs precmd
# hooks when we call caret_precmd directly.
_render() {
  local dir="$1" exit_status="${2:-0}"
  ( cd "$dir" && zsh -f -c "
    source '$CARET_DIR/caret.zsh'
    (exit $exit_status)
    caret_precmd
    print -P -r -- \$PROMPT
  ")
}

@test "clean repo shows branch main" {
  run _render "$FIXDIR/clean"
  [ "$status" -eq 0 ]
  [[ "$output" == *"main"* ]]
}

@test "detached HEAD shows 7-char sha, not a ref name" {
  run _render "$FIXDIR/detached"
  [ "$status" -eq 0 ]
  [[ "$output" != *"refs/heads"* ]]
  [[ "$output" =~ [0-9a-f]{7} ]]
}

@test "linked worktree resolves gitdir: pointer and shows its own branch" {
  run _render "$FIXDIR/worktree"
  [ "$status" -eq 0 ]
  [[ "$output" == *"wt-branch"* ]]
}

@test "submodule resolves gitdir: pointer and shows main" {
  run _render "$FIXDIR/submod-outer/sub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"main"* ]]
}

@test "mid-rebase shows the rebase indicator" {
  run _render "$FIXDIR/rebase-fixture"
  [ "$status" -eq 0 ]
  [[ "$output" == *"rebase"* ]]
}

@test "non-repo directory shows no branch segment" {
  run _render "$FIXDIR/nonrepo"
  [ "$status" -eq 0 ]
  [[ "$output" != *"main"* ]]
}

@test "exit status 0 renders green (32), nonzero renders red (31)" {
  run _render "$FIXDIR/nonrepo" 0
  ok_output="$output"
  run _render "$FIXDIR/nonrepo" 1
  err_output="$output"
  [[ "$ok_output" == *$'\033[32m'* ]]
  [[ "$err_output" == *$'\033[31m'* ]]
}

@test "prompt renders identically with PATH completely empty (zero-fork proof)" {
  local zsh_bin
  zsh_bin="$(command -v zsh)"
  out_with_path="$(_render "$FIXDIR/clean" 0)"
  out_without_path="$(cd "$FIXDIR/clean" && "$zsh_bin" -f -c "
    PATH=
    source '$CARET_DIR/caret.zsh'
    (exit 0)
    caret_precmd
    print -P -r -- \$PROMPT
  " 2>&1)"
  [ "$out_with_path" = "$out_without_path" ]
}

@test "cd-based cache invalidates correctly between two repos" {
  out="$( ( cd "$FIXDIR/clean" && zsh -f -c "
    source '$CARET_DIR/caret.zsh'
    caret_precmd
    cd '$FIXDIR/worktree'
    caret_precmd
    print -P -r -- \$PROMPT
  " ) )"
  [[ "$out" == *"wt-branch"* ]]
}
