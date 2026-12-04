$ErrorActionPreference='SilentlyContinue'

# Remove native toast registration / shortcut
try {
    $shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) '노노 상태판.lnk'
    if(Test-Path $shortcut){ Remove-Item $shortcut -Force }
} catch {}
try { Remove-Item 'HKCU:\Software\Classes\nono-widget' -Recurse -Force -ErrorAction SilentlyContinue } catch {}
try { Remove-Item 'HKCU:\Software\Classes\AppUserModelId\Nono.Widget' -Recurse -Force -ErrorAction SilentlyContinue } catch {}
$InstallDir=Join-Path $env:LOCALAPPDATA 'NonoWidget'
$startup=[Environment]::GetFolderPath('Startup')
Remove-Item (Join-Path $startup 'Nono Widget.lnk') -Force
Remove-Item (Join-Path $startup 'Nono Server.lnk') -Force
Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'powershell.exe' -and $_.CommandLine -match 'Nono(Server|Widget)\.ps1' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Write-Host 'Startup entries removed. Installed files were kept at:' $InstallDir
