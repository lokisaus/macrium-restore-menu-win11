@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "SELF=%~f0"
if not exist "%~dp0MacriumRestoreMenu.msix" (
    echo Extract the whole ZIP before running this file.
    pause
    exit /b 1
)
fltmc >nul 2>&1
if not errorlevel 1 goto :start
powershell -NoProfile -Command "Start-Process -FilePath $env:SELF -Verb RunAs"
exit /b
:start
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install.ps1"
if errorlevel 1 pause
