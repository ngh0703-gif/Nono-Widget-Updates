param()

$ErrorActionPreference = 'Stop'
[System.Threading.Thread]::CurrentThread.CurrentUICulture = 'ko-KR'

$AppDir = Join-Path $env:LOCALAPPDATA 'NonoWidget'
$SdkDir = Join-Path $AppDir 'WebView2'
$ProfileDir = Join-Path $AppDir 'WebView2LoginProfile'
$ConfigPath = Join-Path $AppDir 'webview2_login_config.json'
$LatestPath = Join-Path $AppDir 'webview2_login_latest.txt'
$LogPath = Join-Path $AppDir 'webview2_login.log'

New-Item -ItemType Directory -Path $AppDir,$SdkDir,$ProfileDir -Force | Out-Null

function Log([string]$Text) {
    try {
        Add-Content -Path $LogPath -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'), $Text) -Encoding UTF8
    } catch {}
}

function Fail([string]$Message) {
    Log ("FATAL " + $Message)
    [System.Windows.Forms.MessageBox]::Show(
        $Message,
        '노노 WebView2 테스트 오류',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    throw $Message
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$coreDll = Join-Path $SdkDir 'Microsoft.Web.WebView2.Core.dll'
$formsDll = Join-Path $SdkDir 'Microsoft.Web.WebView2.WinForms.dll'
$loaderDll = Join-Path $SdkDir 'WebView2Loader.dll'

foreach($p in @($coreDll,$formsDll,$loaderDll)){
    if(-not (Test-Path $p)){ Fail "WebView2 파일이 없습니다.`r`n$p`r`n`r`nINSTALL_TEST.vbs를 다시 실행해 주세요." }
}

$env:PATH = "$SdkDir;$env:PATH"
Add-Type -Path $coreDll
Add-Type -Path $formsDll

function Wait-Task($Task, [int]$TimeoutMs = 45000) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while(-not $Task.IsCompleted) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 30
        if($sw.ElapsedMilliseconds -gt $TimeoutMs){
            throw "비동기 작업 시간 초과 (${TimeoutMs}ms)"
        }
    }
    if($Task.IsFaulted){
        throw $Task.Exception.GetBaseException()
    }
    if($Task.IsCanceled){
        throw '비동기 작업이 취소되었습니다.'
    }
    return $Task.GetAwaiter().GetResult()
}

function Load-Config {
    $cfg = [pscustomobject]@{
        NonoUrl = 'https://chatgpt.com/'
    }
    if(Test-Path $ConfigPath){
        try {
            $saved = Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if(-not [string]::IsNullOrWhiteSpace([string]$saved.NonoUrl)){
                $cfg.NonoUrl = [string]$saved.NonoUrl
            }
        } catch {
            Log ("config load warning: " + $_.Exception.Message)
        }
    }
    return $cfg
}

function Save-Config([string]$Url) {
    try {
        [pscustomobject]@{ NonoUrl = $Url } |
            ConvertTo-Json |
            Set-Content -Path $ConfigPath -Encoding UTF8
    } catch {
        Log ("config save warning: " + $_.Exception.Message)
    }
}

$script:Config = Load-Config
$script:LatestText = ''
$script:ObserverInstalled = $false
$ApplyFlag = Join-Path $AppDir 'webview2_login_apply.flag'
$script:ApplyRequested = $false

# -------------------------------------------------------
# UI
# -------------------------------------------------------
$form = New-Object System.Windows.Forms.Form
$form.Text = '노노 깨끗한 WebView2 로그인 테스트 v0.3.11'
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$form.Size = New-Object System.Drawing.Size(1180,820)
$form.MinimumSize = New-Object System.Drawing.Size(900,640)
$form.Font = New-Object System.Drawing.Font('Malgun Gothic',9)
$form.BackColor = [System.Drawing.Color]::FromArgb(245,246,248)

$root = New-Object System.Windows.Forms.TableLayoutPanel
$root.Dock = [System.Windows.Forms.DockStyle]::Fill
$root.RowCount = 4
$root.ColumnCount = 1
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,46)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,70)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,30)))
$form.Controls.Add($root)

