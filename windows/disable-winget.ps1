#Requires -Version 7.0
# Turns off the winget command line for every user of this PC through the
# machine policy Windows Package Manager reads (ADMX DesktopAppInstaller,
# "Enable Windows Package Manager command line interfaces" = Disabled):
#   HKLM\SOFTWARE\Policies\Microsoft\Windows\AppInstaller
#     EnableWindowsPackageManagerCommandLineInterfaces = 0 (DWORD)
# Disabled, `winget` and the Microsoft.WinGet.Client PowerShell cmdlets refuse
# to run in every shell. The Microsoft Store, .exe/.msi installers, .msix
# double-click and mise keep working: they are governed by other policies.
#
# This is the one script in windows/ that needs admin (HKLM): the write runs
# in an elevated reg.exe, so Windows shows a UAC prompt, and declining it
# changes nothing. Everything else runs as the normal user: the backup of the
# previous value goes to <BackupDir>/<timestamp>/disable-winget.json and the
# result is read back from the registry afterwards. An organization policy
# (GPO/Intune) can overwrite the value on its next refresh.
#
#   pwsh windows/disable-winget.ps1 -WhatIf              # preview only
#   pwsh windows/disable-winget.ps1                      # apply (UAC prompt)
#   pwsh windows/disable-winget.ps1 -Restore <backup .json>
[CmdletBinding(SupportsShouldProcess)]
param([string]$Restore)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot ".." "lib" "common.ps1")

$tag = "windows"
if (-not $IsWindows) {
  Write-Log -Tag $tag -Message "Not Windows - nothing to do"
  return
}

$policyKey = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppInstaller"
$regKey = "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppInstaller"
$valueName = "EnableWindowsPackageManagerCommandLineInterfaces"
$reg = Join-Path $env:SystemRoot "System32" "reg.exe"

function Get-PolicyValue {
  $item = Get-ItemProperty -LiteralPath $policyKey -Name $valueName -ErrorAction SilentlyContinue
  if ($null -eq $item) { return $null }
  return $item.$valueName
}

# Runs reg.exe elevated (UAC prompt) with a bounded wait. A declined prompt
# surfaces as an exception from Start-Process.
function Invoke-ElevatedReg {
  param([string[]]$Arguments, [int]$TimeoutSec = 120)
  Write-Log -Tag $tag -Message "Running reg.exe ELEVATED - accept the UAC prompt: reg $($Arguments -join ' ')"
  try {
    $proc = Start-Process -FilePath $reg -ArgumentList $Arguments -Verb RunAs -WindowStyle Hidden -PassThru
  } catch {
    throw "Elevation was declined or failed - nothing changed: $($_.Exception.Message)"
  }
  if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
    try { Stop-Process -Id $proc.Id -Force } catch { }
    throw "reg.exe did not finish within ${TimeoutSec}s and was stopped"
  }
  if ($proc.ExitCode -ne 0) { throw "reg.exe exited with code $($proc.ExitCode)" }
}

if ($Restore) {
  if (-not (Test-Path -LiteralPath $Restore)) { throw "Backup file not found: $Restore" }
  $saved = Get-Content -LiteralPath $Restore -Raw | ConvertFrom-Json
  $label = "$regKey\$valueName"
  if ($null -eq $saved.Value) {
    if ($PSCmdlet.ShouldProcess($label, "Remove (was absent)")) {
      Invoke-ElevatedReg -Arguments @("delete", "`"$regKey`"", "/v", $valueName, "/f")
    }
  } elseif ($PSCmdlet.ShouldProcess($label, "Set $($saved.Value)")) {
    Invoke-ElevatedReg -Arguments @("add", "`"$regKey`"", "/v", $valueName, "/t", "REG_DWORD", "/d", "$([int]$saved.Value)", "/f")
  }
  if (-not $WhatIfPreference) {
    $now = Get-PolicyValue
    if ("$now" -ne "$($saved.Value)") { throw "Restore did not take: $valueName is '$now', expected '$($saved.Value)'" }
    Write-Log -Tag $tag -Message "Restored $label ($(if ($null -eq $now) { 'not set' } else { $now }))"
  }
  return
}

$current = Get-PolicyValue
if ($null -ne $current -and [int]$current -eq 0) {
  Write-Log -Tag $tag -Message "OK   winget command line already disabled by policy ($valueName = 0)"
  return
}

if (-not $PSCmdlet.ShouldProcess("$regKey\$valueName", "Set 0 (winget command line off for every user)")) {
  Write-Log -Tag $tag -Message "WhatIf: nothing was changed (current value: $(if ($null -eq $current) { 'not set' } else { $current }))"
  return
}

Invoke-ElevatedReg -Arguments @("add", "`"$regKey`"", "/v", $valueName, "/t", "REG_DWORD", "/d", "0", "/f")

$now = Get-PolicyValue
if ($null -eq $now -or [int]$now -ne 0) { throw "The policy did not take: $valueName is '$now'" }

# Backup of the value read before the write, as the normal user (BackupDir is
# the user's own folder); written only once the change took, so a declined
# UAC prompt leaves no backup behind.
$paths = Get-BootstrapPaths
$dir = Join-Path $paths.BackupDir (Get-Date -Format "yyyyMMdd-HHmmss")
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$file = Join-Path $dir "disable-winget.json"
[ordered]@{ Key = $regKey; Name = $valueName; Value = $current } | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding utf8
Write-Log -Tag $tag -Message "SET  winget command line disabled by policy ($valueName`: $(if ($null -eq $current) { 'not set' } else { $current }) -> 0)"
Write-Log -Tag $tag -Message "Undo with: pwsh windows/disable-winget.ps1 -Restore `"$file`""
