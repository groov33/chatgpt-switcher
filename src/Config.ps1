# Account profile configuration and storage path management.

function Get-Config {
  $cfg = $null
  if (Test-Path -LiteralPath $script:ConfigPath) {
    try {
      $raw = [System.IO.File]::ReadAllText($script:ConfigPath, [System.Text.Encoding]::UTF8)
      $cfg = $raw | ConvertFrom-Json
    } catch { Write-Log "config read error: $_" }
  }
  if (-not $cfg) { $cfg = [pscustomobject]@{ accounts = @() } }
  if (-not ($cfg.PSObject.Properties.Name -contains 'accounts')) {
    $cfg | Add-Member -NotePropertyName accounts -NotePropertyValue @() -Force
  }
  $cfg.accounts = @($cfg.accounts | Where-Object { $_ -ne $null })
  return $cfg
}

function Save-Config {
  param($Config)
  New-Item -ItemType Directory -Force -Path $script:Root | Out-Null
  $Config.accounts = @($Config.accounts)
  $json = ConvertTo-Json -InputObject $Config -Depth 5
  [System.IO.File]::WriteAllText($script:ConfigPath, $json, (New-Object System.Text.UTF8Encoding($false)))
}

function Get-AccountPaths {
  param([string]$Id)
  $base = Join-Path $script:Root $Id
  return [pscustomobject]@{
    Base     = $base
    Electron = (Join-Path $base 'electron')
    Codex    = (Join-Path $base 'codex')
  }
}

function Find-Account {
  param([string]$Key)   # Can be ID or display name
  $cfg = Get-Config
  $acc = $cfg.accounts | Where-Object { $_.id -eq $Key } | Select-Object -First 1
  if (-not $acc) { $acc = $cfg.accounts | Where-Object { $_.display -eq $Key } | Select-Object -First 1 }
  if (-not $acc) { $acc = $cfg.accounts | Where-Object { $_.id -eq (Get-SafeName $Key) } | Select-Object -First 1 }
  return $acc
}

function Add-Account {
  param([string]$Display, [switch]$SkipShortcut, [switch]$Shared)
  $Display = $Display.Trim()
  if ([string]::IsNullOrWhiteSpace($Display)) { throw (T 'ErrAccountNameEmpty') }
  $cfg = Get-Config
  if ($cfg.accounts | Where-Object { $_.display -eq $Display }) { throw (T 'ErrAccountExists' @($Display)) }
  $id = Get-SafeName $Display
  $n = 2
  while ($cfg.accounts | Where-Object { $_.id -eq $id }) { $id = (Get-SafeName $Display) + "_$n"; $n++ }
  $color = $script:Palette[ $cfg.accounts.Count % $script:Palette.Count ]
  $acc = [pscustomobject]@{
    id      = $id
    display = $Display
    color   = $color
    created = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    mode    = $(if ($Shared) { 'shared' } else { 'isolated' })
  }
  $cfg.accounts = @($cfg.accounts) + @($acc)
  Save-Config $cfg
  $p = Get-AccountPaths $id
  New-Item -ItemType Directory -Force -Path $p.Electron, $p.Codex | Out-Null
  Write-Log "account added: $id ($Display)"
  if (-not $SkipShortcut) { New-AccountShortcut -Account $acc | Out-Null }
  Set-JumpList
  return $acc
}

function Remove-Account {
  param([string]$Key)
  $acc = Find-Account $Key
  if (-not $acc) { throw (T 'ErrAccountNotFound' @($Key)) }
  if ((Get-RunningAccountIds) -contains $acc.id) { throw (T 'ErrAccountRunning' @($acc.display)) }
  $p = Get-AccountPaths $acc.id
  if (Test-Path -LiteralPath $p.Base) { Remove-Item -LiteralPath $p.Base -Recurse -Force }
  $cfg = Get-Config
  $cfg.accounts = @($cfg.accounts | Where-Object { $_.id -ne $acc.id })
  Save-Config $cfg
  $lnk = Get-AccountShortcutPath $acc
  if (Test-Path -LiteralPath $lnk) { Remove-Item -LiteralPath $lnk -Force }
  Write-Log "account removed: $($acc.id)"
  Set-JumpList
}

function Rename-Account {
  param([string]$Key, [string]$NewDisplay)
  $acc = Find-Account $Key
  if (-not $acc) { throw (T 'ErrAccountNotFound' @($Key)) }
  $NewDisplay = $NewDisplay.Trim()
  if ([string]::IsNullOrWhiteSpace($NewDisplay)) { return }
  $old = Get-AccountShortcutPath $acc
  $cfg = Get-Config
  foreach ($a in $cfg.accounts) { if ($a.id -eq $acc.id) { $a.display = $NewDisplay } }
  Save-Config $cfg
  if (Test-Path -LiteralPath $old) {
    Remove-Item -LiteralPath $old -Force
    New-AccountShortcut -Account (Find-Account $acc.id) | Out-Null
  }
  Set-JumpList
}
