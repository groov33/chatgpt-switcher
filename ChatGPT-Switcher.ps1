#Requires -Version 5.1
<#
.SYNOPSIS
  ChatGPT Account Switcher Launcher (for Windows / new ChatGPT desktop app)

.DESCRIPTION
  Prepares an isolated data area (Electron user-data and CODEX_HOME) for each account,
  and launches the ChatGPT desktop app as a separate process. Multiple accounts can run simultaneously.
  Your existing login (Main) remains untouched.

  Usage:
    ChatGPT-Switcher.ps1                  ... Show account picker window
    ChatGPT-Switcher.ps1 -Launch Work     ... Launch specified account (bring to front if running)
    ChatGPT-Switcher.ps1 -Add Work        ... Add an account (also creates desktop shortcut)
    ChatGPT-Switcher.ps1 -Remove Work     ... Remove an account (deletes local data)
    ChatGPT-Switcher.ps1 -List            ... List registered accounts
    ChatGPT-Switcher.ps1 -Setup           ... Create picker shortcuts on Desktop / Start Menu
    ChatGPT-Switcher.ps1 -Tray            ... Run in system tray (left click = picker, right click = accounts)
    ChatGPT-Switcher.ps1 -AutoStartTray   ... Start tray mode automatically on Windows startup
    ChatGPT-Switcher.ps1 -Diagnose        ... Run environment diagnostics (detection, paths, status)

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
  [string]$SaveAuth
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$script:AppVersion = '1.2.0'
$script:AppId      = 'Alyawmu.ChatGPTSwitcher'   # taskbar grouping + jump list identity
$script:ScriptPath = $MyInvocation.MyCommand.Path
$script:Root       = Join-Path $env:USERPROFILE 'ChatGPT-Accounts'
$script:ConfigPath = Join-Path $script:Root 'accounts.json'
$script:LogPath    = Join-Path $script:Root 'switcher.log'
$script:MainId     = '__main__'
$script:MainLabel  = 'Main (original logged-in account)'
$script:Palette    = @('#4285F4','#34A853','#EA4335','#F9AB00','#A142F4','#F538A0','#12B5CB','#FF6D01')
$script:AppCache   = $null
$script:Gui        = $false

# ------------------------------------------------------------------ Common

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
  param([string]$Text, [string]$Title = 'ChatGPT Switcher', [string]$Icon = 'Information')
  Ensure-Gui
  $owner = Get-DialogOwner
  if ($owner) { [void][System.Windows.Forms.MessageBox]::Show($owner, $Text, $Title, 'OK', $Icon) }
  else        { [void][System.Windows.Forms.MessageBox]::Show($Text, $Title, 'OK', $Icon) }
}

function Ask-YesNo {
  param([string]$Text, [string]$Title = 'ChatGPT Switcher')
  Ensure-Gui
  $owner = Get-DialogOwner
  if ($owner) { $r = [System.Windows.Forms.MessageBox]::Show($owner, $Text, $Title, 'YesNo', 'Question') }
  else        { $r = [System.Windows.Forms.MessageBox]::Show($Text, $Title, 'YesNo', 'Question') }
  return ($r -eq 'Yes')
}

