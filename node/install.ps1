#Requires -Version 7.0
# Installs ONE Node.js via mise, pinned to an exact version, and removes
# every other Node version. Runs under pwsh7 on both Windows and Linux.
#
# Needed by Neovim: Mason installs several LazyVim packages from npm
# (markdownlint-cli2, markdown-toc, pyright) and calls whatever `npm` is on
# PATH - Mason cannot install Node itself (its registry has no node
# package; `:checkhealth mason` lists npm as an external requirement).
#
# Version: NODE__VERSION (defaults.properties / application.properties,
# optional, an exact x.y.z such as 26.15.1). Empty = the newest LTS release at
# install time (`mise latest node@lts`), pinned as that exact version. The
# global config gets the exact version (`node@26.15.1`), so a new patch is
# only picked up by changing NODE__VERSION and re-running this stage.
#
# Cleanup: every Node version other than the pinned one is
# `mise uninstall`ed, after the new one is in place. Global npm CLIs
# installed with mise's npm: backend are separate mise tools and survive.
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot ".." "lib" "common.ps1")

# --- 1. Resolve the exact version ---
$latest = Get-ToolVersionPin -Key "NODE__VERSION"
if (-not $latest) {
  $latest = ((& mise latest "node@lts") | Select-Object -Last 1).Trim()
  if ($LASTEXITCODE -ne 0 -or $latest -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw "mise latest node@lts failed (exit code $LASTEXITCODE, output '$latest')" }
  Write-Log -Tag "node" -Message "NODE__VERSION is empty: pinning the newest LTS, $latest"
}

# --- 2. Install + global default ---
Invoke-ExternalCommand -Exe "mise" -Arguments @("use", "--global", "node@$latest") -Label "mise use --global node@$latest"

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