$top = New-Object System.Windows.Forms.FlowLayoutPanel
$top.Dock = [System.Windows.Forms.DockStyle]::Fill
$top.WrapContents = $false
$top.Padding = New-Object System.Windows.Forms.Padding(8,7,8,4)
$root.Controls.Add($top,0,0)

$status = New-Object System.Windows.Forms.Label
$status.Text = '● 초기화 중'
$status.AutoSize = $true
$status.Padding = New-Object System.Windows.Forms.Padding(0,7,14,0)
$status.Font = New-Object System.Drawing.Font('Malgun Gothic',9,[System.Drawing.FontStyle]::Bold)
$top.Controls.Add($status)

$homeBtn = New-Object System.Windows.Forms.Button
$homeBtn.Text = 'ChatGPT 홈'
$homeBtn.AutoSize = $true
$top.Controls.Add($homeBtn)

$applyBtn = New-Object System.Windows.Forms.Button
$applyBtn.Text = '로그인 적용 → 메인 위젯 연결'
$applyBtn.AutoSize = $true
$applyBtn.Enabled = $false
$applyBtn.Font = New-Object System.Drawing.Font('Malgun Gothic',9,[System.Drawing.FontStyle]::Bold)
$top.Controls.Add($applyBtn)

$openSavedBtn = New-Object System.Windows.Forms.Button
$openSavedBtn.Text = '저장 URL 열기'
$openSavedBtn.AutoSize = $true
$top.Controls.Add($openSavedBtn)

$saveUrlBtn = New-Object System.Windows.Forms.Button
$saveUrlBtn.Text = '현재 주소를 노노 URL로 저장'
$saveUrlBtn.AutoSize = $true
$top.Controls.Add($saveUrlBtn)

$readBtn = New-Object System.Windows.Forms.Button
$readBtn.Text = '진단용 읽기'
$readBtn.AutoSize = $true
$top.Controls.Add($readBtn)

$folderBtn = New-Object System.Windows.Forms.Button
$folderBtn.Text = '로그 폴더 열기'
$folderBtn.AutoSize = $true
$top.Controls.Add($folderBtn)

$urlPanel = New-Object System.Windows.Forms.TableLayoutPanel
$urlPanel.Dock = [System.Windows.Forms.DockStyle]::Fill
$urlPanel.ColumnCount = 2
$urlPanel.Padding = New-Object System.Windows.Forms.Padding(8,4,8,5)
[void]$urlPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,75)))
[void]$urlPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
$root.Controls.Add($urlPanel,0,1)

$urlLabel = New-Object System.Windows.Forms.Label
$urlLabel.Text = '현재 주소'
$urlLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
$urlLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$urlPanel.Controls.Add($urlLabel,0,0)

$urlBox = New-Object System.Windows.Forms.TextBox
$urlBox.Dock = [System.Windows.Forms.DockStyle]::Fill
$urlBox.ReadOnly = $true
$urlPanel.Controls.Add($urlBox,1,0)

$web = New-Object Microsoft.Web.WebView2.WinForms.WebView2
$web.Dock = [System.Windows.Forms.DockStyle]::Fill
$web.BackColor = [System.Drawing.Color]::White
$root.Controls.Add($web,0,2)

$outputPanel = New-Object System.Windows.Forms.TableLayoutPanel
$outputPanel.Dock = [System.Windows.Forms.DockStyle]::Fill
$outputPanel.RowCount = 2
$outputPanel.ColumnCount = 1
[void]$outputPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,30)))
[void]$outputPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
$root.Controls.Add($outputPanel,0,3)

$outputTitle = New-Object System.Windows.Forms.Label
$outputTitle.Text = '로그인 전용 테스트 — 답변 자동 감지는 메인 위젯에서 처리'
$outputTitle.Dock = [System.Windows.Forms.DockStyle]::Fill
$outputTitle.Padding = New-Object System.Windows.Forms.Padding(8,6,0,0)
$outputTitle.Font = New-Object System.Drawing.Font('Malgun Gothic',9,[System.Drawing.FontStyle]::Bold)
$outputPanel.Controls.Add($outputTitle,0,0)

