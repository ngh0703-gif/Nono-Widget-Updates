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
        try{Wait-Process -Id $ParentPid -Timeout 25 -ErrorAction SilentlyContinue}catch{}
        Start-Sleep -Milliseconds 700
    }
    if(-not(Test-Path -LiteralPath $Package)){throw '업데이트 ZIP을 찾을 수 없습니다.'}
    $tmp=Join-Path $env:TEMP ('NonoUpdate_'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    Expand-Archive -LiteralPath $Package -DestinationPath $tmp -Force
    $installer=Get-ChildItem $tmp -Recurse -Filter 'install.ps1' -File | Select-Object -First 1
    if($null -eq $installer){throw '업데이트 패키지 안에 install.ps1이 없습니다.'}
    LogU ('running installer '+$installer.FullName)
    $proc=Start-Process powershell.exe -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',$installer.FullName) -Wait -PassThru
    if($proc.ExitCode -ne 0){throw "설치기가 종료 코드 $($proc.ExitCode)로 실패했습니다."}
    try{Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue}catch{}
    try{Remove-Item $Package -Force -ErrorAction SilentlyContinue}catch{}
    LogU 'update helper completed'
}catch{
    FailU ('자동 업데이트 실패: '+$_.Exception.Message)
}
