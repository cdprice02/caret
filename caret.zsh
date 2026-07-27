# caret.zsh — zero-subprocess minimal prompt for zsh.
#
# Architecture: every operation below is a zsh builtin. No command is ever
# forked or exec'd to render the prompt. Config is resolved into plain
# variables once, at source time — never re-parsed at render time.
#
# Shows: directory (truncated) + git branch (+ optional in-progress-op flag)
# + exit-status arrow. Nothing else. No dirty-worktree marker by design.

# ── Config (override before sourcing, or export as env vars) ───────────────
: "${CARET_TRUNC_LEN:=3}"          # directory truncation length (0 = full path)
: "${CARET_SHOW_GITOP:=1}"         # show rebase/merge/cherry-pick indicator
: "${CARET_COLOR_OK:=green}"       # arrow color on success
: "${CARET_COLOR_ERR:=red}"        # arrow color on failure
: "${CARET_COLOR_DIR:=blue}"       # directory color
: "${CARET_COLOR_GIT:=yellow}"     # git branch color
: "${CARET_ARROW:=❯}"              # arrow glyph

# Precompute color escapes once — never parsed/looked-up at render time.
typeset -g _caret_dir_pre="%F{${CARET_COLOR_DIR}}"
typeset -g _caret_git_pre="%F{${CARET_COLOR_GIT}}"
typeset -g _caret_ok_pre="%F{${CARET_COLOR_OK}}"
typeset -g _caret_err_pre="%F{${CARET_COLOR_ERR}}"
typeset -g _caret_reset="%f"

# Per-directory git-dir cache, invalidated on cd via chpwd.
typeset -g _caret_gitdir=""
typeset -g _caret_gitdir_checked=""

# Walk up from $1 looking for a .git entry (dir or file). Echoes the
# resolved git-common-dir (handles worktrees/submodules via `gitdir:`
# pointer files) or nothing if not inside a repo. Builtin-only: no `git`,
# no `find`, no subshell command substitution of external tools.
_caret_find_gitdir() {
  local dir="$1" candidate resolved line
  while [[ -n "$dir" ]]; do
    candidate="$dir/.git"
    if [[ -d "$candidate" ]]; then
      print -r -- "$candidate"
      return 0
    elif [[ -f "$candidate" ]]; then
      # Worktree/submodule: file contains "gitdir: <path>"
      IFS= read -r line <"$candidate"
      resolved="${line#gitdir: }"
      [[ "$resolved" = /* ]] || resolved="$dir/$resolved"
      print -r -- "$resolved"
      return 0
    fi
    [[ "$dir" = "/" ]] && return 1
    dir="${dir%/*}"
    [[ -z "$dir" ]] && dir="/"
  done
  return 1
}

# Recompute the cached gitdir only when PWD actually changes.
_caret_chpwd() {
  _caret_gitdir_checked="$PWD"
  _caret_gitdir="$(_caret_find_gitdir "$PWD")"
}
typeset -ga chpwd_functions
chpwd_functions+=(_caret_chpwd)

# Read HEAD fresh on every render (cheap builtin read; branch/commit state
# can change without $PWD changing, so this must not be cached).
_caret_branch() {
  [[ "$_caret_gitdir_checked" == "$PWD" ]] || _caret_chpwd
  [[ -n "$_caret_gitdir" ]] || return 1

  local head_file="$_caret_gitdir/HEAD" line
  [[ -r "$head_file" ]] || return 1
  IFS= read -r line <"$head_file"

  if [[ "$line" == ref:\ refs/heads/* ]]; then
    print -r -- "${line#ref: refs/heads/}"
  elif [[ "$line" =~ ^[0-9a-f]{40}$ ]]; then
    print -r -- "${line[1,7]}"
  else
    print -r -- "$line"
  fi
}

# Stat-only in-progress-operation check — no forks.
_caret_gitop() {
  [[ "$CARET_SHOW_GITOP" == "1" ]] || return 1
  [[ -n "$_caret_gitdir" ]] || return 1
  local g="$_caret_gitdir"
  if [[ -d "$g/rebase-merge" || -d "$g/rebase-apply" ]]; then
    print -r -- "rebase"
  elif [[ -f "$g/MERGE_HEAD" ]]; then
    print -r -- "merge"
  elif [[ -f "$g/CHERRY_PICK_HEAD" ]]; then
    print -r -- "cherry-pick"
  elif [[ -f "$g/BISECT_LOG" ]]; then
    print -r -- "bisect"
  else
    return 1
  fi
}

# Directory segment, truncated to the last N components via zsh's own
# prompt-expansion (%~ then a builtin parameter expansion) — no external fmt.
_caret_dir() {
  local pwd_expanded="${PWD/#$HOME/~}"
  if (( CARET_TRUNC_LEN > 0 )); then
    local -a parts
    parts=("${(s:/:)pwd_expanded}")
    if (( ${#parts} > CARET_TRUNC_LEN )); then
      print -r -- "${(j:/:)parts[-CARET_TRUNC_LEN,-1]}"
      return
    fi
  fi
  print -r -- "$pwd_expanded"
}

caret_precmd() {
  local exit_status=$?
  local branch gitop arrow_pre
  branch="$(_caret_branch)"
  local -a segs
  segs=("${_caret_dir_pre}$(_caret_dir)${_caret_reset}")
  if [[ -n "$branch" ]]; then
    gitop="$(_caret_gitop)"
    if [[ -n "$gitop" ]]; then
      segs+=("${_caret_git_pre}${branch}|${gitop}${_caret_reset}")
    else
      segs+=("${_caret_git_pre}${branch}${_caret_reset}")
    fi
  fi
  local ok_pre="${_caret_err_pre}"
  (( exit_status == 0 )) && ok_pre="${_caret_ok_pre}"
  PROMPT="${(j: :)segs} ${ok_pre}${CARET_ARROW}${_caret_reset} "
}

typeset -ga precmd_functions
# Prepend, not append — caret_precmd must run before any other precmd hook
# has a chance to run a command and disturb $?.
precmd_functions=(caret_precmd $precmd_functions)

setopt PROMPT_SUBST
_caret_chpwd
caret_precmd