$output = New-Object System.Windows.Forms.TextBox
$output.Multiline = $true
$output.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
$output.Dock = [System.Windows.Forms.DockStyle]::Fill
$output.ReadOnly = $true
$output.BackColor = [System.Drawing.Color]::White
$output.Font = New-Object System.Drawing.Font('Malgun Gothic',10)
$outputPanel.Controls.Add($output,0,1)

function Set-Status([string]$Text, [bool]$Good = $false) {
    $status.Text = if($Good){ "● $Text" } else { "● $Text" }
    $status.ForeColor = if($Good){
        [System.Drawing.Color]::FromArgb(27,120,55)
    } else {
        [System.Drawing.Color]::FromArgb(120,90,20)
    }
    [System.Windows.Forms.Application]::DoEvents()
}

function Set-Latest([string]$Text, [string]$Reason = 'manual') {
    if([string]::IsNullOrWhiteSpace($Text)){ return }
    $clean = $Text.Trim()
    if($clean -eq $script:LatestText -and $Reason -ne 'manual'){ return }

    $script:LatestText = $clean
    $output.Text = $clean
    try { Set-Content -Path $LatestPath -Value $clean -Encoding UTF8 } catch {}
    Log ("latest updated reason=$Reason length=" + $clean.Length)
    Set-Status "최신 답변 감지됨 ($Reason)" $true
}

$extractJs = @'
(() => {
  function cleanNode(node) {
    if (!node) return "";
    const clone = node.cloneNode(true);
    clone.querySelectorAll(
      'button, svg, [role="button"], [data-testid*="copy"], [aria-label*="Copy"], [aria-label*="복사"]'
    ).forEach(x => x.remove());
    return (clone.innerText || clone.textContent || "").trim();
  }

  let nodes = Array.from(document.querySelectorAll('[data-message-author-role="assistant"]'));
  if (!nodes.length) {
    nodes = Array.from(document.querySelectorAll('article')).filter(n => {
      const t=(n.innerText||"").trim();
      return t.length > 0;
    });
  }

  if (!nodes.length) return "";
  return cleanNode(nodes[nodes.length - 1]);
})()
'@

$observerJs = @'
(() => {
  if (window.__NONO_WV2_OBSERVER__) return "already";

  function cleanNode(node) {
    if (!node) return "";
    const clone = node.cloneNode(true);
    clone.querySelectorAll(
      'button, svg, [role="button"], [data-testid*="copy"], [aria-label*="Copy"], [aria-label*="복사"]'
    ).forEach(x => x.remove());
    return (clone.innerText || clone.textContent || "").trim();
  }

  function latest() {
    let nodes = Array.from(document.querySelectorAll('[data-message-author-role="assistant"]'));
    if (!nodes.length) {
      nodes = Array.from(document.querySelectorAll('article')).filter(n => {
        const t=(n.innerText||"").trim();
        return t.length > 0;
      });
    }
    if (!nodes.length) return "";
    return cleanNode(nodes[nodes.length - 1]);
  }

  let last = "";
  let timer = null;

  function emit() {
    const text = latest();
    if (!text || text === last) return;
    last = text;
    try {
      window.chrome.webview.postMessage(JSON.stringify({
        type: "latest",
        text: text,
        url: location.href,
        at: new Date().toISOString()
      }));
    } catch(e) {}
  }

  const obs = new MutationObserver(() => {
    clearTimeout(timer);
    timer = setTimeout(emit, 350);
  });

  obs.observe(document.documentElement || document, {
    childList: true,
    subtree: true,
    characterData: true
  });

  window.__NONO_WV2_OBSERVER__ = obs;
  setTimeout(emit, 800);
  return "installed";
})()
'@

