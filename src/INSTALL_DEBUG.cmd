@echo off
setlocal EnableExtensions
set "PWSH=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PWSH%" (
  echo ERROR: Windows PowerShell 5.1 was not found.
  pause
  exit /b 2
)
cd /d "%~dp0"
"%PWSH%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
pause
