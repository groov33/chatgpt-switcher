# Pester 3.4+ compatible test suite for ChatGPT Switcher.

$RepoRoot  = Split-Path -Parent $PSScriptRoot
$EntryPath = Join-Path $RepoRoot 'src\ChatGPT-Switcher.ps1'

# Dot-source entry script in test scope without invoking GUI/CLI dispatch
. $EntryPath -Lang en

Describe 'Project structure & syntax' {
  It 'keeps the root directory minimal and clean' {
    $rootFiles = Get-ChildItem -LiteralPath $RepoRoot -File | Select-Object -ExpandProperty Name | Sort-Object
    ($rootFiles -join ',') | Should Be '.gitignore,ChatGPT-Switcher.cmd,LICENSE,README.md'
  }

  It 'has zero PowerShell parse errors in src/, scripts/, and tests/' {
    $psFiles = Get-ChildItem -Path (Join-Path $RepoRoot 'src'), (Join-Path $RepoRoot 'scripts'), (Join-Path $RepoRoot 'tests') -Filter '*.ps1' -Recurse
    $psFiles.Count | Should BeGreaterThan 0
    foreach ($f in $psFiles) {
      $errors = $null
      $tokens = $null
      [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
      $errors.Count | Should Be 0
    }
  }

  It 'keeps scripts/install.ps1 manifest synchronized with repository files' {
    $installScript = Get-Content -LiteralPath (Join-Path $RepoRoot 'scripts\install.ps1') -Raw -Encoding UTF8
    $m = [regex]::Match($installScript, '\$files\s*=\s*@\(([\s\S]*?)\)')
    $m.Success | Should Be $true
    $entries = [regex]::Matches($m.Groups[1].Value, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value }
    $entries.Count | Should BeGreaterThan 5
    foreach ($rel in $entries) {
      $full = Join-Path $RepoRoot ($rel -replace '/', '\')
      Test-Path -LiteralPath $full | Should Be $true
    }
  }
}

Describe 'Localization resources (en.json & ja.json)' {
  It 'contains identical non-empty key sets in en.json and ja.json' {
    $enObj = [System.IO.File]::ReadAllText((Join-Path $RepoRoot 'locales\en.json'), [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    $jaObj = [System.IO.File]::ReadAllText((Join-Path $RepoRoot 'locales\ja.json'), [System.Text.Encoding]::UTF8) | ConvertFrom-Json

    $enKeys = @($enObj.PSObject.Properties.Name | Sort-Object)
    $jaKeys = @($jaObj.PSObject.Properties.Name | Sort-Object)

    ($enKeys -join "`n") | Should Be ($jaKeys -join "`n")

    foreach ($k in $enKeys) {
      [string]::IsNullOrWhiteSpace([string]$enObj.$k) | Should Be $false
      [string]::IsNullOrWhiteSpace([string]$jaObj.$k) | Should Be $false

      $enPlaceholders = ([regex]::Matches([string]$enObj.$k, '\{\d+\}') | ForEach-Object { $_.Value } | Sort-Object -Unique) -join ','
      $jaPlaceholders = ([regex]::Matches([string]$jaObj.$k, '\{\d+\}') | ForEach-Object { $_.Value } | Sort-Object -Unique) -join ','
      $jaPlaceholders | Should Be $enPlaceholders
    }
  }

  It 'loads Japanese strings when initialized with -Lang ja and English with -Lang en' {
    Initialize-SwitcherLocale -Lang 'ja'
    $script:ActiveLang | Should Be 'ja'
    (T 'CancelButton') | Should Be 'キャンセル'
    (T 'UiFont') | Should Be 'Yu Gothic UI'

    Initialize-SwitcherLocale -Lang 'en'
    $script:ActiveLang | Should Be 'en'
    (T 'CancelButton') | Should Be 'Cancel'
    (T 'UiFont') | Should Be 'Segoe UI'
  }

  It 'formats empty or scalar format arguments cleanly in T()' {
    Initialize-SwitcherLocale -Lang 'en'
    (T 'DiagAppKind' @('')) | Should Be '  Kind       : '
    (T 'ErrAccountNotFound' @('Work')) | Should Be "Account 'Work' not found."
  }
}

Describe 'Common utilities' {
  It 'sanitizes invalid filename characters and whitespace in Get-SafeName' {
    (Get-SafeName 'Work Account') | Should Be 'Work_Account'
    (Get-SafeName 'a<b>c:d/e\f') | Should Be 'a_b_c_d_e_f'
    (Get-SafeName '   ') | Should Be 'account'
  }
}

Describe 'Account configuration CRUD' {
  BeforeEach {
    Initialize-SwitcherLocale -Lang 'en'
    $script:Root       = Join-Path $TestDrive 'ChatGPT-Accounts'
    $script:ConfigPath = Join-Path $script:Root 'accounts.json'
    $script:LogPath    = Join-Path $script:Root 'switcher.log'
    if (Test-Path -LiteralPath $script:Root) { Remove-Item -LiteralPath $script:Root -Recurse -Force }

    Mock Set-JumpList {}
    Mock New-AccountShortcut { param($Account) return (Join-Path $TestDrive ("ChatGPT - {0}.lnk" -f $Account.id)) }
    Mock Get-AccountShortcutPath { param($Account) return (Join-Path $TestDrive ("ChatGPT - {0}.lnk" -f $Account.id)) }
    Mock Get-RunningAccountIds { return @() }
  }

  It 'adds isolated and shared accounts and creates profile directories' {
    $a1 = Add-Account -Display 'Work'
    $a2 = Add-Account -Display 'Personal' -Shared

    $a1.id | Should Be 'Work'
    $a1.mode | Should Be 'isolated'
    $a2.id | Should Be 'Personal'
    $a2.mode | Should Be 'shared'

    $p1 = Get-AccountPaths $a1.id
    Test-Path -LiteralPath $p1.Electron | Should Be $true
    Test-Path -LiteralPath $p1.Codex | Should Be $true

    $cfg = Get-Config
    $cfg.accounts.Count | Should Be 2
  }

  It 'rejects empty or duplicate display names and resolves ID collisions' {
    { Add-Account -Display '   ' } | Should Throw
    Add-Account -Display 'Work Team' | Out-Null
    { Add-Account -Display 'Work Team' } | Should Throw

    # Distinct display name that sanitizes to the same safe ID
    $dupSafe = Add-Account -Display 'Work/Team'
    $dupSafe.id | Should Be 'Work_Team_2'
  }

  It 'finds, renames, and removes accounts cleanly' {
    Add-Account -Display 'Side Project' | Out-Null
    $found = Find-Account 'Side Project'
    $found | Should Not BeNullOrEmpty
    $found.id | Should Be 'Side_Project'

    Rename-Account -Key 'Side_Project' -NewDisplay 'Client Work'
    (Find-Account 'Side_Project').display | Should Be 'Client Work'

    Remove-Account -Key 'Client Work'
    (Find-Account 'Side_Project') | Should BeNullOrEmpty
    (Get-Config).accounts.Count | Should Be 0
  }

  It 'refuses to remove an account while it is running' {
    Add-Account -Display 'ActiveAcc' | Out-Null
    Mock Get-RunningAccountIds { return @('ActiveAcc') }
    { Remove-Account -Key 'ActiveAcc' } | Should Throw
  }
}

Describe 'CLI entry point smoke tests' {
  It 'prints version via src/ChatGPT-Switcher.ps1 -Version' {
    $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $EntryPath -Version
    $LASTEXITCODE | Should Be 0
    ($out -join "`n") | Should Match 'ChatGPT-Switcher 1\.2\.0'
  }

  It 'prints CLI help and version via ChatGPT-Switcher.cmd' {
    $cmdPath = Join-Path $RepoRoot 'ChatGPT-Switcher.cmd'
    $helpOut = & cmd.exe /c "`"$cmdPath`" -Help"
    $LASTEXITCODE | Should Be 0
    ($helpOut -join "`n") | Should Match 'Usage:'

    $verOut = & cmd.exe /c "`"$cmdPath`" -Version"
    $LASTEXITCODE | Should Be 0
    ($verOut -join "`n") | Should Match 'ChatGPT-Switcher 1\.2\.0'
  }
}
