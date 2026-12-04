param()

$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms

$AppDir=Join-Path $env:LOCALAPPDATA 'NonoWidget'
$Helper=Join-Path $AppDir 'NonoWebView2Login.ps1'
$LoginProfile=Join-Path $AppDir 'WebView2LoginProfile'
$MainProfile=Join-Path $AppDir 'WebView2Profile'
$BackupProfile=Join-Path $AppDir 'WebView2Profile_before_v039_login'
$DoneFlag=Join-Path $AppDir 'webview2_login_done.flag'
$LogPath=Join-Path $AppDir 'webview2_login_launcher.log'
$LaunchWidget=Join-Path $AppDir 'launch_widget.vbs'

function Log([string]$Text){
    try { Add-Content $LogPath ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'),$Text) -Encoding UTF8 } catch {}
}

function Stop-LoginProfileWebViewProcesses {
    try {
        Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
          Where-Object {
            $_.Name -match '^msedgewebview2\.exe$' -and
            $_.CommandLine -and
            $_.CommandLine -like ('*' + $LoginProfile + '*')
          } | ForEach-Object {
            try { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } catch {}
          }
    } catch {}
}

function Launch-MainWidget {
    if(Test-Path $LaunchWidget){
        try {
            Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\wscript.exe') `
                -ArgumentList ('"' + $LaunchWidget + '"')
        } catch { Log ('main widget launch failed: ' + $_.Exception.Message) }
    }
}

try {
    if(-not (Test-Path $Helper)){ throw "로그인 도우미를 찾지 못했습니다: $Helper" }

    # Every login attempt starts from a truly clean WebView2 profile, matching
    # the successful v0.3.0 TEST behavior.
    Remove-Item $DoneFlag -Force -ErrorAction SilentlyContinue
    Stop-LoginProfileWebViewProcesses
    if(Test-Path $LoginProfile){
        Remove-Item $LoginProfile -Recurse -Force -ErrorAction SilentlyContinue
    }
    New-Item -ItemType Directory -Path $LoginProfile -Force | Out-Null
    Log 'clean login profile prepared'

    $pw=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $p=Start-Process -FilePath $pw -ArgumentList @(
        '-NoLogo','-NoProfile','-STA','-ExecutionPolicy','Bypass',
        '-File',('"'+$Helper+'"')
    ) -PassThru -Wait
    Log ('login helper exited code=' + $p.ExitCode)

    Stop-LoginProfileWebViewProcesses
    Start-Sleep -Milliseconds 700

    if(Test-Path $DoneFlag){
        if(-not (Test-Path $LoginProfile)){ throw '로그인 프로필이 사라졌습니다.' }

        # Keep one rollback copy of the previous main WebView2 profile.
        if(Test-Path $BackupProfile){
            Remove-Item $BackupProfile -Recurse -Force -ErrorAction SilentlyContinue
        }
        if(Test-Path $MainProfile){
            Move-Item $MainProfile $BackupProfile -Force
            Log 'old main profile backed up'
        }

        try {
            Move-Item $LoginProfile $MainProfile -Force
            Log 'clean authenticated profile promoted to main WebView2Profile'
        } catch {
            Log ('profile promotion failed: ' + $_.Exception.ToString())
            if((Test-Path $BackupProfile) -and -not (Test-Path $MainProfile)){
                Move-Item $BackupProfile $MainProfile -Force -ErrorAction SilentlyContinue
            }
            throw
        }

        Remove-Item $DoneFlag -Force -ErrorAction SilentlyContinue
        [System.Windows.Forms.MessageBox]::Show(
            "WebView2 로그인 프로필 적용 완료.\r\n\r\n이제 메인 위젯은 이 로그인 세션으로 독립 실행됩니다.\r\nChrome은 필요 없습니다.",
            '노노 로그인 완료'
        ) | Out-Null
    } else {
        Log 'login helper closed without completion; old main profile kept'
    }
} catch {
    Log ('FATAL ' + $_.Exception.ToString())
    [System.Windows.Forms.MessageBox]::Show(
        "로그인 프로필 적용 중 오류가 발생했습니다.\r\n\r\n" + $_.Exception.Message + "\r\n\r\n로그: $LogPath",
        '노노 로그인 도우미'
    ) | Out-Null
} finally {
    Launch-MainWidget
}
