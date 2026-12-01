# Contributing

Thanks for your interest! This is a lightweight, dependency-free Windows PowerShell tool and the goal is to keep it simple, modular, and auditable.

## Ground rules

- **No new runtime dependencies.** Keep all code compatible with native Windows PowerShell 5.1+ (as well as PowerShell 7+).
- **Keep it readable and modular.** Place focused responsibilities into the appropriate module under `src/`, and keep UI/CLI text externalized in `locales/en.json` and `locales/ja.json`.
- **Don't touch credentials or account data beyond what's needed to launch a window.** The tool only sets data-dir paths (or swaps `auth.json` when explicitly using Full-share mode) and launches the official app; it must never inspect, log, or transmit credentials, cookies, or tokens.

## Project layout

- `ChatGPT-Switcher.cmd` — Root launcher for double-click and CLI invocation.
- `src/` — Modular PowerShell source files (`Common.ps1`, `AppDetection.ps1`, `Config.ps1`, `Launcher.ps1`, `NativeShell.ps1`, `PickerGui.ps1`, `TrayGui.ps1`, `Diagnostics.ps1`, and entry script `ChatGPT-Switcher.ps1`).
- `locales/` — Localization JSON files (`en.json`, `ja.json`) with identical keys.
- `scripts/` — Installer script (`install.ps1`).
- `docs/` — Additional documentation (`README.ja.md`, `CHANGELOG.md`, `CONTRIBUTING.md`).
- `tests/` — Pester test suite.

## Dev setup & verification

There's no build step. Edit the relevant module under `src/` or locale under `locales/` and run it.

Syntax check all PowerShell files without executing:

```powershell
Get-ChildItem -Path src, scripts, tests -Filter *.ps1 -Recurse | ForEach-Object {
  $e = $null; $t = $null
  [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$t, [ref]$e) | Out-Null
  if ($e) { $e } else { "OK: $($_.Name)" }
}
```

Run Pester tests:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -Command "Import-Module Pester; Invoke-Pester .\tests"
```

Please test on a real ChatGPT desktop install before opening a PR when touching launch/detection logic, and mention:
- Windows version and PowerShell version
- ChatGPT app version (`-Diagnose` prints it)

## Reporting bugs

Open an issue with the output of `ChatGPT-Switcher.cmd -Diagnose` (redact anything you consider private). Launch failures after an app update are the most likely class of bug — the diagnostics show the detected exe path and package name.

## Scope

Good fits: reliability of app detection/launch, UX of the picker, accessibility, localization, automated tests.

Out of scope: anything that scrapes, automates, or interacts with the ChatGPT service itself; anything that touches server-side accounts; bundling a browser or a full app runtime.
