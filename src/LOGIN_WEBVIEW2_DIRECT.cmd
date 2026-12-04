@echo off
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "APP=%LOCALAPPDATA%\NonoWidget\NonoWebView2LoginLauncher.ps1"
"%PS%" -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%APP%"
