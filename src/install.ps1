Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.IO.Compression.FileSystem

$ErrorActionPreference='Stop'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$InstallDir = Join-Path $env:LOCALAPPDATA 'NonoWidget'
$WebView2Dir = Join-Path $InstallDir 'WebView2'
$WebView2ProfileDir = Join-Path $InstallDir 'WebView2Profile'
$OldTestDir = Join-Path $env:LOCALAPPDATA 'NonoWebView2Test'
$OldTestSdk = Join-Path $OldTestDir 'WebView2'
$OldTestProfile = Join-Path $OldTestDir 'Profile'
$CacheDir = Join-Path $InstallDir '_sdk_cache'
New-Item -ItemType Directory -Path $InstallDir,$WebView2Dir,$CacheDir -Force | Out-Null
$LogPath = Join-Path $InstallDir 'install.log'

$PackageVersion='unknown'
try{
    $widgetSourcePath=Join-Path $Root 'NonoWidget.ps1'
    $widgetSourceText=Get-Content $widgetSourcePath -Raw -Encoding UTF8
    $vm=[regex]::Match($widgetSourceText,'\$script:AppVersion\s*=\s*''([^'']+)''')
    if($vm.Success){$PackageVersion=$vm.Groups[1].Value}
}catch{}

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
    Log ('install start '+$PackageVersion)

    # TRANSACTIONAL PRE-FLIGHT: parse SOURCE scripts before touching the
    # currently installed working version. If this build has a syntax error,
    # installation stops here and the existing widget remains untouched.
    $sourceParseTargets=@(
        (Join-Path $Root 'NonoWidget.ps1'),
        (Join-Path $Root 'RunWidget.ps1'),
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

    # Stop only stale widget/helper hosts.  Never kill NonoUpdater.ps1 or the
    # launch VBS here: the updater is the parent of this installer and force-
    # terminating that PowerShell can trigger Windows crash-report UI.
    $selfPid=$PID
    Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
      Where-Object {
        $_.ProcessId -ne $selfPid -and $_.CommandLine -and (
          $_.CommandLine -match '(?i)(RunWidget|NonoWidget)\.ps1' -or
          $_.CommandLine -match '(?i)NonoWebView2Test\.ps1' -or
          $_.CommandLine -match '(?i)NonoWebView2Login\.ps1'
        )
      } | ForEach-Object {
        try { Log ("stopping PID="+$_.ProcessId); Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue } catch {}
      }
    Start-Sleep -Milliseconds 800

    # v1.4.2 removes retired bridge/server/toast assets from older installs.
    foreach($retired in @('NonoServer.ps1','launch_server.vbs','RegisterToast.ps1','chrome_extension','BrowserBridgeProfile')){
        $retiredPath=Join-Path $InstallDir $retired
        try{
            if(Test-Path $retiredPath){Remove-Item $retiredPath -Recurse -Force -ErrorAction SilentlyContinue}
        }catch{}
    }


    # Remove old Nono startup links. v0.3.17 uses ONE widget process only.
    $startup=[Environment]::GetFolderPath('Startup')
    Get-ChildItem $startup -Filter '*.lnk' -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -match '(?i)Nono|노노' } |
      ForEach-Object { try { Remove-Item $_.FullName -Force } catch {} }


    # Keep a small rollback snapshot of the previous installed core.
    $RollbackDir=Join-Path $InstallDir 'rollback_before_v136'
    if(Test-Path $RollbackDir){ Remove-Item $RollbackDir -Recurse -Force -ErrorAction SilentlyContinue }
    New-Item -ItemType Directory -Path $RollbackDir -Force | Out-Null
    foreach($old in 'NonoWidget.ps1','RunWidget.ps1','settings.json'){
        $oldPath=Join-Path $InstallDir $old
        if(Test-Path $oldPath){ Copy-Item $oldPath $RollbackDir -Force -ErrorAction SilentlyContinue }
    }
    Log 'rollback snapshot created'

    # Copy application files.
    foreach($f in 'NonoWidget.ps1','RunWidget.ps1','NonoWebView2Login.ps1','NonoWebView2LoginLauncher.ps1','NonoUpdater.ps1','LOGIN_WEBVIEW2.vbs','LOGIN_WEBVIEW2_DIRECT.cmd','launch_widget.vbs','nono.ico','nono.png','open_widget.vbs'){
        Copy-Item (Join-Path $Root $f) $InstallDir -Force
    }

    $SoundDir=Join-Path $InstallDir 'sounds'
    if(Test-Path $SoundDir){ Remove-Item $SoundDir -Recurse -Force }
    Copy-Item (Join-Path $Root 'sounds') $SoundDir -Recurse -Force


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


    # PRE-FLIGHT: real Windows PowerShell parser before launch.
    $parseTargets=@(
        (Join-Path $InstallDir 'NonoWidget.ps1'),
        (Join-Path $InstallDir 'RunWidget.ps1'),
        (Join-Path $InstallDir 'NonoWebView2Login.ps1'),
        (Join-Path $InstallDir 'NonoWebView2LoginLauncher.ps1'),
        (Join-Path $InstallDir 'NonoUpdater.ps1')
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

    Log ('install completed '+$PackageVersion)
    [System.Windows.Forms.MessageBox]::Show(
        "노노 위젯 v$PackageVersion 설치 완료.`r`n`r`n설정과 저장 브리핑은 그대로 유지됩니다.",
        ('노노 위젯 v'+$PackageVersion)
    ) | Out-Null
    exit 0
} catch {
    Die $_.Exception.ToString()
}
