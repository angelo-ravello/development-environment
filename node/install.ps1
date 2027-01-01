#Requires -Version 7.0
# Installs ONE Node.js via mise, pinned to a major line, and removes every
# other Node version. Runs under pwsh7 on both Windows and Linux.
#
# Needed by Neovim: Mason installs several LazyVim packages from npm
# (markdownlint-cli2, markdown-toc, pyright) and calls whatever `npm` is on
# PATH - Mason cannot install Node itself (its registry has no node
# package; `:checkhealth mason` lists npm as an external requirement).
#
# Version: NODE__VERSION in application.properties (optional, a major such
# as 26). Empty = `lts` (mise core:node resolves it to the newest LTS line).
# The global config keeps the major (`node@26`), and every run installs that
# line's newest patch explicitly: `mise use node@26` alone is satisfied by
# any 26.x already installed and would never move to a newer patch.
#
# Cleanup: every Node version other than that newest patch is
# `mise uninstall`ed, after the new one is in place. Global npm CLIs
# installed with mise's npm: backend are separate mise tools and survive.
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot ".." "lib" "common.ps1")

# --- 1. Resolve the line and its newest patch ---
$line = Get-ToolVersionPin -Key "NODE__VERSION"
if (-not $line) {
  $line = "lts"
  Write-Log -Tag "node" -Message "NODE__VERSION is empty: following the current LTS line"
}
$latest = ((& mise latest "node@$line") | Select-Object -Last 1).Trim()
if ($LASTEXITCODE -ne 0 -or $latest -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw "mise latest node@$line failed (exit code $LASTEXITCODE, output '$latest')" }
Write-Log -Tag "node" -Message "Newest node@${line}: $latest"

# --- 2. Install + global default ---
Invoke-ExternalCommand -Exe "mise" -Arguments @("install", "node@$latest") -Label "mise install node@$latest"
Invoke-ExternalCommand -Exe "mise" -Arguments @("use", "--global", "node@$line") -Label "mise use --global node@$line"

# --- 3. Uninstall every other Node version ---
$others = @(Get-MiseInstalled -Tool "node" | ForEach-Object { [string]$_.version } | Where-Object { $_ -and $_ -ne $latest })
if ($others.Count -eq 0) { Write-Log -Tag "node" -Message "Nothing to uninstall" }
foreach ($v in $others) {
  Write-Log -Tag "node" -Message "Uninstalling node@$v (not the pinned $latest)"
  try {
    Invoke-ExternalCommand -Exe "mise" -Arguments @("uninstall", "node@$v") -Label "mise uninstall node@$v"
  } catch {
    Write-Log -Tag "node" -Level "WARN" -Message "Could not uninstall node@${v}: $($_.Exception.Message). Continuing; run 'mise uninstall node@$v' by hand."
  }
}

# npm checks the registry for a newer npm once a day and prints an upgrade
# notice; mise owns the version (npm ships with Node). Same as
# `npm config set update-notifier false`, but as an env var so it needs no
# .npmrc and applies to every Node version.
Set-UserEnvVar -Name "NPM_CONFIG_UPDATE_NOTIFIER" -Value "false"

# Another Node earlier on PATH (nvm-windows, an MSI install, scoop) would
# shadow mise's copy in new terminals. Report it; removing it is up to you.
$shadowing = @(Get-Command node -All -ErrorAction SilentlyContinue | Where-Object { $_.Source -notmatch 'mise' })
foreach ($other in $shadowing) {
  Write-Log -Tag "node" -Level "WARN" -Message "Another node is on PATH: $($other.Source). Uninstall it or move it after mise in PATH, or Neovim/Mason may use that one instead."
}
