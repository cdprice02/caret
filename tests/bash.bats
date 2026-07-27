#!/usr/bin/env bats
# tests/bash.bats — fixture and no-fork tests for caret.bash.
# Mirrors tests/zsh.bats; see tests/golden.md for the shared behavioral spec.

setup() {
  CARET_DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
  FIXDIR="$(bash "$CARET_DIR/tests/gen-fixtures.sh")"
}

teardown() {
  rm -rf "$FIXDIR"
}

_render() {
  local dir="$1" exit_status="${2:-0}"
  ( cd "$dir" && bash --norc --noprofile -c "
    source '$CARET_DIR/caret.bash'
    (exit $exit_status)
    _caret_prompt_command
    printf '%s' \"\$PS1\"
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
  local bash_bin
  bash_bin="$(command -v bash)"
  out_with_path="$(_render "$FIXDIR/clean" 0)"
  out_without_path="$(cd "$FIXDIR/clean" && "$bash_bin" --norc --noprofile -c "
    PATH=
    source '$CARET_DIR/caret.bash'
    (exit 0)
    _caret_prompt_command
    printf '%s' \"\$PS1\"
  " 2>&1)"
  [ "$out_with_path" = "$out_without_path" ]
}

@test "cd-based cache invalidates correctly between two repos" {
  out="$( ( cd "$FIXDIR/clean" && bash --norc --noprofile -c "
    source '$CARET_DIR/caret.bash'
    _caret_prompt_command
    cd '$FIXDIR/worktree'
    _caret_prompt_command
    printf '%s' \"\$PS1\"
  " ) )"
  [[ "$out" == *"wt-branch"* ]]
}
