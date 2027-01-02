# development-environment

**English** · [Español](README.es.md)

Dotfiles + bootstrap repo. Two steps set up a brand new Windows 11 or
Ubuntu/Linux machine with the tools below (all of them, or just the ones
you pick) - no administrator/root account
required anywhere it's technically possible to avoid one.

**Pure PowerShell, no external orchestration tool.** Every script in this
repo (past the very first prerequisite step) is PowerShell 7 (`pwsh`), and
runs unmodified on both Windows and Linux. `main.ps1` *is*
the orchestrator - it calls each tool's own `install.ps1` directly, in a
fixed, explicit order, with no external dependency-resolution tool
involved. (This repo used to use [rotz](https://volllly.github.io/rotz)
for that; it was removed - see "Why no external tool" below.)

## What gets installed

| Tool                             | How                                                                                                                                                                                                                                                                                                                                                                                                        | Windows                                                        | Linux                               |
| -------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------- | ----------------------------------- |
| `git`                            | portable download, no admin                                                                                                                                                                                                                                                                                                                                                                                | `PortableGit-*-64-bit.7z.exe` from git-for-windows             | `apt` (sudo) or manual if no sudo   |
| `mise`                           | portable zip / official installer                                                                                                                                                                                                                                                                                                                                                                          | `mise-*-windows-x64.zip`                                       | `curl https://mise.run \| sh`       |
| `fonts`                          | JetBrainsMono Nerd Font from `ryanoasis/nerd-fonts` releases, **per-user** (no admin) - needed for Neovim/LazyVim icons; set as the default font in Windows Terminal                                                                                                                                                                                                                                       | `%LOCALAPPDATA%\Microsoft\Windows\Fonts` + `HKCU` registration | `~/.local/share/fonts` + `fc-cache` |
| `atac`                           | `mise use --global github:Julien-cpsn/ATAC` (mise's generic GitHub-release backend, no registry entry needed)                                                                                                                                                                                                                                                                                              | via mise                                                       | via mise                            |
| `gh` (GitHub CLI)                | `mise use --global aqua:cli/cli` (checksum and GitHub attestation verified)                                                                                                                                                                                                                                                                                                                                | via mise                                                       | via mise                            |
| `python`, `zig`                  | `mise use --global <tool>`                                                                                                                                                                                                                                                                                                                                                                                 | via mise                                                       | via mise                            |
| `rust`                           | `mise use --global rust@<RUST__VERSION>` (exact pin; only that toolchain is kept); Windows build tools per `RUST__BUILD_TOOLS`: MSVC (installed via UAC when you are an administrator) or GNU + pinned WinLibs GCC - [`rust/README.md`](rust/README.md)                                                                                                                                                    | via mise                                                       | via mise                            |
| `java`                           | `mise install` the Eclipse Temurin majors listed in `JAVA__VERSIONS` (default 8, 25) side-by-side, or `mise link` a JDK you already have (`JAVA__LOCAL_PATHS`); `JAVA__DEFAULT` set as `mise use --global` default and as the `JAVA_HOME` user variable; keeps 2 patches per major; uninstalls dropped/superseded JDKs; imports `~/.config/java/certs` into every JDK - [`java/README.md`](java/README.md) | via mise                                                       | via mise                            |
| `maven`                          | `mise use --global aqua:apache/maven@<pin>` (keeps only the pinned one), or `mise link` an existing Maven (`MAVEN__LOCAL_PATH`) - [`maven/README.md`](maven/README.md)                                                                                                                                                                                                                                     | via mise                                                       | via mise                            |
| `fzf`                            | `mise use --global aqua:junegunn/fzf` (fuzzy finder; used by yazi's `g z` and tmux's palette) - [`fzf/README.md`](fzf/README.md)                                                                                                                                                                                                                                                                           | via mise                                                       | via mise                            |
| `zoxide`                         | `mise use --global aqua:ajeetdsouza/zoxide` (recent-directory jumps: yazi, and `z`/`zi` through nav on Windows) - [`zoxide/README.md`](zoxide/README.md)                                                                                                                                                                                                                                                   | via mise                                                       | via mise                            |
| `yazi`                           | `mise use --global aqua:sxyazi/yazi` + config + `y` shell wrapper (see below)                                                                                                                                                                                                                                                                                                                              | via mise                                                       | via mise                            |
| `nav`                            | Folder navigator `t` (fzf: subfolders + recent folders), `z`/`zi`, recent-folders history, cmd aliases and prompt, `pw5`/`pw7`; scripts to `~/.local/bin` + a `$PROFILE` block - [`nav/README.md`](nav/README.md)                                                                                                                                                                                          | copied scripts                                                 | n/a (no-op)                         |
| `lazygit`                        | `mise use --global aqua:jesseduffield/lazygit` (used by LazyVim's `<leader>gg`)                                                                                                                                                                                                                                                                                                                            | via mise                                                       | via mise                            |
| `lazysql`                        | `mise use --global aqua:jorgerojas26/lazysql` (terminal SQL client) - [`lazysql/README.md`](lazysql/README.md)                                                                                                                                                                                                                                                                                             | via mise                                                       | via mise                            |
| `tmux`                           | `mise use --global aqua:tmux/tmux-builds` + config. **Linux only** - no native Windows build; Windows Terminal's panes and tabs cover that                                                                                                                                                                                                                                                                 | n/a (no-op)                                                    | via mise                            |
| `tree-sitter`                    | `mise use --global aqua:tree-sitter/tree-sitter`; nvim-treesitter builds parsers with it - [`tree-sitter/README.md`](tree-sitter/README.md)                                                                                                                                                                                                                                                                | via mise                                                       | via mise                            |
| `node`                           | `mise use --global node@<NODE__VERSION>` (exact version, else the newest LTS pinned as that version; every other Node uninstalled; Mason installs `markdownlint-cli2`, `pyright`, `markdown-toc` with npm)                                                                                                                                                                                                 | via mise                                                       | via mise                            |
| `ripgrep`                        | `mise use --global aqua:BurntSushi/ripgrep` (`rg`, Neovim's grep pickers and grug-far)                                                                                                                                                                                                                                                                                                                     | via mise                                                       | via mise                            |
| `fd`                             | `mise use --global aqua:sharkdp/fd` (Neovim's file pickers)                                                                                                                                                                                                                                                                                                                                                | via mise                                                       | via mise                            |
| `rumdl`                          | `mise use --global aqua:rvben/rumdl` (aligns markdown tables: `<leader>cT` in Neovim, `rumdl fmt` in this repo)                                                                                                                                                                                                                                                                                            | via mise                                                       | via mise                            |
| `jq`                             | `mise use --global aqua:jqlang/jq` (JSON processor: `jq .key file.json`; Claude Code hooks read their JSON input with it)                                                                                                                                                                                                                                                                                  | via mise                                                       | via mise                            |
| `bat`                            | `mise use --global aqua:sharkdp/bat` (`cat` with syntax highlighting and line numbers: `bat file.ps1`)                                                                                                                                                                                                                                                                                                     | via mise                                                       | via mise                            |
| `eza`                            | `mise use --global aqua:eza-community/eza` (`ls` with icons and git status: `eza -la --git`)                                                                                                                                                                                                                                                                                                               | via mise                                                       | via mise                            |
| `sd`                             | `mise use --global aqua:chmln/sd` (find and replace with plain regex syntax: `sd 'old' 'new' file`)                                                                                                                                                                                                                                                                                                        | via mise                                                       | via mise                            |
| `d2`                             | `mise use --global aqua:d2lang/d2` (D2 diagram language: `d2 file.d2 file.svg`; this repo's docs draw diagrams with it)                                                                                                                                                                                                                                                                                    | via mise                                                       | via mise                            |
| `neovim` + `LazyVim`             | `mise use --global aqua:neovim/neovim` + clone/update [LazyVim/starter](https://github.com/LazyVim/starter) (see below)                                                                                                                                                                                                                                                                                    | via mise                                                       | via mise                            |
| `azure-cli`                      | `mise use --global github:Azure/azure-cli` (portable release, bundled Python) - login/proxy/certificate guide in [`azure-cli/README.md`](azure-cli/README.md)                                                                                                                                                                                                                                              | via mise                                                       | via mise                            |
| `kubectl`                        | `mise use --global aqua:kubernetes/kubernetes/kubectl` + `aqua:Azure/kubelogin` (AKS Entra ID login) - [`kubectl/README.md`](kubectl/README.md)                                                                                                                                                                                                                                                            | via mise                                                       | via mise                            |
| `mcp-inspector` (off by default) | `mise use --global npm:@modelcontextprotocol/inspector` (test MCP servers: `mcp-inspector`; needs Node)                                                                                                                                                                                                                                                                                                    | via mise                                                       | via mise                            |
| `rscode` (off by default)        | `mise use --global github:rokartur/rscode` (VS Code ported to Rust/GPUI; update/reinstall/remove in [`rscode/README.md`](rscode/README.md))                                                                                                                                                                                                                                                                | via mise                                                       | via mise                            |
| `vscode`                         | Installed only if missing (Windows per-user setup, Linux `.tar.gz`) + profiles `Lite` / `NoAI-NoGit` + Workspace Trust off - [`vscode/README.md`](vscode/README.md)                                                                                                                                                                                                                                        | `%LOCALAPPDATA%\Programs\Microsoft VS Code`                    | `INSTALL_DIR/vscode`                |
| `winc`                           | `mise use --global github:DEEIX-AI/Winc`, Windows only (native Rust editor; portable `data` folder removed so settings live in `%APPDATA%\winc`; update checks off) - [`winc/README.md`](winc/README.md)                                                                                                                                                                                                   | via mise                                                       | -                                   |
| `toolbox` (off by default)       | JetBrains Toolbox App, Windows only, installed only if missing (SHA-256-checked per-user setup) + anonymous statistics off - [`toolbox/README.md`](toolbox/README.md)                                                                                                                                                                                                                                      | `%LOCALAPPDATA%\JetBrains\Toolbox`                             | -                                   |

**Which tools get installed** is decided per tool by `<TOOL>__INSTALL=true|false`
(every tool except `mise` and `git`, which everything needs), in
`defaults.properties` and overridable per machine in `application.properties`.
`-All`, the dashboard's `I` and `-Verify` cover only the tools set to `true`.
The ones set to `false` - by default `mcp-inspector`, `rscode` and, on Windows, `toolbox` - are listed under a separate "Other
installs" heading (pick them by number) and in their own `-List` section, and
`-Tool azure-cli,kubectl` still installs them (with a WARN). To leave a tool out
on one machine, e.g. `LAZYSQL__INSTALL=false`; to include one, e.g.
`KUBECTL__INSTALL=true`. If a tool set to `true` needs (`Needs`) one set to
`false` that is not on PATH either, `main.ps1` stops before installing anything
and names both.

`git` is **not** in mise's tool registry (verified against
`github.com/jdx/mise/registry/*.toml`), so it is fetched directly from its
GitHub Releases as a portable self-extracting archive instead (apt on Linux) - no winget/scoop/apt dependency, no admin.

PowerShell 7 itself is installed by the prerequisite step below, before
anything else in this table.

## Bootstrapping a new machine

Two steps: **(1) prereq** installs PowerShell 7, **(2) `main.ps1`** installs
the tools you choose.

```powershell
# Windows 11, from a normal (non-admin) PowerShell prompt
git clone <this-repo-url> $env:USERPROFILE\development-environment  # or copy the folder over
cd $env:USERPROFILE\development-environment
powershell -ExecutionPolicy Bypass -File .\prereq.ps1
```

```bash
# Ubuntu/Linux
git clone <this-repo-url> ~/development-environment  # or copy the folder over
cd ~/development-environment
bash prereq.sh
```

`prereq.ps1` first removes the "downloaded from the internet" mark
(`Zone.Identifier`, Mark of the Web) from every `.ps1` in the repo - a repo
copied as a zip would otherwise be refused by the `RemoteSigned` policy it
sets - and logs how many files it unblocked. It then asks for your
configuration (see below). If a script is ever refused anyway, run it with
the policy bypassed: `pwsh -ExecutionPolicy Bypass -File .\main.ps1`.

If Windows still refuses a script as "not digitally signed" (for example
because the repo was copied as a zip and you run a script before
`prereq.ps1`), unblock every file in the repo by hand - no admin needed;
replace the path with wherever your copy lives:

```powershell
Get-ChildItem -Path "$env:USERPROFILE\development-environment" -Recurse -File |
    Unblock-File
```

Then open a **new terminal** (so the updated PATH is picked up) and, from
the repo root:

```
pwsh ./main.ps1                  # dashboard: configuration + status, then an action
pwsh ./main.ps1 -All             # everything, non-interactive
pwsh ./main.ps1 -Verify          # status of every tool; exit code 1 if one is MISSING
pwsh ./main.ps1 -Tool fd -Reinstall   # mise re-downloads it, then the stage runs
pwsh ./main.ps1 -Outdated        # pins (<TOOL>__VERSION) that have a newer release
pwsh ./main.ps1 -Tool lazysql    # one tool (dependencies are added if missing)
pwsh ./main.ps1 -Tool neovim,fonts   # several tools (comma-separated)
pwsh ./main.ps1 -List            # print the tools and exit
pwsh ./main.ps1 -Tool azure-cli,kubectl   # tools with <TOOL>__INSTALL=false: installed when named
```

The dashboard first prints the configuration this run applies (every key
from `defaults.properties` with your overrides, each marked `default` or
`override`), then every tool with a number, its status and its installed
version:

| Status    | Meaning                                                                                                                     |
| --------- | --------------------------------------------------------------------------------------------------------------------------- |
| `OK`      | Installed (mise has it, and its command is on PATH)                                                                         |
| `MISSING` | Not in mise's global config, not installed, or its command is not on PATH                                                   |
| `DRIFT`   | Installed, but not the version pinned in `<TOOL>__VERSION` (git and mise: listed in `pins.psd1`): the next install fixes it |
| `N/A`     | Nothing to check (fonts, settings-only stages)                                                                              |
| `SKIP`    | For the other OS                                                                                                            |

A line `-> <command> resolves to ..., not mise's` under a tool means another
copy (winget, scoop, a manual install) comes first on PATH. Then pick one
action:

| Input        | Action                                                                                |
| ------------ | ------------------------------------------------------------------------------------- |
| `I` (or `A`) | Install/update every tool with `<TOOL>__INSTALL=true` (not the "Other installs")      |
| `3,5 7`      | Install those tools                                                                   |
| `R`          | Reinstall: asks which (`I` or numbers); mise re-downloads them, then their stages run |
| `V`          | Verify: print the statuses again and exit (code 1 if one is `MISSING`)                |
| `Q`          | Quit                                                                                  |

Invalid input just asks again. With no terminal attached (CI, piped input)
the dashboard refuses to run and tells you to use `-All`, `-Tool` or
`-Verify`. Reinstall forces `mise install --force` for the versions mise
already has; a tool mise does not manage just re-runs its stage (every stage
is idempotent).

Since git itself might not exist yet on a fresh machine, you can also just
copy this folder onto the new machine (USB drive, `scp`, cloud sync, etc.)
and run the prerequisite script from there - `main.ps1` installs git for
you (see "What actually runs" below).

### Configuration: `defaults.properties` + `application.properties`

Where downloads/installs/backups land, your git identity, Java majors and
tool version pins come from two files at the repo root, read as layers:

- **`defaults.properties`** (tracked): every key, its default and its
  documentation - the same on every machine (Java 8 and 25, the pinned
  Rust and Node versions, paths relative to home).
- **`application.properties`** (per machine, gitignored, it holds personal
  data): only your git identity and the keys you override on this machine.
  A key present here wins, **even with an empty value** (e.g.
  `RUST__VERSION=` = newest stable on this machine); delete the line to
  follow the default again. The other OS's keys and unknown keys are ignored.
- **`application-sample.properties`** (tracked): every key, optional ones
  included, grouped by tool and commented out. Copy only the lines you want
  to override into `application.properties`: copying the whole file
  uncommented would freeze every default on that machine. `main.ps1` warns
  when its keys and `defaults.properties`' keys differ.

Every key is named `<TOOL>__<SETTING>`: the catalog tool it configures (upper
case, `-` as `_`), two underscores, then the setting (`GIT__EMAIL`,
`MAVEN__LOCAL_PATH`, `FD__VERSION`), and both files group the keys by tool
in install order. Two prefixes are not tools: `WINDOWS__`/`LINUX__`
(directories, each read only on its OS) and `FOLDER__SHORTCUTS` (shared by
yazi and nav).

**`prereq.ps1` / `prereq.sh` configure it interactively:**

- Any key whose effective value is missing/empty/invalid is asked first -
  on a new machine that is normally just `GIT__NAME`/`GIT__EMAIL` (default
  in brackets: `git config --global` when git exists; Enter accepts it).
- Then every effective setting is printed, marked `default` or `override`,
  with `Use these settings? [Y/n/e]` - `Y`/Enter continues, `n` aborts
  cleanly (nothing installed, file untouched), `e` re-asks every value with
  the current ones as defaults.
- Saving rewrites `application.properties` with only the git identity and
  the values that differ from `defaults.properties`: a value equal to the
  default is dropped, and so are the other OS's keys and unknown keys (the
  scripts say so first). An older full file is normalized this way on `Y`.
- **Validation** (effective values): paths are relative to home or absolute
  *for this OS* (the other OS's shape is rejected and re-asked), and must be
  creatable and writable (no admin/sudo; a temp file is written/removed to
  prove it). `GIT__NAME` cannot be empty and `GIT__EMAIL` must contain `@`.
  `GIT__SSL_VERIFY` must be `true` or `false` (any case, stored lowercase;
  answering `false` prints a man-in-the-middle warning). `JAVA__VERSIONS` is
  a comma-separated list of positive integers and `JAVA__DEFAULT` must be one
  of them. Only the optional keys (`JAVA__LOCAL_PATHS`, `MAVEN__LOCAL_PATH`,
  `RUST__VERSION`, `RUST__TARGETS`, `RUST__BUILD_TOOLS`, `NODE__VERSION`,
  `FOLDER__SHORTCUTS`) and the `<TOOL>__VERSION` pins may be empty.
- **Non-interactive** (no terminal, piped input, CI): no questions. A missing
  file is created with an empty git identity and the script **fails**
  listing the keys still empty, so a first non-interactive run fails by
  design; fill in `application.properties` and re-run. An existing file is
  left untouched (with a warning if it has the other OS's keys).
- `main.ps1` refuses to run until the effective configuration is complete
  (so a hand-edited file can't skip the checks); other-OS keys only produce
  a warning there.

**Tool versions are pinned too.** Every mise-installed tool has a
`<TOOL>__VERSION` key in `defaults.properties` (`FD__VERSION=10.5.2`; a
tool's second download adds its name: `KUBECTL__KUBELOGIN_VERSION=0.2.23`),
so every machine installs the same, tested versions (`mise use
--global fd@10.5.2`). Override one per machine in `application.properties`;
an empty value means "latest at install time". Every spec is
backend-qualified (`aqua:sharkdp/fd`, not `fd`), so a change in mise's
registry can never move a tool to another backend: the short names
`neovim` and `eza` resolve to vfox plugins (Lua code, no checksum). Only
mise's built-in tools (python, zig, java, node, rust) keep their short
name. A catalog entry's `Replaces` moves an install made under the old
short name to the new key the next time its stage runs. `RUST__VERSION` (an exact
x.y.z) and `NODE__VERSION` (an exact x.y.z too) follow their own rules, and Java uses
`JAVA__VERSIONS`.
`pwsh ./main.ps1 -Outdated` lists the pins that have a newer release
(read-only); `-Verify` reports a tool installed at another version as
`DRIFT`. Tools you install yourself with `mise use -g` are untouched.

**Downloads outside mise are pinned by SHA-256.** Their version is a key
too (`GIT__VERSION`, `MISE__VERSION`, `FONTS__VERSION`,
`RUST__WINLIBS_VERSION`, `RUST__MSVC_VERSION`), and `pins.psd1` lists, per
version, the URL and SHA-256 of PortableGit, mise itself, the JetBrainsMono
Nerd Font, WinLibs GCC and the Visual Studio Build Tools bootstrapper. A version missing there fails `main.ps1` before anything runs (mise
excepted: `mise self-update` checks the release signature itself), and an
empty value means the newest version listed there. A file whose hash differs is
deleted and nothing is extracted. An existing mise is moved to the pinned
version with `mise self-update <version>` (it checks the release
signature), never to "latest", and a PortableGit in `INSTALL_DIR\git` at
another version is replaced by the pinned one (extracted next to it, then
swapped, so a failed download leaves the working git alone). A git
installed some other way (the Git for Windows installer) is never
replaced. `-Verify` and the dashboard show `DRIFT` when `git` or `mise`
report a version other than the pin. To bump one, take the new asset's `sha256`
digest from its GitHub release page, add the version with its Url
and Sha256 to `pins.psd1` and change the key in `defaults.properties`. Two downloads stay unpinned on purpose, because they update
themselves: JetBrains Toolbox (checked against the SHA-256 JetBrains
publishes) and VS Code.

See "Where downloads and installs land" below.

Every line printed follows the same format:
```
[yyyy-MM-dd HH:mm:ss.fff] [LEVEL] [tag] message
```
The millisecond timestamp is the point: if a run ever hangs or fails, look
at the last line printed and the gap since the one before it - that tells
you exactly which stage was running and how long it had already been
running for. See "Standard log format" below for the full story, including
`Invoke-Stage`, which is what actually produces the per-stage
start/finish/elapsed lines.

### What actually runs, in order

1. **`prereq.ps1`** (Windows, under the stock PowerShell 5.1 that ships
   with Windows - nothing else is guaranteed to exist yet) or
   **`prereq.sh`** (Linux, under plain bash). Its only job: install
   PowerShell 7 (`pwsh`) portably, no admin/sudo, at the pinned LTS version
   `PWSH__VERSION` (pins.psd1 `PwshWindows`/`PwshLinux`, SHA-256 checked) in
   `<INSTALL_DIR>/pwsh7`. A copy there at another version is replaced; a pwsh
   installed some other way (Microsoft Store, MSI, apt) is used as it is, with
   a WARN. It also turns off PowerShell's telemetry and update notification
   before pwsh first starts, unblocks the repo's `.ps1` files (Windows) and ask for / confirm
   `application.properties` (see above). It does not
   install any tool and does not hand off - you open a new terminal and run
   `main.ps1`. This is the *one* deliberately duplicated piece of logic in
   the repo - see "Why PowerShell 7 for everything" below for why.
2. **`main.ps1`**, the *only* script from this point on, on both OSes. The
   tools live in one ordered table at its top; whatever you select runs in
   this canonical order:
   1. Environment variables (always first): `$env:DOTFILES` (persisted)
      and, on Windows only, `XDG_CONFIG_HOME`/`XDG_DATA_HOME`/
      `XDG_CACHE_HOME`/`XDG_STATE_HOME` so tools resolve config from
      `~/.config/<tool>` the same way they do by default on Linux. Also on
      Windows: `ssl-revoke-best-effort` in `%USERPROFILE%\.curlrc`, so
      Windows' `curl.exe` does not fail with `CRYPT_E_NO_REVOCATION_CHECK`
      behind a proxy or SSL inspection (the same fix git gets with
      `http.schannelCheckRevoke`). An existing `.curlrc` is kept; only that
      line is added.
   2. **mise** - a *hard* dependency: atac/gh/python/rust/zig/java/maven/
      fzf/zoxide/yazi/nav/tmux/lazygit/lazysql/tree-sitter/rumdl/jq/bat/eza/sd/d2/neovim all need it. If this stage
      fails, the whole run aborts immediately instead of limping through
      stages that can't possibly work without it.
   3. **git** - also hard: neovim (and tmux's plugins) need `git` on PATH
      to clone/update.
   4. **fonts, windows-terminal, atac, gh, python, rust, zig, java,
      maven, fzf, zoxide, yazi, nav, tmux, lazygit, lazysql, tree-sitter, node, ripgrep, fd, rumdl, jq, bat, eza, sd, d2, neovim**, in that order -
      *soft* stages: a failure here is logged and the run keeps going,
      since none of these block each other. `windows-terminal` and `nav` no-op on
      Linux and `tmux` no-ops on Windows (no native build - Windows Terminal's
      panes and tabs cover it there). `neovim` is last because it needs both
      hard tools above.
   5. A final summary: every stage name with `OK`/`FAILED`, and the total
      elapsed time.

   With `-All` (or `I` in the dashboard) every tool runs. With a selection, only
   the selected tools run - plus **mise and/or git first, as hard stages,
   when the selection needs them and they aren't already on PATH**
   (`-Tool lazysql` on a machine that already has mise installs only
   lazysql; on a bare machine it installs mise, then lazysql). Selecting
   `mise` or `git` yourself always runs them.

Open a **new terminal** afterwards so PATH/env var changes take effect.
## Why no external orchestration tool

This repo used to run every tool's install command through
[rotz](https://volllly.github.io/rotz), a dotfile manager, with each tool
folder carrying a `dot.yaml` describing its `installs:`/`links:`/`depends:`.
It was removed:

- **`rotz link` couldn't reliably deploy config files here.** Confirmed by
  reading rotz's own source (`src/config.rs`, `src/commands/link.rs`):
  its only two link modes are `Symbolic` (needs Windows Developer Mode,
  which itself needs an admin session to turn on - reproduced the actual
  failure: `rotz link` erroring "A required privilege is not held by the
  client (os error 1314)") and `Hard` (hard links for files fail outright
  the moment the dotfiles repo and `$HOME` are on different drives, e.g.
  `D:\...\development-environment` vs `C:\Users\...` - an ordinary setup,
  not an edge case). Neither is guaranteed available, so dotfiles are now
  deployed by **copying** instead - see "Deploying dotfiles" below.
- Once `link` needed replacing, `install` was the only thing left rotz was
  doing, and that's just "run a command per tool, in dependency order" -
  easy enough to do directly in `main.ps1` with an explicit, hardcoded
  order (see "What actually runs" above) instead of a generic
  `depends:`-driven resolver. One less moving part, one less thing to
  install before the actual tools can start installing.

## Why PowerShell 7 for everything

This repo used to carry an `install.ps1` **and** an `install.sh` per tool.
That meant every fix had to be written twice, in two different shell
dialects with different error-handling and quoting rules - easy for the
two to quietly drift out of sync (which is exactly what happened and part
of why this repo keeps getting simplified).

PowerShell 7 (`pwsh`) runs natively on Linux as well as Windows, and this
repo already installs it as one of its own tools. So instead of
introducing a brand new language (e.g. Python) to unify things, every
`install.ps1` in this repo is a single pwsh7 script with `$IsWindows`/
`$IsLinux` branches only where the underlying OS genuinely differs (the
Windows registry vs. `~/.profile` for persisting PATH/env vars, `apt` vs.
a portable zip for a given tool, etc.) - one file, one place to fix
things, instead of two.

The only place this doesn't fully apply is the prerequisite step
(`prereq.ps1` / `prereq.sh`): pwsh7 itself has to be installed by
*something*, and that something can't be a pwsh7 script, so it's a small,
intentionally duplicated, self-contained "download and extract pwsh7"
block (with its own tiny copy of the standard log function) in native
PowerShell 5.1 (Windows) and bash (Linux). Everything past that point
lives in exactly one place.

## Standard log format

Every script in this repo logs the same way:
```
[yyyy-MM-dd HH:mm:ss.fff] [LEVEL] [tag] message
```
- **Timestamp**, millisecond resolution - lets you compute exactly how
  long any gap between two lines took, which is the main tool for finding
  a hang or a slow step after the fact.
- **LEVEL** - `INFO`/`WARN`/`ERROR`, padded to a fixed width so lines stay
  aligned.
- **tag** - which script/stage produced the line (`bootstrap`, `mise`,
  `git`, `external`, ...).

`Write-Log` (`lib/common.ps1`) is the function behind this for every
pwsh7 script. `main.ps1` additionally wraps every stage in
`Invoke-Stage`, which logs a start line, an end line with elapsed time,
and - on failure - an `ERROR` line with elapsed time too, so you always
know both which stage was running and how long it had been running for.
`Invoke-ExternalCommand` (also `common.ps1`) does the same for a call to a
real external program (mise, git, apt-get, ...), bracketing its raw
output with `STARTING`/`FINISHED` log lines so it's unambiguous which
console output is this repo's own and which belongs to the program itself.

`prereq.ps1` and `prereq.sh` each carry their own tiny copy of this same
log function (see "Why PowerShell 7 for everything" above for why they
can't share `common.ps1`), so the format is consistent from the very first
line the bootstrap ever prints.

## Where downloads and installs land, and your git identity (`application.properties`)

Configured in one place instead of hardcoded per tool: the tracked
`defaults.properties` at the repo root, with your per-machine overrides in
`application.properties` on top (gitignored, written by
`prereq.ps1`/`prereq.sh` from your answers; see "Configuration" above).
Plain `KEY=value` lines with `#` comments; keys use a double underscore as
the section separator. The defaults look like this:

```
WINDOWS__DOWNLOADS_DIR=.local/downloads   # where downloaded archives are saved
WINDOWS__INSTALL_DIR=.local/opt           # where they get extracted to, one folder per tool
WINDOWS__BACKUP_DIR=.local/backup         # where replaced config files are moved to
LINUX__DOWNLOADS_DIR=.local/downloads
LINUX__INSTALL_DIR=.local/opt
LINUX__BACKUP_DIR=.local/backup
GIT__NAME=                                # git identity, used on both OSes
GIT__EMAIL=
GIT__SSL_VERIFY=true                      # false = git does NOT verify TLS certificates (insecure, see below)
JAVA__VERSIONS=8,25                          # Temurin majors java/install.ps1 installs, both OSes
JAVA__DEFAULT=25                              # system default (java/javac, JAVA_HOME); must be in the list
JAVA__LOCAL_PATHS=                            # OPTIONAL, may be empty: existing JDK homes, ";"-separated
MAVEN__LOCAL_PATH=                            # OPTIONAL, may be empty: an existing Maven home
RUST__VERSION=1.101.0                         # OPTIONAL, may be empty (= newest stable): exact Rust version, the only toolchain kept
RUST__TARGETS=                                # OPTIONAL, may be empty: extra rustup targets, comma-separated (e.g. aarch64-linux-android)
RUST__BUILD_TOOLS=auto                        # OPTIONAL (empty = auto): Windows build tools for Rust, auto|msvc|gnu (see rust/README.md)
NODE__VERSION=26.15.1                         # OPTIONAL, may be empty (= newest LTS): exact Node version, the only one kept
FOLDER__SHORTCUTS=                            # OPTIONAL, may be empty: up to 9 folders for yazi's g 1..g 9 and nav's t, ";"-separated
LAZYSQL__INSTALL=true                         # one per tool but mise/git: false = not in -All / I / -Verify (see above)
```

Each OS reads only its own section (`WINDOWS__*` on Windows, `LINUX__*` on
Linux; `GIT__*`, `JAVA__*`, `MAVEN__*`, `RUST__*`, `NODE__*`, and `FOLDER__*` on both). Each directory value can be **relative** (joined
with `$HOME`/`%USERPROFILE%`, as above) or an **absolute path**, e.g.:

```
WINDOWS__DOWNLOADS_DIR=D:\tools\download
LINUX__DOWNLOADS_DIR=/opt/tools/download
```

Windows and Linux paths are never interchangeable: an absolute `WINDOWS__`
value must be Windows-shaped (drive letter or UNC) and a `LINUX__` value
must not have a drive letter. A wrong-shaped value, or a missing/empty key
for the running OS, makes every script that reads these
(`Get-BootstrapPaths` in `lib/common.ps1`, and `prereq.ps1`/`prereq.sh` by
hand) fail immediately with a clear message naming the key, instead of
silently mangling the path.

**Git identity.** The tracked `git/gitconfig` has no `[user]` section; it
includes `~/.gitconfig.local` instead. `git/install.ps1` writes
`GIT__NAME`/`GIT__EMAIL` there (only when they differ, never touching other
keys in that file, never writing empty values). Both are required (prereq
asks for them and `main.ps1` refuses to run with them empty); to change them
later edit `application.properties` (or re-run prereq and choose `e`) and
re-run `pwsh ./main.ps1 -Tool git`.

**Git TLS verification.** `GIT__SSL_VERIFY` (`true`/`false`, required) controls
`http.sslVerify` in `~/.gitconfig.local`. `false` turns certificate
verification OFF for every HTTPS remote (man-in-the-middle risk; a WARN is
logged on every git stage run); `true` removes the override again. Prefer the
system certificate store, `http.sslCAInfo` or a per-host override - see
`git/README.md`.

**Java versions.** `JAVA__VERSIONS` (comma-separated Temurin majors) and
`JAVA__DEFAULT` (one of them) tell `java/install.ps1` what to install and
which JDK is the default; it also sets the `JAVA_HOME` user variable to
mise's `temurin-<DEFAULT>` link. Both are required. After changing them re-run
`pwsh ./main.ps1 -Tool java` (see [`java/README.md`](java/README.md)).
Dropping a major from the list **uninstalls** its Temurin JDKs on that run
(never the default; only `temurin-*`/`local-*` names are touched).

**Local JDK / Maven (optional keys).** `JAVA__LOCAL_PATHS` (`;`-separated
JDK homes, each major must be in `JAVA__VERSIONS`) and `MAVEN__LOCAL_PATH` (one
Maven home) let you use installs you already have: they are linked into mise
(`mise link`, a junction/symlink; your directory is never changed) instead of
downloaded, and the Temurin download of a covered major is uninstalled. These
are the **only keys that may be empty or absent** (everything else is
required). `prereq` asks for them (Enter = empty = download; `-` clears an
existing value) and rejects paths that do not exist or lack `bin/java(.exe)` /
`bin/mvn(.cmd)`. Details: [`java/README.md`](java/README.md),
[`maven/README.md`](maven/README.md).

**Rust and Node versions (optional keys).** `RUST__VERSION` pins an exact
Rust version (`1.101.0`) and `NODE__VERSION` an exact Node version (`26.15.1`), so every
machine runs the same ones. `pwsh ./main.ps1 -Tool rust` installs that
toolchain, makes it rustup's default and uninstalls every other numbered
toolchain (channel toolchains such as `stable`/`nightly` are kept);
`-Tool node` installs that Node version and uninstalls every other one.
Empty = newest stable Rust / newest Node LTS, each pinned as that exact
version. On Windows the Rust stage uses the GNU
toolchain (`<version>-x86_64-pc-windows-gnu`, ships its own linker) unless
the MSVC C++ build tools are installed (found with `vswhere`): a `*-msvc`
toolchain needs Microsoft's `link.exe`. Installing Visual Studio Build
Tools (C++ workload) needs admin, so it stays a manual step; re-run
`-Tool rust` afterwards to switch to MSVC. `RUST__TARGETS` (comma-separated,
e.g. `aarch64-linux-android,x86_64-linux-android` for Android with
`cargo ndk`) is added to the pinned toolchain with `rustup target add`, so a
new `RUST__VERSION` keeps the same targets. Android builds work with the GNU
toolchain: the NDK's clang links the `.so`, the host toolchain only builds
`build.rs` and proc macros.

**yazi shortcuts (optional key).** `FOLDER__SHORTCUTS` is a third key that may be
empty or absent: up to 9 folders, `;`-separated, each an absolute path for the
OS or starting with `~` (home), e.g. `~/projects;D:\work\my notes`. The
yazi stage turns them into `g 1` .. `g 9` jumps (`Go to <folder name>`).
`prereq` only checks the *shape* of each path; a folder that does not exist
is skipped with a WARN when the yazi stage runs, and the numbers stay
contiguous. On Windows the folder navigator `t` lists the same folders. After
changing it, re-run `pwsh ./main.ps1 -Tool yazi,nav`. Details:
[`yazi/README.md`](yazi/README.md), [`nav/README.md`](nav/README.md#shortcut-folders).

In practice:

- **`DOWNLOADS_DIR`** ends up holding the raw `.zip`/`.tar.gz`/self-extracting
  `.exe` for every portable tool (mise, git, pwsh7 itself) exactly
  as downloaded from GitHub Releases. Files here are **kept, not deleted**
  after extraction - a re-run that finds the same filename already there
  skips the download entirely (GitHub release asset names virtually always
  embed the version, so this is a meaningful cache, not just a debugging
  convenience).
- **`INSTALL_DIR`** (the current OS's `INSTALL_DIR`) ends up holding one subfolder per tool -
  `<INSTALL_DIR>/git`, `<INSTALL_DIR>/mise`,
  `<INSTALL_DIR>/pwsh7` - each the full extracted contents of that tool's
  archive. Every install script resolves its executable from inside its
  own subfolder here (searching for it if the archive nests things) and
  adds that subfolder to PATH - nothing gets copied out into a separate
  `bin` directory.

Two exceptions, both called out in the scripts themselves: mise on Linux
is installed by mise's own official installer script, which picks its own
location (`~/.local/bin/mise`); and mise's *own* internal data (installed
toolchains, shims) lives under `~/.local/share/mise/...`, mise's own
convention, unrelated to `INSTALL_DIR`.

**Windows long paths.** On Windows, `main.ps1` reads (never writes)
`HKLM\SYSTEM\CurrentControlSet\Control\FileSystem\LongPathsEnabled` right
after the environment stage and logs OK or a WARN. Git already copes via
`core.longpaths` in `git/gitconfig`; enabling long paths OS-wide needs
admin, so the repo never does it - from an elevated PowerShell run
`New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force`.

## yazi's `y` shell wrapper (quick `cd` on quit)

`yazi/install.ps1` installs yazi via mise *and* adds the
[official `y` shell wrapper function](https://yazi-rs.github.io/docs/quick-start#shell-wrapper)
to your shell profile - Windows: pwsh7's `$PROFILE`; Linux: `~/.bashrc`.

Running `yazi` directly only ever affects yazi's own process: whatever
directory you end up browsing to, quitting always drops your shell back
exactly where you started. The `y` function works around that by passing
`--cwd-file` to yazi, reading back whatever directory you were in when you
quit, and `cd`-ing your actual shell there - so `y` (instead of `yazi`) is
the "browse around, then actually land there" version.

This is written idempotently between `# >>> yazi shell wrapper ... >>>` /
`# <<< ... <<<` markers, and a re-run replaces everything between them
instead of appending a duplicate. On Windows it goes into pwsh7's
all-hosts profile (`$PROFILE.CurrentUserAllHosts`,
`Documents\PowerShell\profile.ps1`), so `y` also works in the VS Code and
IntelliJ terminals; a block left in the console-only `$PROFILE` by older
versions is moved there. On Linux it goes into `~/.bashrc`. Open a **new
terminal** (or `. $PROFILE.CurrentUserAllHosts` / `source ~/.bashrc`)
before `y` is available.

It also enables yazi's zoxide plugin (`zoxide` and `fzf` come from their
own stages, which run right before `yazi`), so `g z` / `Z` inside yazi jumps back to recently visited
directories. On Windows it sets `YAZI_CONFIG_HOME=~/.config/yazi`, since
yazi otherwise reads `%APPDATA%\yazi\config`. Key bindings and how to
verify the setup: [`yazi/README.md`](yazi/README.md).

## Configuring GitHub CLI (`gh`): login and git integration

Git always authenticates to GitHub through `gh`: the tracked
`git/gitconfig` sets `!gh auth git-credential` as the credential helper for
`github.com` and `gist.github.com`. These are the entries `gh auth setup-git`
would write, kept in the tracked file because `Sync-DotLink` redeploys
`~/.gitconfig` and would drop anything `setup-git` added there. The only
manual step, once per machine (interactive browser/device-code flow):

```powershell
gh auth login -h github.com -p https -w
```

Commands, checks and troubleshooting (including the Windows Schannel
`CRYPT_E_NO_REVOCATION_CHECK` error): [`gh/README.md`](gh/README.md).

## LazyVim: cloned once, updated on every re-run

`neovim/install.ps1` clones [LazyVim/starter](https://github.com/LazyVim/starter)
into `~/.config/nvim` the first time, and **keeps its `.git` folder** (an
earlier version of this repo deleted it right after cloning, which meant
it could only ever be installed once and never updated). On every
subsequent run:

- If `~/.config/nvim/.git` exists, it runs `git -C <path> pull --ff-only`
  to bring it up to date with upstream.
- If `~/.config/nvim` exists but has no `.git` (a leftover from an older
  version of this repo), it removes that folder and re-clones fresh -
  self-healing, so a machine that ran the old behavior once
  automatically gets update capability on its next run.

This repo's own overrides (`neovim/config/lua/config`, `neovim/config/lua/plugins`)
are deployed with `Sync-DotLink` *after* the clone/update step, so they
always land on top of whatever LazyVim's current starter looks like, not
before it exists.

## Deploying dotfiles: copied, not symlinked

There's no central "link" pass anymore - each tool's `install.ps1` calls
`Sync-DotLink` (`lib/common.ps1`) directly for whatever config it
owns (e.g. `git/install.ps1` deploys `git/gitconfig` -> `~/.gitconfig`).
It **copies** the source onto the target - see "Why no external
orchestration tool" above for why not a symlink.

Copying has one real cost: **no live sync**. A symlink means editing a
tracked file in this repo immediately shows up at the deployed path; a
copy is a snapshot from whenever `Sync-DotLink` last ran for it. Edit
something in this repo and you need another bootstrap run for the change
to reach `~/.gitconfig` etc.

`Sync-DotLink` still protects whatever was already at a target before
deploying over it:

- **Target doesn't exist** - just copy, nothing to lose.
- **Target already matches the source** (compared by file hash - a whole
  directory tree if the link is a folder, like neovim's `config/lua/config`)
  - skip entirely. This is what keeps re-running the bootstrap on an
  unchanged repo cheap and quiet instead of re-backing-up and re-copying
  everything every single time.
- **Target exists and differs** - move it to
  `BACKUP_DIR/<timestamp>/<same relative path under home>` (`BACKUP_DIR`
  is configured in `application.properties`, default `~/.local/backup`) first,
  *then* copy the current source over it. This also means: if you edit a
  tracked file in this repo and re-run the bootstrap, the previously
  deployed version gets backed up before being replaced by the new one -
  nothing is ever silently overwritten without a copy of what was there
  before.

```
~/.local/backup/20260824-153000/.gitconfig
~/.local/backup/20260824-153000/.config/nvim/lua/config
```

## Telemetry and update checks are off

Every tool is installed and upgraded by this repo (mise or `install.ps1`),
so telemetry and built-in update checks are turned off: they only add
network calls and notices. Checked against each tool's own source/docs.

| Tool                          | What it did by default                                                                                                                    | Turned off with                                                                                                                                                                                                        |
| ----------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| all                           | -                                                                                                                                         | `DO_NOT_TRACK=1` (bootstrap, environment variables stage)                                                                                                                                                              |
| gh                            | Telemetry on every command; release check every 24h; extension update check                                                               | `GH_TELEMETRY=false`, `GH_NO_UPDATE_NOTIFIER=1`, `GH_NO_EXTENSION_UPDATE_NOTIFIER=1`                                                                                                                                   |
| azure-cli                     | Usage telemetry (`core.collect_telemetry`); survey prompts. Auto-upgrade is opt-in, left off                                              | `AZURE_CORE_COLLECT_TELEMETRY=false`, `AZURE_OUTPUT_SHOW_SURVEY_MESSAGE=false`                                                                                                                                         |
| npm (node)                    | Daily npm release check with an upgrade notice                                                                                            | `NPM_CONFIG_UPDATE_NOTIFIER=false`                                                                                                                                                                                     |
| lazysql                       | Usage counts (start, connection, heartbeat); release check                                                                                | `LAZYSQL_NO_TELEMETRY=1`, `LAZYSQL_NO_UPDATE_CHECK=1`                                                                                                                                                                  |
| tree-sitter                   | Nothing (no telemetry, no update check; only an HTTP server for the playground, no outbound client, at v0.27.2)                           | -                                                                                                                                                                                                                      |
| PowerShell 7                  | Startup and session telemetry (Application Insights), update notification on startup                                                      | `POWERSHELL_TELEMETRY_OPTOUT=1`, `POWERSHELL_UPDATECHECK=Off` (set by prereq before pwsh first starts, and by `main.ps1`'s environment stage)                                                                          |
| mise                          | Release check on `mise --version` / `mise doctor` only                                                                                    | `MISE_DISABLE_UPDATE_WARNING=1` (mise 2026.11+; older versions ignore it)                                                                                                                                              |
| lazygit                       | Release check every 14 days                                                                                                               | `update.method: never` in `lazygit/config.yml`                                                                                                                                                                         |
| RSCode                        | Release feed check 30 s after start, then hourly                                                                                          | `"update.mode": "none"` in `~/.rscode/User/settings.json`                                                                                                                                                              |
| Winc                          | Release check on launch and daily; plugin update check (no telemetry documented or found in its dependencies at v0.4.0)                   | `update.autoCheck: false`, `plugins.checkUpdates: false` in `%APPDATA%\winc\config.json`                                                                                                                               |
| VS Code                       | Usage telemetry, experiments, background update checks and notifications (VS Code and extensions); `Help > Check for Updates` still works | `telemetry.telemetryLevel: off`, `workbench.enableExperiments: false`, `update.mode: manual`, `update.showReleaseNotes: false`, `extensions.autoCheckUpdates: false`, `extensions.autoUpdate: false` (Default profile) |
| JetBrains Toolbox             | Anonymous usage statistics. Its self-update is left on: keeping itself and the IDEs current is its job                                    | `"statistics": {"allow": false}` in `%LOCALAPPDATA%\JetBrains\Toolbox\.settings.json`                                                                                                                                  |
| redhat.java (VS Code, RSCode) | Red Hat usage telemetry (asks on first start)                                                                                             | `redhat.telemetry.enabled: false`                                                                                                                                                                                      |
| LazyVim (lazy.nvim)           | `git fetch` of every plugin at startup and hourly                                                                                         | `checker = { enabled = false }`; use `:Lazy check` / `:Lazy update`                                                                                                                                                    |

No telemetry or update check found in: git (portable), fzf, zoxide, yazi,
tmux, atac, kubectl, Azure kubelogin, Node.js, ripgrep, fd, rumdl (only `rumdl vscode` checks for updates; nothing here runs it), jq, bat, eza, sd, d2, Neovim, rustup/cargo, zig, Maven, MCP Inspector. jdtls telemetry is opt-in and off by
default. Windows Terminal has no app-level setting: it follows the Windows
diagnostic data setting.

Deliberately left on: Mason's registry refresh. Turning it off would stop
`ensure_installed` from finding packages on a fresh machine.

## Every network call has a timeout

Every `Invoke-WebRequest`/`Invoke-RestMethod` call in this repo passes an
explicit `-TimeoutSec`, and the one place a native subprocess could hang
forever (Git for Windows' self-extracting `.7z.exe` installer) is guarded
with `Start-Process -PassThru` + `WaitForExit(<ms>)` and force-killed if it
doesn't finish in time. Without this, a stalled connection (offline, a
corporate proxy, a firewall) would hang the whole bootstrap indefinitely
with no error and no indication of where it got stuck - which is what this
repo used to do before these guards were added.

## Repo layout

`catalog.psd1` is the single place that lists every tool, its description,
platform and hard dependencies, in install order. A simple tool is
**declarative** there - its mise specs, the env vars that turn off its
telemetry/update checks, and the config files it deploys - and has no
script of its own: `Install-CatalogTool` (`lib/common.ps1`) installs it.
Any other tool has a top-level folder with an `install.ps1` that installs
it (via mise, or a portable download) and deploys its own config files via
`Sync-DotLink`. `main.ps1` validates the catalog before running anything
(unknown fields, missing scripts or config files, dependencies on later
entries) and refuses to start when it is broken.

```
prereq.ps1        - Windows: installs pwsh7 (stock PS 5.1); no hand-off
prereq.sh         - Linux: installs pwsh7 (bash); no hand-off
main.ps1          - the orchestrator: menu/-All/-Tool/-List, stage order,
                    logging, summary
pins.psd1         - non-mise downloads pinned by version, URL and SHA-256
catalog.psd1      - the tool table: order, descriptions, dependencies, and
                    the declarative tools (mise specs, env vars, config files)
defaults.properties    - tracked defaults for every key, <TOOL>__<SETTING>, grouped by tool (WINDOWS__/LINUX__ dirs, GIT__, JAVA__, <TOOL>__VERSION pins, FOLDER__ shortcuts, ...)
application.properties - per-machine overrides of defaults.properties (gitignored)
application-sample.properties - every key, optional ones included, commented out (tracked)
lib/
  common.ps1      - shared functions (Write-Log, Invoke-Stage, Sync-DotLink,
                    Get-AppConfig, Get-AppConfigValue,
                    Get-BootstrapPaths, Get-Pin, Save-PinnedDownload,
                    Install-PinnedZip, Add-UserPath, Set-UserEnvVar,
                    Invoke-ExternalCommand, Get-LocalJdkInfo,
                    Get-LocalMavenInfo, Set-MiseLink, Import-ToolCatalog,
                    Install-CatalogTool)
<tool>/
  install.ps1    - scripted tools only: installs the tool, deploys its config via Sync-DotLink
  README.md      - optional English cheat sheet
  README.es.md   - the same cheat sheet in Spanish
  <config files> - whatever that tool deploys (its install.ps1 or catalog Sync)
```

## Adding a new tool

1. Add an entry to `catalog.psd1`, in install order: `Name`,
   `Description`, its hard dependencies (`Needs = @('mise')` if mise
   installs it) and `Hard = $true` only if something later genuinely can't
   work without it, like `mise`/`git`. Add its `<NAME>__INSTALL=true` (or
   `false`: off by default, entry at the end) to `defaults.properties` and,
   commented, to `application-sample.properties`: the catalog refuses to load
   without it.
2. If mise installs it and nothing else is needed beyond env vars and
   config files, keep it **declarative**: `Mise = @('<spec>')` (registry
   short name, `aqua:<owner>/<repo>` or `github:<owner>/<repo>`),
   `Env = @{ NAME = 'value' }` for its telemetry/update-check switches, and
   `Sync = @(@{ Source = '<tool>/<file>'; Target = '~/...' })` for its config.
   Otherwise create `<tool>/install.ps1` (a portable download like `git`,
   with `$IsWindows`/`$IsLinux` branches only where the two OSes genuinely
   differ) and deploy its config with
   `Sync-DotLink -Source ... -Target ... -BackupDir $paths.BackupDir`.
   Test one tool with `pwsh ./main.ps1 -Tool <name>`.
3. If you want to layer your *own* overrides on top of a cloned repo (like
   this repo does for neovim/LazyVim), clone/update it first, then call
   `Sync-DotLink` for just the subfolders/files you're overriding -
   always in that order, so the clone exists before your overrides land
   on top of it.
4. If you write a `<tool>/README.md`, add its translation
   `<tool>/README.es.md` too (see "Documentation in two languages" below).

## Documentation in two languages

English is the primary language: every `README.md` (and
`neovim/TROUBLESHOOTING.md`) is the source of truth. Next to it sits a
`.es.md` with the same structure in Spanish, and the first line under each
title links to the other language. Commands, key names, shortcuts, paths
and log messages are not translated: they are what the code prints and
expects. If a `.es.md` and its English original disagree, the English one
wins.

## Gotchas

- Don't name a tracked file `mise/config.toml` inside this repo again if
  you extend it - `mise` itself recognizes `mise/config.toml` (relative to
  the current directory) as one of its own local-project config file
  names, so having one at the repo root makes every `mise` invocation from
  inside this repo prompt to "trust" and load it as if it were a project
  config. Tool versions are pinned instead by each tool's `install.ps1`
  running `mise use --global <tool>`, which writes straight to mise's real
  global config (`~/.config/mise/config.toml`) - no repo-tracked mise
  config needed.
- `git/gitconfig` ships without `user.name`/`user.email` - the identity is
  per machine: set `GIT__NAME`/`GIT__EMAIL` in `application.properties` and
  run `pwsh ./main.ps1 -Tool git`, which writes them to `~/.gitconfig.local`
  (included by the deployed `~/.gitconfig`). Don't put them in the tracked
  file.
- If `main.ps1` is run directly under Windows PowerShell 5.1 instead
  of `pwsh`, it fails immediately with a clear error (it
  requires pwsh7 - see `#Requires -Version 7.0` at the top of the file)
  rather than failing confusingly partway through.
