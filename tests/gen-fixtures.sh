#!/usr/bin/env bash
# tests/gen-fixtures.sh — builds real git repo states into a temp directory
# on demand. Repos with worktree/submodule pointers embed absolute paths, so
# they cannot be vendored as static fixtures — this script (re)creates them
# fresh for every test run, in CI and locally alike.
#
# Usage: FIXDIR=$(tests/gen-fixtures.sh) ; use "$FIXDIR/<name>" per below.
#
# Produces, under $FIXDIR:
#   clean/            branch "main", one commit
#   detached/         detached HEAD at that same commit
#   worktree/         linked worktree of clean/, on branch "wt-branch"
#   submod-outer/sub  submodule checkout of clean/
#   rebase-fixture/   a real conflicted mid-rebase (rebase-merge present)
#   nonrepo/          plain empty directory, not a git repo
set -euo pipefail

FIXDIR=$(mktemp -d)
export GIT_AUTHOR_NAME=caret-test
export GIT_AUTHOR_EMAIL=caret-test@example.com
export GIT_COMMITTER_NAME=caret-test
export GIT_COMMITTER_EMAIL=caret-test@example.com

git() { command git -c protocol.file.allow=always "$@"; }

mkdir -p "$FIXDIR/clean" && (cd "$FIXDIR/clean" && \
  git init -q -b main && touch f && git add f && git commit -qm init)

(cd "$FIXDIR" && git clone -q clean detached && cd detached && \
  git checkout -q "$(git rev-parse HEAD)")

(cd "$FIXDIR/clean" && git branch -q wt-branch && \
  git worktree add -q "$FIXDIR/worktree" wt-branch)

mkdir -p "$FIXDIR/submod-outer" && (cd "$FIXDIR/submod-outer" && \
  git init -q -b main && git submodule add -q "$FIXDIR/clean" sub >/dev/null 2>&1)

(cd "$FIXDIR" && git clone -q clean rebase-fixture && cd rebase-fixture && \
  git checkout -q -b feature && \
  printf 'one\n' >>f && git add f && git commit -qm "feature change" && \
  git checkout -q main && \
  printf 'two\n' >>f && git add f && git commit -qm "main change" && \
  git checkout -q feature && \
  (git rebase main >/dev/null 2>&1 || true))

mkdir -p "$FIXDIR/nonrepo"

printf '%s\n' "$FIXDIR"