function Read-LatestManually {
    try {
        if($null -eq $web.CoreWebView2){
            Set-Status 'WebView2가 아직 준비되지 않았습니다.'
            return
        }

        $task = $web.CoreWebView2.ExecuteScriptAsync($extractJs)
        $json = Wait-Task $task 15000
        $text = $json | ConvertFrom-Json
        if([string]::IsNullOrWhiteSpace([string]$text)){
            $output.Text = "최신 assistant 답변을 찾지 못했습니다.`r`n`r`n노노 대화 페이지가 맞는지 확인해 주세요."
            Set-Status '답변 DOM을 찾지 못함'
            return
        }
        Set-Latest ([string]$text) 'manual'
    } catch {
        Log ("manual read failed: " + $_.Exception.ToString())
        $output.Text = "읽기 실패:`r`n" + $_.Exception.Message
        Set-Status '최신 답변 읽기 실패'
    }
}

function Install-Observer {
    try {
        if($null -eq $web.CoreWebView2){ return }
        $task = $web.CoreWebView2.ExecuteScriptAsync($observerJs)
        $result = Wait-Task $task 15000
        $script:ObserverInstalled = $true
        Log ("observer result=" + $result)
        Set-Status '노노 페이지 감시 중' $true
    } catch {
        Log ("observer install failed: " + $_.Exception.ToString())
        Set-Status '자동 감지 설치 실패 — 수동 읽기는 가능'
    }
}

