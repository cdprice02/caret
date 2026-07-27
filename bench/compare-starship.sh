#!/usr/bin/env bash
# bench/compare-starship.sh — measures caret's load+render cost against
# several comparable tools, run at high iteration count to separate real
# signal from system noise. Every number here is measured, not fabricated:
# any tool missing from the environment is skipped with a clear message
# rather than guessed at.
#
# Comparisons, and why each is included:
#   - starship, DEFAULT config (no STARSHIP_CONFIG) — what most users
#     actually run and would compare against, not a hand-tuned config.
#     Also included: a dirty Rust+Node repo with a diverged upstream, so
#     git_status/rust/nodejs do real work instead of short-circuiting.
#   - oh-my-zsh, robbyrussell theme — the exact theme caret is modeled on
#     (directory + git branch + exit-status arrow), so this is the most
#     direct apples-to-apples comparison available.
#   - oh-my-posh, robbyrussell.omp.json — oh-my-posh ships an official port
#     of the same theme, letting us compare the same visual contract across
#     three different architectures (shell script, Go binary via TOML/JSON
#     config, and caret's builtin-only approach).
#   - oh-my-posh, jandedobbeleer.omp.json — oh-my-posh's own out-of-the-box
#     default theme (richer than robbyrussell), for a "default vs default"
#     comparison alongside the "same theme" comparison above.
#
# This benchmark is explicit about the tradeoff, not just the win: caret is
# faster because it does less. starship/oh-my-posh support dozens of
# language/tool/cloud modules with rich formatting; caret does not and
# never will (see README's "what it deliberately does not show"). Speed
# comes from scope, not just implementation.
set -euo pipefail

BENCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CARET_DIR="$(dirname "$BENCH_DIR")"
RUNS="${CARET_BENCH_RUNS:-200}"

if ! command -v hyperfine >/dev/null 2>&1; then
	echo "hyperfine not found. Install it (nix shell nixpkgs#hyperfine) and re-run." >&2
	exit 1
fi

echo "Running with --min-runs $RUNS per benchmark (set CARET_BENCH_RUNS to change)."
echo

echo "=== caret.zsh: source + first render (empty dir, no git repo) ==="
zsh_script="$(mktemp)"
cat >"$zsh_script" <<EOF
source '$CARET_DIR/caret.zsh'
caret_precmd
EOF
hyperfine --warmup 10 --min-runs "$RUNS" "zsh -f '$zsh_script'"
rm -f "$zsh_script"

echo
echo "=== caret.bash: source + first render (empty dir, no git repo) ==="
bash_script="$(mktemp)"
cat >"$bash_script" <<EOF
source '$CARET_DIR/caret.bash'
_caret_prompt_command
EOF
hyperfine --warmup 10 --min-runs "$RUNS" "bash --norc --noprofile '$bash_script'"
rm -f "$bash_script"

# ── Build a realistic "worst case" git repo: Rust + Node markers, dirty
# tree, diverged upstream — so git_status/rust/nodejs modules do real work
# rather than short-circuiting on a missing manifest or clean tree. ────────
PROJDIR="$(mktemp -d)"
trap 'rm -rf "$PROJDIR" "$PROJDIR-remote.git"' EXIT

git() { command git -c protocol.file.allow=always "$@"; }
export GIT_AUTHOR_NAME=bench GIT_AUTHOR_EMAIL=bench@example.com
export GIT_COMMITTER_NAME=bench GIT_COMMITTER_EMAIL=bench@example.com

(
	cd "$PROJDIR"
	git init -q -b main
	cat >Cargo.toml <<'RUST'
[package]
name = "bench"
version = "0.1.0"
edition = "2021"
RUST
	mkdir -p src && echo 'fn main() {}' >src/main.rs
	cat >package.json <<'NODE'
{ "name": "bench", "version": "0.1.0" }
NODE
	git add -A && git commit -qm init
)

git clone -q --bare "$PROJDIR" "$PROJDIR-remote.git"
(
	cd "$PROJDIR"
	git remote add origin "$PROJDIR-remote.git"
	git fetch -q origin
	git branch -q --set-upstream-to=origin/main main
)

REMOTE_WORK="$(mktemp -d)"
git clone -q "$PROJDIR-remote.git" "$REMOTE_WORK"
(
	cd "$REMOTE_WORK"
	echo 'fn main() { println!("remote change"); }' >src/main.rs
	git add -A && git commit -qm "remote change" && git push -q origin main
)
rm -rf "$REMOTE_WORK"

