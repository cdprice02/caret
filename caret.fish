# caret.fish — zero-subprocess minimal prompt for fish.
#
# Same contract as caret.zsh / caret.bash: every operation is a fish
# builtin (`string`, `read`, `test`, `set`). No command is forked/exec'd
# to render the prompt.

if not set -q CARET_TRUNC_LEN
    set -g CARET_TRUNC_LEN 3
end
if not set -q CARET_SHOW_GITOP
    set -g CARET_SHOW_GITOP 1
end
if not set -q CARET_COLOR_OK
    set -g CARET_COLOR_OK green
end
if not set -q CARET_COLOR_ERR
    set -g CARET_COLOR_ERR red
end
if not set -q CARET_COLOR_DIR
    set -g CARET_COLOR_DIR blue
end
if not set -q CARET_COLOR_GIT
    set -g CARET_COLOR_GIT yellow
end
if not set -q CARET_ARROW
    set -g CARET_ARROW ❯
end

# Precompute escapes once at load, via the `set_color` builtin (not an
# external binary in fish — it's implemented in the shell itself).
set -g _caret_dir_pre (set_color $CARET_COLOR_DIR)
set -g _caret_git_pre (set_color $CARET_COLOR_GIT)
set -g _caret_ok_pre (set_color $CARET_COLOR_OK)
set -g _caret_err_pre (set_color $CARET_COLOR_ERR)
set -g _caret_reset (set_color normal)

set -g _caret_gitdir ""
set -g _caret_gitdir_checked ""

function _caret_find_gitdir --argument-names start_dir
    set -l dir $start_dir
    while test -n "$dir"
        set -l candidate "$dir/.git"
        if test -d "$candidate"
            echo $candidate
            return 0
        else if test -f "$candidate"
            read -l line <"$candidate"
            set -l resolved (string replace -r '^gitdir: ' '' -- $line)
            if not string match -q '/*' -- $resolved
                set resolved "$dir/$resolved"
            end
            echo $resolved
            return 0
        end
        if test "$dir" = "/"
            return 1
        end
        set dir (string replace -r '/[^/]*$' '' -- $dir)
        if test -z "$dir"
            set dir "/"
        end
    end
    return 1
end

function _caret_on_pwd --on-variable PWD
    set -g _caret_gitdir_checked $PWD
    set -g _caret_gitdir (_caret_find_gitdir $PWD)
end

function _caret_branch
    if test "$_caret_gitdir_checked" != "$PWD"
        _caret_on_pwd
    end
    if test -z "$_caret_gitdir"
        return 1
    end
    set -l head_file "$_caret_gitdir/HEAD"
    if not test -r "$head_file"
        return 1
    end
    read -l line <$head_file
    if string match -q 'ref: refs/heads/*' -- $line
        string replace -r '^ref: refs/heads/' '' -- $line
    else if string match -qr '^[0-9a-f]{40}$' -- $line
        string sub -l 7 -- $line
    else
        echo $line
    end
end

function _caret_gitop
    if test "$CARET_SHOW_GITOP" != "1"
        return 1
    end
    if test -z "$_caret_gitdir"
        return 1
    end
    set -l g $_caret_gitdir
    if test -d "$g/rebase-merge"; or test -d "$g/rebase-apply"
        echo rebase
    else if test -f "$g/MERGE_HEAD"
        echo merge
    else if test -f "$g/CHERRY_PICK_HEAD"
        echo cherry-pick
    else if test -f "$g/BISECT_LOG"
        echo bisect
    else
        return 1
    end
end

function _caret_dir
    set -l p (string replace -r "^$HOME" '~' -- $PWD)
    if test $CARET_TRUNC_LEN -gt 0
        set -l parts (string split '/' -- $p)
        if test (count $parts) -gt $CARET_TRUNC_LEN
            set -l tail_start (math (count $parts) - $CARET_TRUNC_LEN + 1)
            string join '/' -- $parts[$tail_start..-1]
            return
        end
    end
    echo $p
end

function fish_prompt
    set -l last_status $status
    set -l branch (_caret_branch)
    set -l line "$_caret_dir_pre"(_caret_dir)"$_caret_reset"
    if test -n "$branch"
        set -l gitop (_caret_gitop)
        if test -n "$gitop"
            set line "$line $_caret_git_pre$branch|$gitop$_caret_reset"
        else
            set line "$line $_caret_git_pre$branch$_caret_reset"
        end
    end
    set -l arrow_pre $_caret_ok_pre
    if test $last_status -ne 0
        set arrow_pre $_caret_err_pre
    end
    echo -n "$line $arrow_pre$CARET_ARROW$_caret_reset "
end

_caret_on_pwd