function Show-InputDialog {
  # Custom input dialog (VisualBasic InputBox cannot set an owner window and hides behind)
  param([string]$Prompt, [string]$Title = 'ChatGPT Switcher', [string]$Default = '')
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
  $dlg.Font = New-Object System.Drawing.Font('Segoe UI', 10)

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
  $ok.Text = 'OK'
  $ok.Size = New-Object System.Drawing.Size(90, 30)
  $ok.Location = New-Object System.Drawing.Point(216, 92)
  $ok.DialogResult = 'OK'

  $cancel = New-Object System.Windows.Forms.Button
  $cancel.Text = 'Cancel'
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

# ------------------------------------------------------------------ App Detection

function Get-ChatGptApp {
  if ($script:AppCache) { return $script:AppCache }

  # Microsoft Store (MSIX) version: OpenAI.Codex_2p2nqsd0c76g0 (* the current "ChatGPT" desktop app)
  $pkg = $null
  try {
    if ($PSVersionTable.PSEdition -eq 'Core') { Import-Module Appx -UseWindowsPowerShell -ErrorAction SilentlyContinue -WarningAction SilentlyContinue }
    $pkg = Get-AppxPackage -Name 'OpenAI.Codex' -ErrorAction SilentlyContinue |
      Sort-Object { [version]$_.Version } -Descending | Select-Object -First 1
  } catch {}

  if ($pkg) {
    $loc = $pkg.InstallLocation
    $exe = $null
    foreach ($cand in @((Join-Path $loc 'ChatGPT.exe'), (Join-Path $loc 'app\ChatGPT.exe'), (Join-Path $loc 'Codex.exe'))) {
      if (Test-Path -LiteralPath $cand) { $exe = $cand; break }
    }
    if (-not $exe) {
      $found = Get-ChildItem -LiteralPath $loc -Filter 'ChatGPT.exe' -Recurse -Depth 3 -ErrorAction SilentlyContinue | Select-Object -First 1
      if ($found) { $exe = $found.FullName }
    }
    $appId = $null
    try {
      $manifest = Get-AppxPackageManifest -Package $pkg
      $appId = @($manifest.Package.Applications.Application)[0].Id
    } catch {}
    $script:AppCache = [pscustomobject]@{
      Kind              = 'Store'
      Exe               = $exe
      PackageFamilyName = $pkg.PackageFamilyName
      AppId             = $appId
      Version           = $pkg.Version
      InstallLocation   = $loc
    }
    return $script:AppCache
  }

  # Standard installer version (fallback)
  foreach ($c in @(
      (Join-Path $env:LOCALAPPDATA 'Programs\ChatGPT\ChatGPT.exe'),
      (Join-Path $env:LOCALAPPDATA 'Programs\Codex\Codex.exe'),
      (Join-Path $env:ProgramFiles 'ChatGPT\ChatGPT.exe'))) {
    if (Test-Path -LiteralPath $c) {
      $script:AppCache = [pscustomobject]@{
        Kind = 'Installer'; Exe = $c; PackageFamilyName = $null; AppId = $null
        Version = (Get-Item -LiteralPath $c).VersionInfo.ProductVersion
        InstallLocation = (Split-Path -Parent $c)
      }
      return $script:AppCache
    }
  }
  return $null
}

# ------------------------------------------------------------------ Configuration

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
  if ([string]::IsNullOrWhiteSpace($Display)) { throw 'Account name cannot be empty.' }
  $cfg = Get-Config
  if ($cfg.accounts | Where-Object { $_.display -eq $Display }) { throw "'$Display' is already registered." }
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
  if (-not $acc) { throw "Account '$Key' not found." }
  if ((Get-RunningAccountIds) -contains $acc.id) { throw "ChatGPT for '$($acc.display)' is currently running. Please close it first." }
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
  if (-not $acc) { throw "Account '$Key' not found." }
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

# ------------------------------------------------------------------ Launching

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
  if (-not $app) { throw "ChatGPT desktop app not found. Please install 'ChatGPT' from Microsoft Store." }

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
  if (-not $acc) { throw "Account '$Id' is not registered." }

  # Full-share mode: uses real ~/.codex, swapping only auth.json (one account at a time)
  if ($acc.mode -eq 'shared') { Start-SharedAccount -Account $acc; return }

  if (-not $app.Exe) { throw "ChatGPT.exe not found ($($app.InstallLocation))." }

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

# ------------------------------------------------------------------ Full-Share Mode (Real ~/.codex + auth.json swap)

function Get-RealCodexHome { return (Join-Path $env:USERPROFILE '.codex') }

function Get-SharedAuthStore { param($Account) return (Join-Path (Get-AccountPaths $Account.id).Base 'shared-auth.json') }

# Check if ChatGPT.exe using real home (~/.codex) is running (no --user-data-dir, no --type=)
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

# Save current ~/.codex/auth.json to the specified account storage (also used after sign-in)
function Save-CurrentAuthToAccount {
  param($Account)
  $realAuth = Join-Path (Get-RealCodexHome) 'auth.json'
  if (-not (Test-Path -LiteralPath $realAuth)) { throw "Current ~/.codex\auth.json not found. Please log in to ChatGPT first." }
  $store = Get-SharedAuthStore $Account
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $store) | Out-Null
  Copy-Item -LiteralPath $realAuth -Destination $store -Force
  Set-ActiveShared $Account.id
  Write-Log "shared: saved current auth as $($Account.id)"
}

