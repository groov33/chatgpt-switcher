# Windows Shell integration: AppUserModelID, Jump Lists, and desktop/Start Menu shortcuts.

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
    $langArg = Get-ChildLangArg
    $jl = New-Object System.Windows.Shell.JumpList
    $jl.ShowRecentCategory = $false
    $jl.ShowFrequentCategory = $false

    $rows = @()
    $rows += [pscustomobject]@{ id = $script:MainId; label = (T 'MainJumpLabel') }
    foreach ($a in (Get-Config).accounts) { $rows += [pscustomobject]@{ id = $a.id; label = $a.display } }

    foreach ($r in $rows) {
      $t = New-Object System.Windows.Shell.JumpTask
      $t.Title           = $r.label
      $t.CustomCategory  = T 'JumpCategoryAccounts'
      $t.ApplicationPath = $ps
      $t.Arguments       = ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Launch "{1}"{2}' -f $script:ScriptPath, $r.id, $langArg)
      if ($icon) { $t.IconResourcePath = $icon }
      $t.Description = T 'JumpOpenAccountDesc' @($r.label)
      $jl.JumpItems.Add($t)
    }

    # Task to open picker window
    $open = New-Object System.Windows.Shell.JumpTask
    $open.Title = T 'JumpOpenSwitcher'
    $open.ApplicationPath = $ps
    $open.Arguments = ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"{1}' -f $script:ScriptPath, $langArg)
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
  $langArg = Get-ChildLangArg
  $argTail = ("{0}{1}" -f $Arguments, $langArg).Trim()
  $lnk.Arguments = if ($argTail) {
    ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" {1}' -f $script:ScriptPath, $argTail)
  } else {
    ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}"' -f $script:ScriptPath)
  }
  $lnk.WorkingDirectory = if ($script:ProjectRoot) { $script:ProjectRoot } else { Split-Path -Parent $script:ScriptPath }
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
  return (Join-Path $desktop ('{0}{1}.lnk' -f (T 'AccountShortcutPrefix'), (Get-SafeName $Account.display)))
}

function New-AccountShortcut {
  param($Account)
  $lnk = Get-AccountShortcutPath $Account
  New-Shortcut -LnkPath $lnk -Arguments ('-Launch "{0}"' -f $Account.id) -IconPath (Get-AppIconPath) -Description (T 'AccountShortcutDesc' @($Account.display)) | Out-Null
  Write-Log "shortcut created: $lnk"
  return $lnk
}

function New-PickerShortcuts {
  $icon = Get-AppIconPath
  $desktop = [Environment]::GetFolderPath('Desktop')
  $programs = Join-Path ([Environment]::GetFolderPath('Programs')) (T 'PickerFolderName')
  $made = @()
  $made += New-Shortcut -LnkPath (Join-Path $desktop (T 'PickerShortcutName')) -Arguments '' -IconPath $icon -Description (T 'PickerShortcutDesc')
  $made += New-Shortcut -LnkPath (Join-Path $programs (T 'PickerShortcutName')) -Arguments '' -IconPath $icon -Description (T 'PickerShortcutDesc')
  $made += New-Shortcut -LnkPath (Join-Path $programs (T 'TrayShortcutName')) -Arguments '-Tray' -IconPath $icon -Description (T 'TrayShortcutDesc')
  # Attach AppID so that right-clicking the pinned icon displays the jump list
  foreach ($m in $made) { Set-ShortcutAppId -LnkPath $m }
  Set-JumpList
  return $made
}

function Install-TrayAutoStart {
  $startup = [Environment]::GetFolderPath('Startup')
  return New-Shortcut -LnkPath (Join-Path $startup (T 'TrayShortcutName')) -Arguments '-Tray' -IconPath (Get-AppIconPath) -Description (T 'TrayAutoStartDesc')
}