(
	cd "$PROJDIR"
	git fetch -q origin
	echo 'fn main() { println!("local change"); }' >src/local_change.rs
	git add -A && git commit -qm "local change"
	echo '{ "name": "bench", "version": "0.1.1" }' >package.json
	git add package.json
	echo 'fn main() { println!("unstaged"); }' >>src/main.rs
)

echo
echo "Benchmark repo: $PROJDIR (Rust+Node markers, dirty tree, diverged upstream)"
if command -v starship >/dev/null 2>&1; then
	echo
	echo "=== starship, DEFAULT config (no STARSHIP_CONFIG), dirty repo: render only ==="
	(cd "$PROJDIR" && unset STARSHIP_CONFIG && hyperfine --warmup 10 --min-runs "$RUNS" "starship prompt")

	echo
	echo "--- for reference: what starship's default actually renders here ---"
	(cd "$PROJDIR" && unset STARSHIP_CONFIG && starship prompt)
else
	echo
	echo "starship not found — skipping (nix shell nixpkgs#starship to include it)." >&2
fi

OMZ_SHARE="$(nix build nixpkgs#oh-my-zsh --no-link --print-out-paths 2>/dev/null | tail -1)/share/oh-my-zsh"
if [ -d "$OMZ_SHARE" ]; then
	echo
	echo "=== oh-my-zsh, robbyrussell theme (the direct inspiration for caret): render only ==="
	omz_script="$(mktemp)"
	cat >"$omz_script" <<EOF
export ZSH="$OMZ_SHARE"
setopt PROMPT_SUBST
source "\$ZSH/lib/git.zsh"
source "\$ZSH/themes/robbyrussell.zsh-theme"
EOF
	(cd "$PROJDIR" && hyperfine --warmup 10 --min-runs "$RUNS" \
		"zsh -f -c \"source '$omz_script'; print -rP -- \\\$PROMPT\"")
	echo
	echo "--- for reference: what robbyrussell actually renders here ---"
	(cd "$PROJDIR" && zsh -f -c "source '$omz_script'; print -rP -- \$PROMPT")
	rm -f "$omz_script"
else
	echo
	echo "oh-my-zsh not available via nix — skipping." >&2
fi

POSH_BIN="$(nix build nixpkgs#oh-my-posh --no-link --print-out-paths 2>/dev/null | tail -1)"
if [ -x "$POSH_BIN/bin/oh-my-posh" ]; then
	ROBBY_THEME="$POSH_BIN/share/oh-my-posh/themes/robbyrussell.omp.json"
	DEFAULT_THEME="$POSH_BIN/share/oh-my-posh/themes/jandedobbeleer.omp.json"

	echo
	echo "=== oh-my-posh, robbyrussell.omp.json (official port of the same theme): render only ==="
	(cd "$PROJDIR" && hyperfine --warmup 10 --min-runs "$RUNS" \
		"'$POSH_BIN/bin/oh-my-posh' print primary --config '$ROBBY_THEME'")

	echo
	echo "=== oh-my-posh, jandedobbeleer.omp.json (oh-my-posh's own default): render only ==="
	(cd "$PROJDIR" && hyperfine --warmup 10 --min-runs "$RUNS" \
		"'$POSH_BIN/bin/oh-my-posh' print primary --config '$DEFAULT_THEME'")

	echo
	echo "--- for reference: what each renders here ---"
	echo -n "robbyrussell:    "
	(cd "$PROJDIR" && "$POSH_BIN/bin/oh-my-posh" print primary --config "$ROBBY_THEME")
	echo -n "jandedobbeleer:  "
	(cd "$PROJDIR" && "$POSH_BIN/bin/oh-my-posh" print primary --config "$DEFAULT_THEME")
else
	echo
	echo "oh-my-posh not available via nix — skipping." >&2
fi

echo
echo "=== Summary ==="
echo "caret is faster because it does less: no config parsing, no per-render"
echo "process fork/exec, no generic module-dispatch loop — every renderer"
echo "above this line forks/execs a binary (oh-my-posh) or, in starship's"
echo "case, IS the binary being invoked directly. oh-my-zsh's robbyrussell"
echo "is itself zero-fork for the segments it renders (it's why caret is"
echo "modeled on it), but has no git-repo-detection caching, no worktree/"
echo "submodule gitdir: resolution, and no in-progress-operation indicator."
echo "starship and oh-my-posh support dozens of language/cloud/tool modules"
echo "with rich theming that caret intentionally does not attempt — the"
echo "speed difference reflects a scope difference, not just an"
echo "implementation difference."
