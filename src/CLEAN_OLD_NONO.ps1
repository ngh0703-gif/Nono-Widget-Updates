Add-Type -AssemblyName System.Windows.Forms
$ErrorActionPreference='Continue'

$log = Join-Path $env:LOCALAPPDATA 'NonoWidget\cleanup.log'
New-Item -ItemType Directory -Path (Split-Path $log) -Force | Out-Null

function Log([string]$s){
    try { Add-Content $log ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$s) -Encoding UTF8 } catch {}
}

$selfPid=$PID
$count=0
try {
    Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
        Where-Object {
            $_.ProcessId -ne $selfPid -and
            $_.Name -match '^(powershell|pwsh|wscript|cscript)\.exe$' -and
            $_.CommandLine -and (
                $_.CommandLine -match '(?i)(RunWidget|NonoWidget|NonoServer)\.ps1' -or
                $_.CommandLine -match '(?i)NonoWidget\\(launch_widget|launch_server)\.vbs'
            )
        } |
        ForEach-Object {
            Log ("stopping PID=" + $_.ProcessId + " " + $_.CommandLine)
            Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
            $count++
        }
} catch {}

try {
    $startup=[Environment]::GetFolderPath('Startup')
    Get-ChildItem $startup -Filter '*.lnk' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '(?i)Nono|노노' } |
        ForEach-Object { Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue }
} catch {}

[System.Windows.Forms.MessageBox]::Show(
    "기존 노노 위젯/서버 프로세스를 정리했습니다.`r`n종료 시도 프로세스: $count`r`n`r`n이제 INSTALL_SILENT.vbs를 실행하세요.",
    "노노 중복 프로세스 정리 완료"
) | Out-Null
