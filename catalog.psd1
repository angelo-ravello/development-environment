# Tool catalog: the ONE ordered table main.ps1 installs from. Read with
# Import-ToolCatalog (lib/common.ps1), which validates every entry and fills
# in the defaults below. Order = install order (the tools off by default last).
#
# Fields (only Name and Description are required):
#   Name         catalog name (-Tool <name>), unique.
#   Description  one line for -List and the menu.
#   Needs        hard dependencies: names of EARLIER entries.
#   Platform     all (default) | windows | linux.
#   Hard         $true = a failure aborts the run (mise, git).
#   Command      executable that proves the tool is installed (status,
#                -Verify) and, for a dependency, that it is already there
#                (default: Name; '' = the tool has no executable to check).
#   Pin          name of a pins.psd1 entry (non-mise download) whose Version
#                `<Command> --version` must report; otherwise the status
#                and -Verify show DRIFT (checked only on the pin's Platform).
#   Mise         DECLARATIVE tool: mise specs, each run as
#                `mise use --global <spec>`. Always a backend-qualified spec
#                (aqua:<owner>/<repo>, github:<owner>/<repo>) so a registry
#                change cannot move a tool to another backend (the registry's
#                neovim/eza are vfox plugins: Lua code, no checksum); only
#                mise's built-in core tools (python, zig, java, node, rust)
#                keep their short name. Carry over any `Tool Options`
#                `mise tool <short name>` lists (e.g. azure-cli's
#                [version_prefix=azure-cli-]): a bare backend spec loses
#                them. No install.ps1 at all.
#   Replaces     declarative only: older mise keys of the same tool (the
#                registry short name it used before), removed by
#                Invoke-MiseUse: `mise unuse --global --no-prune` BEFORE the
#                new spec is used (mise's unuse treats the short name and its
#                backend spec as one tool, so after it would drop both),
#                then `mise uninstall <old key>@<version>` of the old install
#                dir (exact key from `mise ls --installed --json`).
#   Env          declarative only: user env vars to set (telemetry/update
#                checks off), name = value.
#   Sync         declarative only: config files to deploy with Sync-DotLink,
#                @{ Source = '<path under the repo>'; Target = '~/...' }.
#   Note         declarative only: logged after the install.
#   Folder       SCRIPTED tool: folder of its script (default: Name).
#   Script       SCRIPTED tool: script to run (default: install.ps1).
#   Arguments    SCRIPTED tool: splatted to the script.
#   MiseTools    SCRIPTED tool: the mise tool keys its script installs (as in
#                `mise ls --global`), for the status column, -Verify and
#                -Reinstall (`mise install --force`).
# An entry is declarative when it has Mise, otherwise scripted.
# Whether -All / the dashboard's I install an entry is NOT a field here: every
# non-Hard entry has a <NAME>__INSTALL=true|false key in defaults.properties
# (per machine in application.properties); Import-ToolCatalog checks it exists.
@{
  Tools = @(
    @{ Name = 'mise'; Hard = $true; Pin = 'Mise'; Description = 'Tool/version manager; installs most tools below' }
    @{ Name = 'git'; Hard = $true; Pin = 'PortableGit'; Description = 'Portable Git (apt on Linux)' }
    @{ Name = 'fonts'; Command = ''; Description = 'JetBrainsMono Nerd Font, per-user' }
    @{ Name = 'windows-terminal'; Platform = 'windows'; Command = ''; Description = 'Windows Terminal settings and keybindings' }

    # ATAC has no registry short name; its GitHub releases ship per-OS
    # binaries that mise's generic github: backend picks automatically.
    @{ Name = 'atac'; Needs = @('mise'); Description = 'ATAC API client (TUI)'; Mise = @('github:Julien-cpsn/ATAC') }

    # gh (aqua:cli/cli: checksum + GitHub attestations; it used to be
    # github:cli/cli, whose asset mise does not verify).
    # Telemetry is on by default (config key "telemetry") and gh checks for
    # a new release every 24h plus an extension update check on each run
    # (internal/config/config.go, pkg/cmd/root/help_topic.go).
    @{ Name = 'gh'; Needs = @('mise'); Description = 'GitHub CLI'; Mise = @('aqua:cli/cli'); Replaces = @('gh', 'github:cli/cli')
      Env = @{ GH_TELEMETRY = 'false'; GH_NO_UPDATE_NOTIFIER = '1'; GH_NO_EXTENSION_UPDATE_NOTIFIER = '1' } }

    @{ Name = 'python'; Needs = @('mise'); Description = 'Python'; Mise = @('python') }
    @{ Name = 'rust'; Needs = @('mise'); Command = 'rustc'; MiseTools = @('rust'); Description = 'Rust toolchain, one pinned version (RUST__VERSION) + Windows build tools (RUST__BUILD_TOOLS)' }
    @{ Name = 'zig'; Needs = @('mise'); Description = 'Zig'; Mise = @('zig') }
    @{ Name = 'java'; Needs = @('mise'); MiseTools = @('java'); Description = 'JDKs (JAVA__VERSIONS; Temurin or JAVA__LOCAL_PATHS) + JAVA_HOME + certificates' }
    @{ Name = 'maven'; Needs = @('mise'); Command = 'mvn'; MiseTools = @('aqua:apache/maven'); Description = 'Apache Maven (latest, or MAVEN__LOCAL_PATH)' }

    # fzf (aqua:junegunn/fzf): yazi's zoxide jump and tmux's palette use it.
    @{ Name = 'fzf'; Needs = @('mise'); Description = 'Fuzzy finder'; Mise = @('aqua:junegunn/fzf'); Replaces = @('fzf') }
    # zoxide (aqua:ajeetdsouza/zoxide): fed from yazi (update_db) and nav.
    @{ Name = 'zoxide'; Needs = @('mise'); Description = 'Smarter cd (recent directories)'; Mise = @('aqua:ajeetdsouza/zoxide'); Replaces = @('zoxide') }
    @{ Name = 'yazi'; Needs = @('mise'); MiseTools = @('aqua:sxyazi/yazi'); Description = 'Terminal file manager + config' }
    @{ Name = 'nav'; Needs = @('mise', 'fzf', 'zoxide'); Platform = 'windows'; Command = 't'; Description = 'Folder navigator t + cmd/pwsh helpers (z, zi, recents, pw5/pw7)' }
    @{ Name = 'tmux'; Needs = @('mise', 'git'); Platform = 'linux'; MiseTools = @('aqua:tmux/tmux-builds'); Description = 'tmux + config + plugins' }

    # lazygit: LazyVim's <leader>gg. config.yml turns off its release check;
    # target = `lazygit --print-config-dir` (XDG_CONFIG_HOME is set on Windows).
    @{ Name = 'lazygit'; Needs = @('mise'); Description = 'Git TUI (used by LazyVim)'; Mise = @('aqua:jesseduffield/lazygit'); Replaces = @('lazygit')
      Sync = @(@{ Source = 'lazygit/config.yml'; Target = '~/.config/lazygit/config.yml' }) }

    # lazysql: aqua (exact asset per OS + checksums.txt) rather than github:.
    # Its in-app upgrade replaces the binary mise installed, so the check is
    # off; release builds send anonymous usage counts by default
    # (docs/telemetry.md at v0.7.0).
    @{ Name = 'lazysql'; Needs = @('mise'); Description = 'Terminal SQL client'; Mise = @('aqua:jorgerojas26/lazysql')
      Env = @{ LAZYSQL_NO_UPDATE_CHECK = '1'; LAZYSQL_NO_TELEMETRY = '1' } }

    # tree-sitter (aqua:tree-sitter/tree-sitter): nvim-treesitter's main
    # branch compiles parsers with the real CLI (>= 0.26.1, not npm's).
    @{ Name = 'tree-sitter'; Needs = @('mise'); Description = 'tree-sitter CLI (nvim-treesitter builds parsers with it)'; Mise = @('aqua:tree-sitter/tree-sitter'); Replaces = @('tree-sitter') }
    @{ Name = 'node'; Needs = @('mise'); MiseTools = @('node'); Description = 'Node.js, one pinned version (NODE__VERSION, else the newest LTS); Mason uses it' }
    # ripgrep (aqua:BurntSushi/ripgrep): snacks grep pickers and grug-far.
    @{ Name = 'ripgrep'; Needs = @('mise'); Command = 'rg'; Description = "ripgrep (rg): Neovim's grep pickers"; Mise = @('aqua:BurntSushi/ripgrep'); Replaces = @('ripgrep') }
    # fd (aqua:sharkdp/fd): snacks file pickers.
    @{ Name = 'fd'; Needs = @('mise'); Description = "fd: Neovim's file pickers"; Mise = @('aqua:sharkdp/fd'); Replaces = @('fd') }
    # rumdl (aqua:rvben/rumdl): MD060 table alignment only; no telemetry,
    # its only update check is `rumdl vscode`, which nothing here runs.
    @{ Name = 'rumdl'; Needs = @('mise'); Description = 'rumdl: aligns markdown tables (<leader>cT in Neovim)'; Mise = @('aqua:rvben/rumdl'); Replaces = @('rumdl') }
    # jq (registry jq = aqua:jqlang/jq, checksum-verified asset): JSON on the
    # command line; Claude Code hooks parse their JSON input with it. No network
    # access at all, so nothing to turn off.
    @{ Name = 'jq'; Needs = @('mise'); Description = 'jq JSON processor (jq .key file.json)'; Mise = @('aqua:jqlang/jq'); Replaces = @('jq') }
    # bat / eza / sd (aqua packages, checksum-verified assets; explicit aqua:
    # specs because the registry's eza is a vfox plugin that `mise latest`
    # clones): cat with syntax highlighting, ls with git status, find-and-
    # replace with plain regex syntax. None of them touches the network, so
    # there is no telemetry or update check to turn off.
    @{ Name = 'bat'; Needs = @('mise'); Description = 'bat: cat with syntax highlighting (bat file.ps1)'; Mise = @('aqua:sharkdp/bat') }
    @{ Name = 'eza'; Needs = @('mise'); Description = 'eza: ls with icons and git status (eza -la --git)'; Mise = @('aqua:eza-community/eza') }
    @{ Name = 'sd'; Needs = @('mise'); Description = "sd: find and replace (sd 'old' 'new' file)"; Mise = @('aqua:chmln/sd') }
    # d2 (registry d2 = aqua:d2lang/d2): diagram language; renders .d2 to SVG
    # (PNG/PDF export downloads a headless browser on first use). No telemetry
    # or update check in its source at v0.12.2; its only network access is
    # fetching remote images a diagram references.
    @{ Name = 'd2'; Needs = @('mise'); Description = 'D2 diagram language (d2 file.d2 file.svg)'; Mise = @('aqua:d2lang/d2'); Replaces = @('d2') }
    @{ Name = 'neovim'; Needs = @('mise', 'git', 'tree-sitter', 'node', 'ripgrep', 'fd', 'rumdl'); Command = 'nvim'; MiseTools = @('aqua:neovim/neovim'); Description = 'Neovim + LazyVim + config' }

    # --- Off by default (<NAME>__INSTALL=false): by number in the menu, -Tool, or set to true ---
    @{ Name = 'azure-cli'; Needs = @('mise'); Command = 'az'; MiseTools = @('github:Azure/azure-cli'); Description = 'Azure CLI (az); login guide in azure-cli/README.md' }
    # kubectl (aqua:kubernetes/kubernetes/kubectl) + azure-kubelogin
    # (aqua:Azure/kubelogin, NOT the registry's `kubelogin` = int128's OIDC
    # plugin with the same binary name). Neither has telemetry.
    @{ Name = 'kubectl'; Needs = @('mise'); Description = 'kubectl + Azure kubelogin (AKS)'; Mise = @('aqua:kubernetes/kubernetes/kubectl', 'aqua:Azure/kubelogin'); Replaces = @('kubectl', 'azure-kubelogin')
      Note = 'Open a NEW terminal. AKS: az aks get-credentials, then kubelogin convert-kubeconfig (see kubectl/README.md).' }
    # MCP Inspector (npm:@modelcontextprotocol/inspector, not in mise's
    # registry): web UI, TUI and CLI for testing MCP servers. Needs Node
    # >=26.12.1 (engines). Checked in the 2.21.0 tarball: no telemetry or
    # update check (only OpenTelemetry's no-op API, opt-in per client).
    @{ Name = 'mcp-inspector'; Needs = @('mise', 'node'); Description = 'MCP Inspector: test MCP servers (mcp-inspector)'; Mise = @('npm:@modelcontextprotocol/inspector') }
    @{ Name = 'rscode'; Needs = @('mise'); MiseTools = @('github:rokartur/rscode'); Description = 'RSCode editor (VS Code ported to Rust/GPUI) + Java/Maven extensions; see rscode/README.md' }
    @{ Name = 'vscode'; Command = 'code'; Description = 'VS Code (only if missing) + Java/Maven (LightWeight jdtls) + Lite and NoAI-NoGit profiles, Workspace Trust off' }
    @{ Name = 'toolbox'; Platform = 'windows'; Command = ''; Description = 'JetBrains Toolbox App (only if missing, Windows), anonymous statistics off; see toolbox/README.md' }
    @{ Name = 'winc'; Needs = @('mise'); Platform = 'windows'; MiseTools = @('github:DEEIX-AI/Winc'); Description = 'Winc editor (native, Rust; Windows), update checks off; see winc/README.md' }
    @{ Name = 'windows-optimize'; Platform = 'windows'; Command = ''; Folder = 'windows'; Script = 'optimize.ps1'; Description = 'Per-user Windows tweaks (privacy, Start, Explorer, Alt+Tab); see windows/README.md' }
    @{ Name = 'edge-tabs'; Platform = 'windows'; Command = ''; Folder = 'windows'; Script = 'optimize.ps1'; Arguments = @{ Tweak = @('EdgeTabsAltTab') }; Description = 'Only the Edge tweak: Alt+Tab shows windows, not every Edge tab' }
  )
}
