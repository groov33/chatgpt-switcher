# Environment diagnostics and CLI help output.

function Show-Diagnose {
  Write-Host (T 'DiagTitle') -ForegroundColor Cyan
  Write-Host (T 'DiagVersion' @($script:AppVersion))
  Write-Host (T 'DiagScript' @($script:ScriptPath))
  Write-Host (T 'DiagDataRoot' @($script:Root))
  Write-Host (T 'DiagLanguage' @($script:ActiveLang))
  Write-Host (T 'DiagPowerShell' @($PSVersionTable.PSVersion))
  Write-Host (T 'DiagOS' @([Environment]::OSVersion.VersionString))
  Write-Host ''
  $app = Get-ChatGptApp
  if (-not $app) {
    Write-Host (T 'DiagAppNotFound') -ForegroundColor Red
  } else {
    Write-Host (T 'DiagAppFound') -ForegroundColor Green
    Write-Host (T 'DiagAppKind' @($app.Kind))
    Write-Host (T 'DiagAppVersion' @($app.Version))
    Write-Host (T 'DiagAppLocation' @($app.InstallLocation))
    Write-Host (T 'DiagAppExe' @($(if ($app.Exe) { $app.Exe } else { T 'DiagAppNotFoundVal' })))
    Write-Host (T 'DiagAppPfn' @($app.PackageFamilyName))
    Write-Host (T 'DiagAppId' @($app.AppId))
    if ($app.Exe) {
      try { $null = [System.IO.File]::OpenRead($app.Exe).Dispose(); Write-Host (T 'DiagExeReadOk') }
      catch { Write-Host (T 'DiagExeReadFail' @($_)) -ForegroundColor Yellow }
    }
  }
  Write-Host ''
  Write-Host (T 'DiagDefaultCodexHome' @((Join-Path $env:USERPROFILE '.codex'), (Test-Path (Join-Path $env:USERPROFILE '.codex'))))
  $stock = Join-Path $env:LOCALAPPDATA 'Packages\OpenAI.Codex_2p2nqsd0c76g0\LocalCache\Roaming\Codex'
  Write-Host (T 'DiagDefaultElectronData' @($stock, (Test-Path $stock)))
  Write-Host ''
  $running = Get-RunningAccountIds
  $cfg = Get-Config
  $active = Get-ActiveShared
  Write-Host (T 'DiagAccountsHeader' @($cfg.accounts.Count, $(if ($active) { $active } else { T 'DiagNone' }))) -ForegroundColor Cyan
  Write-Host ("  [main] {0}{1}" -f $script:MainLabel, $(if ($running -contains $script:MainId) { '  ' + (T 'StatusRunning') } else { '' }))
  foreach ($a in $cfg.accounts) {
    $p = Get-AccountPaths $a.id
    $m = if ($a.PSObject.Properties.Name -contains 'mode') { $a.mode } else { 'isolated' }
    Write-Host ("  [{0}] {1}  <{2}>{3}" -f $a.id, $a.display, $m, $(if ($running -contains $a.id) { '  ' + (T 'StatusRunning') } else { '' }))
    if ($m -eq 'shared') {
      $store = Get-SharedAuthStore $a
      Write-Host (T 'DiagSharedSaved' @($store, (Test-Path $store)))
    } else {
      Write-Host ("      electron: {0}" -f $p.Electron)
      Write-Host ("      codex   : {0}" -f $p.Codex)
    }
  }
  Write-Host ''
  Write-Host (T 'DiagProcessesHeader') -ForegroundColor Cyan
  try {
    Get-CimInstance Win32_Process -Filter "Name = 'ChatGPT.exe'" | Where-Object { $_.CommandLine -notmatch '--type=' } |
      ForEach-Object { Write-Host ("  PID {0}: {1}" -f $_.ProcessId, $_.CommandLine) }
  } catch { Write-Host (T 'DiagProcessQueryFail' @($_)) }
  Write-Host ''
  Write-Host (T 'DiagLog' @($script:LogPath))
}

function Show-CliHelp {
  Write-Host ("ChatGPT Switcher v{0}" -f $script:AppVersion) -ForegroundColor Cyan
  Write-Host @"

Usage:
  ChatGPT-Switcher.cmd                  Show account picker window
  ChatGPT-Switcher.cmd -Launch <name>   Launch specified account (bring to front if running)
  ChatGPT-Switcher.cmd -Add <name>      Add an isolated account (and create desktop shortcut)
  ChatGPT-Switcher.cmd -Add <name> -Shared
                                        Add a Full-share mode account
  ChatGPT-Switcher.cmd -SaveAuth <id>   Save current ~/.codex/auth.json into a shared account
  ChatGPT-Switcher.cmd -Remove <name>   Remove an account and delete its local data
  ChatGPT-Switcher.cmd -List            List registered accounts
  ChatGPT-Switcher.cmd -Setup           Create Desktop / Start Menu shortcuts & Jump List
  ChatGPT-Switcher.cmd -Tray            Run in system tray
  ChatGPT-Switcher.cmd -AutoStartTray   Start tray mode automatically on Windows startup
  ChatGPT-Switcher.cmd -Diagnose        Run environment diagnostics
  ChatGPT-Switcher.cmd -Lang <en|ja>    Override UI language (default: auto)
  ChatGPT-Switcher.cmd -Version         Print script version
  ChatGPT-Switcher.cmd -Help            Show this help message
"@
}
