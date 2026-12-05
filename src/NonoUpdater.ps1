param(
    [Parameter(Mandatory=$true)][string]$Package,
    [Parameter(Mandatory=$true)][string]$InstallDir,
    [string]$TargetVersion='',
    [int]$ParentPid=0
)

Add-Type -AssemblyName System.Windows.Forms
$ErrorActionPreference='Stop'
$log=Join-Path $InstallDir 'update.log'
function LogU([string]$s){try{Add-Content -Path $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss')+' '+$s) -Encoding UTF8}catch{}}
function FailU([string]$s){LogU ('ERROR '+$s);[System.Windows.Forms.MessageBox]::Show($s+'`r`n`r`n로그: '+$log,'노노 업데이트 오류')|Out-Null;exit 1}

try{
    LogU ("update helper start target=$TargetVersion package=$Package")
    if($ParentPid -gt 0){
        # Do not race the still-running WinForms/WebView2 host.  A previous
        # updater ignored Wait-Process timeout and let install.ps1 force-kill
        # the parent PowerShell, which can surface Windows crash-report UI.
        $deadline=(Get-Date).AddSeconds(35)
        while((Get-Date) -lt $deadline){
            $p=Get-Process -Id $ParentPid -ErrorAction SilentlyContinue
            if($null -eq $p){break}
            Start-Sleep -Milliseconds 250
        }
        if($null -ne (Get-Process -Id $ParentPid -ErrorAction SilentlyContinue)){
            throw "기존 노노 위젯이 정상 종료되지 않아 업데이트를 중단했습니다. PID=$ParentPid"
        }
        Start-Sleep -Milliseconds 350
    }
    if(-not(Test-Path -LiteralPath $Package)){throw '업데이트 ZIP을 찾을 수 없습니다.'}
    $tmp=Join-Path $env:TEMP ('NonoUpdate_'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    Expand-Archive -LiteralPath $Package -DestinationPath $tmp -Force
    $installer=Get-ChildItem $tmp -Recurse -Filter 'install.ps1' -File | Select-Object -First 1
    if($null -eq $installer){throw '업데이트 패키지 안에 install.ps1이 없습니다.'}
    LogU ('running installer '+$installer.FullName)
    # Hand off the installer and exit. Older builds waited for the child
    # PowerShell and could leave one updater process resident after every update.
    $pw=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    Start-Process -FilePath $pw -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$installer.FullName) -WindowStyle Hidden | Out-Null
    LogU 'installer handed off; updater exiting without wait'
    exit 0
}catch{
    FailU ('자동 업데이트 실패: '+$_.Exception.Message)
}
