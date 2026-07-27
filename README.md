# caret

A minimal shell prompt: **directory + git branch + exit-status arrow**. Nothing else.
No dirty-worktree marker, no language-version segments, no command-duration timer.

```
~/code/caret main ❯
```

## Why this exists, and why it isn't "starship but trimmed"

[starship](https://starship.rs) is a config-driven **framework**: every shell writes to
a pipe, execs the `starship` binary, which parses a TOML config on load and runs a
generic module-dispatch loop — even for modules that render nothing. That's the
architecture, not the config. Trimming the config to fewer modules doesn't remove the
per-render fork/exec, the TOML parse, or the dispatch machinery.

caret takes a different approach entirely: **every renderer is shell-native code using
only that shell's own builtins.** No subprocess is ever spawned to render the prompt.
Config is resolved into plain variables once, at shell startup — never re-parsed at
render time.

This is a testable, not just claimed, property. Every renderer's test suite includes a
"zero-fork proof": the prompt is rendered with `PATH` completely empty. If it still
renders correctly, no external command could possibly have been used — there was
nothing on `PATH` to find. See `tests/*.bats`, `tests/fish_test.fish`, and
`tests/ps1_test.ps1` for the "prompt renders identically with PATH completely empty"
test in each.

### Benchmark

Measured on this machine with [hyperfine](https://github.com/sharkdp/hyperfine)
(`bench/compare-starship.sh`, 200+ runs per benchmark), rendering inside a dirty
Rust+Node git repo with a diverged upstream (so git-status/language-version modules in
the other tools do real work, not a short-circuited empty case):

| Tool | Config | mean render time |
|---|---|---|
| **caret.zsh** | — | **4.5 ms** *(includes zsh startup + source)* |
| **caret.bash** | — | **5.1 ms** *(includes bash startup + source)* |
| oh-my-zsh | `robbyrussell` theme (caret's direct inspiration) | 3.2 ms *(includes zsh startup + source)* |
| starship | default (no config file) | 10.0 ms *(render only, shell already warm)* |
| oh-my-posh | `robbyrussell.omp.json` (official port of the same theme) | 9.2 ms *(render only)* |
| oh-my-posh | `jandedobbeleer.omp.json` (its own default) | 12.7 ms *(render only)* |

Run it yourself — these numbers are specific to this machine and will vary on yours:

```sh
nix shell nixpkgs#hyperfine nixpkgs#starship nixpkgs#oh-my-zsh nixpkgs#oh-my-posh nixpkgs#git \
  -c bash bench/compare-starship.sh
```

Any tool missing from your environment is skipped with a clear message rather than
guessed at. `CARET_BENCH_RUNS` controls the iteration count (default 200).

**Read this honestly, not just favorably.** starship and oh-my-posh are 2-3x slower
than caret here — that's real, and it's the architecture this project exists to avoid:
every one of those renders forks/execs a separate binary and, for starship and
oh-my-posh's own default theme, parses a config file on top. But **oh-my-zsh's
robbyrussell theme — caret's direct inspiration — is itself zero-fork for the segments
it renders, and it's about 1.3-1.6ms *faster* than caret in this measurement.** caret
does not claim to be faster than robbyrussell; the two are architecturally similar
(both builtin-only) and close enough that the difference is mostly the cost of caret's
additional correctness work: resolving `gitdir:` pointers for worktrees and submodules
(robbyrussell does not), an in-progress-operation indicator, and doing the equivalent
work identically across zsh, bash, fish, and PowerShell rather than one shell's script.

caret's actual case for existing isn't "faster than everything" — it's "as fast as the
fastest possible architecture (zero-fork), portable across four shells with one shared
behavioral contract, and correct on worktrees/submodules/rebases that robbyrussell
doesn't handle." Against the config-driven frameworks (starship, oh-my-posh), the speed
gap is real and is the point. Against robbyrussell specifically, the case is
portability and correctness, not raw speed — and this project says so rather than
hiding it behind a rigged benchmark.

## What it shows

- **Directory**, truncated to the last N path components (default 3, `~` collapsed).
- **Git branch**, resolved by walking up from `$PWD` to the nearest `.git`, parsing the
  `gitdir:` pointer file for worktrees and submodules, and reading `HEAD` with the
  shell's own `read`/equivalent builtin. Detached HEAD shows a 7-character SHA.
- An **in-progress-operation indicator** (`branch|rebase`, `branch|merge`,
  `branch|cherry-pick`, `branch|bisect`) via stat-only checks — no forks. On by default,
  one line to disable.
- An **arrow** (`❯`) colored green on success, red on failure, based on the exit status
  of the last command.

What it deliberately does **not** show: dirty-worktree status (`git status` requires a
fork and gets slow in large repos — rejected explicitly), language/runtime versions,
command duration, hostname, or anything else. If you want those, caret isn't the right
tool; that's a deliberate scope boundary, not a missing feature.

## Supported shells

| Shell | File | Notes |
|---|---|---|
| zsh | `caret.zsh` | `chpwd_functions` for gitdir caching, `precmd_functions` for render |
| bash | `caret.bash` | `PROMPT_COMMAND`; works unmodified under Git Bash / MSYS on Windows |
| fish | `caret.fish` | `--on-variable PWD` for caching, `string` builtins only |
| PowerShell | `caret.ps1` | `prompt` function; see the note on `$LASTEXITCODE` below |

All four are tested against the same fixture set (clean repo, detached HEAD, linked
worktree, submodule, mid-rebase, non-repo) and produce the same *information* for the
same fixture (exact byte sequences differ per shell's native color mechanism — see
`tests/cross-shell.sh`).

### A note on PowerShell and exit status

PowerShell resets `$?` to `True` the moment *any* function is called — including the
`prompt` function itself — before its body runs. This means `$?` cannot be read
reliably from inside a custom prompt at all; it's a real PowerShell limitation, not a
caret bug (see [starship#3686](https://github.com/starship/starship/issues/3686) for
the same issue hitting starship). `caret.ps1` reads `$LASTEXITCODE` instead, which
reflects the exit code of the last *native* command (cargo, npm, git, ...) — the case
people actually care about in a prompt. Pure-cmdlet failures with no native command
involved won't flip the arrow red.

## Installation

### Via Nix (flake + Home Manager)

```nix
{
  inputs.caret.url = "github:cdprice02/caret";

  outputs = { home-manager, caret, ... }: {
    # in your home-manager modules:
    imports = [ caret.homeManagerModules.default ];
    programs.caret = {
      enable = true;
      # all optional, shown with defaults:
      enableZshIntegration = true;
      enableBashIntegration = true;
      enableFishIntegration = true;
      truncationLength = 3;
      showGitOp = true;
      arrow = "❯";
    };
  };
}
```

Or just the package, without the module:

```sh
nix run github:cdprice02/caret
```

### Plain clone-and-source (no Nix, any OS)

```sh
git clone https://github.com/cdprice02/caret.git ~/.caret
```

**zsh** — add to `~/.zshrc`:
```sh
source ~/.caret/caret.zsh
```

**bash** — add to `~/.bashrc` (and works unmodified in Git Bash's `~/.bashrc` on Windows):
```sh
source ~/.caret/caret.bash
```

**fish** — add to `~/.config/fish/config.fish`:
```fish
source ~/.caret/caret.fish
```

**PowerShell** — add to your `$PROFILE` (find its path with `echo $PROFILE`):
```powershell
. "$HOME\.caret\caret.ps1"
```

## Configuration

All four renderers read the same knobs, via shell variables (POSIX shells) or global
PowerShell variables:

| POSIX var | PowerShell var | Default | Meaning |
|---|---|---|---|
| `CARET_TRUNC_LEN` | `$CaretTruncLen` | `3` | Trailing path components to show (`0` = full path) |
| `CARET_SHOW_GITOP` | `$CaretShowGitOp` | `1` / `$true` | Show the in-progress-operation indicator |
| `CARET_COLOR_OK` | `$CaretColorOk` | `green` | Arrow color on success |
| `CARET_COLOR_ERR` | `$CaretColorErr` | `red` | Arrow color on failure |
| `CARET_COLOR_DIR` | `$CaretColorDir` | `blue` | Directory color |
| `CARET_COLOR_GIT` | `$CaretColorGit` | `yellow` | Branch color |
| `CARET_ARROW` | `$CaretArrow` | `❯` | Arrow glyph |

Set these *before* sourcing the script.

## Testing

```sh
nix flake check                              # runs everything below, hermetically
nix shell nixpkgs#bats nixpkgs#git -c bats tests/zsh.bats tests/bash.bats
nix shell nixpkgs#fish nixpkgs#git -c fish tests/fish_test.fish
nix shell nixpkgs#powershell nixpkgs#git -c pwsh -NoProfile -File tests/ps1_test.ps1
bash tests/cross-shell.sh                    # cross-shell consistency
```

CI (`.github/workflows/ci.yml`) runs the full matrix — {ubuntu, macos, windows} ×
{zsh, bash, fish, pwsh} — plus a dedicated Git Bash job on Windows proving `caret.bash`
works completely unmodified under MSYS.

`tests/gen-fixtures.sh` builds real git repo states (worktrees and submodules embed
absolute paths in their `gitdir:` pointers, so these can't be vendored as static
fixtures — they're generated fresh on every test run instead).

## License

MIT — see [LICENSE](LICENSE).
