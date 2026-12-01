# Common utilities, localization, logging, and dialog helpers.

function Resolve-SwitcherLang {
  param([string]$Lang = 'auto')

  if (-not [string]::IsNullOrWhiteSpace($Lang) -and $Lang -ne 'auto') {
    $norm = $Lang.Trim().ToLowerInvariant()
    if ($norm -in @('en', 'ja')) { return $norm }
  }
  if (-not [string]::IsNullOrWhiteSpace($env:CHATGPT_SWITCHER_LANG)) {
    $envLang = $env:CHATGPT_SWITCHER_LANG.Trim().ToLowerInvariant()
    if ($envLang -in @('en', 'ja')) { return $envLang }
  }
  try {
    $ui = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
    if ($ui -eq 'ja') { return 'ja' }
  } catch {}
  return 'en'
}

function Initialize-SwitcherLocale {
  param([string]$Lang = 'auto')

  $script:ExplicitLang = $null
  if (-not [string]::IsNullOrWhiteSpace($Lang) -and $Lang -ne 'auto') {
    $norm = $Lang.Trim().ToLowerInvariant()
    if ($norm -in @('en', 'ja')) { $script:ExplicitLang = $norm }
  }

  $resolved = Resolve-SwitcherLang -Lang $Lang
  $script:ActiveLang = $resolved

  $localesDir = if ($script:LocalesDir) {
    $script:LocalesDir
  } else {
    Join-Path (Split-Path -Parent $PSScriptRoot) 'locales'
  }

  $fallbackFile = Join-Path $localesDir 'en.json'
  $targetFile = Join-Path $localesDir ("{0}.json" -f $resolved)
  if (-not (Test-Path -LiteralPath $targetFile)) { $targetFile = $fallbackFile }

  $table = @{}
  if (Test-Path -LiteralPath $fallbackFile) {
    $fbObj = [System.IO.File]::ReadAllText($fallbackFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($prop in $fbObj.PSObject.Properties) { $table[$prop.Name] = [string]$prop.Value }
  }
  if ((Test-Path -LiteralPath $targetFile) -and ($targetFile -ne $fallbackFile)) {
    $locObj = [System.IO.File]::ReadAllText($targetFile, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($prop in $locObj.PSObject.Properties) { $table[$prop.Name] = [string]$prop.Value }
  }

  if ($table.Count -eq 0) {
    throw "Localization files not found under: $localesDir"
  }

  $script:L = $table
  $script:MainLabel = $table['MainLabel']
}

function T {
  param(
    [Parameter(Mandatory = $true)][string]$Key,
    [object[]]$FormatArgs
  )

  $val = if ($script:L -and $script:L.ContainsKey($Key)) { $script:L[$Key] } else { $Key }
  if ($null -ne $FormatArgs -and $FormatArgs.Count -gt 0) {
    return ($val -f $FormatArgs)
  }
  return $val
}

function Get-ChildLangArg {
  if ($script:ExplicitLang) { return (' -Lang ' + $script:ExplicitLang) }
  return ''
}

function Write-Log {
  param([string]$Message)
  try {
    New-Item -ItemType Directory -Force -Path $script:Root | Out-Null
    Add-Content -Path $script:LogPath -Value ("[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message) -Encoding UTF8
  } catch {}
}

function Ensure-Gui {
  if ($script:Gui) { return }
  Add-Type -AssemblyName System.Windows.Forms
  Add-Type -AssemblyName System.Drawing
  [System.Windows.Forms.Application]::EnableVisualStyles()
  $script:Gui = $true
  Set-ProcessAppId   # taskbar button groups under the pinned switcher icon
}

function Get-DialogOwner {
  # If picker is currently visible, make it the owner to prevent dialogs from hiding behind it
  $f = $script:PickerForm
  if ($f -and -not $f.IsDisposed -and $f.Visible) { return $f }
  return $null
}

function Show-Message {
  param(
    [string]$Text,
    [string]$Title = (T 'AppTitle'),
    [string]$Icon = 'Information'
  )
  Ensure-Gui
  $owner = Get-DialogOwner
  if ($owner) { [void][System.Windows.Forms.MessageBox]::Show($owner, $Text, $Title, 'OK', $Icon) }
  else        { [void][System.Windows.Forms.MessageBox]::Show($Text, $Title, 'OK', $Icon) }
}

function Ask-YesNo {
  param(
    [string]$Text,
    [string]$Title = (T 'AppTitle')
  )
  Ensure-Gui
  $owner = Get-DialogOwner
  if ($owner) { $r = [System.Windows.Forms.MessageBox]::Show($owner, $Text, $Title, 'YesNo', 'Question') }
  else        { $r = [System.Windows.Forms.MessageBox]::Show($Text, $Title, 'YesNo', 'Question') }
  return ($r -eq 'Yes')
}

function Show-InputDialog {
  # Custom input dialog (VisualBasic InputBox cannot set an owner window and hides behind)
  param(
    [string]$Prompt,
    [string]$Title = (T 'AppTitle'),
    [string]$Default = ''
  )
  Ensure-Gui
  $owner = Get-DialogOwner

  $dlg = New-Object System.Windows.Forms.Form
  $dlg.Text = $Title
  $dlg.FormBorderStyle = 'FixedDialog'
  $dlg.MaximizeBox = $false
  $dlg.MinimizeBox = $false
  $dlg.ShowInTaskbar = $false
  $dlg.TopMost = $true
  $dlg.StartPosition = $(if ($owner) { 'CenterParent' } else { 'CenterScreen' })
  $dlg.ClientSize = New-Object System.Drawing.Size(420, 130)
  $dlg.Font = New-Object System.Drawing.Font((T 'UiFont'), 10)

  $lbl = New-Object System.Windows.Forms.Label
  $lbl.Text = $Prompt
  $lbl.AutoSize = $false
  $lbl.Location = New-Object System.Drawing.Point(14, 12)
  $lbl.Size = New-Object System.Drawing.Size(392, 40)

  $tb = New-Object System.Windows.Forms.TextBox
  $tb.Location = New-Object System.Drawing.Point(14, 56)
  $tb.Size = New-Object System.Drawing.Size(392, 28)
  $tb.Text = $Default

  $ok = New-Object System.Windows.Forms.Button
  $ok.Text = T 'OkButton'
  $ok.Size = New-Object System.Drawing.Size(90, 30)
  $ok.Location = New-Object System.Drawing.Point(216, 92)
  $ok.DialogResult = 'OK'

  $cancel = New-Object System.Windows.Forms.Button
  $cancel.Text = T 'CancelButton'
  $cancel.Size = New-Object System.Drawing.Size(90, 30)
  $cancel.Location = New-Object System.Drawing.Point(316, 92)
  $cancel.DialogResult = 'Cancel'

  $dlg.Controls.AddRange(@($lbl, $tb, $ok, $cancel))
  $dlg.AcceptButton = $ok
  $dlg.CancelButton = $cancel
  $dlg.add_Shown({ $this.Activate(); $tb.Focus(); $tb.SelectAll() })

  $result = $(if ($owner) { $dlg.ShowDialog($owner) } else { $dlg.ShowDialog() })
  $text = $tb.Text
  $dlg.Dispose()
  if ($result -eq 'OK') { return $text }
  return $null
}

function Get-SafeName {
  param([string]$Name)
  $invalid = [System.IO.Path]::GetInvalidFileNameChars() -join ''
  $re = '[{0}]' -f [regex]::Escape($invalid)
  $s = ($Name -replace $re, '_').Trim()
  $s = $s -replace '\s+', '_'
  if ([string]::IsNullOrWhiteSpace($s)) { $s = 'account' }
  return $s
}

function Get-PowerShellExe {
  return (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
}
