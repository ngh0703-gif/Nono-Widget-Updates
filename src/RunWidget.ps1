Add-Type -AssemblyName System.Windows.Forms
$ErrorActionPreference='Stop'
$AppDir=Join-Path $env:LOCALAPPDATA 'NonoWidget'
$Err=Join-Path $AppDir 'widget_startup_error.log'

try {
    . (Join-Path $PSScriptRoot 'NonoWidget.ps1')
}
catch {
    try {
        New-Item -ItemType Directory -Path $AppDir -Force | Out-Null
        $details = @(
            $_.Exception.ToString(),
            "",
            "POSITION:",
            $_.InvocationInfo.PositionMessage,
            "",
            "SCRIPT STACK:",
            $_.ScriptStackTrace
        ) -join "`r`n"
        $details | Set-Content $Err -Encoding UTF8
    } catch {}

    [System.Windows.Forms.MessageBox]::Show(
        "노노 위젯 실행 중 오류가 발생했습니다.`r`n`r`n" +
        $_.Exception.Message +
        "`r`n`r`n로그: " + $Err,
        "노노 위젯 실행 오류"
    ) | Out-Null
}
