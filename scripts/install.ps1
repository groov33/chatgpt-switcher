<#
  ChatGPT Switcher for Windows - one-line installer
    irm https://raw.githubusercontent.com/groov33/chatgpt-switcher/main/scripts/install.ps1 | iex

  Downloads the switcher into Documents\ChatGPT-Switcher and creates
  Desktop + Start Menu shortcuts. Nothing is installed system-wide and
  no background service is registered.
#>
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$repoRaw = 'https://raw.githubusercontent.com/groov33/chatgpt-switcher/main'
$dest    = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'ChatGPT-Switcher'
$files   = @(
  'ChatGPT-Switcher.cmd',
  'LICENSE',
  'README.md',
  'docs/README.ja.md',
  'locales/en.json',
  'locales/ja.json',
  'src/ChatGPT-Switcher.ps1',
  'src/Common.ps1',
  'src/AppDetection.ps1',
  'src/Config.ps1',
  'src/Launcher.ps1',
  'src/NativeShell.ps1',
  'src/PickerGui.ps1',
  'src/TrayGui.ps1',
  'src/Diagnostics.ps1'
)

Write-Host 'ChatGPT Switcher installer' -ForegroundColor Cyan
Write-Host ("Installing to: {0}" -f $dest)
New-Item -ItemType Directory -Force -Path $dest | Out-Null

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
foreach ($f in $files) {
  $url = "$repoRaw/$f"
  $out = Join-Path $dest ($f -replace '/', '\')
  $dir = Split-Path -Parent $out
  if (-not (Test-Path -LiteralPath $dir)) {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
  }
  Write-Host ("  downloading {0}" -f $f)
  Invoke-WebRequest -Uri $url -OutFile $out -UseBasicParsing
}

# Create Desktop + Start Menu shortcuts via the entry script (bypass execution policy for this process)
$psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
& $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $dest 'src\ChatGPT-Switcher.ps1') -Setup -NoShortcut
if ($LASTEXITCODE -ne 0) { throw "Setup failed with exit code $LASTEXITCODE" }

Write-Host ''
Write-Host 'Done.' -ForegroundColor Green
Write-Host "Launch it from the Start Menu / Desktop shortcut 'ChatGPT Switcher',"
Write-Host ("or run: {0}" -f (Join-Path $dest 'ChatGPT-Switcher.cmd'))
