# ChatGPT desktop application detection (Microsoft Store MSIX & standard installer).

function Get-ChatGptApp {
  if ($script:AppCache) { return $script:AppCache }

  # Microsoft Store (MSIX) version: OpenAI.Codex_2p2nqsd0c76g0 (current ChatGPT desktop app)
  $pkg = $null
  try {
    if ($PSVersionTable.PSEdition -eq 'Core') {
      Import-Module Appx -UseWindowsPowerShell -ErrorAction SilentlyContinue -WarningAction SilentlyContinue
    }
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
        Kind              = 'Installer'
        Exe               = $c
        PackageFamilyName = $null
        AppId             = $null
        Version           = (Get-Item -LiteralPath $c).VersionInfo.ProductVersion
        InstallLocation   = (Split-Path -Parent $c)
      }
      return $script:AppCache
    }
  }
  return $null
}
