Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.IO.Compression.FileSystem

$ErrorActionPreference='Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$InstallDir = Join-Path $env:LOCALAPPDATA 'NonoWidget'
$ExtDir = Join-Path $InstallDir 'chrome_extension'
$WebView2Dir = Join-Path $InstallDir 'WebView2'
$WebView2ProfileDir = Join-Path $InstallDir 'WebView2Profile'
$OldTestDir = Join-Path $env:LOCALAPPDATA 'NonoWebView2Test'
$OldTestSdk = Join-Path $OldTestDir 'WebView2'
$OldTestProfile = Join-Path $OldTestDir 'Profile'
$OldTestLatest = Join-Path $OldTestDir 'latest.txt'
$IntegratedLatest = Join-Path $InstallDir 'webview2_latest.txt'
$CacheDir = Join-Path $InstallDir '_sdk_cache'
New-Item -ItemType Directory -Path $InstallDir,$WebView2Dir,$CacheDir -Force | Out-Null
$LogPath = Join-Path $InstallDir 'install.log'

function Log([string]$s){
    Add-Content -Path $LogPath -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$s) -Encoding UTF8
}

function Die([string]$Message){
    Log ('ERROR '+$Message)
    [System.Windows.Forms.MessageBox]::Show(
        $Message + "`r`n`r`n로그: " + $LogPath,
        '노노 위젯 설치 오류',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    exit 1
}

try {
    Log 'install start 1.2.1 status-candidates-updater'

    # TRANSACTIONAL PRE-FLIGHT: parse SOURCE scripts before touching the
    # currently installed working version. If this build has a syntax error,
    # installation stops here and the existing widget remains untouched.
    $sourceParseTargets=@(
        (Join-Path $Root 'NonoWidget.ps1'),
        (Join-Path $Root 'RunWidget.ps1'),
        (Join-Path $Root 'NonoServer.ps1'),
        (Join-Path $Root 'RegisterToast.ps1'),
        (Join-Path $Root 'NonoWebView2Login.ps1'),
        (Join-Path $Root 'NonoUpdater.ps1'),
        (Join-Path $Root 'tests\TEST_TICKER_WINDOWS.ps1')
    )
    foreach($parseTarget in $sourceParseTargets){
        $tokens=$null; $parseErrors=$null
        [System.Management.Automation.Language.Parser]::ParseFile($parseTarget,[ref]$tokens,[ref]$parseErrors) | Out-Null
        if($null -ne $parseErrors -and $parseErrors.Count -gt 0){
            $first=$parseErrors[0]
            throw ("SOURCE PowerShell syntax check failed: $parseTarget`r`nLine $($first.Extent.StartLineNumber), Column $($first.Extent.StartColumnNumber): $($first.Message)")
        }
        Log ('source syntax check OK: '+$parseTarget)
    }

    # Exercise the real Windows PowerShell 5.1 ticker model before the current
    # installed version is stopped or overwritten.  This builds two temporary
    # briefing JSON files and verifies 8 parts, sequential/random behavior and
    # source metadata.
    & (Join-Path $Root 'tests\TEST_TICKER_WINDOWS.ps1') | Out-Null
    Log 'ticker runtime self-test OK'

    # Stop old widget/server and the separate v0.3.0 WebView2 test app.
    $selfPid=$PID
    Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
      Where-Object {
        $_.ProcessId -ne $selfPid -and $_.CommandLine -and (
          $_.CommandLine -match '(?i)(RunWidget|NonoWidget|NonoServer)\.ps1' -or
          $_.CommandLine -match '(?i)NonoWebView2Test\.ps1' -or
          $_.CommandLine -match '(?i)NonoWebView2Login\.ps1' -or
          $_.CommandLine -match '(?i)NonoWidget\\(launch_widget|launch_server)\.vbs'
        )
      } | ForEach-Object {
        try { Log ("stopping PID="+$_.ProcessId); Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } catch {}
      }
    Start-Sleep -Milliseconds 800

    # v0.3.6 could leave a dedicated Chrome/Edge bridge alive even after
    # the widget was closed. Kill ONLY processes launched with NonoWidget's
    # dedicated BrowserBridgeProfile, never the user's normal Chrome.
    Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
      Where-Object {
        $_.Name -match '^(chrome|msedge)\.exe$' -and
        $_.CommandLine -and
        $_.CommandLine -match '(?i)NonoWidget\\BrowserBridgeProfile'
      } | ForEach-Object {
        try { Log ("stopping old bridge browser PID="+$_.ProcessId); Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } catch {}
      }
    Start-Sleep -Milliseconds 300

    # Discard ONLY the broken v0.3.6 logged-out bridge clone. History and the
    # working home WebView2 profile are intentionally preserved.
    $oldBridge=Join-Path $InstallDir 'BrowserBridgeProfile'
    if(Test-Path $oldBridge){ Remove-Item $oldBridge -Recurse -Force -ErrorAction SilentlyContinue }
    foreach($f in 'browser_bridge_ready.flag','browser_bridge_clone_v037.flag','browser_bridge_profile_name.txt'){
        Remove-Item (Join-Path $InstallDir $f) -Force -ErrorAction SilentlyContinue
    }

    # Remove old Nono startup links. v0.3.17 uses ONE widget process only.
    $startup=[Environment]::GetFolderPath('Startup')
    Get-ChildItem $startup -Filter '*.lnk' -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '(?i)Nono|노노' } |
      ForEach-Object { try { Remove-Item $_.FullName -Force } catch {} }

    # v1.2.1: create a user-data backup before overwriting the installed core.
    # This intentionally includes only settings/history/layout profiles, not large WebView2 caches.
    try {
        $BackupsDir=Join-Path $InstallDir 'backups'
        New-Item -ItemType Directory -Path $BackupsDir -Force | Out-Null
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'
        $stage=Join-Path $InstallDir ('_install_backup_'+$stamp)
        New-Item -ItemType Directory -Path $stage -Force | Out-Null
        $oldSettings=Join-Path $InstallDir 'settings.json'
        $oldHistory=Join-Path $InstallDir 'history'
        $oldProfiles=Join-Path $InstallDir 'profiles'
        if(Test-Path $oldSettings){Copy-Item $oldSettings (Join-Path $stage 'settings.json') -Force}
        if(Test-Path $oldHistory){Copy-Item $oldHistory (Join-Path $stage 'history') -Recurse -Force}
        if(Test-Path $oldProfiles){Copy-Item $oldProfiles (Join-Path $stage 'profiles') -Recurse -Force}
        if((Get-ChildItem $stage -Force -ErrorAction SilentlyContinue | Measure-Object).Count -gt 0){
            $backupZip=Join-Path $BackupsDir ('NonoBackup_'+$stamp+'.zip')
            Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $backupZip -Force
            Log ('pre-install user backup created: '+$backupZip)
            @(Get-ChildItem $BackupsDir -Filter 'NonoBackup_*.zip' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -Skip 10) | Remove-Item -Force -ErrorAction SilentlyContinue
        }
        Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
    } catch {
        Log ('pre-install backup warning: '+$_.Exception.Message)
    }

    # Keep a small rollback snapshot of the previous installed core.
    $RollbackDir=Join-Path $InstallDir 'rollback_before_v031'
    if(Test-Path $RollbackDir){ Remove-Item $RollbackDir -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $RollbackDir -Force | Out-Null
    foreach($old in 'NonoWidget.ps1','RunWidget.ps1','NonoServer.ps1','settings.json'){
        $oldPath=Join-Path $InstallDir $old
        if(Test-Path $oldPath){ Copy-Item $oldPath $RollbackDir -Force -ErrorAction SilentlyContinue }
    }
    Log 'rollback snapshot created'

    # Copy application files.
    foreach($f in 'NonoWidget.ps1','RunWidget.ps1','NonoServer.ps1','NonoWebView2Login.ps1','NonoWebView2LoginLauncher.ps1','NonoUpdater.ps1','LOGIN_WEBVIEW2.vbs','LOGIN_WEBVIEW2_DIRECT.cmd','launch_widget.vbs','launch_server.vbs','nono.ico','nono.png','open_widget.vbs'){
        Copy-Item (Join-Path $Root $f) $InstallDir -Force
    }

    $SoundDir=Join-Path $InstallDir 'sounds'
    if(Test-Path $SoundDir){ Remove-Item $SoundDir -Recurse -Force }
    Copy-Item (Join-Path $Root 'sounds') $SoundDir -Recurse -Force

    # Keep Chrome extension/server as an emergency backup, but do NOT auto-start them.
    if(Test-Path $ExtDir){ Remove-Item $ExtDir -Recurse -Force }
    Copy-Item (Join-Path $Root 'chrome_extension') $ExtDir -Recurse -Force

    # Reuse the SDK downloaded by the successful v0.3.0 test when available.
    $sdkNames=@('Microsoft.Web.WebView2.Core.dll','Microsoft.Web.WebView2.WinForms.dll','WebView2Loader.dll')
    $sdkReady=$true
    foreach($n in $sdkNames){ if(-not (Test-Path (Join-Path $WebView2Dir $n))){ $sdkReady=$false } }

    if(-not $sdkReady -and (Test-Path $OldTestSdk)){
        Log 'copying WebView2 SDK from successful v0.3.0 test install'
        foreach($n in $sdkNames){
            $src=Join-Path $OldTestSdk $n
            if(Test-Path $src){ Copy-Item $src (Join-Path $WebView2Dir $n) -Force }
        }
    }

    $sdkReady=$true
    foreach($n in $sdkNames){ if(-not (Test-Path (Join-Path $WebView2Dir $n))){ $sdkReady=$false } }

    if(-not $sdkReady){
        $Version='1.0.4370.26'
        $Nupkg=Join-Path $CacheDir "Microsoft.Web.WebView2.$Version.nupkg"
        $ExtractDir=Join-Path $CacheDir "Microsoft.Web.WebView2.$Version"
        Log 'downloading official WebView2 SDK from NuGet'
        if(-not (Test-Path $Nupkg)){
            [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest -Uri "https://www.nuget.org/api/v2/package/Microsoft.Web.WebView2/$Version" -OutFile $Nupkg -UseBasicParsing
        }
        if(Test-Path $ExtractDir){ Remove-Item $ExtractDir -Recurse -Force }
        New-Item -ItemType Directory -Path $ExtractDir -Force | Out-Null
        [System.IO.Compression.ZipFile]::ExtractToDirectory($Nupkg,$ExtractDir)

        $core=Get-ChildItem $ExtractDir -Recurse -Filter 'Microsoft.Web.WebView2.Core.dll' | Where-Object { $_.FullName -match '\\lib\\net462\\' } | Select-Object -First 1
        $forms=Get-ChildItem $ExtractDir -Recurse -Filter 'Microsoft.Web.WebView2.WinForms.dll' | Where-Object { $_.FullName -match '\\lib\\net462\\' } | Select-Object -First 1
        if([Environment]::Is64BitProcess){
            $loader=Get-ChildItem $ExtractDir -Recurse -Filter 'WebView2Loader.dll' | Where-Object { $_.FullName -match '\\win-x64\\native\\' } | Select-Object -First 1
        } else {
            $loader=Get-ChildItem $ExtractDir -Recurse -Filter 'WebView2Loader.dll' | Where-Object { $_.FullName -match '\\win-x86\\native\\' } | Select-Object -First 1
        }
        if($null -eq $core -or $null -eq $forms -or $null -eq $loader){ throw 'WebView2 SDK 파일 추출 실패' }
        Copy-Item $core.FullName (Join-Path $WebView2Dir 'Microsoft.Web.WebView2.Core.dll') -Force
        Copy-Item $forms.FullName (Join-Path $WebView2Dir 'Microsoft.Web.WebView2.WinForms.dll') -Force
        Copy-Item $loader.FullName (Join-Path $WebView2Dir 'WebView2Loader.dll') -Force
    }

    foreach($n in $sdkNames){
        $p=Join-Path $WebView2Dir $n
        if(-not (Test-Path $p) -or (Get-Item $p).Length -lt 1000){ throw "WebView2 SDK 검증 실패: $n" }
    }
    Log 'WebView2 SDK verified'

    # Migrate the already-authenticated test profile only when integrated profile does not exist.
    if(-not (Test-Path $WebView2ProfileDir) -and (Test-Path $OldTestProfile)){
        Log 'migrating authenticated WebView2 profile from v0.3.0 test'
        Copy-Item $OldTestProfile $WebView2ProfileDir -Recurse -Force
    }
    if(-not (Test-Path $WebView2ProfileDir)){ New-Item -ItemType Directory -Path $WebView2ProfileDir -Force | Out-Null }

    # Reuse the latest text captured by the successful v0.3.0 test as an
    # immediate startup cache. Live WebView2 sync will replace it shortly.
    if(-not (Test-Path $IntegratedLatest) -and (Test-Path $OldTestLatest)){
        try {
            Copy-Item $OldTestLatest $IntegratedLatest -Force
            Log 'migrated latest answer cache from v0.3.0 test'
        } catch {
            Log ('latest cache migration warning: '+$_.Exception.Message)
        }
    }

    # PRE-FLIGHT: real Windows PowerShell parser before launch.
    $parseTargets=@(
        (Join-Path $InstallDir 'NonoWidget.ps1'),
        (Join-Path $InstallDir 'RunWidget.ps1'),
        (Join-Path $InstallDir 'NonoServer.ps1'),
        (Join-Path $InstallDir 'NonoWebView2Login.ps1'),
        (Join-Path $InstallDir 'NonoWebView2LoginLauncher.ps1'),
        (Join-Path $InstallDir 'NonoUpdater.ps1'),
        (Join-Path $Root 'RegisterToast.ps1')
    )
    foreach($parseTarget in $parseTargets){
        $tokens=$null; $parseErrors=$null
        [System.Management.Automation.Language.Parser]::ParseFile($parseTarget,[ref]$tokens,[ref]$parseErrors) | Out-Null
        if($null -ne $parseErrors -and $parseErrors.Count -gt 0){
            $first=$parseErrors[0]
            throw ("PowerShell syntax check failed: $parseTarget`r`nLine $($first.Extent.StartLineNumber), Column $($first.Extent.StartColumnNumber): $($first.Message)")
        }
        Log ('syntax check OK: '+$parseTarget)
    }

    & (Join-Path $Root 'RegisterToast.ps1') -InstallDir $InstallDir
    Log 'toast registration OK'

    # Single startup entry: WebView2 is inside the widget process.
    $wsh=New-Object -ComObject WScript.Shell
    $lnk=Join-Path $startup 'Nono Widget.lnk'
    $s=$wsh.CreateShortcut($lnk)
    $s.TargetPath=(Join-Path $env:SystemRoot 'System32\wscript.exe')
    $s.Arguments='"'+(Join-Path $InstallDir 'launch_widget.vbs')+'"'
    $s.WorkingDirectory=$InstallDir
    $s.WindowStyle=7
    $s.Save()

    Start-Process (Join-Path $env:SystemRoot 'System32\wscript.exe') -ArgumentList ('"'+(Join-Path $InstallDir 'launch_widget.vbs')+'"')
    Start-Sleep -Milliseconds 1800

    $running=@(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -and $_.CommandLine -match '(?i)(RunWidget|NonoWidget)\.ps1' })
    if($running.Count -gt 1){ throw "중복 위젯 프로세스 감지: $($running.Count)개" }

    Log 'install completed 1.2.1'
    [System.Windows.Forms.MessageBox]::Show(
        "노노 위젯 v1.2.1 설치 완료.`r`n`r`n" +
        "회사컴 로그인 테스트:`r`n" +
        "1. 노노 열기 → [어제 테스트판 로그인]`r`n" +
        "2. 반드시 별도 창 '노노 깨끗한 WebView2 로그인 테스트 v0.3.17'이 떠야 함`r`n" +
        "3. 그 별도 창 안에서 Google 로그인`r`n" +
        "4. 로그인 후 [로그인 적용 → 메인 위젯 연결]`r`n`r`n" +
        "이번 버전은 로그인 테스트가 실패해도 메인 위젯을 자동 재실행하지 않습니다.",
        '노노 위젯 v1.2.1'
    ) | Out-Null
    exit 0
} catch {
    Die $_.Exception.ToString()
}
