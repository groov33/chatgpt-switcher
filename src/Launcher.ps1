# Account launching, active process inspection, and Full-Share auth.json swapping.

function Get-RunningAccountIds {
  $ids = @()
  $procs = @()
  try { $procs = @(Get-CimInstance Win32_Process -Filter "Name = 'ChatGPT.exe' OR Name = 'Codex.exe'" -ErrorAction SilentlyContinue) } catch {}
  if ($procs.Count -eq 0) { return $ids }
  $cfg = Get-Config
  foreach ($acc in $cfg.accounts) {
    $p = Get-AccountPaths $acc.id
    $hit = $procs | Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf($p.Electron, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 } | Select-Object -First 1
    if ($hit) { $ids += $acc.id }
  }
  $mainHit = $procs | Where-Object {
    $_.CommandLine -and ($_.CommandLine -notmatch '--user-data-dir=') -and ($_.CommandLine -notmatch '--type=')
  } | Select-Object -First 1
  if ($mainHit) { $ids += $script:MainId }
  return $ids
}

function Start-Account {
  param([string]$Id)
  $app = Get-ChatGptApp
  if (-not $app) { throw (T 'ErrAppNotFoundStore') }

  if ($Id -eq $script:MainId) {
    if ($app.Kind -eq 'Store' -and $app.AppId) {
      Start-Process -FilePath 'explorer.exe' -ArgumentList ("shell:AppsFolder\{0}!{1}" -f $app.PackageFamilyName, $app.AppId)
    } else {
      Start-Process -FilePath $app.Exe
    }
    Write-Log 'launched: main'
    return
  }

  $acc = Find-Account $Id
  if (-not $acc) { throw (T 'ErrAccountNotRegistered' @($Id)) }

  # Full-share mode: uses real ~/.codex, swapping only auth.json (one account at a time)
  if ($acc.mode -eq 'shared') { Start-SharedAccount -Account $acc; return }

  if (-not $app.Exe) { throw (T 'ErrExeNotFound' @($app.InstallLocation)) }

  $p = Get-AccountPaths $acc.id
  New-Item -ItemType Directory -Force -Path $p.Electron, $p.Codex | Out-Null

  # Key to account isolation: Electron user data (Cookies/session) and Codex home
  $env:CODEX_HOME = $p.Codex
  $env:CODEX_ELECTRON_USER_DATA_PATH = $p.Electron
  $arg = '--user-data-dir="' + $p.Electron + '"'

  try {
    Start-Process -FilePath $app.Exe -ArgumentList $arg -WorkingDirectory $p.Base
    Write-Log "launched: $($acc.id) via direct exe"
  } catch {
    Write-Log "direct launch failed: $_"
    if ($app.Kind -eq 'Store' -and $app.AppId -and (Get-Command Invoke-CommandInDesktopPackage -ErrorAction SilentlyContinue)) {
      Invoke-CommandInDesktopPackage -PackageFamilyName $app.PackageFamilyName -AppId $app.AppId -Command $app.Exe -Args $arg -PreventBreakaway
      Write-Log "launched: $($acc.id) via Invoke-CommandInDesktopPackage"
    } else { throw }
  }
}

# ------------------------------------------------------------------ Full-Share Mode

function Get-RealCodexHome { return (Join-Path $env:USERPROFILE '.codex') }

function Get-SharedAuthStore {
  param($Account)
  return (Join-Path (Get-AccountPaths $Account.id).Base 'shared-auth.json')
}

function Test-RealHomeInstanceRunning {
  try { $procs = @(Get-CimInstance Win32_Process -Filter "Name='ChatGPT.exe'" -ErrorAction SilentlyContinue) } catch { return $false }
  foreach ($pr in $procs) {
    if ($pr.CommandLine -and ($pr.CommandLine -notmatch '--user-data-dir=') -and ($pr.CommandLine -notmatch '--type=')) { return $true }
  }
  return $false
}

function Get-ActiveShared {
  $cfg = Get-Config
  if ($cfg.PSObject.Properties.Name -contains 'activeShared') { return $cfg.activeShared }
  return $null
}

function Set-ActiveShared {
  param([string]$Id)
  $cfg = Get-Config
  $cfg | Add-Member -NotePropertyName activeShared -NotePropertyValue $Id -Force
  Save-Config $cfg
}

function Save-CurrentAuthToAccount {
  param($Account)
  $realAuth = Join-Path (Get-RealCodexHome) 'auth.json'
  if (-not (Test-Path -LiteralPath $realAuth)) { throw (T 'ErrRealAuthNotFound') }
  $store = Get-SharedAuthStore $Account
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $store) | Out-Null
  Copy-Item -LiteralPath $realAuth -Destination $store -Force
  Set-ActiveShared $Account.id
  Write-Log "shared: saved current auth as $($Account.id)"
}

function Start-SharedAccount {
  param($Account)
  $app = Get-ChatGptApp
  if (-not $app) { throw (T 'ErrAppNotFound') }
  $real = Get-RealCodexHome
  $realAuth = Join-Path $real 'auth.json'
  New-Item -ItemType Directory -Force -Path $real, (Get-AccountPaths $Account.id).Base | Out-Null

  if (Test-RealHomeInstanceRunning) {
    throw (T 'ErrSharedAlreadyRunning')
  }

  $active = Get-ActiveShared

  if (Test-Path -LiteralPath $realAuth) {
    # Always create a backup (for recovery if swap fails)
    Copy-Item -LiteralPath $realAuth -Destination (Join-Path $real 'auth.json.switcher-bak') -Force
    # Capture current auth (login updates) into the previously active shared account storage
    if ($active -and $active -ne $Account.id) {
      $prev = Find-Account $active
      if ($prev -and $prev.mode -eq 'shared') {
        Copy-Item -LiteralPath $realAuth -Destination (Get-SharedAuthStore $prev) -Force
        Write-Log "shared: captured current auth into $($prev.id)"
      }
    }
  }

  # If target saved auth exists, restore it to real home. Otherwise leave as is (first run: save after login)
  $store = Get-SharedAuthStore $Account
  if (Test-Path -LiteralPath $store) {
    Copy-Item -LiteralPath $store -Destination $realAuth -Force
    Write-Log "shared: restored auth for $($Account.id)"
  } else {
    Write-Log "shared: no saved auth for $($Account.id); launching with current login"
  }
  Set-ActiveShared $Account.id

  # Standard launch with real home and real Electron data (do not override environment variables)
  Remove-Item Env:CODEX_HOME -ErrorAction SilentlyContinue
  Remove-Item Env:CODEX_ELECTRON_USER_DATA_PATH -ErrorAction SilentlyContinue
  if ($app.Kind -eq 'Store' -and $app.AppId) {
    Start-Process -FilePath 'explorer.exe' -ArgumentList ("shell:AppsFolder\{0}!{1}" -f $app.PackageFamilyName, $app.AppId)
  } else {
    Start-Process -FilePath $app.Exe
  }
  Write-Log "launched shared: $($Account.id)"
}
