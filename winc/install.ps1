#Requires -Version 7.0
# Installs Winc (https://github.com/DEEIX-AI/Winc), a native code editor
# written in Rust with its own UI toolkit. OPTIONAL stage, Windows only: not
# in main.ps1's menu "A" nor in -All; only `pwsh ./main.ps1 -Tool winc`
# installs it.
#
# Winc is in neither mise's registry nor aqua (checked with mise 2026.12.9:
# `mise latest aqua:DEEIX-AI/Winc` -> no aqua-registry entry), so it comes
# from mise's generic "github:" backend, which picks
# Winc-<v>-windows-x64-portable.zip on Windows (checked with v0.4.0 under an
# isolated MISE_DATA_DIR); bin/winc.cmd in the archive is the launcher that
# mise puts on PATH. The github: backend verifies no checksum. Windows only
# because the Linux release also ships a bare winc-server-Linux-* binary next
# to the AppImage/deb/rpm, and which asset mise would pick there was not
# checked.
#
# The portable archive ships a data\ folder next to winc.exe; while it exists
# Winc keeps settings, recent folders and unsaved-change backups there
# (data\README.txt), i.e. inside mise's per-version install folder, so they
# would be lost on every upgrade. Without it Winc uses %APPDATA%\winc and
# %LOCALAPPDATA%\winc, which every version shares. So the tool is registered
# with a mise `postinstall` hook that deletes data\ right after each install,
# `mise upgrade` included ($env:MISE_TOOL_INSTALL_PATH is the new version's
# folder; checked with mise 2026.12.9: 0.3.1030 -> 0.4.0 upgrade left no
# data\). `exit 0` is load-bearing: pwsh -Command exits 1 when Remove-Item
# finds nothing, even with -ErrorAction Ignore, and a failing hook would fail
# the install if a release ever drops data\. `mise use --global` with the
# option writes `{ version = "latest", postinstall = "..." }`, replaces an
# older plain `= "latest"` entry and is a no-op on re-runs. This script still
# removes a data\ folder left in the current version (installed before the
# hook existed), backing it up first when it holds more than README.txt.
#
# Update checks: `update.autoCheck` (launch + daily) and
# `plugins.checkUpdates` are set to false in %APPDATA%\winc\config.json (key
# names from the Winc manual, Appendix C/D, at v0.4.0); mise owns the
# version. Telemetry: none documented in the manual, and no telemetry crate
# in the workspace Cargo.toml - nothing to turn off. config.json is JSONC and
# the user's own file: only those two keys are merged in, through
# Set-JsonSettingValues (backup first; comments are not kept by the rewrite;
# a file that does not parse is left alone with a WARN). Skipped while Winc
# runs, since it may write the file back from memory.
#
# Font sizes: editor.size, ui.size, markdown.size and terminal.size are
# written with Winc's own defaults (checked in the v0.4.0 source: CODE_FONT 12
# and UI_FONT 13 in winc-theme; terminal.size unset = CODE_FONT; markdown.size
# unset = round(editor size * 16/13) = 15 in winc-app preview/markdown/laid.rs)
# so the keys are visible in the file and easy to change. Only a missing key is
# written, never one that is already set. Side effect: an explicit
# markdown.size no longer follows the editor size.
#
# -ConfigDir: tests only, a throwaway folder standing in for %APPDATA%\winc.
param([string]$ConfigDir)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot ".." "lib" "common.ps1")

$tag = "winc"
$tool = "github:DEEIX-AI/Winc"

if (-not $IsWindows) {
  Write-Log -Tag $tag -Message "Winc is installed on Windows only by this repo - skipping"
  return
}