# -------------------------------------------------------
# Initialize WebView2 using a persistent dedicated profile.
# -------------------------------------------------------
try {
    Set-Status 'WebView2 Runtime 확인 중'
    $runtimeVersion = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::GetAvailableBrowserVersionString()
    if([string]::IsNullOrWhiteSpace([string]$runtimeVersion)){
        throw 'Microsoft Edge WebView2 Runtime을 찾지 못했습니다.'
    }
    Log ("runtime=" + $runtimeVersion)

    Set-Status '전용 프로필 초기화 중'
    $envTask = [Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null,$ProfileDir)
    $wvEnv = Wait-Task $envTask 30000

    $ensureTask = $web.EnsureCoreWebView2Async($wvEnv)
    Wait-Task $ensureTask 30000 | Out-Null

    $web.CoreWebView2.Settings.AreDevToolsEnabled = $true
    $web.CoreWebView2.Settings.AreDefaultContextMenusEnabled = $true
    $web.CoreWebView2.Settings.IsStatusBarEnabled = $true

    $web.CoreWebView2.add_WebMessageReceived({
        param($sender,$e)
        try {
            $raw = $e.TryGetWebMessageAsString()
            if([string]::IsNullOrWhiteSpace($raw)){ return }
            $msg = $raw | ConvertFrom-Json
            if([string]$msg.type -eq 'latest' -and -not [string]::IsNullOrWhiteSpace([string]$msg.text)){
                Set-Latest ([string]$msg.text) 'auto'
            }
        } catch {
            Log ("web message failed: " + $_.Exception.Message)
        }
    })

    $web.add_SourceChanged({
        param($sender,$e)
        try {
            $urlBox.Text = [string]$web.Source.AbsoluteUri
        } catch {}
    })

    $web.add_NavigationCompleted({
        param($sender,$e)
        try {
            $urlBox.Text = [string]$web.Source.AbsoluteUri
            if($e.IsSuccess){
                Log ("navigation completed " + $urlBox.Text)

                $u=[string]$web.Source.AbsoluteUri
                $looksLoggedIn=(
                    $u -match '^https://(www\.)?chatgpt\.com/' -and
                    $u -notmatch '/auth/' -and
                    $u -notmatch '/login'
                )

                if($looksLoggedIn){
                    $applyBtn.Enabled=$true
                    Set-Status 'ChatGPT 화면 확인됨 — 로그인 완료 후 [로그인 적용]을 누르세요' $true
                } else {
                    $applyBtn.Enabled=$false
                    Set-Status '이 테스트 창 안에서 Google 로그인을 진행하세요'
                }

                # Login helper is intentionally login-only.
                # Do not install the answer observer here; the main widget
                # will resume monitoring after the authenticated profile is applied.
            } else {
                Log ("navigation failed " + [string]$e.WebErrorStatus)
                Set-Status ('페이지 로드 실패: ' + [string]$e.WebErrorStatus)
            }
        } catch {
            Log ("navigation event failed: " + $_.Exception.Message)
        }
    })

    $homeBtn.Add_Click({
        try { $web.CoreWebView2.Navigate('https://chatgpt.com/') } catch {}
    })

    $applyBtn.Add_Click({
        try {
            $u=[string]$web.Source.AbsoluteUri
            if(
                $u -notmatch '^https://(www\.)?chatgpt\.com/' -or
                $u -match '/auth/' -or
                $u -match '/login'
            ){
                [System.Windows.Forms.MessageBox]::Show(
                    "아직 로그인 완료 화면이 아닙니다.`r`n`r`n" +
                    "이 테스트 창 안에서 로그인을 끝내고 ChatGPT 메인/노노 화면이 나온 뒤 다시 눌러주세요.",
                    '노노 깨끗한 로그인'
                ) | Out-Null
                return
            }

            $script:ApplyRequested=$true
            Set-Status '로그인 프로필 적용 요청됨 — 테스트 창을 닫는 중' $true
            $form.Close()
        } catch {
            Log ("apply click failed: " + $_.Exception.ToString())
        }
    })

    $openSavedBtn.Add_Click({
        try {
            $u = [string]$script:Config.NonoUrl
            if([string]::IsNullOrWhiteSpace($u)){ $u = 'https://chatgpt.com/' }
            $web.CoreWebView2.Navigate($u)
        } catch {}
    })

    $saveUrlBtn.Add_Click({
        try {
            $u = [string]$web.Source.AbsoluteUri
            if([string]::IsNullOrWhiteSpace($u)){ return }
            if($u -notmatch '^https://chatgpt\.com/'){
                [System.Windows.Forms.MessageBox]::Show(
                    "현재 주소가 chatgpt.com이 아닙니다.`r`n노노 대화 페이지로 이동한 다음 다시 눌러주세요.",
                    '노노 URL 저장'
                ) | Out-Null
                return
            }
            $script:Config.NonoUrl = $u
            Save-Config $u
            [System.Windows.Forms.MessageBox]::Show(
                "저장했습니다.`r`n`r`n$u",
                '노노 URL 저장'
            ) | Out-Null
            Log ("saved nono url " + $u)
        } catch {
            Log ("save url failed: " + $_.Exception.Message)
        }
    })

    $readBtn.Add_Click({ Read-LatestManually })

    $folderBtn.Add_Click({
        try { Start-Process explorer.exe $AppDir } catch {}
    })

    Set-Status '준비 완료 — 로그인 후 노노 대화로 이동하세요' $true

    $web.CoreWebView2.Navigate('https://chatgpt.com/')

} catch {
    Log ("initialization failed: " + $_.Exception.ToString())
    [System.Windows.Forms.MessageBox]::Show(
        "WebView2 초기화에 실패했습니다.`r`n`r`n" + $_.Exception.Message +
        "`r`n`r`n로그:`r`n" + $LogPath,
        '노노 WebView2 테스트',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
}

$form.Add_FormClosed({
    try { $web.Dispose() } catch {}
    try { [GC]::Collect(); [GC]::WaitForPendingFinalizers() } catch {}
    Log 'login test form closed'
})

Log 'login test app start'
[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($form)

# Critical: only signal the main widget after the helper GUI/WebView2 loop
# has completely ended, so the profile is no longer in active use.
if($script:ApplyRequested){
    try {
        Set-Content -Path $ApplyFlag -Value (Get-Date).ToString('o') -Encoding UTF8
        Log 'apply flag written after helper shutdown'
    } catch {
        Log ("apply flag write failed: " + $_.Exception.ToString())
        exit 2
    }
}
