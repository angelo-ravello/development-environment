#Requires -Version 7.0
# Installs Apache Maven via mise, or registers a Maven you already have on
# disk (MAVEN__LOCAL_PATH). Runs under pwsh7 on both Windows and Linux.
#
# MAVEN__LOCAL_PATH empty (default): `mise use --global
# aqua:apache/maven@<MAVEN__VERSION>`. Always the aqua spec, not the
# registry short name `maven` (aqua:apache/maven, vfox:jdx/vfox-maven as
# fallback; `mise registry maven`), so it can never fall back to the vfox
# plugin; Invoke-MiseUse moves an install made under `maven` to it. Then only
# the pinned (else newest) mise-installed Maven is kept: the others are
# uninstalled (Get-MavenUninstallPlan).
#
# MAVEN__LOCAL_PATH set: an existing Maven home. bin/mvn (Linux) /
# bin/mvn.cmd (Windows) must exist; the version comes from
# lib/maven-core-<version>.jar, else from `bin/mvn -v` (which needs a JDK, so
# this stage must run after java - it does, see main.ps1's catalog).
# `mise link --force aqua:apache/maven@local-<version> <path>` registers the
# directory (a junction on Windows / symlink on Linux; only re-run when the
# link points elsewhere) and `mise use --global
# aqua:apache/maven@local-<version>` makes it the
# default. mise never modifies or deletes the target directory.
#
# Uninstalls run AFTER the wanted version is installed/linked and set as the
# global default, so a failed download can never leave the machine without a
# Maven. Only versions of this tool are touched; `mise uninstall` of a linked
# version removes only the link, never the Maven directory. A failure on one
# version WARNs and the rest continue. Not `mise prune maven`: it would remove
# every version no config file references.
#
# Maven has no telemetry and no update check (nothing to turn off).
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot ".." "lib" "common.ps1")

# The mise key of every step below (`mise ls <key>` of the backend spec lists
# only its own installs; the short name would also list the old ones).
$tool = "aqua:apache/maven"

# What to uninstall, as a pure function (testable with a fake installed list):
# a list of [pscustomobject]@{ Version; Reason } where $Installed items have a
# .version. $LocalVersion is the wanted local version (e.g. "3.9.9") or $null.
#   - local mode:  every mise-installed (non-local-*) version is "superseded";
#                  every local-* link except local-<LocalVersion> is "stale-link".
#   - default mode: all but the kept version are "old" - $Keep (the
#                  MAVEN__VERSION pin) when given, else the newest non-local
#                  one; every local-* link is "stale-link" (the path left
#                  MAVEN__LOCAL_PATH).
function Get-MavenUninstallPlan {
  param([Parameter(Mandatory)]$Installed, [string]$LocalVersion, [string]$Keep)
  $plan = @()
  $regular = @($Installed | Where-Object { ([string]$_.version) -notlike "local-*" })
  $links = @($Installed | Where-Object { ([string]$_.version) -like "local-*" })
  if ($LocalVersion) {
    foreach ($r in $regular) { $plan += [pscustomobject]@{ Version = [string]$r.version; Reason = "superseded" } }
  } else {
    if ($Keep) {
      foreach ($r in $regular) { if ([string]$r.version -ne $Keep) { $plan += [pscustomobject]@{ Version = [string]$r.version; Reason = "old" } } }
    } else {
      $sorted = @($regular | Sort-Object -Property { Get-VersionSortKey ([string]$_.version) } -Descending)
      foreach ($r in ($sorted | Select-Object -Skip 1)) { $plan += [pscustomobject]@{ Version = [string]$r.version; Reason = "old" } }
    }
  }
  foreach ($l in $links) {
    if ($LocalVersion -and ([string]$l.version) -eq "local-$LocalVersion") { continue }
    $plan += [pscustomobject]@{ Version = [string]$l.version; Reason = "stale-link" }
  }
  return $plan
}

