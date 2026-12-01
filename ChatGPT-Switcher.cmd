@echo off
rem ChatGPT account switcher launcher (double-click to open the picker)
rem Usage: ChatGPT-Switcher.cmd [-Launch name | -Add name | -Remove name | -List | -Setup | -Tray | -AutoStartTray | -Diagnose | -Lang en|ja | -Version | -Help]
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "ENTRY=%~dp0src\ChatGPT-Switcher.ps1"

set "MODE=gui"
for %%A in (%*) do (
  if /I "%%~A"=="-Diagnose" set "MODE=stay"
  if /I "%%~A"=="-List"     set "MODE=stay"
  if /I "%%~A"=="-Version"  set "MODE=cli"
  if /I "%%~A"=="-Help"     set "MODE=cli"
  if /I "%%~A"=="-h"        set "MODE=help"
  if /I "%%~A"=="--help"    set "MODE=help"
  if /I "%%~A"=="/?"        set "MODE=help"
  if /I "%%~A"=="-Add"      set "MODE=cli"
  if /I "%%~A"=="-Remove"   set "MODE=cli"
  if /I "%%~A"=="-SaveAuth" set "MODE=cli"
  if /I "%%~A"=="-Setup"    set "MODE=cli"
  if /I "%%~A"=="-AutoStartTray" set "MODE=cli"
)

if "%MODE%"=="stay" (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -NoExit -File "%ENTRY%" %*
  exit /b %ERRORLEVEL%
) else if "%MODE%"=="cli" (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%ENTRY%" %*
  exit /b %ERRORLEVEL%
) else if "%MODE%"=="help" (
  "%PS%" -NoProfile -ExecutionPolicy Bypass -File "%ENTRY%" -Help
  exit /b %ERRORLEVEL%
) else (
  start "" "%PS%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%ENTRY%" %*
)
endlocal
