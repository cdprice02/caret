# caret.bash — zero-subprocess minimal prompt for bash.
#
# Same contract as caret.zsh: every operation is a bash builtin, no command
# is ever forked/exec'd to render the prompt. Works unmodified under Git
# Bash / MSYS on Windows (MSYS presents POSIX paths and a real bash).

: "${CARET_TRUNC_LEN:=3}"
: "${CARET_SHOW_GITOP:=1}"
: "${CARET_COLOR_OK:=32}"    # ANSI green
: "${CARET_COLOR_ERR:=31}"   # ANSI red
: "${CARET_COLOR_DIR:=34}"   # ANSI blue
: "${CARET_COLOR_GIT:=33}"   # ANSI yellow
: "${CARET_ARROW:=❯}"

# Precompute escapes once at source time.
_caret_dir_pre=$'\001\033['"${CARET_COLOR_DIR}"$'m\002'
_caret_git_pre=$'\001\033['"${CARET_COLOR_GIT}"$'m\002'
_caret_ok_pre=$'\001\033['"${CARET_COLOR_OK}"$'m\002'
_caret_err_pre=$'\001\033['"${CARET_COLOR_ERR}"$'m\002'
_caret_reset=$'\001\033[0m\002'

_caret_gitdir=""
_caret_gitdir_checked=""

_caret_find_gitdir() {
  local dir="$1" candidate resolved line
  while [[ -n "$dir" ]]; do
    candidate="$dir/.git"
    if [[ -d "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    elif [[ -f "$candidate" ]]; then
      IFS= read -r line <"$candidate"
      resolved="${line#gitdir: }"
      [[ "$resolved" = /* ]] || resolved="$dir/$resolved"
      printf '%s\n' "$resolved"
      return 0
    fi
    [[ "$dir" == "/" ]] && return 1
    dir="${dir%/*}"
    [[ -z "$dir" ]] && dir="/"
  done
  return 1
}

_caret_maybe_refresh() {
  if [[ "$_caret_gitdir_checked" != "$PWD" ]]; then
    _caret_gitdir_checked="$PWD"
    _caret_gitdir="$(_caret_find_gitdir "$PWD")"
  fi
}

_caret_branch() {
  _caret_maybe_refresh
  [[ -n "$_caret_gitdir" ]] || return 1
  local head_file="$_caret_gitdir/HEAD" line
  [[ -r "$head_file" ]] || return 1
  IFS= read -r line <"$head_file"
  case "$line" in
    "ref: refs/heads/"*)
      printf '%s' "${line#ref: refs/heads/}"
      ;;
    [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]*)
      printf '%s' "${line:0:7}"
      ;;
    *)
      printf '%s' "$line"
      ;;
  esac
}

_caret_gitop() {
  [[ "$CARET_SHOW_GITOP" == "1" ]] || return 1
  [[ -n "$_caret_gitdir" ]] || return 1
  local g="$_caret_gitdir"
  if [[ -d "$g/rebase-merge" || -d "$g/rebase-apply" ]]; then
    printf 'rebase'
  elif [[ -f "$g/MERGE_HEAD" ]]; then
    printf 'merge'
  elif [[ -f "$g/CHERRY_PICK_HEAD" ]]; then
    printf 'cherry-pick'
  elif [[ -f "$g/BISECT_LOG" ]]; then
    printf 'bisect'
  else
    return 1
  fi
}

_caret_dir() {
  local pwd_expanded="$PWD"
  [[ "$pwd_expanded" == "$HOME"* ]] && pwd_expanded="~${pwd_expanded#$HOME}"
  if (( CARET_TRUNC_LEN > 0 )); then
    local -a parts
    IFS='/' read -ra parts <<<"$pwd_expanded"
    # drop empty leading element from a leading slash
    [[ -z "${parts[0]}" ]] && parts=("${parts[@]:1}")
    local n=${#parts[@]}
    if (( n > CARET_TRUNC_LEN )); then
      local -a tail=("${parts[@]: -CARET_TRUNC_LEN}")
      local joined
      printf -v joined '%s/' "${tail[@]}"
      printf '%s' "${joined%/}"
      return
    fi
  fi
  printf '%s' "$pwd_expanded"
}

caret_precmd() {
  local branch gitop line
  branch="$(_caret_branch)"
  line="${_caret_dir_pre}$(_caret_dir)${_caret_reset}"
  if [[ -n "$branch" ]]; then
    gitop="$(_caret_gitop)"
    if [[ -n "$gitop" ]]; then
      line+=" ${_caret_git_pre}${branch}|${gitop}${_caret_reset}"
    else
      line+=" ${_caret_git_pre}${branch}${_caret_reset}"
    fi
  fi
  local arrow_pre="${_caret_ok_pre}"
  [[ "$1" -ne 0 ]] && arrow_pre="${_caret_err_pre}"
  PS1="${line} ${arrow_pre}${CARET_ARROW}${_caret_reset} "
}

# Capture exit status before anything else runs, then build PS1.
_caret_prompt_command() {
  local status=$?
  caret_precmd "$status"
}
PROMPT_COMMAND="_caret_prompt_command${PROMPT_COMMAND:+; $PROMPT_COMMAND}"

_caret_maybe_refresh
caret_precmd 0
