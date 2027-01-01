#Requires -Version 7.0
# Installs git and deploys gitconfig -> ~/.gitconfig. Runs under pwsh7 on
# both Windows and Linux.
#   Windows: portable Git for Windows under <InstallDir>/git (see
#            application.properties) - no admin, no installer.
#   Linux:   apt (sudo) if available; otherwise prints manual instructions -
#            most Ubuntu images already ship git, so this is usually a no-op.
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot ".." "lib" "common.ps1")

$paths = Get-BootstrapPaths

# Writes GIT__NAME / GIT__EMAIL from application.properties into
# ~/.gitconfig.local with the given git. Idempotent: a key is rewritten only
# when its current value differs. Empty values are never written - a WARN
# tells the user what to fill in instead. No other key in the file is touched.
function Set-GitIdentity {
  param([Parameter(Mandatory)][string]$GitCommand)
  # A key missing entirely (neither defaults.properties nor the local file)
  # is treated like an empty one: warn, don't abort the git stage.
  $config = Get-AppConfig
  $name = $config["GIT__NAME"]
  $email = $config["GIT__EMAIL"]
  if ([string]::IsNullOrWhiteSpace($name) -or [string]::IsNullOrWhiteSpace($email)) {
    Write-Log -Tag "git" -Level "WARN" -Message "GIT__NAME and/or GIT__EMAIL are empty in application.properties - git identity NOT configured. Fill them in and re-run: pwsh ./main.ps1 -Tool git"
    return
  }

  Set-GitLocalValue -GitCommand $GitCommand -Key "user.name" -Value $name
  Set-GitLocalValue -GitCommand $GitCommand -Key "user.email" -Value $email
}

# Writes one key into the untracked ~/.gitconfig.local (included by the
# deployed ~/.gitconfig), only when it differs. Other keys are untouched.
function Set-GitLocalValue {
  param(
    [Parameter(Mandatory)][string]$GitCommand,
    [Parameter(Mandatory)][string]$Key,
    [Parameter(Mandatory)][string]$Value
  )
  $localConfig = Join-Path (Get-HomeDir) ".gitconfig.local"
  $current = & $GitCommand config --file $localConfig --get $Key 2>$null
  if ($LASTEXITCODE -eq 0 -and $current -ceq $Value) {
    Write-Log -Tag "git" -Message "OK: $Key already set to '$Value' in $localConfig"
    return
  }
  & $GitCommand config --file $localConfig $Key $Value
  if ($LASTEXITCODE -ne 0) { throw "git config --file $localConfig $Key failed (exit $LASTEXITCODE)" }
  Write-Log -Tag "git" -Message "SET: $Key = '$Value' in $localConfig"
}

# Applies GIT__SSL_VERIFY from application.properties to ~/.gitconfig.local
# (never the tracked gitconfig). false -> http.sslVerify=false there, with a
# WARN on every run; true -> the key is removed again if present. A missing
# key (absent from both config layers) is treated as true.
function Set-GitSslVerify {
  param([Parameter(Mandatory)][string]$GitCommand)
  $config = Get-AppConfig
  $raw = $config["GIT__SSL_VERIFY"]
  $localConfig = Join-Path (Get-HomeDir) ".gitconfig.local"
  if ([string]::IsNullOrWhiteSpace($raw)) {
    Write-Log -Tag "git" -Level "WARN" -Message "GIT__SSL_VERIFY is missing in application.properties - treating it as true (verification ON). Re-run prereq.ps1 / prereq.sh to be asked for it."
    $verify = "true"
  } else {
    $verify = $raw.Trim().ToLowerInvariant()
    if ($verify -notin @("true", "false")) {
      throw "GIT__SSL_VERIFY '$raw' in application.properties must be true or false"
    }
  }

  if ($verify -eq "false") {
    Set-GitLocalValue -GitCommand $GitCommand -Key "http.sslVerify" -Value "false"
    Write-Log -Tag "git" -Level "WARN" -Message "TLS certificate verification is OFF for all git HTTPS remotes (GIT__SSL_VERIFY=false): credentials and code are exposed to man-in-the-middle attacks. Set GIT__SSL_VERIFY=true and re-run: pwsh ./main.ps1 -Tool git"
    return
  }

  $null = & $GitCommand config --file $localConfig --get http.sslVerify 2>$null
  if ($LASTEXITCODE -eq 0) {
    & $GitCommand config --file $localConfig --unset-all http.sslVerify
    if ($LASTEXITCODE -ne 0) { throw "git config --file $localConfig --unset-all http.sslVerify failed (exit $LASTEXITCODE)" }
    Write-Log -Tag "git" -Message "UNSET: http.sslVerify removed from $localConfig (GIT__SSL_VERIFY=true) - certificate verification is back ON"
  } else {
    Write-Log -Tag "git" -Message "OK: GIT__SSL_VERIFY=true, http.sslVerify not overridden in $localConfig"
  }
}