function Start-SharedAccount {
  param($Account)
  $app  = Get-ChatGptApp
  if (-not $app) { throw 'ChatGPT desktop app not found.' }
  $real = Get-RealCodexHome
  $realAuth = Join-Path $real 'auth.json'
  New-Item -ItemType Directory -Force -Path $real, (Get-AccountPaths $Account.id).Base | Out-Null

  if (Test-RealHomeInstanceRunning) {
    throw 'Only one Full-share account can run at a time. Please close the currently open ChatGPT window before switching.'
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

# ------------------------------------------------------------------ Shortcuts

function Get-PowerShellExe {
  return (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe')
}

# ------------------------------------------------------------------ Native (AppID / Jump List)

function Ensure-Native {
  if ('CGS.Native' -as [type]) { return $true }
  $code = @'
using System;
using System.Runtime.InteropServices;
namespace CGS {
  [ComImport, Guid("00021401-0000-0000-C000-000000000046")] class CShellLink { }
  [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
  interface IShellLinkW {
    void GetPath([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder f, int c, IntPtr fd, int fl);
    void GetIDList(out IntPtr ppidl); void SetIDList(IntPtr pidl);
    void GetDescription([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder n, int c);
    void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string n);
    void GetWorkingDirectory([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder d, int c);
    void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string d);
    void GetArguments([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder a, int c);
    void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string a);
    void GetHotkey(out short h); void SetHotkey(short h);
    void GetShowCmd(out int s); void SetShowCmd(int s);
    void GetIconLocation([Out, MarshalAs(UnmanagedType.LPWStr)] System.Text.StringBuilder p, int c, out int i);
    void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string p, int i);
    void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string r, int dw);
    void Resolve(IntPtr hwnd, int fl); void SetPath([MarshalAs(UnmanagedType.LPWStr)] string f);
  }
  [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("0000010b-0000-0000-C000-000000000046")]
  interface IPersistFile {
    void GetClassID(out Guid c); [PreserveSig] int IsDirty();
    void Load([MarshalAs(UnmanagedType.LPWStr)] string f, int m);
    void Save([MarshalAs(UnmanagedType.LPWStr)] string f, [MarshalAs(UnmanagedType.Bool)] bool r);
    void SaveCompleted([MarshalAs(UnmanagedType.LPWStr)] string f);
    void GetCurFile([MarshalAs(UnmanagedType.LPWStr)] out string f);
  }
  [StructLayout(LayoutKind.Sequential)] struct PROPERTYKEY { public Guid fmtid; public uint pid; }
  [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("886d8eeb-8cf2-4446-8d02-cdba1dbdcf99")]
  interface IPropertyStore {
    void GetCount(out uint c); void GetAt(uint i, out PROPERTYKEY k);
    void GetValue(ref PROPERTYKEY k, out PROPVARIANT v);
    void SetValue(ref PROPERTYKEY k, ref PROPVARIANT v); void Commit();
  }
  [StructLayout(LayoutKind.Explicit, Size = 24)] struct PROPVARIANT {
    [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p;
  }
  public static class Native {
    [DllImport("shell32.dll")] static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string id);
    [DllImport("propsys.dll")] static extern int InitPropVariantFromString([MarshalAs(UnmanagedType.LPWStr)] string s, out PROPVARIANT pv);
    [DllImport("ole32.dll")] static extern int PropVariantClear(ref PROPVARIANT pv);
    public static void SetProcessAppId(string id) { SetCurrentProcessExplicitAppUserModelID(id); }
    public static void SetShortcutAppId(string lnk, string id) {
      var sl = (IShellLinkW)new CShellLink();
      var pf = (IPersistFile)sl;
      pf.Load(lnk, 2); // STGM_READWRITE
      var ps = (IPropertyStore)sl;
      var key = new PROPERTYKEY(); key.fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"); key.pid = 5;
      PROPVARIANT pv; InitPropVariantFromString(id, out pv);
      ps.SetValue(ref key, ref pv); ps.Commit();
      pf.Save(lnk, true); PropVariantClear(ref pv);
    }
  }
}
'@
  try { Add-Type -TypeDefinition $code -ErrorAction Stop; return $true }
  catch { Write-Log ("native load failed: {0}" -f $_.Exception.Message); return $false }
}

function Set-ProcessAppId {
  try { if (Ensure-Native) { [CGS.Native]::SetProcessAppId($script:AppId) } } catch { Write-Log "SetProcessAppId: $_" }
}

function Set-ShortcutAppId {
  param([string]$LnkPath)
  try { if (Ensure-Native) { [CGS.Native]::SetShortcutAppId($LnkPath, $script:AppId) } } catch { Write-Log "SetShortcutAppId: $_" }
}

# Display account list on taskbar right-click (Jump List)
function Set-JumpList {
  try {
    Set-ProcessAppId
    Add-Type -AssemblyName PresentationFramework -ErrorAction Stop
    $ps   = Get-PowerShellExe
    $icon = Get-AppIconPath
    $jl = New-Object System.Windows.Shell.JumpList
    $jl.ShowRecentCategory = $false
    $jl.ShowFrequentCategory = $false

    $rows = @()
    $rows += [pscustomobject]@{ id = $script:MainId; label = 'Main' }
    foreach ($a in (Get-Config).accounts) { $rows += [pscustomobject]@{ id = $a.id; label = $a.display } }

    foreach ($r in $rows) {
      $t = New-Object System.Windows.Shell.JumpTask
      $t.Title           = $r.label
      $t.CustomCategory  = 'Accounts'
      $t.ApplicationPath = $ps
      $t.Arguments       = ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Launch "{1}"' -f $script:ScriptPath, $r.id)
      if ($icon) { $t.IconResourcePath = $icon }
      $t.Description = ("Open ChatGPT as '{0}'" -f $r.label)
      $jl.JumpItems.Add($t)
    }

    # Task to open picker window
    $open = New-Object System.Windows.Shell.JumpTask
    $open.Title = 'Open Switcher'
    $open.ApplicationPath = $ps
    $open.Arguments = ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $script:ScriptPath)
    if ($icon) { $open.IconResourcePath = $icon }
    $jl.JumpItems.Add($open)

    $jl.Apply()
    Write-Log ("jumplist applied: {0} items" -f $jl.JumpItems.Count)
  } catch { Write-Log ("jumplist skipped: {0}" -f $_.Exception.Message) }
}

function New-Shortcut {
  param([string]$LnkPath, [string]$Arguments, [string]$IconPath, [string]$Description)
  $dir = Split-Path -Parent $LnkPath
  New-Item -ItemType Directory -Force -Path $dir | Out-Null
  $wsh = New-Object -ComObject WScript.Shell
  $lnk = $wsh.CreateShortcut($LnkPath)
  $lnk.TargetPath = Get-PowerShellExe
  $lnk.Arguments = ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" {1}' -f $script:ScriptPath, $Arguments)
  $lnk.WorkingDirectory = Split-Path -Parent $script:ScriptPath
  $lnk.WindowStyle = 7   # Run minimized (prevents console window flash)
  if ($IconPath -and (Test-Path -LiteralPath $IconPath)) { $lnk.IconLocation = "$IconPath,0" }
  if ($Description) { $lnk.Description = $Description }
  $lnk.Save()
  return $LnkPath
}

function Get-AppIconPath {
  $app = Get-ChatGptApp
  if ($app -and $app.Exe) { return $app.Exe }
  return $null
}

function Get-AccountShortcutPath {
  param($Account)
  $desktop = [Environment]::GetFolderPath('Desktop')
  return (Join-Path $desktop ('ChatGPT - {0}.lnk' -f (Get-SafeName $Account.display)))
}

function New-AccountShortcut {
  param($Account)
  $lnk = Get-AccountShortcutPath $Account
  New-Shortcut -LnkPath $lnk -Arguments ('-Launch "{0}"' -f $Account.id) -IconPath (Get-AppIconPath) -Description ("Launch ChatGPT as '{0}'" -f $Account.display)
  Write-Log "shortcut created: $lnk"
  return $lnk
}

function New-PickerShortcuts {
  $icon = Get-AppIconPath
  $desktop = [Environment]::GetFolderPath('Desktop')
  $programs = Join-Path ([Environment]::GetFolderPath('Programs')) 'ChatGPT Switcher'
  $made = @()
  $made += New-Shortcut -LnkPath (Join-Path $desktop 'ChatGPT Switcher.lnk') -Arguments '' -IconPath $icon -Description 'Choose and launch a ChatGPT account'
  $made += New-Shortcut -LnkPath (Join-Path $programs 'ChatGPT Switcher.lnk') -Arguments '' -IconPath $icon -Description 'Choose and launch a ChatGPT account'
  $made += New-Shortcut -LnkPath (Join-Path $programs 'ChatGPT Switcher (Tray).lnk') -Arguments '-Tray' -IconPath $icon -Description 'Run in system tray to switch accounts via right-click'
  # Attach AppID so that right-clicking the pinned icon displays the jump list
  foreach ($m in $made) { Set-ShortcutAppId -LnkPath $m }
  Set-JumpList
  return $made
}

function Install-TrayAutoStart {
  $startup = [Environment]::GetFolderPath('Startup')
  return New-Shortcut -LnkPath (Join-Path $startup 'ChatGPT Switcher (Tray).lnk') -Arguments '-Tray' -IconPath (Get-AppIconPath) -Description 'ChatGPT Switcher (Tray)'
}

# ------------------------------------------------------------------ GUI: Picker

function New-AvatarImage {
  param([string]$Hex, [string]$Text, [int]$Size = 28)
  Ensure-Gui
  $bmp = New-Object System.Drawing.Bitmap($Size, $Size)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
  $color = [System.Drawing.ColorTranslator]::FromHtml($Hex)
  $brush = New-Object System.Drawing.SolidBrush($color)
  $g.FillEllipse($brush, 0, 0, $Size - 1, $Size - 1)
  $font = New-Object System.Drawing.Font('Segoe UI', [float]($Size * 0.45), [System.Drawing.FontStyle]::Bold)
  $fmt = New-Object System.Drawing.StringFormat
  $fmt.Alignment = 'Center'; $fmt.LineAlignment = 'Center'
  $rect = New-Object System.Drawing.RectangleF(0, 0, $Size, $Size)
  $g.DrawString($Text, $font, [System.Drawing.Brushes]::White, $rect, $fmt)
  $g.Dispose()
  return $bmp
}

function Invoke-AddAccountFlow {
  Ensure-Gui
  $name = Show-InputDialog -Prompt 'Enter account display name (e.g. Work / Personal / Side):' -Title 'Add Account'
  if ([string]::IsNullOrWhiteSpace($name)) { return $null }
  # Mode selection: Isolated (simultaneous running / separate projects) vs Full-share (one at a time / shared projects)
  $shared = Ask-YesNo ("Choose mode for '{0}':`n`n[Yes] Full-share mode:`n  Shares Codex projects and chats across all shared accounts (official-like). One account at a time (no simultaneous running).`n`n[No] Isolated mode:`n  Fully isolated per account. Can run simultaneously. Separate projects." -f $name) 'Use Full-Share Mode?'
  try {
    $acc = Add-Account -Display $name -Shared:$shared
  } catch {
    Show-Message $_.Exception.Message 'Error' 'Error'
    return $null
  }
  if ($acc.mode -eq 'shared') {
    if (Ask-YesNo ("Added '{0}' in Full-share mode.`n`nLaunch now to sign in with this account?`n(After signing in, right-click the account in the picker and choose 'Save current login to this account')" -f $acc.display)) {
      try { Start-Account $acc.id } catch { Show-Message $_.Exception.Message 'Error' 'Error' }
    }
  } else {
    if (Ask-YesNo ("Added '{0}'. A desktop shortcut was also created.`n`nLaunch now to sign in?" -f $acc.display)) {
      try { Start-Account $acc.id } catch { Show-Message $_.Exception.Message 'Error' 'Error' }
    }
  }
  return $acc
}

function Show-Picker {
  Ensure-Gui
  Set-JumpList

  $form = New-Object System.Windows.Forms.Form
  $form.Text = 'ChatGPT Switcher'
  $form.StartPosition = 'CenterScreen'
  $form.FormBorderStyle = 'FixedDialog'
  $form.MaximizeBox = $false
  $form.MinimizeBox = $false
  $form.ShowInTaskbar = $true
  $form.KeyPreview = $true
  # Do not keep permanently on top (can hide child dialogs). Bring to front once on show.
  $form.add_Shown({ $this.Activate(); $this.TopMost = $true; $this.TopMost = $false; $this.BringToFront() })
  $form.AutoSize = $true
  $form.AutoSizeMode = 'GrowAndShrink'
  $form.Font = New-Object System.Drawing.Font('Segoe UI', 10)
  $form.BackColor = [System.Drawing.Color]::White
  $form.Padding = New-Object System.Windows.Forms.Padding(12)
  $iconPath = Get-AppIconPath
  if ($iconPath) { try { $form.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon($iconPath) } catch {} }

  $script:PickerForm = $form

  $header = New-Object System.Windows.Forms.Label
  $header.Text = 'Which account do you want to open?'
  $header.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
  $header.AutoSize = $true
  $header.Margin = New-Object System.Windows.Forms.Padding(4, 0, 4, 8)

  $panel = New-Object System.Windows.Forms.FlowLayoutPanel
  $panel.FlowDirection = 'TopDown'
  $panel.WrapContents = $false
  $panel.AutoSize = $true
  $panel.AutoSizeMode = 'GrowAndShrink'
  $script:PickerPanel = $panel

  $footer = New-Object System.Windows.Forms.FlowLayoutPanel
  $footer.FlowDirection = 'LeftToRight'
  $footer.AutoSize = $true
  $footer.Margin = New-Object System.Windows.Forms.Padding(0, 8, 0, 0)

  $btnAdd = New-Object System.Windows.Forms.Button
  $btnAdd.Text = '＋ Add account'
  $btnAdd.AutoSize = $true
  $btnAdd.Height = 34
  $btnAdd.FlatStyle = 'System'
  $btnAdd.add_Click({ if (Invoke-AddAccountFlow) { Update-PickerRows } })

  $btnMenu = New-Object System.Windows.Forms.Button
  $btnMenu.Text = 'Settings ▾'
  $btnMenu.AutoSize = $true
  $btnMenu.Height = 34
  $btnMenu.FlatStyle = 'System'
  $menu = New-Object System.Windows.Forms.ContextMenuStrip
  [void]$menu.Items.Add('Create shortcuts for this switcher (Desktop/Start Menu)', $null, { try { New-PickerShortcuts | Out-Null; Show-Message 'Shortcuts created successfully.' } catch { Show-Message $_.Exception.Message 'Error' 'Error' } })
  [void]$menu.Items.Add('Run in system tray (Start now)', $null, { Start-Process -FilePath (Get-PowerShellExe) -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Tray' -f $script:ScriptPath) })
  [void]$menu.Items.Add('Start tray mode automatically at Windows startup', $null, { try { Install-TrayAutoStart | Out-Null; Show-Message 'Added to startup successfully.' } catch { Show-Message $_.Exception.Message 'Error' 'Error' } })
  [void]$menu.Items.Add('-')
  [void]$menu.Items.Add('Open data folder', $null, { New-Item -ItemType Directory -Force -Path $script:Root | Out-Null; Start-Process explorer.exe $script:Root })
  [void]$menu.Items.Add('Show diagnostics', $null, { Start-Process -FilePath (Get-PowerShellExe) -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -NoExit -File "{0}" -Diagnose' -f $script:ScriptPath) })
  $btnMenu.add_Click({ $menu.Show($btnMenu, (New-Object System.Drawing.Point(0, $btnMenu.Height))) })

  $footer.Controls.Add($btnAdd)
  $footer.Controls.Add($btnMenu)

  $outer = New-Object System.Windows.Forms.FlowLayoutPanel
  $outer.FlowDirection = 'TopDown'
  $outer.WrapContents = $false
  $outer.AutoSize = $true
  $outer.AutoSizeMode = 'GrowAndShrink'
  $outer.Controls.Add($header)
  $outer.Controls.Add($panel)
  $outer.Controls.Add($footer)
  $form.Controls.Add($outer)

  $form.add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Escape') { $script:PickerForm.Close() } })

  Update-PickerRows
  [void]$form.ShowDialog()
  $form.Dispose()
}

function Update-PickerRows {
  $panel = $script:PickerPanel
  $panel.SuspendLayout()
  $panel.Controls.Clear()
  $running = Get-RunningAccountIds
  $cfg = Get-Config

  $rows = @()
  $rows += [pscustomobject]@{ id = $script:MainId; display = $script:MainLabel; color = '#10A37F'; initial = 'M'; mode = 'isolated' }
  foreach ($a in $cfg.accounts) {
    $m = if ($a.PSObject.Properties.Name -contains 'mode') { $a.mode } else { 'isolated' }
    $rows += [pscustomobject]@{ id = $a.id; display = $a.display; color = $a.color; initial = $a.display.Substring(0, 1).ToUpper(); mode = $m }
  }

  foreach ($r in $rows) {
    $btn = New-Object System.Windows.Forms.Button
    $isRunning = ($running -contains $r.id)
    $badge = $(if ($r.mode -eq 'shared') { '  [Shared]' } else { '' })
    $btn.Text = '   ' + $r.display + $badge + $(if ($isRunning) { '   ● Running' } else { '' })
    $btn.Tag = $r.id
    $btn.Width = 400
    $btn.Height = 46
    $btn.TextAlign = 'MiddleLeft'
    $btn.ImageAlign = 'MiddleLeft'
    $btn.TextImageRelation = 'ImageBeforeText'
    $btn.Image = New-AvatarImage -Hex $r.color -Text $r.initial
    $btn.Padding = New-Object System.Windows.Forms.Padding(10, 0, 0, 0)
    $btn.FlatStyle = 'Flat'
    $btn.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(225, 225, 225)
    $btn.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(243, 244, 246)
    $btn.BackColor = [System.Drawing.Color]::White
    $btn.Cursor = [System.Windows.Forms.Cursors]::Hand
    $btn.Margin = New-Object System.Windows.Forms.Padding(4, 3, 4, 3)
    if ($isRunning) { $btn.ForeColor = [System.Drawing.Color]::FromArgb(16, 163, 127) }

    $btn.add_Click({
      try {
        Start-Account $this.Tag
        $script:PickerForm.Close()
      } catch { Show-Message $_.Exception.Message 'Error' 'Error' }
    })

    if ($r.id -ne $script:MainId) {
      $cm = New-Object System.Windows.Forms.ContextMenuStrip
      $cm.Tag = $r.id
      if ($r.mode -eq 'shared') {
        $miSave = $cm.Items.Add('Save current login to this account')
        $miSave.Tag = $r.id
        $miSave.add_Click({
          $acc = Find-Account $this.Tag
          if (Ask-YesNo ("Save currently logged-in account in ~/.codex as '{0}'?" -f $acc.display)) {
            try { Save-CurrentAuthToAccount $acc; Show-Message ("Saved current login as '{0}'." -f $acc.display) } catch { Show-Message $_.Exception.Message 'Error' 'Error' }
          }
        })
        [void]$cm.Items.Add('-')
      }
      $mi1 = $cm.Items.Add('Create desktop shortcut')
      $mi1.Tag = $r.id
      $mi1.add_Click({ try { New-AccountShortcut -Account (Find-Account $this.Tag) | Out-Null; Show-Message 'Desktop shortcut created successfully.' } catch { Show-Message $_.Exception.Message 'Error' 'Error' } })
      $mi2 = $cm.Items.Add('Rename')
      $mi2.Tag = $r.id
      $mi2.add_Click({
        $acc = Find-Account $this.Tag
        $n = Show-InputDialog -Prompt 'Enter a new display name:' -Title 'Rename' -Default $acc.display
        if (-not [string]::IsNullOrWhiteSpace($n)) { try { Rename-Account $this.Tag $n; Update-PickerRows } catch { Show-Message $_.Exception.Message 'Error' 'Error' } }
      })
      $mi3 = $cm.Items.Add('Delete this account...')
      $mi3.Tag = $r.id
      $mi3.add_Click({
        $acc = Find-Account $this.Tag
        if (Ask-YesNo ("Are you sure you want to delete '{0}'?`nThis will remove login credentials and cache on this PC (server-side ChatGPT account and chat history will not be deleted)." -f $acc.display)) {
          try { Remove-Account $this.Tag; Update-PickerRows } catch { Show-Message $_.Exception.Message 'Error' 'Error' }
        }
      })
      $btn.ContextMenuStrip = $cm
    }
    $panel.Controls.Add($btn)
  }

  $hint = New-Object System.Windows.Forms.Label
  $hint.Text = 'Right-click for options. [Shared] = shared projects (one at a time). Others are isolated (run simultaneously).'
  $hint.AutoSize = $true
  $hint.ForeColor = [System.Drawing.Color]::Gray
  $hint.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
  $hint.Margin = New-Object System.Windows.Forms.Padding(6, 6, 4, 0)
  $panel.Controls.Add($hint)

  $panel.ResumeLayout()
}

# ------------------------------------------------------------------ GUI: Tray Mode

function Start-Tray {
  Ensure-Gui
  Set-JumpList
  $ni = New-Object System.Windows.Forms.NotifyIcon
  $iconPath = Get-AppIconPath
  $ni.Icon = [System.Drawing.SystemIcons]::Application
  if ($iconPath) { try { $ni.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon($iconPath) } catch {} }
  $ni.Text = 'ChatGPT Switcher'
  $menu = New-Object System.Windows.Forms.ContextMenuStrip
  $menu.Font = New-Object System.Drawing.Font('Segoe UI', 10)

  $menu.add_Opening({
    $m = $this
    $m.Items.Clear()
    $running = Get-RunningAccountIds
    $head = $m.Items.Add('Open ChatGPT:')
    $head.Enabled = $false
    $mainItem = $m.Items.Add($script:MainLabel + $(if ($running -contains $script:MainId) { '  ● Running' } else { '' }))
    $mainItem.Tag = $script:MainId
    $mainItem.Image = New-AvatarImage -Hex '#10A37F' -Text 'M' -Size 20
    $mainItem.add_Click({ try { Start-Account $this.Tag } catch { Show-Message $_.Exception.Message 'Error' 'Error' } })
    foreach ($a in (Get-Config).accounts) {
      $it = $m.Items.Add($a.display + $(if ($running -contains $a.id) { '  ● Running' } else { '' }))
      $it.Tag = $a.id
      $it.Image = New-AvatarImage -Hex $a.color -Text $a.display.Substring(0, 1).ToUpper() -Size 20
      $it.add_Click({ try { Start-Account $this.Tag } catch { Show-Message $_.Exception.Message 'Error' 'Error' } })
    }
    [void]$m.Items.Add('-')
    $add = $m.Items.Add('＋ Add account')
    $add.add_Click({ Invoke-AddAccountFlow | Out-Null })
    $pick = $m.Items.Add('Open Switcher')
    $pick.add_Click({ Show-Picker })
    [void]$m.Items.Add('-')
    $quit = $m.Items.Add('Exit tray')
    $quit.add_Click({ [System.Windows.Forms.Application]::Exit() })
  })

  $ni.ContextMenuStrip = $menu
  $ni.add_MouseClick({ param($s, $e) if ($e.Button -eq 'Left') { Show-Picker } })
  $ni.Visible = $true
  Write-Log 'tray started'
  try {
    [System.Windows.Forms.Application]::Run((New-Object System.Windows.Forms.ApplicationContext))
  } finally {
    $ni.Visible = $false
    $ni.Dispose()
  }
}

# ------------------------------------------------------------------ Diagnostics

function Show-Diagnose {
  Write-Host '=== ChatGPT Switcher Diagnostics ===' -ForegroundColor Cyan
  Write-Host ("Version      : {0}" -f $script:AppVersion)
  Write-Host ("Script       : {0}" -f $script:ScriptPath)
  Write-Host ("Data root    : {0}" -f $script:Root)
  Write-Host ("PowerShell   : {0}" -f $PSVersionTable.PSVersion)
  Write-Host ("OS           : {0}" -f [Environment]::OSVersion.VersionString)
  Write-Host ''
  $app = Get-ChatGptApp
  if (-not $app) {
    Write-Host 'ChatGPT desktop app: Not found (neither Store OpenAI.Codex nor standalone installer)' -ForegroundColor Red
  } else {
    Write-Host 'ChatGPT desktop app:' -ForegroundColor Green
    Write-Host ("  Kind       : {0}" -f $app.Kind)
    Write-Host ("  Version    : {0}" -f $app.Version)
    Write-Host ("  Location   : {0}" -f $app.InstallLocation)
    Write-Host ("  EXE        : {0}" -f $(if ($app.Exe) { $app.Exe } else { '(not found)' }))
    Write-Host ("  PFN        : {0}" -f $app.PackageFamilyName)
    Write-Host ("  AppId      : {0}" -f $app.AppId)
    if ($app.Exe) {
      try { $null = [System.IO.File]::OpenRead($app.Exe).Dispose(); Write-Host '  EXE read   : OK' } catch { Write-Host "  EXE read   : Failed ($_)" -ForegroundColor Yellow }
    }
  }
  Write-Host ''
  Write-Host ("Default CODEX_HOME    : {0}  (Exists: {1})" -f (Join-Path $env:USERPROFILE '.codex'), (Test-Path (Join-Path $env:USERPROFILE '.codex')))
  $stock = Join-Path $env:LOCALAPPDATA 'Packages\OpenAI.Codex_2p2nqsd0c76g0\LocalCache\Roaming\Codex'
  Write-Host ("Default Electron data : {0}  (Exists: {1})" -f $stock, (Test-Path $stock))
  Write-Host ''
  $running = Get-RunningAccountIds
  $cfg = Get-Config
  $active = Get-ActiveShared
  Write-Host ("Registered accounts: {0}   Active shared: {1}" -f $cfg.accounts.Count, $(if ($active) { $active } else { '(none)' })) -ForegroundColor Cyan
  Write-Host ("  [main] {0}{1}" -f $script:MainLabel, $(if ($running -contains $script:MainId) { '  ● Running' } else { '' }))
  foreach ($a in $cfg.accounts) {
    $p = Get-AccountPaths $a.id
    $m = if ($a.PSObject.Properties.Name -contains 'mode') { $a.mode } else { 'isolated' }
    Write-Host ("  [{0}] {1}  <{2}>{3}" -f $a.id, $a.display, $m, $(if ($running -contains $a.id) { '  ● Running' } else { '' }))
    if ($m -eq 'shared') {
      $store = Get-SharedAuthStore $a
      Write-Host ("      shared-auth: {0}  (Saved: {1})" -f $store, (Test-Path $store))
    } else {
      Write-Host ("      electron: {0}" -f $p.Electron)
      Write-Host ("      codex   : {0}" -f $p.Codex)
    }
  }
  Write-Host ''
  Write-Host 'ChatGPT.exe processes:' -ForegroundColor Cyan
  try {
    Get-CimInstance Win32_Process -Filter "Name = 'ChatGPT.exe'" | Where-Object { $_.CommandLine -notmatch '--type=' } |
      ForEach-Object { Write-Host ("  PID {0}: {1}" -f $_.ProcessId, $_.CommandLine) }
  } catch { Write-Host "  (Failed to query: $_)" }
  Write-Host ''
  Write-Host ("Log: {0}" -f $script:LogPath)
}

# ------------------------------------------------------------------ Entry Point

try {
  if ($Version) { Write-Host ("ChatGPT-Switcher {0}" -f $script:AppVersion); return }

  if ($Diagnose) { Show-Diagnose; return }

  if ($List) {
    $running = Get-RunningAccountIds
    $cfg = Get-Config
    Write-Host ("[{0}] {1}{2}" -f $script:MainId, $script:MainLabel, $(if ($running -contains $script:MainId) { '  (running)' } else { '' }))
    foreach ($a in $cfg.accounts) {
      Write-Host ("[{0}] {1}{2}" -f $a.id, $a.display, $(if ($running -contains $a.id) { '  (running)' } else { '' }))
    }
    return
  }

  if ($Add) {
    $acc = Add-Account -Display $Add -SkipShortcut:$NoShortcut -Shared:$Shared
    Write-Host ("Added: [{0}] {1}{2}" -f $acc.id, $acc.display, $(if ($acc.mode -eq 'shared') { ' (shared)' } else { '' }))
    Write-Host ("Launch: ChatGPT-Switcher.ps1 -Launch {0}" -f $acc.id)
    if ($acc.mode -eq 'shared') {
      Write-Host "Full-share mode: After logging in with this account for the first time, run the following to save the login:"
      Write-Host ("  ChatGPT-Switcher.ps1 -SaveAuth {0}" -f $acc.id)
    }
    return
  }

  if ($SaveAuth) {
    $acc = Find-Account $SaveAuth
    if (-not $acc) { throw "Account '$SaveAuth' not found." }
    if ($acc.mode -ne 'shared') { throw "'$($acc.display)' is not a shared account." }
    Save-CurrentAuthToAccount $acc
    Write-Host ("Saved current login as '{0}'." -f $acc.display)
    return
  }

  if ($Remove) { Remove-Account $Remove; Write-Host "Removed: $Remove"; return }

  if ($Setup) {
    $made = New-PickerShortcuts
    $made | ForEach-Object { Write-Host "Created: $_" }
    $msg = "Shortcuts created:`n" + ($made -join "`n") + "`n`nTo pin to taskbar:`nRight-click 'ChatGPT Switcher' in Start Menu -> 'Pin to taskbar'.`nOnce pinned, right-click the icon to view accounts (Jump List)."
    Write-Host $msg
    if (-not $NoShortcut) { Show-Message $msg }
    return
  }

  if ($AutoStartTray) { $lnk = Install-TrayAutoStart; Write-Host "Registered in startup: $lnk"; return }

  if ($Tray) { Start-Tray; return }

  if ($Launch) { Start-Account $Launch; return }

  Show-Picker
} catch {
  Write-Log ("ERROR: {0}`n{1}" -f $_.Exception.Message, $_.ScriptStackTrace)
  if ($Diagnose -or $List -or $Add -or $Remove) {
    Write-Host ("Error: {0}" -f $_.Exception.Message) -ForegroundColor Red
    exit 1
  }
  Show-Message ("Error: {0}`n`nLog file: {1}" -f $_.Exception.Message, $script:LogPath) 'ChatGPT Switcher' 'Error'
  exit 1
}