# MAVEN__LOCAL_PATH is optional: absent or empty means "download".
$localPaths = @(ConvertTo-LocalPathList -Value ([string](Get-AppConfig)["MAVEN__LOCAL_PATH"]))
if ($localPaths.Count -gt 1) { throw "MAVEN__LOCAL_PATH takes ONE path, got $($localPaths.Count): $($localPaths -join '; ')" }
$localInfo = $null
if ($localPaths.Count -eq 1) {
  $localInfo = Get-LocalMavenInfo -Path $localPaths[0]
  # A path inside mise's own maven installs would be uninstalled below as
  # "superseded" - refuse it before anything is linked or removed.
  Assert-OutsideMiseInstalls -Path $localInfo.Path -Installed (Get-MiseInstalled -Tool $tool) -Key "MAVEN__LOCAL_PATH"
}

# --- 1. Install / link + global default ---
$wanted = $null   # mise version name that is now the global default
if ($localInfo) {
  $wanted = "local-$($localInfo.Version)"
  Write-Log -Tag "maven" -Message "Maven $($localInfo.Version): local install at $($localInfo.Path) - linking, not downloading"
  Set-MiseLink -Tool $tool -Version $wanted -Path $localInfo.Path -Tag "maven" | Out-Null
  Invoke-MiseUse -Spec "$tool@$wanted" -Replaces @("maven") -Tag "maven"
} else {
  # MAVEN__VERSION (defaults.properties) pins it; empty = latest.
  $pin = ([string](Get-AppConfig)["MAVEN__VERSION"]).Trim()
  $spec = Get-PinnedMiseSpec -Spec $tool -Key "MAVEN__VERSION"
  if ($spec -eq $tool) { $spec = "$tool@latest" }
  Invoke-MiseUse -Spec $spec -Replaces @("maven") -Tag "maven"
}

# --- 2. Uninstall what is no longer wanted ---
$installed = Get-MiseInstalled -Tool $tool
$plan = @(Get-MavenUninstallPlan -Installed $installed -LocalVersion ($localInfo ? $localInfo.Version : $null) -Keep ($localInfo ? $null : $pin))
if (-not $localInfo) {
  if ($pin) {
    $wanted = $pin
    Write-Log -Tag "maven" -Message "Keeping the pinned Maven (MAVEN__VERSION): $wanted"
  } else {
    $wanted = [string](@($installed | Where-Object { $_.version -notlike "local-*" } |
        Sort-Object -Property { Get-VersionSortKey ([string]$_.version) } -Descending | Select-Object -First 1).version)
    Write-Log -Tag "maven" -Message "Keeping the newest mise-installed Maven: $wanted"
  }
}
if ($plan.Count -eq 0) { Write-Log -Tag "maven" -Message "Nothing to uninstall" }
foreach ($entry in $plan) {
  Write-Log -Tag "maven" -Message "Uninstalling $tool@$($entry.Version) ($($entry.Reason))"
  try {
    Invoke-ExternalCommand -Exe "mise" -Arguments @("uninstall", "$tool@$($entry.Version)") -Label "mise uninstall $tool@$($entry.Version)"
  } catch {
    Write-Log -Tag "maven" -Level "WARN" -Message "Could not uninstall $tool@$($entry.Version): $($_.Exception.Message). Continuing; run 'mise uninstall $tool@$($entry.Version)' by hand."
  }
}

# --- 3. Verify (soft: mvn needs a JDK; a missing one is a WARN, not a failed stage) ---
Write-Log -Tag "maven" -Message "Verifying $tool@$wanted"
& mise exec "$tool@$wanted" -- mvn -v
if ($LASTEXITCODE -ne 0) {
  Write-Log -Tag "maven" -Level "WARN" -Message "mvn -v failed (exit code $LASTEXITCODE). Maven needs a JDK: run the java tool first (it sets JAVA_HOME) and open a new terminal."
}