if (Get-Command git -ErrorAction SilentlyContinue) {
  Write-Log -Tag "git" -Message "Already available: $(git --version)"
} elseif ($IsWindows) {
  $destDir = Join-Path $paths.InstallDir "git"
  $gitExe = Join-Path $destDir "cmd" "git.exe"

  Write-Log -Tag "git" -Message "Target executable: $gitExe"

  $pin = Get-Pin -Name "PortableGit"
  $sfx = Save-PinnedDownload -Pin $pin -DownloadsDir $paths.DownloadsDir -TimeoutSec 300 -Tag "git"
  New-Item -ItemType Directory -Force -Path $destDir | Out-Null

  # Self-extracting 7z archive: -y = assume yes, -o<dir> = output dir (no
  # space). Guarded with a timeout: a stuck/hung SFX process would
  # otherwise block this script forever with no visible error.
  Write-Log -Tag "external" -Message "STARTING PortableGit self-extraction (timeout 120s)"
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  $proc = Start-Process -FilePath $sfx -ArgumentList "-y", "-o$destDir" -PassThru -WindowStyle Hidden
  if (-not $proc.WaitForExit(120000)) {
    $proc | Stop-Process -Force
    throw "PortableGit self-extraction did not finish within 120s - aborted"
  }
  $sw.Stop()
  Write-Log -Tag "external" -Message "FINISHED PortableGit self-extraction (elapsed $([math]::Round($sw.Elapsed.TotalSeconds, 3))s)"

  # Populates cmd\ with the wrapper executables (git.exe, gitk.exe, ...).
  # It also tries a couple of steps that assume the standard "C:\Program
  # Files\Git" install path and fail with "Permission denied" when
  # portable - that's expected and harmless, cmd\git.exe still works.
  Write-Log -Tag "git" -Message "Running post-install.bat"
  Push-Location $destDir
  try { & ".\post-install.bat" 2>&1 | Out-Null } catch { }
  Pop-Location

  Add-UserPath (Join-Path $destDir "cmd")
  Write-Log -Tag "git" -Message "Verifying installation"
  & $gitExe --version
} elseif ($IsLinux) {
  Write-Log -Tag "git" -Message "Not found on PATH - checking for sudo"
  & sudo -n true 2>$null
  $sudoNonInteractive = ($LASTEXITCODE -eq 0)
  $hasSudo = ($env:USER -eq "root") -or $sudoNonInteractive
  Write-Log -Tag "git" -Message "sudo available: $hasSudo"

  if ($hasSudo) {
    Write-Log -Tag "git" -Message "Installing via apt-get"
    Invoke-ExternalCommand -Exe "sudo" -Arguments @("apt-get", "update", "-y") -Label "apt-get update"
    Invoke-ExternalCommand -Exe "sudo" -Arguments @("apt-get", "install", "-y", "git") -Label "apt-get install git"
  } else {
    Write-Log -Tag "git" -Level "ERROR" -Message @"
git is missing and this account has no sudo access.
Options:
  - Ask an admin to run: sudo apt-get install -y git
  - Install Homebrew (https://brew.sh, no root required) and run: brew install git
"@
    exit 1
  }

  Write-Log -Tag "git" -Message "Verifying installation"
  & git --version
}

Sync-DotLink -Source (Join-Path $PSScriptRoot "gitconfig") -Target "~/.gitconfig" -BackupDir $paths.BackupDir

# --- Per-machine identity -> ~/.gitconfig.local --------------------------
# The tracked gitconfig has no [user] section; it includes ~/.gitconfig.local
# instead. The identity comes from GIT__NAME / GIT__EMAIL in
# application.properties (per machine, gitignored). Only user.name and
# user.email are ever touched in that file, and only when they differ.
$gitCmd = (Get-Command git -ErrorAction SilentlyContinue)?.Source
if (-not $gitCmd -and $gitExe) { $gitCmd = $gitExe }   # portable git on Windows isn't on this process's PATH yet
if (-not $gitCmd) { throw "git is not resolvable - cannot write the git identity" }
Set-GitIdentity -GitCommand $gitCmd
Set-GitSslVerify -GitCommand $gitCmd

# Windows: Git uses Schannel, which by default fails the TLS handshake
# when it can't reach the certificate's revocation servers (CRL/OCSP) -
# "CRYPT_E_NO_REVOCATION_CHECK" behind corporate proxies/firewalls or
# offline. best-effort (Git for Windows only; upstream git on Linux would
# reject it as a bad boolean, hence .gitconfig.local) still checks
# revocation when the servers answer and only skips it when they can't
# be reached - safer than turning the check off.
if ($IsWindows) {
  Set-GitLocalValue -GitCommand $gitCmd -Key "http.schannelCheckRevoke" -Value "best-effort"
}

# Windows, only for this repo's PortableGit: its system config
# (<InstallDir>/git/etc/gitconfig) ships credential.helper=helper-selector,
# which pops a window asking which helper to use the first time a
# non-GitHub host (Azure DevOps, a corporate server) needs credentials.
# The Git for Windows installer writes credential.helper=manager there
# instead, so set that: Git Credential Manager (bundled with PortableGit)
# stores credentials in the Windows Credential Manager. GitHub hosts are
# unaffected: the tracked gitconfig resets their helper list to gh.
# That file belongs to the portable install (no admin); another git's
# system config (e.g. C:\Program Files\Git) is never touched.
if ($IsWindows) {
  $portableRoot = Join-Path $paths.InstallDir "git"
  $gitRoot = Split-Path -Parent (Split-Path -Parent $gitCmd)
  if ((Get-NormalizedPathEntry $gitRoot) -eq (Get-NormalizedPathEntry $portableRoot)) {
    $current = & $gitCmd config --system --get-all credential.helper 2>$null
    if (@($current).Count -eq 1 -and $current -eq "manager") {
      Write-Log -Tag "git" -Message "OK: system credential.helper=manager in $portableRoot"
    } else {
      & $gitCmd config --system --replace-all credential.helper manager
      if ($LASTEXITCODE -ne 0) { throw "git config --system credential.helper manager failed (exit $LASTEXITCODE)" }
      Write-Log -Tag "git" -Message "SET: system credential.helper=manager in $portableRoot (was: $(@($current) -join ', '))"
    }
  } else {
    Write-Log -Tag "git" -Message "git at $gitRoot is not this repo's PortableGit - its system credential.helper is left alone"
  }
}
