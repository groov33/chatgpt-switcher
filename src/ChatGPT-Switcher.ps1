#Requires -Version 5.1
<#
.SYNOPSIS
  ChatGPT Account Switcher Launcher (Windows / ChatGPT desktop app)

.DESCRIPTION
  Prepares an isolated data area (Electron user-data and CODEX_HOME) for each account,
  or manages Full-share auth.json profiles, and launches the ChatGPT desktop app.
  Your existing login (Main) remains untouched.

  Usage:
    ChatGPT-Switcher.cmd                  ... Show account picker window
    ChatGPT-Switcher.cmd -Launch Work     ... Launch specified account
    ChatGPT-Switcher.cmd -Add Work        ... Add an account (also creates desktop shortcut)
    ChatGPT-Switcher.cmd -Remove Work     ... Remove an account (deletes local data)
    ChatGPT-Switcher.cmd -List            ... List registered accounts
    ChatGPT-Switcher.cmd -Setup           ... Create picker shortcuts on Desktop / Start Menu
    ChatGPT-Switcher.cmd -Tray            ... Run in system tray
    ChatGPT-Switcher.cmd -AutoStartTray   ... Start tray mode automatically on Windows startup
    ChatGPT-Switcher.cmd -Diagnose        ... Run environment diagnostics
    ChatGPT-Switcher.cmd -Lang ja|en      ... Override display language (auto-detected by default)
    ChatGPT-Switcher.cmd -Version         ... Print version
    ChatGPT-Switcher.cmd -Help            ... Show CLI help

  Data directory: %USERPROFILE%\ChatGPT-Accounts\<AccountID>\{electron,codex}
#>
param(
  [string]$Launch,
  [string]$Add,
  [string]$Remove,
  [switch]$List,
  [switch]$Setup,
  [switch]$Tray,
  [switch]$AutoStartTray,
  [switch]$Diagnose,
  [switch]$NoShortcut,
  [switch]$Version,
  [switch]$Shared,
  [string]$SaveAuth,
  [ValidateSet('auto', 'en', 'ja')]
  [string]$Lang = 'auto',
  [switch]$Help
)

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$script:AppVersion  = '1.2.0'
$script:AppId       = 'Alyawmu.ChatGPTSwitcher'   # taskbar grouping + jump list identity
$script:SrcDir      = $PSScriptRoot
$script:ProjectRoot = Split-Path -Parent $PSScriptRoot
$script:LocalesDir  = Join-Path $script:ProjectRoot 'locales'
$script:ScriptPath  = $MyInvocation.MyCommand.Path
$script:Root        = Join-Path $env:USERPROFILE 'ChatGPT-Accounts'
$script:ConfigPath  = Join-Path $script:Root 'accounts.json'
$script:LogPath     = Join-Path $script:Root 'switcher.log'
$script:MainId      = '__main__'
$script:MainLabel   = 'Main (original logged-in account)'
$script:Palette     = @('#4285F4','#34A853','#EA4335','#F9AB00','#A142F4','#F538A0','#12B5CB','#FF6D01')
$script:AppCache    = $null
$script:Gui         = $false

foreach ($module in @(
  'Common.ps1',
  'AppDetection.ps1',
  'Config.ps1',
  'Launcher.ps1',
  'NativeShell.ps1',
  'PickerGui.ps1',
  'TrayGui.ps1',
  'Diagnostics.ps1'
)) {
  . (Join-Path $script:SrcDir $module)
}

Initialize-SwitcherLocale -Lang $Lang

# Allow dot-sourcing for tests without triggering CLI/GUI dispatch
if ($MyInvocation.InvocationName -eq '.') { return }

$ErrorActionPreference = 'Stop'

try {
  if ($Help) { Show-CliHelp; return }

  if ($Version) { Write-Host ("ChatGPT-Switcher {0}" -f $script:AppVersion); return }

  if ($Diagnose) { Show-Diagnose; return }

  if ($List) {
    $running = Get-RunningAccountIds
    $cfg = Get-Config
    $runSuffix = '  ' + (T 'StatusRunningCli')
    Write-Host ("[{0}] {1}{2}" -f $script:MainId, $script:MainLabel, $(if ($running -contains $script:MainId) { $runSuffix } else { '' }))
    foreach ($a in $cfg.accounts) {
      Write-Host ("[{0}] {1}{2}" -f $a.id, $a.display, $(if ($running -contains $a.id) { $runSuffix } else { '' }))
    }
    return
  }

  if ($Add) {
    $acc = Add-Account -Display $Add -SkipShortcut:$NoShortcut -Shared:$Shared
    $sharedSuffix = if ($acc.mode -eq 'shared') { T 'CliAddedSharedSuffix' } else { '' }
    Write-Host (T 'CliAdded' @($acc.id, $acc.display, $sharedSuffix))
    Write-Host (T 'CliLaunchHint' @($acc.id))
    if ($acc.mode -eq 'shared') {
      Write-Host (T 'CliSharedFirstRunHint')
      Write-Host (T 'CliSharedSaveHint' @($acc.id))
    }
    return
  }

  if ($SaveAuth) {
    $acc = Find-Account $SaveAuth
    if (-not $acc) { throw (T 'ErrAccountNotFound' @($SaveAuth)) }
    if ($acc.mode -ne 'shared') { throw (T 'CliErrNotShared' @($acc.display)) }
    Save-CurrentAuthToAccount $acc
    Write-Host (T 'CliSavedAuth' @($acc.display))
    return
  }

  if ($Remove) {
    Remove-Account $Remove
    Write-Host (T 'CliRemoved' @($Remove))
    return
  }

  if ($Setup) {
    $made = New-PickerShortcuts
    $made | ForEach-Object { Write-Host (T 'CliCreatedShortcut' @($_)) }
    $msg = T 'CliSetupDone' @(($made -join "`n"))
    Write-Host $msg
    if (-not $NoShortcut) { Show-Message $msg }
    return
  }

  if ($AutoStartTray) {
    $lnk = Install-TrayAutoStart
    Write-Host (T 'CliStartupRegistered' @($lnk))
    return
  }

  if ($Tray) { Start-Tray; return }

  if ($Launch) { Start-Account $Launch; return }

  Show-Picker
} catch {
  Write-Log ("ERROR: {0}`n{1}" -f $_.Exception.Message, $_.ScriptStackTrace)
  if ($Diagnose -or $List -or $Add -or $Remove -or $SaveAuth) {
    Write-Host (T 'CliErrorPrefix' @($_.Exception.Message)) -ForegroundColor Red
    exit 1
  }
  Show-Message (T 'CliErrorModal' @($_.Exception.Message, $script:LogPath)) (T 'AppTitle') 'Error'
  exit 1
}