$paths = Get-BootstrapPaths
# No commas or square brackets in the hook: mise splits tool options on them.
$postinstall = 'pwsh -NoProfile -Command Remove-Item -Recurse -Force -LiteralPath (Join-Path $env:MISE_TOOL_INSTALL_PATH ''data'') -ErrorAction Ignore; exit 0'
$spec = Get-PinnedMiseSpec -Spec "$tool[postinstall=$postinstall]" -Key "VERSION__WINC"   # pinned in defaults.properties
Invoke-ExternalCommand -Exe "mise" -Arguments @("use", "--global", $spec) -Label "mise use --global $tool@$((Get-AppConfig)['VERSION__WINC']) (postinstall: remove the portable data folder)"

if (Get-Process -Name "winc" -ErrorAction SilentlyContinue) {
  Write-Log -Tag $tag -Level "WARN" -Message "Winc is running - data folder and update settings skipped: quit Winc and re-run pwsh ./main.ps1 -Tool winc"
  return
}

# Portable data folder -> profile folders (see header).
$installDir = & mise where $tool 2>$null | Select-Object -First 1
if ($LASTEXITCODE -eq 0 -and $installDir) {
  $dataDir = Join-Path $installDir.Trim() "data"
  if (Test-Path -LiteralPath $dataDir) {
    $extra = @(Get-ChildItem -LiteralPath $dataDir -Force | Where-Object { $_.Name -ne "README.txt" })
    if ($extra.Count -gt 0) {
      $backupPath = Join-Path $paths.BackupDir (Get-Date -Format "yyyyMMdd-HHmmss") "winc-portable-data"
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $backupPath) | Out-Null
      Move-Item -LiteralPath $dataDir -Destination $backupPath
      Write-Log -Tag $tag -Level "WARN" -Message "Moved the portable data folder ($($extra.Count) entries) to $backupPath - Winc now uses %APPDATA%\winc; copy anything you need from the backup"
    } else {
      Remove-Item -LiteralPath $dataDir -Recurse -Force
      Write-Log -Tag $tag -Message "Removed the portable data folder $dataDir - settings go to %APPDATA%\winc"
    }
  } else {
    Write-Log -Tag $tag -Message "OK no portable data folder in $($installDir.Trim())"
  }
} else {
  Write-Log -Tag $tag -Level "WARN" -Message "mise where $tool found nothing - portable data folder not removed; open a NEW terminal and re-run"
}

# Update checks off. "update" and "plugins" are whole objects in the file, so
# the existing ones are read and only their one key is changed.
$configRoot = if ($ConfigDir) { $ConfigDir } else { Join-Path $env:APPDATA "winc" }
$configPath = Join-Path $configRoot "config.json"
$sections = [ordered]@{ update = "autoCheck"; plugins = "checkUpdates" }
$fontSizes = [ordered]@{ editor = 12; ui = 13; markdown = 15; terminal = 12 }
$current = @{}
if (Test-Path -LiteralPath $configPath) {
  try {
    $current = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json -AsHashtable -Depth 64
    if ($null -eq $current) { $current = @{} }
  } catch {
    $current = $null
  }
}
if ($null -eq $current) {
  Write-Log -Tag $tag -Level "WARN" -Message "$configPath does not parse - left untouched; set update.autoCheck and plugins.checkUpdates to false by hand"
} else {
  $values = [ordered]@{}
  foreach ($section in $sections.Keys) {
    $object = [ordered]@{}
    if ($current[$section] -is [System.Collections.IDictionary]) { $object = $current[$section] }
    $object[$sections[$section]] = $false
    $values[$section] = $object
  }
  # Font sizes written out at Winc's own defaults (see header), only when the
  # key is missing: a size the user picked (Settings or by hand) is kept.
  foreach ($section in $fontSizes.Keys) {
    $object = [ordered]@{}
    if ($current[$section] -is [System.Collections.IDictionary]) { $object = $current[$section] }
    if (-not $object.Contains("size")) {
      $object["size"] = $fontSizes[$section]
      $values[$section] = $object
    }
  }
  [void](Set-JsonSettingValues -Path $configPath -Values $values -BackupDir $paths.BackupDir -Tag $tag)
}

Write-Log -Tag $tag -Message "Done. Open a NEW terminal and run: winc <folder>. Update/remove: see winc/README.md."
