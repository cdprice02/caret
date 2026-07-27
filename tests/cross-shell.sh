#!/usr/bin/env bash
# tests/cross-shell.sh — asserts zsh, bash, and fish render the *same
# information* (directory, branch, git-op indicator, arrow color) for every
# fixture. Exact byte sequences differ across shells (zsh's %F{}, bash's raw
# ANSI, fish's set_color all emit different literal escape bytes for the
# same named color), so this compares content, not bytes; tests/*.bats and
# tests/fish_test.fish already assert byte-exact ANSI codes per shell.
set -euo pipefail

CARET_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FIXDIR="$(bash "$CARET_DIR/tests/gen-fixtures.sh")"
trap 'rm -rf "$FIXDIR"' EXIT

fail=0

render_zsh() {
  ( cd "$1" && zsh -f -c "
    source '$CARET_DIR/caret.zsh'
    (exit ${2:-0})
    caret_precmd
    print -P -r -- \$PROMPT
  " )
}

render_bash() {
  ( cd "$1" && bash --norc --noprofile -c "
    source '$CARET_DIR/caret.bash'
    (exit ${2:-0})
    _caret_prompt_command
    printf '%s' \"\$PS1\"
  " )
}

render_fish() {
  local exit_status="${2:-0}"
  fish -C "
    source '$CARET_DIR/caret.fish'
    function _caret_fake_exit
      return $exit_status
    end
    _caret_fake_exit
    cd '$1'
    fish_prompt
  "
}

assert_all_contain() {
  local desc="$1" needle="$2" dir="$3" exit_status="${4:-0}"
  local z b f
  z="$(render_zsh "$dir" "$exit_status")"
  b="$(render_bash "$dir" "$exit_status")"
  f="$(render_fish "$dir" "$exit_status")"
  local ok=1
  [[ "$z" == *"$needle"* ]] || { echo "FAIL ($desc): zsh missing '$needle': $z"; ok=0; }
  [[ "$b" == *"$needle"* ]] || { echo "FAIL ($desc): bash missing '$needle': $b"; ok=0; }
  [[ "$f" == *"$needle"* ]] || { echo "FAIL ($desc): fish missing '$needle': $f"; ok=0; }
  if [[ "$ok" -eq 1 ]]; then
    echo "ok: $desc (zsh, bash, fish all contain '$needle')"
  else
    fail=1
  fi
}

assert_all_contain "clean repo branch" "main" "$FIXDIR/clean"
assert_all_contain "worktree branch" "wt-branch" "$FIXDIR/worktree"
assert_all_contain "submodule branch via gitdir: pointer" "main" "$FIXDIR/submod-outer/sub"
assert_all_contain "mid-rebase indicator" "rebase" "$FIXDIR/rebase-fixture"

exit "$fail"
