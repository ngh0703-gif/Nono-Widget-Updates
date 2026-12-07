Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic

# Borderless form with real Windows resize hit-testing on all 8 directions.
$NonoCs = @"
using System;
using System.Drawing;
using System.Windows.Forms;
using System.Runtime.InteropServices;

public class NonoResponsiveForm : Form
{
    public int ResizeBorder = 8;

    protected override void WndProc(ref Message m)
    {
        const int WM_NCHITTEST = 0x0084;
        const int HTCLIENT = 1;
        const int HTLEFT = 10;
        const int HTRIGHT = 11;
        const int HTTOP = 12;
        const int HTTOPLEFT = 13;
        const int HTTOPRIGHT = 14;
        const int HTBOTTOM = 15;
        const int HTBOTTOMLEFT = 16;
        const int HTBOTTOMRIGHT = 17;

        if (m.Msg == WM_NCHITTEST)
        {
            base.WndProc(ref m);
            if ((int)m.Result == HTCLIENT)
            {
                Point p = PointToClient(Cursor.Position);
                bool left   = p.X <= ResizeBorder;
                bool right  = p.X >= ClientSize.Width  - ResizeBorder;
                bool top    = p.Y <= ResizeBorder;
                bool bottom = p.Y >= ClientSize.Height - ResizeBorder;

                if (top && left)       { m.Result = (IntPtr)HTTOPLEFT; return; }
                if (top && right)      { m.Result = (IntPtr)HTTOPRIGHT; return; }
                if (bottom && left)    { m.Result = (IntPtr)HTBOTTOMLEFT; return; }
                if (bottom && right)   { m.Result = (IntPtr)HTBOTTOMRIGHT; return; }
                if (left)              { m.Result = (IntPtr)HTLEFT; return; }
                if (right)             { m.Result = (IntPtr)HTRIGHT; return; }
                if (top)               { m.Result = (IntPtr)HTTOP; return; }
                if (bottom)            { m.Result = (IntPtr)HTBOTTOM; return; }
            }
            return;
        }
        base.WndProc(ref m);
    }
}



public class NonoTickerForm : NonoResponsiveForm
{
    private const int WS_EX_TOOLWINDOW = 0x00000080;
    private const int WS_EX_NOACTIVATE = 0x08000000;
    private const int WM_MOUSEACTIVATE = 0x0021;
    private const int MA_NOACTIVATE = 3;

    protected override bool ShowWithoutActivation
    {
        get { return true; }
    }

    protected override CreateParams CreateParams
    {
        get
        {
            CreateParams cp = base.CreateParams;
            cp.ExStyle |= WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE;
            return cp;
        }
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WM_MOUSEACTIVATE)
        {
            m.Result = (IntPtr)MA_NOACTIVATE;
            return;
        }
        base.WndProc(ref m);
    }
}

public static class NonoNative
{
    [DllImport("user32.dll")]
    private static extern bool ReleaseCapture();

    [DllImport("user32.dll")]
    private static extern IntPtr SendMessage(IntPtr hWnd, int Msg, IntPtr wParam, IntPtr lParam);

    public static void BeginMove(Form form)
    {
        if (form == null || form.IsDisposed || !form.IsHandleCreated) return;
        ReleaseCapture();
        SendMessage(form.Handle, 0xA1, (IntPtr)2, IntPtr.Zero);
    }

    public static void BeginResize(Form form, int hitTest)
    {
        if (form == null || form.IsDisposed || !form.IsHandleCreated) return;
        ReleaseCapture();
        SendMessage(form.Handle, 0xA1, (IntPtr)hitTest, IntPtr.Zero);
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    private static extern IntPtr FindWindow(string lpClassName, string lpWindowName);

    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern int GetWindowLong(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW", SetLastError = true)]
    private static extern IntPtr GetWindowLongPtr64(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongW", SetLastError = true)]
    private static extern int GetWindowLong32(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll")]
    private static extern bool IsIconic(IntPtr hWnd);

    [DllImport("dwmapi.dll")]
    private static extern int DwmGetWindowAttribute(
        IntPtr hwnd, int dwAttribute, out int pvAttribute, int cbAttribute);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetParent(IntPtr hWnd);

    [DllImport("user32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    private static extern int GetClassName(IntPtr hWnd, System.Text.StringBuilder lpClassName, int nMaxCount);

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    public static extern int SetCurrentProcessExplicitAppUserModelID(string AppID);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(
        IntPtr hWnd, IntPtr hWndInsertAfter,
        int X, int Y, int cx, int cy, uint uFlags);

    private static readonly IntPtr HWND_TOPMOST = new IntPtr(-1);
    private const int GWL_STYLE = -16;
    private const int GWL_EXSTYLE = -20;
    private const int WS_EX_TOPMOST = 0x00000008;
    private const int DWMWA_CLOAKED = 14;
    private const uint SWP_NOSIZE = 0x0001;
    private const uint SWP_NOMOVE = 0x0002;
    private const uint SWP_NOACTIVATE = 0x0010;
    private const uint SWP_SHOWWINDOW = 0x0040;

    private static IntPtr GetWindowLongPtrCompat(IntPtr hWnd, int nIndex)
    {
        if (IntPtr.Size == 8) return GetWindowLongPtr64(hWnd, nIndex);
        return new IntPtr(GetWindowLong32(hWnd, nIndex));
    }

    private static string WindowClassName(IntPtr hwnd)
    {
        if (hwnd == IntPtr.Zero) return "none";
        var value = new System.Text.StringBuilder(256);
        return GetClassName(hwnd, value, value.Capacity) > 0 ? value.ToString() : "unknown";
    }

    public static IntPtr GetRawParent(Form form)
    {
        if (form == null || form.IsDisposed || !form.IsHandleCreated) return IntPtr.Zero;
        return GetParent(form.Handle);
    }

    public static void KeepTopMostNoActivate(Form form)
    {
        if (form == null || form.IsDisposed || !form.IsHandleCreated) return;
        SetWindowPos(
            form.Handle, HWND_TOPMOST,
            0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    }

    public static void ReassertTopMostNoActivate(Form form)
    {
        if (form == null || form.IsDisposed || !form.IsHandleCreated || !form.Visible) return;
        SetWindowPos(
            form.Handle, HWND_TOPMOST,
            0, 0, 0, 0,
            SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    }

    public static bool IsFormNativeVisible(Form form)
    {
        return form != null && !form.IsDisposed && form.IsHandleCreated && IsWindowVisible(form.Handle);
    }

    public static bool IsFormNativeTopMost(Form form)
    {
        if (form == null || form.IsDisposed || !form.IsHandleCreated) return false;
        return (GetWindowLong(form.Handle, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
    }

    public static bool IsFormCloaked(Form form)
    {
        if (form == null || form.IsDisposed || !form.IsHandleCreated) return false;
        try
        {
            int cloaked = 0;
            int hr = DwmGetWindowAttribute(
                form.Handle, DWMWA_CLOAKED, out cloaked, sizeof(int));
            return hr == 0 && cloaked != 0;
        }
        catch { return false; }
    }

    public static string DescribeFormState(Form form)
    {
        if (form == null) return "form=null";
        if (form.IsDisposed) return "form=disposed";
        if (!form.IsHandleCreated) return "handle=missing wfVisible=" + form.Visible;

        Rectangle r = GetFormScreenRect(form);
        bool nativeVisible = false;
        bool iconic = false;
        bool cloaked = false;
        bool topmost = false;
        IntPtr rawParent = IntPtr.Zero;
        long style = 0;
        long exStyle = 0;
        string parentClass = "none";
        try { nativeVisible = IsWindowVisible(form.Handle); } catch { }
        try { iconic = IsIconic(form.Handle); } catch { }
        try { cloaked = IsFormCloaked(form); } catch { }
        try { topmost = IsFormNativeTopMost(form); } catch { }
        try { rawParent = GetRawParent(form); } catch { }
        try { style = GetWindowLongPtrCompat(form.Handle, GWL_STYLE).ToInt64(); } catch { }
        try { exStyle = GetWindowLongPtrCompat(form.Handle, GWL_EXSTYLE).ToInt64(); } catch { }
        try { parentClass = WindowClassName(rawParent); } catch { }

        return string.Format(
            "hwnd=0x{0:X} wfVisible={1} nativeVisible={2} iconic={3} cloaked={4} topmost={5} rawParent=0x{6:X} parentClass={7} style=0x{8:X} exstyle=0x{9:X} rect={10},{11},{12}x{13}",
            form.Handle.ToInt64(), form.Visible, nativeVisible, iconic, cloaked,
            topmost, rawParent.ToInt64(), parentClass, style, exStyle,
            r.Left, r.Top, r.Width, r.Height);
    }

    public static Rectangle GetTaskbarRect()
    {
        IntPtr hwnd = FindWindow("Shell_TrayWnd", null);
        RECT r;
        if (hwnd != IntPtr.Zero && GetWindowRect(hwnd, out r))
            return Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom);

        Rectangle b = Screen.PrimaryScreen.Bounds;
        Rectangle w = Screen.PrimaryScreen.WorkingArea;
        if (w.Bottom < b.Bottom) return Rectangle.FromLTRB(b.Left, w.Bottom, b.Right, b.Bottom);
        if (w.Top > b.Top) return Rectangle.FromLTRB(b.Left, b.Top, b.Right, w.Top);
        if (w.Left > b.Left) return Rectangle.FromLTRB(b.Left, b.Top, w.Left, b.Bottom);
        if (w.Right < b.Right) return Rectangle.FromLTRB(w.Right, b.Top, b.Right, b.Bottom);
        return Rectangle.Empty;
    }



    public static Rectangle GetFormScreenRect(Form form)
    {
        RECT r;
        if (form != null && !form.IsDisposed && form.IsHandleCreated && GetWindowRect(form.Handle, out r))
            return Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom);
        return Rectangle.Empty;
    }


    public static void SetRichTextMargins(RichTextBox box, int left, int right)
    {
        if (box == null || box.IsDisposed) return;

        const int EM_SETMARGINS = 0x00D3;
        const int EC_LEFTMARGIN = 0x0001;
        const int EC_RIGHTMARGIN = 0x0002;

        // Accessing Handle here is intentional: it creates the control handle
        // if needed, then applies true text margins inside the RichTextBox.
        IntPtr hwnd = box.Handle;
        int lParam = (right << 16) | (left & 0xFFFF);
        SendMessage(
            hwnd,
            EM_SETMARGINS,
            (IntPtr)(EC_LEFTMARGIN | EC_RIGHTMARGIN),
            (IntPtr)lParam
        );
    }
}
"@

$NonoRefs = @(
    [System.Windows.Forms.Form].Assembly.Location,
    [System.Drawing.Point].Assembly.Location
) | Select-Object -Unique

Add-Type -TypeDefinition $NonoCs -Language CSharp -ReferencedAssemblies $NonoRefs
try { [void][NonoNative]::SetCurrentProcessExplicitAppUserModelID('Nono.Widget') } catch {}

$ErrorActionPreference = 'Stop'

$AppDir = Join-Path $env:LOCALAPPDATA 'NonoWidget'
$SettingsPath = Join-Path $AppDir 'settings.json'
$LogPath = Join-Path $AppDir 'widget.log'
$ShowFlagPath = Join-Path $AppDir 'show.flag'
$StartupTrace = Join-Path $AppDir 'widget_startup_trace.log'
$WebView2Dir = Join-Path $AppDir 'WebView2'
$WebView2ProfileDir = Join-Path $AppDir 'WebView2Profile'
$WebView2LatestPath = Join-Path $AppDir 'webview2_latest.txt'
$WebView2SummaryPath = Join-Path $AppDir 'webview2_summary.json'
$WebViewLoginHelper = Join-Path $AppDir 'NonoWebView2Login.ps1'
$WebViewLoginProfileDir = Join-Path $AppDir 'WebView2LoginProfile'
$WebViewLoginApplyFlag = Join-Path $AppDir 'webview2_login_apply.flag'
$WebViewLoginBackupDir = Join-Path $AppDir 'WebView2Profile_before_v0310_login'
$HistoryDir = Join-Path $AppDir 'history'
$HistoryLayoutPath = Join-Path $AppDir 'history_layout.json'
New-Item -ItemType Directory -Path $AppDir,$HistoryDir -Force | Out-Null

# Single instance. A second launch only asks the first instance to show itself,
# then exits immediately.
$script:InstanceMutex=$null
$createdNew=$false
try {
    $script:InstanceMutex=[System.Threading.Mutex]::new(
        $true,
        'Local\NonoWidget_SingleInstance_037',
        [ref]$createdNew
    )
} catch {
    $createdNew=$true
}
if(-not $createdNew){
    try { Set-Content -Path $ShowFlagPath -Value (Get-Date).ToString('o') -Encoding UTF8 } catch {}
    [Environment]::Exit(0)
}


function Log([string]$Text) {
    try { Add-Content -Path $LogPath -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Text) -Encoding UTF8 } catch {}
}
function Trace([string]$Text) {
    try { Add-Content -Path $StartupTrace -Value ("{0} {1}" -f (Get-Date -Format 'HH:mm:ss.fff'), $Text) -Encoding UTF8 } catch {}
}

Trace 'START 1.4.31'
$script:AppVersion='1.4.31'
$script:BriefingSummaryPartLimit=5

function Default-Settings {
    [pscustomobject]@{
        TopMost = $true
        X = -1
        Y = -1
        Width = 430
        Height = 420
        NonoUrl = 'https://chatgpt.com/'
        Opacity = 96
        Theme = 'Dark'
        AccentColor = 'Theme'
        FontName = 'Malgun Gothic'
        FontSize = 10
        DetailPopupEnabled = $true
        DetailAutoCloseSeconds = 12
        DetailCloseEffect = 'Fade'
        DetailFontName = 'Malgun Gothic'
        DetailFontSize = 10
        DetailPopupWidth = 520
        DetailPopupHeight = 360
        DetailCompactEnabled = $true
        NotificationSoundEnabled = $true
        NotificationSoundType = 'ClassicDingDong'
        SymbolCompatibilityEnabled = $false
        KeywordFilterEnabled = $true
        AlertKeywords = '브리핑'
        HistoryEnabled = $true
        TickerEnabled = $true
        TickerPosition = 'Top'
        TickerEffect = 'ScrollLeft'
        TickerIntervalSeconds = 6
        TickerSourceMode = 'Recent'
        TickerBriefingCount = 6
        TickerFontSize = 9
        TickerBold = $true
        TickerSpeed = 'Normal'
        TickerRepeatCount = 2
        TickerHoldSeconds = 4
        TickerOrderMode = 'Sequential'
        TickerPauseOnHover = $true
        HistoryRecoveryCount = 10
        HistoryAutoDeleteEnabled = $false
        HistoryAutoDeleteValue = 24
        HistoryAutoDeleteUnit = 'Hours'
        TrayTickerEnabled = $true
        TrayTickerMode = 'AutoDock'
        TrayTickerDocked = $false
        TrayTickerWidth = 620
        TrayTickerHeight = 38
        TrayTickerOpacity = 94
        TrayTickerTopMost = $true
        TrayTickerX = -1
        TrayTickerY = -1
        TrayTickerTaskbarAlign = 'Right'
        HistoryBoardWidth = 1080
        HistoryBoardHeight = 720
        HistoryBoardX = -1
        HistoryBoardY = -1
        HistoryBoardSplitPercent = 37
        HistoryBoardSplitDistance = -1
        HistoryBoardMaximized = $false
        HistoryBoardColumnWeights = '18,18,100,12,12'
        HistoryBoardColumnOrder = 'date,time,title,ticker,main'
        TrayTickerRightMargin = 170
        UpdateManifestUrl = 'https://raw.githubusercontent.com/ngh0703-gif/Nono-Widget-Updates/main/latest.json'
        AutoUpdateCheck = $false
        UpdateCheckHours = 24
    }
}

function Load-Settings {
    $o = Default-Settings
    if (Test-Path $SettingsPath) {
        try {
            $r = Get-Content $SettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach($n in 'TopMost','X','Y','Width','Height','NonoUrl','Opacity','Theme','AccentColor','FontName','FontSize','DetailPopupEnabled','DetailAutoCloseSeconds','DetailCloseEffect','DetailFontName','DetailFontSize','DetailPopupWidth','DetailPopupHeight','DetailCompactEnabled','NotificationSoundEnabled','NotificationSoundType','SymbolCompatibilityEnabled','KeywordFilterEnabled','AlertKeywords','HistoryEnabled','TickerEnabled','TickerPosition','TickerEffect','TickerIntervalSeconds','TickerSourceMode','TickerBriefingCount','TickerFontSize','TickerBold','TickerSpeed','TickerRepeatCount','TickerHoldSeconds','TickerOrderMode','TickerPauseOnHover','HistoryRecoveryCount','HistoryAutoDeleteEnabled','HistoryAutoDeleteValue','HistoryAutoDeleteUnit','TrayTickerEnabled','TrayTickerMode','TrayTickerDocked','TrayTickerWidth','TrayTickerHeight','TrayTickerOpacity','TrayTickerTopMost','TrayTickerX','TrayTickerY','TrayTickerTaskbarAlign','HistoryBoardWidth','HistoryBoardHeight','HistoryBoardX','HistoryBoardY','HistoryBoardSplitPercent','HistoryBoardSplitDistance','HistoryBoardMaximized','HistoryBoardColumnWeights','HistoryBoardColumnOrder','TrayTickerRightMargin','UpdateManifestUrl','AutoUpdateCheck','UpdateCheckHours') {
                if ($null -ne $r.$n) { $o.$n = $r.$n }
            }
        } catch { Log ("settings load failed: " + $_.Exception.Message) }
    }

    # Compatibility with old 0.0~1.0 opacity settings.
    try {
        $ov = [double]$o.Opacity
        if ($ov -le 1.0) { $o.Opacity = [int][Math]::Round($ov * 100) }
    } catch { $o.Opacity = 96 }

    # v1.4.31: restore the user-verified v1.4.13 independent top-level lifecycle.
    # Never trust legacy child-host/overlay state; geometry is migrated to stable adjacent docking.
    try {
        if([string]$o.TrayTickerMode -ne 'Floating'){$o.TrayTickerMode='AutoDock'}
        $o.TrayTickerDocked=$false
    } catch {}

    return $o
}

$script:S = Load-Settings
$script:CanonicalUpdateManifestUrl='https://raw.githubusercontent.com/ngh0703-gif/Nono-Widget-Updates/main/latest.json'
try{
    $currentUpdateUrl=[string]$script:S.UpdateManifestUrl
    if([string]::IsNullOrWhiteSpace($currentUpdateUrl) -or $currentUpdateUrl -match 'ngh0703-gif/Nono-Widget-Updates/.+(latest|bootstrap).*\.json'){
        $script:S.UpdateManifestUrl=$script:CanonicalUpdateManifestUrl
    }
}catch{}
$script:Unread = $false
$script:ReallyExit = $false
$script:StartupComplete = $false
$script:LastRaw = ''
$script:LastMessageKey = ''
$script:SeenMessageKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$script:SeenMessageOrder = New-Object 'System.Collections.Generic.Queue[string]'
$script:WebViewReadBusy = $false
$script:WebViewWatchdogFailures = 0
$script:WebViewLastObserverAt = [datetime]::MinValue
$script:WebViewObserverHeartbeatAt = [datetime]::MinValue
$script:LastWebViewWatchdogAt = [datetime]::MinValue
$script:LastConnectionUiState = ''
$script:TrayHintShown = $false
$script:ActiveDetailPopup = $null
$script:ActiveDetailTimer = $null
$script:ActiveDetailFadeTimer = $null
$script:ActiveSoundPlayer = $null
$script:WebView2Available = $false
$script:WebView2Ready = $false
$script:WebView2Connected = $false
$script:WebView2AuthRequired = $false
$script:WebView2BaselineReady = $false
$script:WebView2LastUrl = ''
$script:BrowserForm = $null
$script:BrowserStatusLabel = $null
$script:WebView = $null
$script:WebViewInitStarted = $false
$script:WebViewObserverInstalled = $false
$script:WebViewObserverInstallTimer = $null
$script:WebViewBaselineTimer = $null
$script:WebViewBaselineAttempts = 0
$script:ExitInProgress = $false
$script:MainTimer = $null
$script:SettingsSaveTimer = $null
$script:TickerTimer = $null
$script:TickerItems = @()
$script:TickerIndex = 0
$script:TickerDirty = $true
$script:TickerLastRefresh = [datetime]::MinValue
$script:TickerCurrentHistoryPath = ''
$script:TickerCurrentItem = $null
$script:TickerPendingNextIndex = 0
$script:TickerPlaybackStateJson = ''
$script:TickerMiniStartupTimer = $null
$script:TickerMiniState = 'Hidden'
$script:TickerMiniStateBeforeGeometry = 'Floating'
$script:TickerMiniLastShowReason = 'none'
$script:TickerMiniLastHideReason = 'none'
$script:TickerMiniStateTransitions = 0
$script:TickerMiniLastMove = 'none'
$script:TickerMiniLastResize = 'none'
$script:TickerMiniLastDock = 'none'
$script:TickerMiniLastUndock = 'none'
$script:TickerMiniLastError = 'none'
$script:TickerMiniRecoveryCount = 0
$script:TickerMiniGeometryInternal = $false
$script:MainTickerRenderTimer = $null
$script:TickerMiniStage = $null
$script:HistoryOpenTimer = $null
$script:HistoryOpenPendingPath = ''
$script:HistoryBoardBusy = $false
$script:LoginHelperProcess = $null
$script:LoginHelperFailureNotified = $false
$script:LoginProfileApplyInProgress = $false
$script:HistoryRecoveryTimer = $null
$script:HistoryRecoveryStarted = $false
$script:HistoryRecoverySeen = @{}
$script:HistoryRecoveryStableRounds = 0
$script:HistoryRecoveryLastCount = -1
$script:HistoryRecoveryScrolls = 0
$script:HistoryRecoveryStatusText = '대기 중'
$script:HistoryRecoveryStatusLabel = $null
$script:HistoryRecoveryLastAssistantCount = 0
$script:HistoryRecoveryLastFirstText = ''
$script:HistoryRecoveryNoMoveRounds = 0
$script:HistoryRecoveryLastScrollChanged = 1
$script:HistoryRecoveryLastScrollClicked = ''
$script:HistoryRecoveryTarget = 1
$script:HistoryRecoveryCompletionCallback = $null
$script:HistoryRecoveryProgressCallback = $null
$script:HistoryRecoveryConnectionMisses = 0
$script:HistoryRecoveryBatchMisses = 0
$script:HistoryRecoveryStartedAt = [datetime]::MinValue
$script:LastHistoryCleanupAt = [datetime]::MinValue
$script:TickerMiniForm = $null
$script:TickerMiniBrowser = $null
$script:TickerMiniDrag = $null
$script:TickerLastHistoryOpenAt = [datetime]::MinValue
$script:TickerMiniResize = $null
$script:LastAcceptedAt = [datetime]::MinValue
$script:LastBriefingSavedAt = [datetime]::MinValue
$script:LastNotificationAt = [datetime]::MinValue
$script:LastNotificationResult = '아직 없음'


function Wait-AsyncTask($Task, [int]$TimeoutMs = 45000) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while(-not $Task.IsCompleted) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 30
        if($sw.ElapsedMilliseconds -gt $TimeoutMs){
            throw "비동기 작업 시간 초과 (${TimeoutMs}ms)"
        }
    }
    if($Task.IsFaulted){ throw $Task.Exception.GetBaseException() }
    if($Task.IsCanceled){ throw '비동기 작업이 취소되었습니다.' }
    return $Task.GetAwaiter().GetResult()
}


function Stop-WebViewProfileProcesses([string]$ProfilePath) {
    if([string]::IsNullOrWhiteSpace($ProfilePath)){ return }
    try {
        Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
          Where-Object {
              $_.Name -match '^msedgewebview2\.exe$' -and
              $_.CommandLine -and
              $_.CommandLine -like ('*' + $ProfilePath + '*')
          } | ForEach-Object {
              try {
                  Log ("stopping WebView2 profile PID=" + $_.ProcessId + " path=" + $ProfilePath)
                  Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
              } catch {}
          }
    } catch {}
}

function Start-WebView2LoginHelper {
    try {
        if(-not (Test-Path $WebViewLoginHelper)){
            [System.Windows.Forms.MessageBox]::Show(
                "어제 테스트판 기반 로그인 프로그램이 없습니다.`r`n`r`n$WebViewLoginHelper",
                '노노 어제 테스트판 로그인'
            ) | Out-Null
            return
        }

        if($null -ne $script:LoginHelperProcess){
            try {
                if(-not $script:LoginHelperProcess.HasExited){
                    [System.Windows.Forms.MessageBox]::Show(
                        "어제 테스트판 로그인 테스트창이 이미 실행 중입니다.",
                        '노노 어제 테스트판 로그인'
                    ) | Out-Null
                    return
                }
            } catch {}
        }

        # Each test must be genuinely clean.
        try { Remove-Item $WebViewLoginApplyFlag -Force -ErrorAction SilentlyContinue } catch {}
        Stop-WebViewProfileProcesses $WebViewLoginProfileDir
        Start-Sleep -Milliseconds 250
        if(Test-Path $WebViewLoginProfileDir){
            Remove-Item $WebViewLoginProfileDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        $script:LoginHelperFailureNotified=$false

        $pw=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $p=Start-Process -FilePath $pw -ArgumentList @(
            '-NoLogo',
            '-NoProfile',
            '-STA',
            '-ExecutionPolicy','Bypass',
            '-WindowStyle','Hidden',
            '-File',('"' + $WebViewLoginHelper + '"')
        ) -PassThru

        if($null -eq $p){ throw '로그인 테스트 프로세스를 시작하지 못했습니다.' }

        $script:LoginHelperProcess=$p
        Log ("v0.3.0-derived clean login TEST launched PID=" + $p.Id)

        # Only after the separate helper is confirmed running, fully dispose
        # the normal internal browser. This prevents the two browser windows
        # from remaining visible together during login.
        Start-Sleep -Milliseconds 350
        try {
            if(-not $p.HasExited){
                Shutdown-InternalWebView
                Log 'main internal browser disposed while login TEST is active'
            }
        } catch {}

        [System.Windows.Forms.MessageBox]::Show(
            "이제 별도 창 제목이`r`n`r`n" +
            "  '노노 어제 테스트판 로그인 테스트 v0.3.17'`r`n`r`n" +
            "으로 떠야 정상입니다.`r`n`r`n" +
            "그 창 안에서 Google 로그인을 진행하세요.`r`n" +
            "로그인 후 [로그인 적용 → 메인 위젯 연결]을 누르면 됩니다.`r`n`r`n" +
            "중요: 별도 테스트창이 뜨지 않으면 메인 위젯은 재실행하지 않습니다.",
            '노노 로그인 테스트 시작'
        ) | Out-Null

        Update-Connection
    } catch {
        Log ("clean login TEST start failed: " + $_.Exception.ToString())
        [System.Windows.Forms.MessageBox]::Show(
            "로그인 테스트 실행 실패:`r`n`r`n" + $_.Exception.Message,
            '노노 어제 테스트판 로그인'
        ) | Out-Null
    }
}

function Apply-CleanLoginProfileIfReady {
    if($script:LoginProfileApplyInProgress){ return }
    if(-not (Test-Path $WebViewLoginApplyFlag)){ return }

    # Helper writes the flag only after Application.Run returned, but also wait
    # for the PowerShell process itself to finish before moving its profile.
    if($null -ne $script:LoginHelperProcess){
        try {
            if(-not $script:LoginHelperProcess.HasExited){ return }
        } catch {}
    }

    $script:LoginProfileApplyInProgress=$true
    try {
        try { Remove-Item $WebViewLoginApplyFlag -Force -ErrorAction SilentlyContinue } catch {}

        if(-not (Test-Path $WebViewLoginProfileDir)){
            throw '로그인 테스트 프로필이 없습니다.'
        }

        Log 'clean login TEST completed; applying profile to main WebView2'

        # Release current main WebView2 profile cleanly.
        Shutdown-InternalWebView
        Stop-WebViewProfileProcesses $WebView2ProfileDir
        Stop-WebViewProfileProcesses $WebViewLoginProfileDir
        Start-Sleep -Milliseconds 500

        if(Test-Path $WebViewLoginBackupDir){
            Remove-Item $WebViewLoginBackupDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        $hadOldMain=Test-Path $WebView2ProfileDir
        if($hadOldMain){
            Move-Item $WebView2ProfileDir $WebViewLoginBackupDir -Force
            Log 'previous main WebView2 profile backed up'
        }

        $moved=$false
        $lastError=$null
        for($i=0; $i -lt 12 -and -not $moved; $i++){
            try {
                Move-Item $WebViewLoginProfileDir $WebView2ProfileDir -Force -ErrorAction Stop
                $moved=$true
            } catch {
                $lastError=$_.Exception
                Start-Sleep -Milliseconds 300
                Stop-WebViewProfileProcesses $WebViewLoginProfileDir
            }
        }

        if(-not $moved){
            if((Test-Path $WebViewLoginBackupDir) -and -not (Test-Path $WebView2ProfileDir)){
                Move-Item $WebViewLoginBackupDir $WebView2ProfileDir -Force -ErrorAction SilentlyContinue
            }
            if($null -ne $lastError){ throw $lastError }
            throw '로그인 프로필을 메인 프로필로 옮기지 못했습니다.'
        }

        Log 'authenticated TEST profile promoted to main WebView2Profile'

        # Reinitialize inside the SAME widget process. No launcher/restart loop.
        Initialize-WebView2Bridge $false
        Update-Connection

        [System.Windows.Forms.MessageBox]::Show(
            "어제 테스트판 로그인 프로필을 메인 위젯에 적용했습니다.`r`n`r`n" +
            "상단 상태가 'WebView2 연결됨'으로 바뀌면 완료입니다.`r`n" +
            "이후 Chrome은 필요 없습니다.",
            '노노 로그인 적용 완료'
        ) | Out-Null
    } catch {
        Log ("clean login profile apply failed: " + $_.Exception.ToString())

        if((Test-Path $WebViewLoginBackupDir) -and -not (Test-Path $WebView2ProfileDir)){
            try { Move-Item $WebViewLoginBackupDir $WebView2ProfileDir -Force } catch {}
        }

        try {
            if(-not $script:WebViewInitStarted){ Initialize-WebView2Bridge $false }
        } catch {}

        [System.Windows.Forms.MessageBox]::Show(
            "로그인 프로필 적용 실패:`r`n`r`n" + $_.Exception.Message + "`r`n`r`n" +
            "기존 메인 프로필은 가능한 경우 복구했습니다.",
            '노노 로그인 적용 오류'
        ) | Out-Null
    } finally {
        $script:LoginProfileApplyInProgress=$false
        $script:LoginHelperProcess=$null
        Update-Connection
    }
}

function Check-LoginHelperFailure {
    if($null -eq $script:LoginHelperProcess){ return }
    if($script:LoginHelperFailureNotified){ return }
    if(Test-Path $WebViewLoginApplyFlag){ return }

    try {
        if(-not $script:LoginHelperProcess.HasExited){ return }
    } catch { return }

    $script:LoginHelperFailureNotified=$true

    $log=Join-Path $AppDir 'webview2_login.log'
    $tail=''
    try {
        if(Test-Path $log){
            $tail=((Get-Content $log -Tail 10 -ErrorAction SilentlyContinue) -join "`r`n")
        }
    } catch {}

    if([string]::IsNullOrWhiteSpace($tail)){
        $tail='로그인 테스트창이 [로그인 적용] 없이 종료되었습니다.'
    }

    Log 'clean login helper exited without apply flag'

    # The normal internal browser was disposed while the helper was active.
    # Restore background WebView2 monitoring if the user cancelled the login.
    try {
        if(-not $script:WebViewInitStarted){
            Initialize-WebView2Bridge $false
            Update-Connection
            Log 'main WebView2 restored after cancelled login TEST'
        }
    } catch {
        Log ("main WebView2 restore after cancelled login failed: " + $_.Exception.Message)
    }

    [System.Windows.Forms.MessageBox]::Show(
        "어제 테스트판 로그인 테스트가 적용 없이 종료됐습니다.`r`n`r`n" +
        "메인 위젯은 재실행하지 않았고 그대로 유지합니다.`r`n`r`n" +
        "마지막 로그:`r`n" + $tail,
        '노노 로그인 테스트 종료'
    ) | Out-Null
}


function Shutdown-InternalWebView {
    try { Stop-WebViewBaselineRetry } catch {}
    try { Stop-WebViewObserverInstallTimer } catch {}
    try {
        if($null -ne $script:WebView){
            try {
                if($null -ne $script:WebView.CoreWebView2){ $script:WebView.CoreWebView2.Stop() }
            } catch {}
            try { $script:WebView.Dispose() } catch {}
        }
    } catch {}
    try {
        if($null -ne $script:BrowserForm -and -not $script:BrowserForm.IsDisposed){
            try { $script:BrowserForm.Hide() } catch {}
            try { $script:BrowserForm.Dispose() } catch {}
        }
    } catch {}
    $script:BrowserForm=$null
    $script:WebView=$null
    $script:WebView2Ready=$false
    $script:WebView2Connected=$false
    $script:WebView2AuthRequired=$false
    $script:WebViewInitStarted=$false
}

function Open-NonoConnection {
    Show-InternalBrowser
}
function Exit-NonoWidget {
    if($script:ExitInProgress){ return }
    $script:ExitInProgress=$true
    $script:ReallyExit=$true

    try { if($null -ne $script:MainTimer){ $script:MainTimer.Stop() } } catch {}
    try { if($null -ne $script:SettingsSaveTimer){$script:SettingsSaveTimer.Stop();$script:SettingsSaveTimer.Dispose();$script:SettingsSaveTimer=$null} } catch {}
    try { if($null -ne $script:TickerTimer){ $script:TickerTimer.Stop(); $script:TickerTimer.Dispose(); $script:TickerTimer=$null } } catch {}
    try { Stop-HistoryRecovery 'exit' } catch {}
    try { Stop-MiniTickerAnimation } catch {}
    try { if($null -ne $script:TickerMiniStartupTimer){$script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null} } catch {}
    try { if($null -ne $script:MainTickerRenderTimer){$script:MainTickerRenderTimer.Stop();$script:MainTickerRenderTimer.Dispose();$script:MainTickerRenderTimer=$null} } catch {}
    try { if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){ $script:TickerMiniForm.Hide(); $script:TickerMiniForm.Dispose() } } catch {}
    try { Close-DetailImmediate } catch {}
    try { Stop-WebViewBaselineRetry } catch {}
    try { Stop-WebViewObserverInstallTimer } catch {}
    try { Shutdown-InternalWebView } catch {}
    try { Save-Settings } catch {}

    try {
        if($null -ne $Tray){
            $Tray.Visible=$false
            $Tray.Dispose()
        }
    } catch {}

    try {
        if($null -ne $Form -and -not $Form.IsDisposed){
            $Form.Hide()
            $Form.Dispose()
        }
    } catch {}

    try {
        if($null -ne $script:InstanceMutex){
            try { $script:InstanceMutex.ReleaseMutex() } catch {}
            try { $script:InstanceMutex.Dispose() } catch {}
        }
    } catch {}

    # Final guarantee. FormClosing handlers, WebView2 callbacks or tray events
    # cannot resurrect the widget after this point.
    [Environment]::Exit(0)
}


function Set-HistoryRecoveryStatus([string]$Text) {
    $script:HistoryRecoveryStatusText=[string]$Text
    try {
        $lbl=$script:HistoryRecoveryStatusLabel
        if($null -ne $lbl -and -not $lbl.IsDisposed){
            $lbl.Text=[string]$Text
        }
    } catch {}
}

function Get-HistoryRecoveryExtractScript([int]$Limit) {
    $n=[Math]::Max(1,[Math]::Min(50,$Limit))
    return @"
(() => {
  function cleanClone(node) {
    if (!node) return null;
    const clone = node.cloneNode(true);
    clone.querySelectorAll(
      'button, svg, [role="button"], [data-testid*="copy"], [aria-label*="Copy"], [aria-label*="복사"], .sr-only'
    ).forEach(x => x.remove());
    return clone;
  }
  function norm(s) {
    return (s || '')
      .replace(/\u00a0/g,' ')
      .replace(/[ \t]+\n/g,'\n')
      .replace(/\n[ \t]+/g,'\n')
      .replace(/[ \t]{2,}/g,' ')
      .replace(/\n{3,}/g,'\n\n')
      .trim();
  }
  function textOf(node) {
    const clone=cleanClone(node);
    if(!clone) return '';
    const root=clone.querySelector('.markdown,[class*="markdown"]')||clone;
    let out='';
    const blocks=new Set(['DIV','P','SECTION','ARTICLE','H1','H2','H3','H4','H5','H6','LI','UL','OL','BLOCKQUOTE','PRE','TABLE','TR']);
    function add(x){if(x)out+=x;}
    function walk(n){
      if(!n)return;
      if(n.nodeType===Node.TEXT_NODE){add(n.nodeValue||'');return;}
      if(n.nodeType!==Node.ELEMENT_NODE)return;
      const tag=n.tagName.toUpperCase();
      if(tag==='A'){
        let href='';
        try{const r=n.getAttribute('href')||'';if(r)href=new URL(r,location.href).href;}catch(e){}
        if(href&&/^https?:\/\//i.test(href)){add('[');Array.from(n.childNodes).forEach(walk);add(']('+href+')');}
        else Array.from(n.childNodes).forEach(walk);
        return;
      }
      if(tag==='STRONG'||tag==='B'){add('**');Array.from(n.childNodes).forEach(walk);add('**');return;}
      if(tag==='EM'||tag==='I'){add('*');Array.from(n.childNodes).forEach(walk);add('*');return;}
      if(tag==='BR'){add('\n');return;}
      if(/^H[1-6]$/.test(tag))add('\n## ');
      else if(tag==='LI')add('\n• ');
      else if(tag==='BLOCKQUOTE')add('\n> ');
      Array.from(n.childNodes).forEach(walk);
      if(blocks.has(tag))add('\n');
    }
    walk(root);
    return norm(out)||norm(root.innerText||root.textContent||'');
  }
  function summary(fullText){
    if(!fullText)return [];
    let head=fullText;
    const d=head.indexOf('자세히 보기');
    if(d>0)head=head.slice(0,d);
    let lines=norm(head).replace(/^(오전|오후)\s*\d{1,2}:\d{2}\s*/u,'').split(/\n+/u).map(x=>x.trim()).filter(Boolean);
    if(lines.length<5){
      const re=/(?:^|\s)((?:\p{Extended_Pictographic}|\p{Emoji_Presentation}|[\u25B6\u25B8\u25CF\u25A0\u25C6])(?:\uFE0E|\uFE0F)?)(?=\s)/gu;
      const starts=[];let m;
      while((m=re.exec(head))!==null){const p=m.index+m[0].length-m[1].length;if(!starts.includes(p))starts.push(p);}
      if(starts.length>=2){
        const chunks=[];
        for(let i=0;i<starts.length;i++){const e=(i+1<starts.length)?starts[i+1]:head.length;const c=head.slice(starts[i],e).trim();if(c)chunks.push(c);}
        if(chunks.length>lines.length)lines=chunks;
      }
    }
    return lines.map(x=>x.replace(/\[([^\]]+)\]\(https?:\/\/[^\)]+\)/gu,'$1').replace(/\*\*([^*]+)\*\*/gu,'$1').replace(/\*([^*]+)\*/gu,'$1').replace(/^[•\-]\s*/u,'').trim()).filter(Boolean).slice(0,5);
  }
  function timestamp(node){
    try{
      let p=node;
      for(let i=0;i<6 && p;i++,p=p.parentElement){
        const t=p.querySelector && p.querySelector('time[datetime]');
        if(t && t.getAttribute('datetime')) return t.getAttribute('datetime');
      }
    }catch(e){}
    return '';
  }
  function messageId(node){
    try{
      let p=node;
      for(let i=0;i<6 && p;i++,p=p.parentElement){
        if(p.getAttribute){
          const v=p.getAttribute('data-message-id');
          if(v) return v;
        }
        if(p.querySelector){
          const x=p.querySelector('[data-message-id]');
          if(x){const v=x.getAttribute('data-message-id');if(v)return v;}
        }
      }
    }catch(e){}
    return '';
  }

  let nodes=Array.from(document.querySelectorAll('[data-message-author-role="assistant"]'));
  if(!nodes.length)nodes=Array.from(document.querySelectorAll('article')).filter(n=>(n.innerText||'').trim().length>0);
  const items=[];
  for(const node of nodes){
    const text=textOf(node);
    if(!text)continue;
    items.push({text:text,summary:summary(text),timestamp:timestamp(node),messageId:messageId(node),conversationId:(location.pathname||'/')});
  }
  return {
    // Return every currently materialized briefing (bounded for IPC size), not
    // merely the newest target rows.  Virtualized ChatGPT history can replace
    // newer DOM nodes while older nodes are loaded.
    items:items.slice(-200),
    assistantCount:nodes.length,
    firstText:nodes.length ? norm((nodes[0].innerText||'')).slice(0,160) : ''
  };
})()
"@
}

function Get-HistoryRecoveryBatch([int]$Limit) {
    try {
        if(-not $script:WebView2Ready -or $null -eq $script:WebView -or $null -eq $script:WebView.CoreWebView2){ return $null }
        $task=$script:WebView.CoreWebView2.ExecuteScriptAsync((Get-HistoryRecoveryExtractScript $Limit))
        $json=Wait-AsyncTask $task 9000
        if([string]::IsNullOrWhiteSpace([string]$json)){ return $null }
        return ($json | ConvertFrom-Json)
    } catch {
        Log ("history recovery batch failed: " + $_.Exception.Message)
        return $null
    }
}

function Scroll-WebViewHistoryEarlier {
    try {
        if(-not $script:WebView2Ready -or $null -eq $script:WebView.CoreWebView2){ return $null }
        $js=@'
(() => {
  const msgs=Array.from(document.querySelectorAll('[data-message-author-role="assistant"]'));
  const first=msgs.length ? msgs[0] : document.querySelector('article');

  // "이전/더 보기/Load more" 류가 있으면 먼저 눌러 본다.
  let clicked='';
  try{
    const buttons=Array.from(document.querySelectorAll('button,[role="button"]'));
    const b=buttons.find(x=>{
      if(x.disabled || x.getAttribute('aria-disabled')==='true')return false;
      const s=((x.innerText||x.textContent||'')+' '+(x.getAttribute('aria-label')||'')).trim();
      return /(이전|더\s*보기|이전\s*메시지|older|load\s*more|show\s*more)/i.test(s);
    });
    if(b){clicked=((b.innerText||b.getAttribute('aria-label')||'').trim());b.click();}
  }catch(e){}

  const candidates=[];
  const all=Array.from(document.querySelectorAll('main *'));
  for(const e of all){
    try{
      const st=getComputedStyle(e);
      const oy=st.overflowY;
      if((oy==='auto'||oy==='scroll') && e.scrollHeight>e.clientHeight+180){
        candidates.push(e);
      }
    }catch(err){}
  }

  if(first){
    let p=first.parentElement;
    while(p){
      try{
        if(p.scrollHeight>p.clientHeight+180 && !candidates.includes(p))candidates.push(p);
      }catch(e){}
      p=p.parentElement;
    }
  }

  candidates.sort((a,b)=>(b.scrollHeight-b.clientHeight)-(a.scrollHeight-a.clientHeight));

  let changed=0;
  let atTop=0;
  let maxHeight=0;
  for(const sc of candidates.slice(0,8)){
    try{
      const before=sc.scrollTop||0;
      maxHeight=Math.max(maxHeight,sc.scrollHeight||0);
      sc.scrollTop=0;
      sc.dispatchEvent(new Event('scroll',{bubbles:true}));
      sc.dispatchEvent(new WheelEvent('wheel',{deltaY:-1400,bubbles:true,cancelable:true}));
      if(Math.abs((sc.scrollTop||0)-before)>2 || before>2)changed++;
      if((sc.scrollTop||0)<=2)atTop++;
    }catch(e){}
  }

  try{if(first)first.scrollIntoView({block:'start',behavior:'auto'});}catch(e){}
  try{window.scrollTo(0,0);window.scrollBy(0,-1800);}catch(e){}
  try{
    document.documentElement.scrollTop=0;
    if(document.body)document.body.scrollTop=0;
  }catch(e){}

  return {
    ok:true,
    assistantCount:msgs.length,
    candidates:candidates.length,
    changed:changed,
    atTop:atTop,
    clicked:clicked,
    maxHeight:maxHeight
  };
})()
'@
        $task=$script:WebView.CoreWebView2.ExecuteScriptAsync($js)
        $json=Wait-AsyncTask $task 8000
        if([string]::IsNullOrWhiteSpace([string]$json)){ return $null }
        return ($json | ConvertFrom-Json)
    } catch {
        Log ("history recovery scroll failed: " + $_.Exception.Message)
        return $null
    }
}


function Stop-HistoryRecovery([string]$Reason='done') {
    try {
        if($null -ne $script:HistoryRecoveryTimer){
            $script:HistoryRecoveryTimer.Stop()
            $script:HistoryRecoveryTimer.Dispose()
            $script:HistoryRecoveryTimer=$null
        }
    } catch {}
    Log ("history recovery stopped reason=" + $Reason + " seen=" + $script:HistoryRecoverySeen.Count + " scrolls=" + $script:HistoryRecoveryScrolls)
    $script:HistoryRecoveryStarted=$false
    $runTarget=[Math]::Max(1,[Math]::Min(50,[int]$script:HistoryRecoveryTarget))
    if($script:HistoryRecoverySeen.Count -ge $runTarget){
        Set-HistoryRecoveryStatus ("복구 완료 " + $script:HistoryRecoverySeen.Count + "/" + $runTarget)
    } elseif($Reason -eq 'exit'){
        Set-HistoryRecoveryStatus '종료'
    } else {
        Set-HistoryRecoveryStatus ("복구 종료 " + $script:HistoryRecoverySeen.Count + "/" + $runTarget + " · " + $Reason)
    }

    if($Reason -ne 'exit'){
        try {
            if($script:WebView2Ready -and $null -ne $script:WebView.CoreWebView2){
                $js="(() => { const n=document.querySelectorAll('[data-message-author-role=`"assistant`"]'); if(n.length){n[n.length-1].scrollIntoView({block:`"end`",behavior:`"auto`"}); return true;} return false; })()"
                [void]$script:WebView.CoreWebView2.ExecuteScriptAsync($js)
                Install-WebViewObserver
            }
        } catch {}

        try{
            $cb=$script:HistoryRecoveryCompletionCallback
            $script:HistoryRecoveryCompletionCallback=$null
            if($null -ne $cb){& $cb $Reason $script:HistoryRecoverySeen.Count $runTarget}
        }catch{Log ('history recovery completion callback failed: '+$_.Exception.Message)}
        $script:HistoryRecoveryProgressCallback=$null
    }
}

function Start-HistoryRecovery {
    if($script:HistoryRecoveryStarted){ return }
    $script:HistoryRecoveryStarted=$true

    $script:HistoryRecoveryTarget=[Math]::Max(1,[Math]::Min(50,[int]$script:S.HistoryRecoveryCount))
    $script:HistoryRecoverySeen=@{}
    $script:HistoryRecoveryStableRounds=0
    $script:HistoryRecoveryLastCount=-1
    $script:HistoryRecoveryScrolls=0
    $script:HistoryRecoveryLastAssistantCount=0
    $script:HistoryRecoveryLastFirstText=''
    $script:HistoryRecoveryNoMoveRounds=0
    $script:HistoryRecoveryLastScrollChanged=1
    $script:HistoryRecoveryLastScrollClicked=''
    $script:HistoryRecoveryConnectionMisses=0
    $script:HistoryRecoveryBatchMisses=0
    $script:HistoryRecoveryStartedAt=Get-Date
    Set-HistoryRecoveryStatus ("복구 준비 0/" + $script:HistoryRecoveryTarget)

    try{
        if($script:WebView2Ready -and $null -ne $script:WebView.CoreWebView2){
            [void]$script:WebView.CoreWebView2.ExecuteScriptAsync("try{if(window.__NONO_WV2_OBSERVER_V033__){window.__NONO_WV2_OBSERVER_V033__.disconnect();}}catch(e){}")
            Log 'history recovery paused live observer'
        }
    }catch{}

    $timer=New-Object System.Windows.Forms.Timer
    $timer.Interval=2100
    $script:HistoryRecoveryTimer=$timer

    $timer.Add_Tick({
        try {
            $elapsed=0.0
            try{if($script:HistoryRecoveryStartedAt -ne [datetime]::MinValue){$elapsed=((Get-Date)-$script:HistoryRecoveryStartedAt).TotalSeconds}}catch{}
            $maxSeconds=[Math]::Max(45,[Math]::Min(180,(30+([int]$script:HistoryRecoveryTarget*3))))
            if($elapsed -ge $maxSeconds){
                Stop-HistoryRecovery 'time-limit'
                return
            }

            if(-not $script:WebView2Connected){
                $script:HistoryRecoveryConnectionMisses++
                Set-HistoryRecoveryStatus ("연결 재확인 " + $script:HistoryRecoveryConnectionMisses + "/3")
                if($script:HistoryRecoveryConnectionMisses -ge 3){Stop-HistoryRecovery 'connection-lost'}
                return
            }
            $script:HistoryRecoveryConnectionMisses=0

            $batch=Get-HistoryRecoveryBatch $script:HistoryRecoveryTarget
            if($null -eq $batch){
                $script:HistoryRecoveryBatchMisses++
                Set-HistoryRecoveryStatus ("복구 응답 대기 " + $script:HistoryRecoveryBatchMisses + "/3")
                if($script:HistoryRecoveryBatchMisses -ge 3){Stop-HistoryRecovery 'batch-unavailable'}
                return
            }
            $script:HistoryRecoveryBatchMisses=0

            $items=@($batch.items)
            foreach($item in $items){
                $raw=[string]$item.text
                if([string]::IsNullOrWhiteSpace($raw)){ continue }
                $sum=@()
                try{$sum=@($item.summary)}catch{}
                if(-not (Test-NonoBriefingContent $raw $sum)){ continue }
                $h=Get-NonoHash $raw
                if(-not $script:HistoryRecoverySeen.ContainsKey($h)){
                    $script:HistoryRecoverySeen[$h]=$true
                    $stamp=$null;$mid='';$cid=''
                    try{$stamp=$item.timestamp}catch{}
                    try{$mid=[string]$item.messageId}catch{}
                    try{$cid=[string]$item.conversationId}catch{}
                    [void](Save-HistoryEntry $raw $sum 'Startup-Recovery' ([string]$script:S.NonoUrl) $stamp $mid $cid ([string]$stamp))
                }
            }

            $seen=$script:HistoryRecoverySeen.Count
            $assistantCount=0
            try{$assistantCount=[int]$batch.assistantCount}catch{}
            $firstText=''
            try{$firstText=[string]$batch.firstText}catch{}

            if($seen -eq $script:HistoryRecoveryLastCount -and
               $assistantCount -eq $script:HistoryRecoveryLastAssistantCount -and
               [string]::Equals($firstText,[string]$script:HistoryRecoveryLastFirstText,[System.StringComparison]::Ordinal)){
                $script:HistoryRecoveryStableRounds++
            } else {
                $script:HistoryRecoveryStableRounds=0
                $script:HistoryRecoveryLastCount=$seen
                $script:HistoryRecoveryLastAssistantCount=$assistantCount
                $script:HistoryRecoveryLastFirstText=$firstText
            }

            if($script:HistoryRecoveryStableRounds -gt 0 -and
               [int]$script:HistoryRecoveryLastScrollChanged -eq 0 -and
               [string]::IsNullOrWhiteSpace([string]$script:HistoryRecoveryLastScrollClicked)){
                $script:HistoryRecoveryNoMoveRounds++
            }else{
                $script:HistoryRecoveryNoMoveRounds=0
            }

            Set-HistoryRecoveryStatus ("복구 " + $seen + "/" + $script:HistoryRecoveryTarget + " · 메시지 " + $assistantCount + "개 · 탐색 " + $script:HistoryRecoveryScrolls + "회")
            Log ("history recovery progress seen=" + $seen + "/" + $script:HistoryRecoveryTarget + " assistants=" + $assistantCount + " stable=" + $script:HistoryRecoveryStableRounds + " scrolls=" + $script:HistoryRecoveryScrolls)
            try{
                $pcb=$script:HistoryRecoveryProgressCallback
                if($null -ne $pcb){& $pcb $seen $script:HistoryRecoveryTarget $assistantCount $script:HistoryRecoveryScrolls}
            }catch{Log ('history recovery progress callback failed: '+$_.Exception.Message)}

            if($seen -ge $script:HistoryRecoveryTarget){
                Stop-HistoryRecovery 'target-reached'
                return
            }

            # Only call it a history end after both the DOM signature and the
            # actual scroll result have remained unchanged.  A separate long
            # safety timeout prevents an endless spinner without mislabelling
            # a simple scroll-count limit as the end of history.
            if($script:HistoryRecoveryStableRounds -ge 12 -and $script:HistoryRecoveryNoMoveRounds -ge 6){
                Stop-HistoryRecovery 'confirmed-history-end'
                return
            }
            if($script:HistoryRecoveryScrolls -ge 80){
                Stop-HistoryRecovery 'recovery-timeout'
                return
            }

            $script:HistoryRecoveryScrolls++
            $scrollInfo=Scroll-WebViewHistoryEarlier
            if($null -ne $scrollInfo){
                try{$script:HistoryRecoveryLastScrollChanged=[int]$scrollInfo.changed}catch{$script:HistoryRecoveryLastScrollChanged=0}
                try{$script:HistoryRecoveryLastScrollClicked=[string]$scrollInfo.clicked}catch{$script:HistoryRecoveryLastScrollClicked=''}
                Log ("history recovery scroll candidates=" + $scrollInfo.candidates + " changed=" + $scrollInfo.changed + " clicked=" + [string]$scrollInfo.clicked + " assistantsBefore=" + $scrollInfo.assistantCount)
            }
        } catch {
            Log ("history recovery tick failed: " + $_.Exception.Message)
        }
    })

    Log ("history recovery started target=" + $script:HistoryRecoveryTarget)
    $timer.Start()
}

function Get-WebViewExtractScript {
    return @'
(() => {
  function cleanClone(node) {
    if (!node) return null;
    const clone = node.cloneNode(true);
    clone.querySelectorAll(
      'button, svg, [role="button"], [data-testid*="copy"], [aria-label*="Copy"], [aria-label*="복사"], .sr-only'
    ).forEach(x => x.remove());
    return clone;
  }

  function normalizeText(s) {
    return (s || '')
      .replace(/\u00a0/g, ' ')
      .replace(/[ \t]+\n/g, '\n')
      .replace(/\n[ \t]+/g, '\n')
      .replace(/[ \t]{2,}/g, ' ')
      .replace(/\n{3,}/g, '\n\n')
      .trim();
  }

  function structuredText(node) {
    const clone = cleanClone(node);
    if (!clone) return '';

    const root = clone.querySelector('.markdown, [class*="markdown"]') || clone;
    let out = '';
    const BLOCKS = new Set([
      'DIV','P','SECTION','ARTICLE','HEADER','FOOTER',
      'H1','H2','H3','H4','H5','H6','LI','UL','OL',
      'BLOCKQUOTE','PRE','TABLE','TR'
    ]);

    function append(t) { if (t) out += t; }

    function walk(n) {
      if (!n) return;
      if (n.nodeType === Node.TEXT_NODE) {
        append(n.nodeValue || '');
        return;
      }
      if (n.nodeType !== Node.ELEMENT_NODE) return;

      const tag = n.tagName.toUpperCase();

      if (tag === 'A') {
        let href = '';
        try {
          const rawHref = n.getAttribute('href') || '';
          if (rawHref) href = new URL(rawHref, location.href).href;
        } catch(e) {}

        if (href && /^https?:\/\//i.test(href)) {
          append('[');
          for (const child of Array.from(n.childNodes)) walk(child);
          append('](' + href + ')');
        } else {
          for (const child of Array.from(n.childNodes)) walk(child);
        }
        return;
      }

      if (tag === 'STRONG' || tag === 'B') {
        append('**');
        for (const child of Array.from(n.childNodes)) walk(child);
        append('**');
        return;
      }

      if (tag === 'EM' || tag === 'I') {
        append('*');
        for (const child of Array.from(n.childNodes)) walk(child);
        append('*');
        return;
      }

      if (tag === 'BR') {
        append('\n');
        return;
      }

      if (tag === 'PRE') {
        const t = normalizeText(n.innerText || n.textContent || '');
        if (t) append('\n```\n' + t + '\n```\n');
        return;
      }

      if (/^H[1-6]$/.test(tag)) append('\n## ');
      else if (tag === 'LI') append('\n• ');
      else if (tag === 'BLOCKQUOTE') append('\n> ');

      for (const child of Array.from(n.childNodes)) walk(child);
      if (BLOCKS.has(tag)) append('\n');
    }

    walk(root);
    let text = normalizeText(out);
    if (!text) text = normalizeText(root.innerText || root.textContent || '');
    return text;
  }

  function compactSummary(fullText) {
    if (!fullText) return [];

    let head = fullText;
    const detailIndex = head.indexOf('자세히 보기');
    if (detailIndex > 0) head = head.slice(0, detailIndex);

    head = normalizeText(head)
      .replace(/^(오전|오후)\s*\d{1,2}:\d{2}\s*/u, '')
      .trim();

    // First trust real rendered line breaks.
    let lines = head.split(/\n+/u).map(x => x.trim()).filter(Boolean);

    // If ChatGPT flattened the five visual rows into one text block,
    // locate row-leading emoji/pictographs and slice the text at those positions.
    if (lines.length < 5) {
      const markerRe = /(?:^|\s)((?:\p{Extended_Pictographic}|\p{Emoji_Presentation}|[\u25B6\u25B8\u25CF\u25A0\u25C6])(?:\uFE0E|\uFE0F)?)(?=\s)/gu;
      const starts = [];
      let m;
      while ((m = markerRe.exec(head)) !== null) {
        const start = m.index + m[0].length - m[1].length;
        if (!starts.includes(start)) starts.push(start);
      }

      if (starts.length >= 2) {
        const chunks = [];
        for (let i = 0; i < starts.length; i++) {
          const end = (i + 1 < starts.length) ? starts[i + 1] : head.length;
          const chunk = head.slice(starts[i], end).trim();
          if (chunk) chunks.push(chunk);
        }
        if (chunks.length > lines.length) lines = chunks;
      }
    }

    // Keep only meaningful rows and cap at five.
    return lines
      .map(x => x
        .replace(/\[([^\]]+)\]\(https?:\/\/[^\)]+\)/gu, '$1')
        .replace(/\*\*([^*]+)\*\*/gu, '$1')
        .replace(/\*([^*]+)\*/gu, '$1')
        .replace(/^[•\-]\s*/u, '')
        .trim())
      .filter(x => x && x !== '[상태판]')
      .slice(0, 5);
  }

  function messageIdentity(node,text) {
    let host=node;
    try { host=node.closest('[data-message-id]') || node; } catch(e) {}
    let messageId='';
    try { messageId=host.getAttribute('data-message-id') || node.getAttribute('data-message-id') || ''; } catch(e) {}
    if (!messageId) {
      try { const x=node.querySelector('[data-message-id]'); if(x) messageId=x.getAttribute('data-message-id') || ''; } catch(e) {}
    }
    let timestamp='';
    try { const t=host.querySelector('time[datetime],time'); if(t) timestamp=t.getAttribute('datetime') || t.dateTime || ''; } catch(e) {}
    const conversationId=location.pathname || '/';
    const eventKey=messageId ? ('message|'+conversationId+'|'+messageId) :
      (timestamp ? ('time|'+conversationId+'|'+timestamp+'|'+text) : ('content|'+conversationId+'|'+text));
    return {messageId:messageId,conversationId:conversationId,messageTimestamp:timestamp,eventKey:eventKey};
  }

  let nodes = Array.from(document.querySelectorAll('[data-message-author-role="assistant"]'));
  if (!nodes.length) {
    nodes = Array.from(document.querySelectorAll('article')).filter(n => {
      const t = (n.innerText || '').trim();
      return t.length > 0;
    });
  }
  if (!nodes.length) return { text: '', summary: [] };

  const node=nodes[nodes.length - 1];
  const text = structuredText(node);
  const id=messageIdentity(node,text);
  return { text, summary: compactSummary(text), messageId:id.messageId, conversationId:id.conversationId, messageTimestamp:id.messageTimestamp, eventKey:id.eventKey };
})()
'@
}

function Get-WebViewObserverScript {
    return @'
(() => {
  if (window.__NONO_WV2_OBSERVER_V033__) return "already";

  function cleanClone(node) {
    if (!node) return null;
    const clone = node.cloneNode(true);
    clone.querySelectorAll(
      'button, svg, [role="button"], [data-testid*="copy"], [aria-label*="Copy"], [aria-label*="복사"], .sr-only'
    ).forEach(x => x.remove());
    return clone;
  }

  function normalizeText(s) {
    return (s || '')
      .replace(/\u00a0/g, ' ')
      .replace(/[ \t]+\n/g, '\n')
      .replace(/\n[ \t]+/g, '\n')
      .replace(/[ \t]{2,}/g, ' ')
      .replace(/\n{3,}/g, '\n\n')
      .trim();
  }

  function structuredText(node) {
    const clone = cleanClone(node);
    if (!clone) return '';

    const root = clone.querySelector('.markdown, [class*="markdown"]') || clone;
    let out = '';
    const BLOCKS = new Set([
      'DIV','P','SECTION','ARTICLE','HEADER','FOOTER',
      'H1','H2','H3','H4','H5','H6','LI','UL','OL',
      'BLOCKQUOTE','PRE','TABLE','TR'
    ]);

    function append(t) { if (t) out += t; }

    function walk(n) {
      if (!n) return;
      if (n.nodeType === Node.TEXT_NODE) {
        append(n.nodeValue || '');
        return;
      }
      if (n.nodeType !== Node.ELEMENT_NODE) return;

      const tag = n.tagName.toUpperCase();

      if (tag === 'A') {
        let href = '';
        try {
          const rawHref = n.getAttribute('href') || '';
          if (rawHref) href = new URL(rawHref, location.href).href;
        } catch(e) {}

        if (href && /^https?:\/\//i.test(href)) {
          append('[');
          for (const child of Array.from(n.childNodes)) walk(child);
          append('](' + href + ')');
        } else {
          for (const child of Array.from(n.childNodes)) walk(child);
        }
        return;
      }

      if (tag === 'STRONG' || tag === 'B') {
        append('**');
        for (const child of Array.from(n.childNodes)) walk(child);
        append('**');
        return;
      }

      if (tag === 'EM' || tag === 'I') {
        append('*');
        for (const child of Array.from(n.childNodes)) walk(child);
        append('*');
        return;
      }

      if (tag === 'BR') {
        append('\n');
        return;
      }

      if (tag === 'PRE') {
        const t = normalizeText(n.innerText || n.textContent || '');
        if (t) append('\n```\n' + t + '\n```\n');
        return;
      }

      if (/^H[1-6]$/.test(tag)) append('\n## ');
      else if (tag === 'LI') append('\n• ');
      else if (tag === 'BLOCKQUOTE') append('\n> ');

      for (const child of Array.from(n.childNodes)) walk(child);
      if (BLOCKS.has(tag)) append('\n');
    }

    walk(root);
    let text = normalizeText(out);
    if (!text) text = normalizeText(root.innerText || root.textContent || '');
    return text;
  }

  function compactSummary(fullText) {
    if (!fullText) return [];

    let head = fullText;
    const detailIndex = head.indexOf('자세히 보기');
    if (detailIndex > 0) head = head.slice(0, detailIndex);

    head = normalizeText(head)
      .replace(/^(오전|오후)\s*\d{1,2}:\d{2}\s*/u, '')
      .trim();

    let lines = head.split(/\n+/u).map(x => x.trim()).filter(Boolean);

    if (lines.length < 5) {
      const markerRe = /(?:^|\s)((?:\p{Extended_Pictographic}|\p{Emoji_Presentation}|[\u25B6\u25B8\u25CF\u25A0\u25C6])(?:\uFE0E|\uFE0F)?)(?=\s)/gu;
      const starts = [];
      let m;
      while ((m = markerRe.exec(head)) !== null) {
        const start = m.index + m[0].length - m[1].length;
        if (!starts.includes(start)) starts.push(start);
      }

      if (starts.length >= 2) {
        const chunks = [];
        for (let i = 0; i < starts.length; i++) {
          const end = (i + 1 < starts.length) ? starts[i + 1] : head.length;
          const chunk = head.slice(starts[i], end).trim();
          if (chunk) chunks.push(chunk);
        }
        if (chunks.length > lines.length) lines = chunks;
      }
    }

    return lines
      .map(x => x
        .replace(/\[([^\]]+)\]\(https?:\/\/[^\)]+\)/gu, '$1')
        .replace(/\*\*([^*]+)\*\*/gu, '$1')
        .replace(/\*([^*]+)\*/gu, '$1')
        .replace(/^[•\-]\s*/u, '')
        .trim())
      .filter(x => x && x !== '[상태판]')
      .slice(0, 5);
  }

  function messageIdentity(node,text) {
    let host=node;
    try { host=node.closest('[data-message-id]') || node; } catch(e) {}
    let messageId='';
    try { messageId=host.getAttribute('data-message-id') || node.getAttribute('data-message-id') || ''; } catch(e) {}
    if (!messageId) {
      try { const x=node.querySelector('[data-message-id]'); if(x) messageId=x.getAttribute('data-message-id') || ''; } catch(e) {}
    }
    let timestamp='';
    try { const t=host.querySelector('time[datetime],time'); if(t) timestamp=t.getAttribute('datetime') || t.dateTime || ''; } catch(e) {}
    const conversationId=location.pathname || '/';
    const eventKey=messageId ? ('message|'+conversationId+'|'+messageId) :
      (timestamp ? ('time|'+conversationId+'|'+timestamp+'|'+text) : ('content|'+conversationId+'|'+text));
    return {messageId:messageId,conversationId:conversationId,messageTimestamp:timestamp,eventKey:eventKey};
  }

  function latestPayload() {
    let nodes = Array.from(document.querySelectorAll('[data-message-author-role="assistant"]'));
    if (!nodes.length) {
      nodes = Array.from(document.querySelectorAll('article')).filter(n => {
        const t = (n.innerText || '').trim();
        return t.length > 0;
      });
    }
    if (!nodes.length) return { text: '', summary: [] };

    const node=nodes[nodes.length - 1];
    const text = structuredText(node);
    const id=messageIdentity(node,text);
    return { text, summary: compactSummary(text), messageId:id.messageId, conversationId:id.conversationId, messageTimestamp:id.messageTimestamp, eventKey:id.eventKey };
  }

  function generationBusy() {
    return !!document.querySelector(
      'button[data-testid="stop-button"], button[aria-label*="Stop"], button[aria-label*="중지"]'
    );
  }

  let last = '';
  let timer = null;
  let stableTimer = null;

  function schedule() {
    clearTimeout(timer);
    timer = setTimeout(() => {
      if (generationBusy()) { schedule(); return; }

      const first = latestPayload();
      if (!first.text || first.eventKey === last) return;

      clearTimeout(stableTimer);
      stableTimer = setTimeout(() => {
        if (generationBusy()) { schedule(); return; }

        const second = latestPayload();
        if (!second.text || second.text !== first.text || second.eventKey !== first.eventKey || second.eventKey === last) {
          schedule();
          return;
        }

        last = second.eventKey;
        try {
          window.chrome.webview.postMessage(JSON.stringify({
            type: 'latest',
            text: second.text,
            summary: second.summary,
            url: location.href,
            at: new Date().toISOString(),
            messageId: second.messageId,
            conversationId: second.conversationId,
            messageTimestamp: second.messageTimestamp,
            eventKey: second.eventKey
          }));
        } catch(e) {}
      }, 1800);
    }, 500);
  }

  function postHeartbeat(){
    try{window.chrome.webview.postMessage(JSON.stringify({type:'heartbeat',at:new Date().toISOString()}));}catch(e){}
  }
  try{
    if(window.__NONO_WV2_HEARTBEAT_TIMER__)clearInterval(window.__NONO_WV2_HEARTBEAT_TIMER__);
    window.__NONO_WV2_HEARTBEAT_TIMER__=setInterval(postHeartbeat,45000);
    setTimeout(postHeartbeat,800);
  }catch(e){}

  const obs = new MutationObserver(schedule);
  obs.observe(document.documentElement || document, {
    childList: true, subtree: true, characterData: true
  });

  window.__NONO_WV2_OBSERVER_V033__ = obs;
  setTimeout(schedule, 700);
  return 'installed';
})()
'@
}

function Is-ChatGptUrl([string]$Url) {
    if([string]::IsNullOrWhiteSpace($Url)){ return $false }
    return ($Url -match '^https://(www\.)?chatgpt\.com/')
}

function Is-NonoTargetUrl([string]$Url) {
    if(-not (Is-ChatGptUrl $Url)){ return $false }
    $saved=[string]$script:S.NonoUrl
    if([string]::IsNullOrWhiteSpace($saved) -or $saved -eq 'https://chatgpt.com/' -or $saved -eq 'https://www.chatgpt.com/'){
        return $true
    }
    try {
        $a=[uri]$Url
        $b=[uri]$saved
        return (
            $a.Host.Equals($b.Host,[System.StringComparison]::OrdinalIgnoreCase) -and
            $a.AbsolutePath.TrimEnd('/').Equals($b.AbsolutePath.TrimEnd('/'),[System.StringComparison]::OrdinalIgnoreCase)
        )
    } catch { return ($Url -eq $saved) }
}

function Is-AuthUrl([string]$Url) {
    if([string]::IsNullOrWhiteSpace($Url)){ return $false }
    return (
        $Url -match '^https://accounts\.google\.com/' -or
        $Url -match '^https://auth\.openai\.com/' -or
        $Url -match '^https://login\.openai\.com/' -or
        $Url -match '/auth/' -or
        $Url -match '/login'
    )
}


function Remove-NonoBriefingMarker([string]$Text) {
    if($null -eq $Text){ return '' }
    $s=[string]$Text
    # [정기브리핑] remains an internal strong signal, but never needs to be
    # visible in the compact panel, ticker or history title.
    $s=[regex]::Replace($s,'\[\s*정기\s*브리핑\s*\]\s*','',[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    return $s.Trim()
}

function Split-NonoSummaryParts([string]$Text) {
    $result=New-Object System.Collections.Generic.List[string]
    if([string]::IsNullOrWhiteSpace($Text)){ return @() }

    $value=([string]$Text).Replace("`r",'').Trim()
    $rows=@($value -split "`n" | ForEach-Object { ([string]$_).Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })

    # Some older history files can contain multiple DOM rows flattened into one value.
    # StringInfo-based splitting works in Windows PowerShell 5.1 as well and
    # avoids the unsupported \x{...} regex form used by the old hotfix.
    if($rows.Count -le 1){
        $split=@(Split-CompactSummaryByUnicodeSymbol $value)
        if($split.Count -gt $rows.Count){ $rows=$split }
    }

    foreach($row in $rows){
        $s=Remove-NonoBriefingMarker (([string]$row).Trim())
        if([string]::IsNullOrWhiteSpace($s)){ continue }
        if($s -eq '*' -or $s -eq '•*' -or $s -eq '[상태판]'){ continue }
        $s=[regex]::Replace($s,'\s{2,}',' ').Trim()
        if($s.Length -gt 220){ $s=$s.Substring(0,217)+'…' }
        if(-not $result.Contains($s)){ $result.Add($s) }
        if($result.Count -ge 7){ break }
    }
    return $result.ToArray()
}

function Normalize-SummaryLines([object[]]$Summary) {
    $list=New-Object System.Collections.Generic.List[string]
    if($null -eq $Summary){ return @() }

    foreach($item in @($Summary)){
        if($null -eq $item){ continue }
        foreach($s in @(Split-NonoSummaryParts ([string]$item))){
            if(-not $list.Contains([string]$s)){ $list.Add([string]$s) }
            if($list.Count -ge [int]$script:BriefingSummaryPartLimit){ break }
        }
        if($list.Count -ge [int]$script:BriefingSummaryPartLimit){ break }
    }
    return $list.ToArray()
}


function Get-NonoHash([string]$Text) {
    try {
        $sha=[System.Security.Cryptography.SHA256]::Create()
        try {
            $bytes=[System.Text.Encoding]::UTF8.GetBytes([string]$Text)
            $hash=$sha.ComputeHash($bytes)
            return (($hash | ForEach-Object { $_.ToString('x2') }) -join '')
        } finally { $sha.Dispose() }
    } catch { return ([guid]::NewGuid().ToString('N')) }
}

function Get-NonoEventKey([string]$Raw,[string]$MessageId='',[string]$ConversationId='',[string]$MessageTimestamp='') {
    if(-not [string]::IsNullOrWhiteSpace($MessageId)){
        return ('message|'+$ConversationId+'|'+$MessageId)
    }
    if(-not [string]::IsNullOrWhiteSpace($MessageTimestamp)){
        return ('time|'+$ConversationId+'|'+$MessageTimestamp+'|'+(Get-NonoHash $Raw))
    }
    return ('content|'+$ConversationId+'|'+(Get-NonoHash $Raw))
}

function Test-AndRememberNonoEvent([string]$EventKey) {
    if([string]::IsNullOrWhiteSpace($EventKey)){return $false}
    if($script:SeenMessageKeys.Contains($EventKey)){return $false}
    [void]$script:SeenMessageKeys.Add($EventKey)
    $script:SeenMessageOrder.Enqueue($EventKey)
    while($script:SeenMessageOrder.Count -gt 200){
        $old=$script:SeenMessageOrder.Dequeue()
        [void]$script:SeenMessageKeys.Remove($old)
    }
    $script:LastMessageKey=$EventKey
    return $true
}

function Test-NonoLeadingPartMarker([string]$Text) {
    if([string]::IsNullOrWhiteSpace($Text)){ return $false }
    try {
        $s=([string]$Text).Trim()
        $s=[regex]::Replace($s,'^#{1,6}\s*','')
        $s=[regex]::Replace($s,'^[•\-*]\s*','')
        if([string]::IsNullOrWhiteSpace($s)){ return $false }

        $enum=[System.Globalization.StringInfo]::GetTextElementEnumerator($s)
        if(-not $enum.MoveNext()){ return $false }
        $el=[string]$enum.GetTextElement()
        $cp=0
        try { $cp=[char]::ConvertToUtf32($el,0) } catch { if($el.Length -gt 0){$cp=[int][char]$el[0]} }
        $explicit=@(0x25B6,0x25B8,0x25CF,0x25A0,0x25C6)
        return (
            ($cp -ge 0x1F000 -and $cp -le 0x1FAFF) -or
            ($cp -ge 0x2600 -and $cp -le 0x27BF) -or
            ($explicit -contains $cp)
        )
    } catch { return $false }
}

function Test-NonoBriefingContent([string]$Raw,[object[]]$Summary=$null) {
    if([string]::IsNullOrWhiteSpace($Raw)){ return $false }

    # The explicit tag is a strong signal, but it is no longer mandatory.
    if([regex]::IsMatch([string]$Raw,'\[\s*정기\s*브리핑\s*\]',[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)){
        return $true
    }

    # Nono scheduled briefings are 5~7 compact parts led by emoji/U+25xx icons.
    # This structural rule lets recovery work even when the visible [정기브리핑]
    # tag is omitted, while avoiding ordinary short chat replies.
    $pieces=New-Object System.Collections.Generic.List[string]
    foreach($v in @($Summary)){
        if($null -eq $v){continue}
        foreach($x in @(Split-NonoSummaryParts ([string]$v))){
            if(-not [string]::IsNullOrWhiteSpace([string]$x)){ $pieces.Add(([string]$x).Trim()) }
            if($pieces.Count -ge 7){break}
        }
        if($pieces.Count -ge 7){break}
    }

    if($pieces.Count -lt 5){
        $head=[string]$Raw
        $detail=$head.IndexOf('자세히 보기',[System.StringComparison]::OrdinalIgnoreCase)
        if($detail -gt 0){$head=$head.Substring(0,$detail)}
        $pieces.Clear()
        foreach($x in @(Split-NonoSummaryParts $head)){
            if(-not [string]::IsNullOrWhiteSpace([string]$x)){ $pieces.Add(([string]$x).Trim()) }
            if($pieces.Count -ge 7){break}
        }
    }

    $marked=0
    foreach($x in @($pieces.ToArray())){
        if(Test-NonoLeadingPartMarker ([string]$x)){ $marked++ }
    }
    if($pieces.Count -ge 5 -and $marked -ge 5){ return $true }
    return $false
}

function Test-HistoryMatch([string]$Raw,[object[]]$Summary=$null) {
    if(-not [bool]$script:S.HistoryEnabled){ return $false }
    if([string]::IsNullOrWhiteSpace($Raw)){ return $false }

    if(Test-NonoBriefingContent $Raw $Summary){
        return $true
    }

    if([regex]::IsMatch([string]$Raw,'정기\s*브리핑',[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)){
        return $true
    }

    $source=[string]$script:S.AlertKeywords
    if([string]::IsNullOrWhiteSpace($source)){ return $false }
    $keywords=@(
        $source -split '[,;\r\n|]' |
        ForEach-Object { $_.Trim() } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    foreach($k in $keywords){
        if($Raw.IndexOf([string]$k,[System.StringComparison]::OrdinalIgnoreCase) -ge 0){
            return $true
        }
    }
    return $false
}

function Promote-HistoryRecordToManualCurrent([string]$Path) {
    try{
        if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
        $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        if(Test-HistoryRecordRegularBriefing $o){return}
        if($o.PSObject.Properties.Name -contains 'kind'){$o.kind='manual-current'}
        else{$o | Add-Member -NotePropertyName kind -NotePropertyValue 'manual-current'}
        $o | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8
    }catch{Log ('manual-current promotion failed: '+$_.Exception.Message)}
}

function Set-HistoryMainExcluded([string]$Path,[bool]$Excluded) {
    try{
        if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
        $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        if($o.PSObject.Properties.Name -contains 'mainExcluded'){$o.mainExcluded=[bool]$Excluded}
        else{$o | Add-Member -NotePropertyName mainExcluded -NotePropertyValue ([bool]$Excluded)}
        $o | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8
    }catch{Log ('main current exclusion save failed: '+$_.Exception.Message)}
}

function Test-IsMainAnswerExcluded([string]$Raw,[string]$EventId='') {
    try{
        if([string]::IsNullOrWhiteSpace($Raw) -or -not(Test-Path $HistoryDir)){return $false}
        $hash=Get-NonoHash $Raw
        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 80)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $excluded=$false;try{$excluded=[bool]$o.mainExcluded}catch{}
                if(-not $excluded){continue}
                $storedEvent='';try{$storedEvent=[string]$o.eventId}catch{}
                if(-not [string]::IsNullOrWhiteSpace($EventId) -and -not [string]::IsNullOrWhiteSpace($storedEvent)){
                    if([string]::Equals($storedEvent,$EventId,[System.StringComparison]::OrdinalIgnoreCase)){return $true}
                    continue
                }
                $storedHash='';try{$storedHash=[string]$o.hash}catch{}
                if($storedHash -ne $hash){continue}
                $dt=Get-HistoryRecordCapturedAt $o $f.LastWriteTime
                if([Math]::Abs(((Get-Date)-$dt).TotalMinutes) -le 60){return $true}
            }catch{}
        }
    }catch{}
    return $false
}

function Save-CurrentAnswerForHistoryBoard {
    try{
        $raw=[string]$script:MainRawText
        if([string]::IsNullOrWhiteSpace($raw) -or $raw -eq '아직 동기화된 노노 답변이 없습니다.'){return ''}
        $isRegular=Test-NonoBriefingContent $raw $script:MainSummaryLines
        $kind=if($isRegular){'regular-briefing'}else{'manual-current'}
        # Ensure the currently displayed answer exists in HistoryBoard even if the
        # user previously deleted its JSON. This makes status-board hide/delete
        # available for both normal answers and structural regular briefings.
        $captured=[object](Get-Date)
        if(-not [string]::IsNullOrWhiteSpace([string]$script:MainMessageTimestamp)){$captured=[string]$script:MainMessageTimestamp}
        $path=Save-HistoryEntry $raw $script:MainSummaryLines 'HistoryBoard-Current' ([string]$script:S.NonoUrl) $captured ([string]$script:MainMessageId) ([string]$script:MainConversationId) ([string]$script:MainMessageTimestamp) $true $kind
        return [string]$path
    }catch{Log ('current answer history capture failed: '+$_.Exception.Message)}
    return ''
}

function Show-MainPanelFromHistoryRecord([string]$Path) {
    try{
        if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
        $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $raw=[string]$o.raw
        if([string]::IsNullOrWhiteSpace($raw)){return}
        $sum=@($o.summary)
        $script:MainRawText=$raw
        $script:MainSummaryLines=@(Normalize-SummaryLines $sum)
        try{$script:MainMessageId=[string]$o.messageId}catch{$script:MainMessageId=''}
        try{$script:MainConversationId=[string]$o.conversationId}catch{$script:MainConversationId=''}
        try{$script:MainMessageTimestamp=[string]$o.messageTimestamp}catch{$script:MainMessageTimestamp=''}
        try{$script:MainEventId=[string]$o.eventId}catch{$script:MainEventId=''}
        $t=Current-Theme
        Set-MainSummaryHtml $Body $script:MainRawText ([string]$script:S.FontName) ([double]$script:S.FontSize) $t.Back $t.Text $script:MainSummaryLines
    }catch{Log ('main history restore failed: '+$_.Exception.Message)}
}

function Save-HistoryEntry([string]$Raw,[object[]]$Summary,[string]$Source,[string]$SourceUrl,[object]$CapturedAt=$null,[string]$MessageId='',[string]$ConversationId='',[string]$MessageTimestamp='',[bool]$Force=$false,[string]$KindOverride='') {
    try {
        if(-not $Force -and -not (Test-HistoryMatch $Raw $Summary)){ return $null }
        New-Item -ItemType Directory -Path $HistoryDir -Force | Out-Null

        $hash=Get-NonoHash $Raw
        $eventKey=Get-NonoEventKey $Raw $MessageId $ConversationId $MessageTimestamp
        $eventId=Get-NonoHash $eventKey
        $short=$eventId.Substring(0,12)
        $dupe=Get-ChildItem $HistoryDir -Filter ('*_' + $short + '.json') -ErrorAction SilentlyContinue | Select-Object -First 1
        if($null -ne $dupe){
            if($Force -and $KindOverride -eq 'manual-current'){ Promote-HistoryRecordToManualCurrent $dupe.FullName }
            return $dupe.FullName
        }

        $sum=@(Normalize-SummaryLines $Summary)
        if($sum.Count -eq 0){ $sum=@(Get-MainSummaryLines $Raw) }

        $title=''
        if($sum.Count -gt 0){ $title=[string]$sum[0] }
        if([string]::IsNullOrWhiteSpace($title)){
            $first=@($Raw -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -First 1)
            if($first.Count -gt 0){ $title=[string]$first[0] }
        }
        $title=Remove-NonoBriefingMarker ($title.Trim())
        if($title.Length -gt 100){ $title=$title.Substring(0,97)+'…' }

        $now=Get-Date
        try {
            if($null -ne $CapturedAt -and -not [string]::IsNullOrWhiteSpace([string]$CapturedAt)){
                $parsed=Convert-NonoHistoryDate $CapturedAt $now
                if($parsed -gt [datetime]'2000-01-01'){ $now=$parsed }
            }
        } catch {}

        # Cross-path dedupe: live observer/watchdog and history recovery can see the
        # same assistant message with different identity richness.  A matching raw
        # hash captured within two minutes is the same briefing for persistence
        # purposes even if one path had data-message-id and the other did not.
        foreach($existing in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 120)){
            try{
                $eo=Get-Content -LiteralPath $existing.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if([string]$eo.hash -ne [string]$hash){ continue }
                $edt=Get-HistoryRecordCapturedAt $eo $existing.LastWriteTime
                if([Math]::Abs(($now-$edt).TotalSeconds) -le 120){
                    Log ('history duplicate suppressed cross-path: ' + $existing.Name)
                    if($Force -and $KindOverride -eq 'manual-current'){ Promote-HistoryRecordToManualCurrent $existing.FullName }
                    return $existing.FullName
                }
            }catch{}
        }

        $file=Join-Path $HistoryDir ($now.ToString('yyyyMMdd-HHmmss') + '_' + $short + '.json')
        $kind=if(-not [string]::IsNullOrWhiteSpace($KindOverride)){$KindOverride}elseif(Test-NonoBriefingContent $Raw $sum){'regular-briefing'}else{'keyword-alert'}

        [ordered]@{
            capturedAt=$now.ToString('o')
            kind=$kind
            title=$title
            summary=$sum
            raw=[string]$Raw
            source=[string]$Source
            sourceUrl=[string]$SourceUrl
            hash=$hash
            eventId=$eventId
            messageId=[string]$MessageId
            conversationId=[string]$ConversationId
            messageTimestamp=[string]$MessageTimestamp
        } | ConvertTo-Json -Depth 6 | Set-Content -Path $file -Encoding UTF8

        $all=@(Get-ChildItem $HistoryDir -Filter '*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
        if($all.Count -gt 500){
            $all | Select-Object -Skip 500 | Remove-Item -Force -ErrorAction SilentlyContinue
        }
        $script:TickerDirty=$true
        $script:LastBriefingSavedAt=Get-Date
        Log ("history saved: " + $title)
        try{[void](Invoke-HistoryRetentionCleanup)}catch{}
        return $file
    } catch {
        Log ("history save failed: " + $_.Exception.Message)
    }
}

function Test-NonoTrayNotificationState {
    # "Tray state" means the main status board is hidden.  The floating/docked
    # ticker is the compact tray companion and MUST NOT suppress notifications.
    # Alerts are suppressed only while the full main board is visible.
    $mainVisible=$false
    try{$mainVisible=($null -ne $Form -and -not $Form.IsDisposed -and $Form.Visible)}catch{}
    return (-not $mainVisible)
}

function Accept-NonoRaw([string]$Raw,[string]$SourceUrl,[bool]$AllowNotify=$true,[string]$Source='WebView2',[object[]]$Summary=$null,[bool]$PersistSettings=$true,[string]$MessageId='',[string]$ConversationId='',[string]$MessageTimestamp='') {
    if([string]::IsNullOrWhiteSpace($Raw)){ return }
    $newRaw = [string]$Raw
    $eventKey=Get-NonoEventKey $newRaw $MessageId $ConversationId $MessageTimestamp
    $eventId=Get-NonoHash $eventKey
    $mainExcluded=Test-IsMainAnswerExcluded $newRaw $eventId

    $script:MainRawText = $newRaw

    if($null -ne $Summary){
        $cleanSummary=@(Normalize-SummaryLines $Summary)
        if($cleanSummary.Count -gt 0){
            $script:MainSummaryLines=@($cleanSummary)
            try {
                $script:MainSummaryLines |
                    ConvertTo-Json -Compress |
                    Set-Content -Path $WebView2SummaryPath -Encoding UTF8
            } catch {}
            Log ("summary array received source=" + $Source + " summaryCount=" + $script:MainSummaryLines.Count)
        } else {
            Log ("summary array empty source=" + $Source)
        }
    }

    if($mainExcluded){
        Log ('main answer suppressed by manual history choice event=' + $eventId)
        try{Sync-MainPanelToLatestActiveBriefing}catch{}
    }else{
        $script:MainMessageId=[string]$MessageId
        $script:MainConversationId=[string]$ConversationId
        $script:MainMessageTimestamp=[string]$MessageTimestamp
        $script:MainEventId=[string]$eventId
        try {
            $t = Current-Theme
            Set-MainSummaryHtml $Body $newRaw ([string]$script:S.FontName) ([double]$script:S.FontSize) $t.Back $t.Text $script:MainSummaryLines
        } catch {}
    }

    if(-not [string]::IsNullOrWhiteSpace($SourceUrl) -and (Is-ChatGptUrl $SourceUrl)){
        $savedNow=[string]$script:S.NonoUrl
        if([string]::IsNullOrWhiteSpace($savedNow) -or $savedNow -eq 'https://chatgpt.com/' -or $savedNow -eq 'https://www.chatgpt.com/'){
            $script:S.NonoUrl = [string]$SourceUrl
        }
    }

    $isActuallyNew=Test-AndRememberNonoEvent $eventKey

    if($isActuallyNew){
        $script:LastAcceptedAt=Get-Date
        try { Set-Content -Path $WebView2LatestPath -Value $newRaw -Encoding UTF8 } catch {}

        $savedHistoryPath=''
        if($AllowNotify){
            $savedHistoryPath=[string](Save-HistoryEntry $newRaw $script:MainSummaryLines $Source $SourceUrl $MessageTimestamp $MessageId $ConversationId $MessageTimestamp)
            if(-not [string]::IsNullOrWhiteSpace($savedHistoryPath) -and (Test-NonoBriefingContent $newRaw $script:MainSummaryLines)){
                try{ Refresh-TickersAfterLiveBriefing }catch{ Log ('live briefing ticker refresh failed: '+$_.Exception.Message) }
            }
        }

        if($AllowNotify -and $script:StartupComplete){
            if(Test-NonoTrayNotificationState){
                Show-NewAnswerNotification $newRaw
            }else{
                Log 'notification suppressed: main status board is visible'
            }
        }

        if($AllowNotify){ Set-Unread $true }
        $script:LastRaw = $newRaw
        Log ("new Nono answer source=" + $Source + " length=" + $newRaw.Length + " notify=" + $AllowNotify + " event=" + $eventKey)
    }

    if($PersistSettings){
        try { Save-Settings } catch { Log ("settings persist skipped: " + $_.Exception.Message) }
    }
}

function Stop-WebViewObserverInstallTimer {
    try {
        if($null -ne $script:WebViewObserverInstallTimer){
            $script:WebViewObserverInstallTimer.Stop()
            $script:WebViewObserverInstallTimer.Dispose()
            $script:WebViewObserverInstallTimer=$null
        }
    } catch {}
}

function Install-WebViewObserver {
    try {
        if(-not $script:WebView2Ready -or $null -eq $script:WebView -or $null -eq $script:WebView.CoreWebView2){ return }

        # Do not synchronously wait for ExecuteScriptAsync inside NavigationCompleted.
        # Some WebView2 builds do not complete that Task until the event handler returns.
        Stop-WebViewObserverInstallTimer

        $timer=New-Object System.Windows.Forms.Timer
        $timer.Interval=350
        $script:WebViewObserverInstallTimer=$timer

        $timer.Add_Tick({
            param($sender,$e)
            try {
                Stop-WebViewObserverInstallTimer

                if(-not $script:WebView2Ready -or $null -eq $script:WebView -or $null -eq $script:WebView.CoreWebView2){
                    return
                }

                $js=Get-WebViewObserverScript
                $task=$script:WebView.CoreWebView2.ExecuteScriptAsync($js)

                # Dispatch only. The observer script is syntax-checked at build time
                # and returns immediately; live messages prove successful execution.
                $script:WebViewObserverInstalled=$true
                Log 'WebView2 observer install dispatched (non-blocking)'
            } catch {
                $script:WebViewObserverInstalled=$false
                Log ("WebView2 observer dispatch failed: " + $_.Exception.ToString())
            }
        })

        $timer.Start()
    } catch {
        $script:WebViewObserverInstalled=$false
        Log ("WebView2 observer schedule failed: " + $_.Exception.ToString())
    }
}

function Read-WebViewLatest([bool]$AllowNotify=$false,[int]$TimeoutMs=15000) {
    try {
        if(-not $script:WebView2Ready -or $null -eq $script:WebView.CoreWebView2){ return $false }
        $task = $script:WebView.CoreWebView2.ExecuteScriptAsync((Get-WebViewExtractScript))
        $json = Wait-AsyncTask $task ([Math]::Max(1500,$TimeoutMs))
        $payload = $json | ConvertFrom-Json
        if($null -eq $payload){ return $false }

        $text=[string]$payload.text
        if([string]::IsNullOrWhiteSpace($text)){ return $false }

        $summary=@()
        try { $summary=@($payload.summary) } catch {}
        Log ("WebView2 manual payload summaryCount=" + $summary.Count + " textLength=" + $text.Length)

        $u=''
        try { $u=[string]$script:WebView.Source.AbsoluteUri } catch {}
        Accept-NonoRaw $text $u $AllowNotify 'WebView2-manual' $summary $true ([string]$payload.messageId) ([string]$payload.conversationId) ([string]$payload.messageTimestamp)
        return $true
    } catch {
        Log ("WebView2 manual read failed: " + $_.Exception.ToString())
        return $false
    }
}


function Stop-WebViewBaselineRetry {
    try {
        if($null -ne $script:WebViewBaselineTimer){
            $script:WebViewBaselineTimer.Stop()
            $script:WebViewBaselineTimer.Dispose()
            $script:WebViewBaselineTimer=$null
        }
    } catch {}
}

function Start-WebViewBaselineRetry {
    Stop-WebViewBaselineRetry
    $script:WebViewBaselineAttempts=0

    # Dynamic ChatGPT pages can finish NavigationCompleted before the
    # conversation DOM is actually populated. Retry for ~18 seconds.
    $timer=New-Object System.Windows.Forms.Timer
    $timer.Interval=1000
    $script:WebViewBaselineTimer=$timer

    $timer.Add_Tick({
        try {
            if($script:WebView2BaselineReady){
                Stop-WebViewBaselineRetry
                return
            }

            if(-not $script:WebView2Connected){
                return
            }

            $script:WebViewBaselineAttempts++
            $got=Read-WebViewLatest $false

            if($got){
                $script:WebView2BaselineReady=$true
                Set-Unread $false
                Log ("WebView2 baseline captured by retry attempt=" + $script:WebViewBaselineAttempts)
                Stop-WebViewBaselineRetry
                return
            }

            if($script:WebViewBaselineAttempts -ge 18){
                Log 'WebView2 baseline retry timed out after 18 attempts'
                Stop-WebViewBaselineRetry
            }
        } catch {
            Log ("WebView2 baseline retry failed: " + $_.Exception.Message)
        }
    })

    # Also make one immediate attempt, then let the timer handle delayed DOM.
    try {
        if(Read-WebViewLatest $false){
            $script:WebView2BaselineReady=$true
            Set-Unread $false
            Log 'WebView2 baseline captured immediately'
            Stop-WebViewBaselineRetry
            return
        }
    } catch {}

    $timer.Start()
}

function Show-InternalBrowser {
    try {
        if($null -eq $script:BrowserForm -or $script:BrowserForm.IsDisposed){
            if(-not $script:WebViewInitStarted){
                Initialize-WebView2Bridge $true
                return
            }
            [System.Windows.Forms.MessageBox]::Show(
                "내부 WebView2 브라우저가 준비되지 않았습니다.`r`n`r`n로그:`r`n$LogPath",
                '노노 내부 브라우저'
            ) | Out-Null
            return
        }
        if(-not $script:BrowserForm.Visible){ $script:BrowserForm.Show() }
        $script:BrowserForm.WindowState=[System.Windows.Forms.FormWindowState]::Normal
        $script:BrowserForm.ShowInTaskbar=$true
        $script:BrowserForm.Activate()
    } catch {
        Log ("show internal browser failed: " + $_.Exception.Message)
    }
}

function Hide-InternalBrowser {
    try {
        if($null -ne $script:BrowserForm -and -not $script:BrowserForm.IsDisposed){
            try {
                if($script:WebView2Ready -and $null -ne $script:WebView.CoreWebView2){
                    $current=''
                    try { $current=[string]$script:WebView.Source.AbsoluteUri } catch {}
                    if(-not (Is-NonoTargetUrl $current)){
                        $target=[string]$script:S.NonoUrl
                        if(-not [string]::IsNullOrWhiteSpace($target)){
                            $script:WebView.CoreWebView2.Navigate($target)
                        }
                    }
                }
            } catch {}
            $script:BrowserForm.ShowInTaskbar=$false
            $script:BrowserForm.Hide()
        }
    } catch {}
}


function Set-InternalBrowserStatus([string]$Text,[System.Drawing.Color]$Color) {
    try {
        $lbl=$script:BrowserStatusLabel
        if($null -eq $lbl){ return }
        if($lbl.IsDisposed){ return }
        if(-not ($lbl -is [System.Windows.Forms.Label])){ return }
        $lbl.Text=[string]$Text
        $lbl.ForeColor=$Color
    } catch {
        Log ("internal browser status UI skipped: " + $_.Exception.Message)
    }
}

function Initialize-WebView2Bridge([bool]$ShowWindow=$false) {
    if($script:WebViewInitStarted){
        if($ShowWindow -and $null -ne $script:BrowserForm -and -not $script:BrowserForm.IsDisposed){
            if(-not $script:BrowserForm.Visible){ $script:BrowserForm.Show() }
            $script:BrowserForm.ShowInTaskbar=$true
            $script:BrowserForm.Activate()
        }
        return
    }
    $script:WebViewInitStarted=$true

    try {
        $coreDll = Join-Path $WebView2Dir 'Microsoft.Web.WebView2.Core.dll'
        $formsDll = Join-Path $WebView2Dir 'Microsoft.Web.WebView2.WinForms.dll'
        $loaderDll = Join-Path $WebView2Dir 'WebView2Loader.dll'
        foreach($p in @($coreDll,$formsDll,$loaderDll)){
            if(-not (Test-Path $p)){ throw "WebView2 구성 파일 없음: $p" }
        }

        $env:PATH = "$WebView2Dir;$env:PATH"
        Add-Type -Path $coreDll
        Add-Type -Path $formsDll
        $script:WebView2Available=$true

        New-Item -ItemType Directory -Path $WebView2ProfileDir -Force | Out-Null

        $bf = New-Object System.Windows.Forms.Form
        $bf.Text='노노 내부 브라우저'
        try{$bfIconPath=Join-Path $PSScriptRoot 'nono.ico';if(Test-Path $bfIconPath){$bf.Icon=New-Object System.Drawing.Icon($bfIconPath)}}catch{}
        $bf.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterScreen
        $bf.Size=New-Object System.Drawing.Size(1160,790)
        $bf.MinimumSize=New-Object System.Drawing.Size(860,600)
        $bf.Font=Safe-Font 'Malgun Gothic' 9
        $bf.ShowInTaskbar=$false

        $br = New-Object System.Windows.Forms.TableLayoutPanel
        $br.Dock=[System.Windows.Forms.DockStyle]::Fill
        $br.RowCount=2
        $br.ColumnCount=1
        [void]$br.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,45)))
        [void]$br.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
        $bf.Controls.Add($br)

        $bar = New-Object System.Windows.Forms.FlowLayoutPanel
        $bar.Dock=[System.Windows.Forms.DockStyle]::Fill
        $bar.WrapContents=$false
        $bar.Padding=New-Object System.Windows.Forms.Padding(7,6,7,4)
        $br.Controls.Add($bar,0,0)

        $bStatus=New-Object System.Windows.Forms.Label
        $bStatus.Text='● 준비 중'
        $bStatus.AutoSize=$true
        $bStatus.Padding=New-Object System.Windows.Forms.Padding(0,7,12,0)
        $bar.Controls.Add($bStatus)
        $script:BrowserStatusLabel=$bStatus

        $bHome=New-Object System.Windows.Forms.Button
        $bHome.Text='ChatGPT 홈'; $bHome.AutoSize=$true
        $bar.Controls.Add($bHome)

        $bSaved=New-Object System.Windows.Forms.Button
        $bSaved.Text='노노 URL 열기'; $bSaved.AutoSize=$true
        $bar.Controls.Add($bSaved)

        $bSave=New-Object System.Windows.Forms.Button
        $bSave.Text='현재 주소를 노노 URL로 저장'; $bSave.AutoSize=$true
        $bar.Controls.Add($bSave)

        $bRead=New-Object System.Windows.Forms.Button
        $bRead.Text='최신 답변 읽기'; $bRead.AutoSize=$true
        $bar.Controls.Add($bRead)

        $bOffice=New-Object System.Windows.Forms.Button
        $bOffice.Text='어제 테스트판 로그인'; $bOffice.AutoSize=$true
        $bar.Controls.Add($bOffice)

        $bHide=New-Object System.Windows.Forms.Button
        $bHide.Text='숨기기'; $bHide.AutoSize=$true
        $bar.Controls.Add($bHide)

        $wv = New-Object Microsoft.Web.WebView2.WinForms.WebView2
        $wv.Dock=[System.Windows.Forms.DockStyle]::Fill
        $br.Controls.Add($wv,0,1)

        $script:BrowserForm=$bf
        $script:WebView=$wv

        $bf.Add_FormClosing({
            param($sender,$e)
            if(-not $script:ReallyExit){
                $e.Cancel=$true
                Hide-InternalBrowser
            }
        })

        $bHome.Add_Click({ try { $script:WebView.CoreWebView2.Navigate('https://chatgpt.com/') } catch {} })
        $bSaved.Add_Click({
            try {
                $u=[string]$script:S.NonoUrl
                if([string]::IsNullOrWhiteSpace($u)){ $u='https://chatgpt.com/' }
                $script:WebView.CoreWebView2.Navigate($u)
            } catch {}
        })
        $bSave.Add_Click({
            try {
                $u=[string]$script:WebView.Source.AbsoluteUri
                if(-not (Is-ChatGptUrl $u)){
                    [System.Windows.Forms.MessageBox]::Show('노노 대화 페이지에서 저장해 주세요.','노노 URL 저장') | Out-Null
                    return
                }
                $script:S.NonoUrl=$u
                Save-Settings
                [System.Windows.Forms.MessageBox]::Show("노노 URL을 저장했습니다.`r`n`r`n$u",'노노 URL 저장') | Out-Null
            } catch {}
        })
        $bRead.Add_Click({ [void](Read-WebViewLatest $false) })
        $bOffice.Add_Click({ Start-WebView2LoginHelper })
        $bHide.Add_Click({ Hide-InternalBrowser })

        $runtime=[Microsoft.Web.WebView2.Core.CoreWebView2Environment]::GetAvailableBrowserVersionString()
        if([string]::IsNullOrWhiteSpace([string]$runtime)){ throw 'Microsoft Edge WebView2 Runtime을 찾지 못했습니다.' }
        Log ("WebView2 runtime=" + $runtime)

        $envTask=[Microsoft.Web.WebView2.Core.CoreWebView2Environment]::CreateAsync($null,$WebView2ProfileDir)
        $wvEnv=Wait-AsyncTask $envTask 30000
        $ensureTask=$wv.EnsureCoreWebView2Async($wvEnv)
        Wait-AsyncTask $ensureTask 30000 | Out-Null

        $wv.CoreWebView2.Settings.AreDevToolsEnabled=$false
        $wv.CoreWebView2.Settings.AreDefaultContextMenusEnabled=$true
        $wv.CoreWebView2.Settings.IsStatusBarEnabled=$true

        $wv.CoreWebView2.add_WebMessageReceived({
            param($sender,$e)
            try {
                $raw=$e.TryGetWebMessageAsString()
                if([string]::IsNullOrWhiteSpace($raw)){ return }
                $msg=$raw | ConvertFrom-Json
                if([string]$msg.type -eq 'heartbeat'){
                    $script:WebViewObserverHeartbeatAt=Get-Date
                    return
                }
                if([string]$msg.type -eq 'latest' -and -not [string]::IsNullOrWhiteSpace([string]$msg.text)){
                    $script:WebViewLastObserverAt=Get-Date
                    $script:WebViewObserverHeartbeatAt=Get-Date
                    $allow=$script:WebView2BaselineReady
                    $summary=@()
                    try { $summary=@($msg.summary) } catch {}
                    Log ("WebView2 auto payload summaryCount=" + $summary.Count + " textLength=" + ([string]$msg.text).Length)
                    Accept-NonoRaw ([string]$msg.text) ([string]$msg.url) $allow 'WebView2-auto' $summary $true ([string]$msg.messageId) ([string]$msg.conversationId) ([string]$msg.messageTimestamp)
                    if(-not $script:WebView2BaselineReady){
                        $script:WebView2BaselineReady=$true
                        Set-Unread $false
                        Stop-WebViewBaselineRetry
                        Log 'WebView2 baseline captured; startup notification suppressed'
                    }
                }
            } catch { Log ("WebView2 message failed: " + $_.Exception.ToString()) }
        })

        $wv.CoreWebView2.add_NewWindowRequested({
            param($sender,$e)
            try {
                $u=[string]$e.Uri
                if([string]::IsNullOrWhiteSpace($u)){ return }

                if(
                    $u -match '^https://accounts\.google\.com/' -or
                    $u -match '^https://([^.]+\.)?google\.com/' -or
                    $u -match '^https://auth\.openai\.com/' -or
                    $u -match '^https://login\.openai\.com/' -or
                    $u -match '^https://(www\.)?chatgpt\.com/' -or
                    $u -match '^https://([^.]+\.)?openai\.com/'
                ){
                    $e.Handled=$true
                    $script:WebView.CoreWebView2.Navigate($u)
                    Log ("OAuth popup redirected into same WebView2: " + $u)
                    return
                }

                if($u -match '^https?://'){
                    $e.Handled=$true
                    try { Start-Process $u } catch {}
                }
            } catch {
                Log ("WebView2 NewWindowRequested failed: " + $_.Exception.Message)
            }
        })

        $wv.CoreWebView2.add_NavigationStarting({
            param($sender,$e)
            try {
                $u=[string]$e.Uri
                if([string]::IsNullOrWhiteSpace($u)){ return }
                if(Is-ChatGptUrl $u -or Is-AuthUrl $u -or $u -match '^https://([^.]+\.)?openai\.com/'){
                    return
                }
                if($u -match '^https?://'){
                    $e.Cancel=$true
                    try { Start-Process $u } catch {}
                    Log ("external link opened outside internal browser: " + $u)
                }
            } catch { Log ("WebView2 navigation guard failed: " + $_.Exception.Message) }
        })

        $wv.add_SourceChanged({
            try {
                $u=[string]$script:WebView.Source.AbsoluteUri
                $script:WebView2LastUrl=$u
                if(Is-AuthUrl $u){
                    $script:WebView2AuthRequired=$true
                    $script:WebView2Connected=$false
                    Set-InternalBrowserStatus '● 로그인 필요' ([System.Drawing.Color]::DarkOrange)
                    if(-not $script:BrowserForm.Visible){
                        $script:BrowserForm.ShowInTaskbar=$true
                        $script:BrowserForm.Show()
                        $script:BrowserForm.Activate()
                    }
                }
            } catch {}
        })

        $wv.add_NavigationCompleted({
            param($sender,$e)
            try {
                $u=[string]$script:WebView.Source.AbsoluteUri
                $script:WebView2LastUrl=$u
                if($e.IsSuccess -and (Is-NonoTargetUrl $u)){
                    $script:WebView2Connected=$true
                    $script:WebView2AuthRequired=$false

                    # Core sync logic first. UI status must never be able to block it.
                    Log ("WebView2 target navigation matched: " + $u)
                    Install-WebViewObserver
                    if(-not $script:WebView2BaselineReady){
                        Start-WebViewBaselineRetry
                    }

                    Set-InternalBrowserStatus '● 노노 연결됨' ([System.Drawing.Color]::DarkGreen)
                } elseif(Is-AuthUrl $u){
                    $script:WebView2Connected=$false
                    $script:WebView2AuthRequired=$true
                } elseif($e.IsSuccess -and (Is-ChatGptUrl $u)){
                    $script:WebView2Connected=$false
                    Set-InternalBrowserStatus '● 다른 ChatGPT 페이지 — 노노 URL 열기 필요' ([System.Drawing.Color]::DarkOrange)
                } else {
                    $script:WebView2Connected=$false
                    Set-InternalBrowserStatus '● 페이지 확인 중' ([System.Drawing.Color]::DarkOrange)
                }
                Update-Connection
            } catch { Log ("WebView2 navigation event failed: " + $_.Exception.ToString()) }
        })

        $script:WebView2Ready=$true
        $startUrl=[string]$script:S.NonoUrl
        if([string]::IsNullOrWhiteSpace($startUrl)){ $startUrl='https://chatgpt.com/' }
        $wv.CoreWebView2.Navigate($startUrl)

        if($ShowWindow){
            $bf.ShowInTaskbar=$true
            $bf.Show()
            $bf.Activate()
        }
        Log 'WebView2 bridge initialized'
    } catch {
        $script:WebView2Available=$false
        $script:WebView2Ready=$false
        $script:WebView2Connected=$false
        Log ("WebView2 bridge init failed: " + $_.Exception.ToString())
        if($ShowWindow){
            [System.Windows.Forms.MessageBox]::Show(
                "내부 브라우저 초기화에 실패했습니다.`r`n`r`n" + $_.Exception.Message +
                "`r`n`r`n기존 Chrome 백업 방식은 계속 사용할 수 있습니다.",
                '노노 WebView2 오류'
            ) | Out-Null
        }
    }
}

$Themes = @{
    Dark   = @{ Back='#1D2028'; Head='#232731'; Foot='#171A21'; Text='#E8EAF0'; Muted='#9BA4B3'; Accent='#7C4DFF'; Button='#2B303B'; Border='#3B4250'; Success='#81C784' }
    Light  = @{ Back='#F4F6FA'; Head='#FFFFFF'; Foot='#E9EDF4'; Text='#1D2430'; Muted='#667085'; Accent='#5B5BD6'; Button='#FFFFFF'; Border='#C9D0DB'; Success='#2E8B57' }
    Navy   = @{ Back='#101827'; Head='#172136'; Foot='#0C1422'; Text='#EAF1FF'; Muted='#95A4C0'; Accent='#4D8DFF'; Button='#1D2A44'; Border='#31415F'; Success='#7AD7A5' }
    Forest = @{ Back='#14231D'; Head='#1C3028'; Foot='#0E1A15'; Text='#E7F2EC'; Muted='#9BB2A6'; Accent='#50C878'; Button='#244034'; Border='#355849'; Success='#78E0A0' }
    Wine   = @{ Back='#29191F'; Head='#392029'; Foot='#1F1217'; Text='#F7E9EE'; Muted='#C3A5AF'; Accent='#E05A87'; Button='#482832'; Border='#6A3A49'; Success='#93D7A6' }
    PastelSky = @{ Back='#F4F9FF'; Head='#EAF4FF'; Foot='#E5F0FA'; Text='#243447'; Muted='#6B7C93'; Accent='#6AA9E9'; Button='#FFFFFF'; Border='#C8DBEE'; Success='#4F9D7A' }
    PastelMint = @{ Back='#F3FBF7'; Head='#E8F7F0'; Foot='#E3F2EB'; Text='#253A33'; Muted='#6D8179'; Accent='#63B896'; Button='#FCFFFD'; Border='#C6E2D5'; Success='#3F9B75' }
    PastelLavender = @{ Back='#F8F5FF'; Head='#F0EAFF'; Foot='#EEE8F8'; Text='#342D45'; Muted='#7C728E'; Accent='#9B83D7'; Button='#FFFFFF'; Border='#D8CDEE'; Success='#5B9C78' }
}

$AccentPalette = @{
    Theme='#000000'
    Lavender='#9B83D7'
    Sky='#5C9FE3'
    Mint='#55AD8B'
    Coral='#E97F72'
    Pink='#D96C9D'
}

function C([string]$Hex) {
    return [System.Drawing.ColorTranslator]::FromHtml($Hex)
}

function Safe-Font([string]$Name, [single]$Size, [System.Drawing.FontStyle]$Style = [System.Drawing.FontStyle]::Regular) {
    try {
        $f = New-Object System.Drawing.Font($Name,$Size,$Style)
        if ($null -ne $f) { return $f }
    } catch {}
    return New-Object System.Drawing.Font('Malgun Gothic',$Size,$Style)
}

function Current-Theme {
    $k = [string]$script:S.Theme
    if (-not $Themes.ContainsKey($k)) {
        $k = 'Dark'
        $script:S.Theme = 'Dark'
    }
    return $Themes[$k]
}

function Get-AccentHex {
    $t=Current-Theme
    $key=[string]$script:S.AccentColor
    if([string]::IsNullOrWhiteSpace($key) -or $key -eq 'Theme' -or -not $AccentPalette.ContainsKey($key)){
        return [string]$t.Accent
    }
    return [string]$AccentPalette[$key]
}

function Load-ImageUnlocked([string]$Path) {
    try {
        if(-not (Test-Path $Path)){ return $null }
        $bytes=[System.IO.File]::ReadAllBytes($Path)
        $ms=New-Object System.IO.MemoryStream(,$bytes)
        try {
            $img=[System.Drawing.Image]::FromStream($ms)
            return New-Object System.Drawing.Bitmap($img)
        } finally { $ms.Dispose() }
    } catch { return $null }
}

# ---------------- Form ----------------
$Form = New-Object NonoResponsiveForm
$Form.Text = ''
$Form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
$Form.ShowInTaskbar = $false
$Form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
$Form.MinimumSize = New-Object System.Drawing.Size(300,190)
$Form.TopMost = [bool]$script:S.TopMost
$Form.ResizeBorder = 8

$opacityPct = [Math]::Max(35,[Math]::Min(100,[int]$script:S.Opacity))
$Form.Opacity = [double]$opacityPct / 100.0

$W = [Math]::Max(300,[int]$script:S.Width)
$H = [Math]::Max(190,[int]$script:S.Height)
$Form.ClientSize = New-Object System.Drawing.Size($W,$H)

$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$x = [int]$script:S.X
$y = [int]$script:S.Y
if ($x -lt $wa.Left -or $x -gt ($wa.Right - 100) -or $y -lt $wa.Top -or $y -gt ($wa.Bottom - 100)) {
    $x = [Math]::Max($wa.Left, ($wa.Right - $Form.Width - 18))
    $y = [Math]::Max($wa.Top, ($wa.Bottom - $Form.Height - 18))
}
$Form.Location = New-Object System.Drawing.Point($x,$y)


# Force the WinForms WebBrowser control into IE11 edge mode for this PowerShell
# process. This materially improves Unicode / emoji rendering on Windows 10/11.
try {
    $emuKey = 'HKCU:\Software\Microsoft\Internet Explorer\Main\FeatureControl\FEATURE_BROWSER_EMULATION'
    if(-not (Test-Path $emuKey)){ New-Item $emuKey -Force | Out-Null }
    New-ItemProperty $emuKey -Name 'powershell.exe' -Value 11001 -PropertyType DWord -Force | Out-Null
} catch {}

function Html-Encode([string]$Text) {
    if($null -eq $Text){ return '' }
    return [System.Net.WebUtility]::HtmlEncode([string]$Text)
}

function Css-EncodeFont([string]$Name) {
    if([string]::IsNullOrWhiteSpace($Name)){ return 'Malgun Gothic' }
    return ([string]$Name).Replace('\','\\').Replace("'","\'")
}

function Build-TextHtml(
    [string]$Text,
    [string]$FontName,
    [double]$FontSize,
    [string]$BackColor,
    [string]$TextColor
) {
    $safe = Html-Encode $Text

    # Keep text exactly as Nono produced it. Browser handles Unicode/emoji glyph fallback.
    # Convert simple URL strings to clickable links after HTML encoding.
    $safe = [regex]::Replace(
        $safe,
        '(https?://[^\s&lt;&gt;]+)',
        '<a href="$1">$1</a>'
    )

    $font = Css-EncodeFont $FontName
    $fs = [Math]::Max(8,[Math]::Min(24,[double]$FontSize))

    return @"
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<meta http-equiv="X-UA-Compatible" content="IE=edge">
<style>
html,body {
  margin:0;
  padding:0;
  width:100%;
  height:100%;
  background:$BackColor;
  color:$TextColor;
  overflow:hidden;
}
body {
  font-family:'$font','Segoe UI Emoji','Segoe UI Symbol','Malgun Gothic',sans-serif;
  font-size:${fs}pt;
}
#viewport {
  box-sizing:border-box;
  width:100%;
  height:100%;
  padding:8px 12px 10px 12px;
  overflow-y:auto;
  overflow-x:hidden;
  white-space:pre-wrap;
  word-wrap:break-word;
  line-height:1.45;
}
a { color:inherit; text-decoration:underline; }
</style>
</head>
<body><div id="viewport">$safe</div></body>
</html>
"@
}

function Set-BrowserHtml(
    [System.Windows.Forms.WebBrowser]$Browser,
    [string]$Text,
    [string]$FontName,
    [double]$FontSize,
    [string]$BackColor,
    [string]$TextColor
) {
    try {
        if($null -eq $Browser -or $Browser.IsDisposed){ return }
        $Browser.DocumentText = Build-TextHtml $Text $FontName $FontSize $BackColor $TextColor
    } catch {
        Log ("browser html render failed: " + $_.Exception.Message)
    }
}


function Clean-NonoLine([string]$Line) {
    if($null -eq $Line){ return '' }
    $s=[string]$Line
    $s=$s.Trim()
    $s=$s -replace '^#{1,6}\s*',''
    $s=$s -replace '^[-*]\s+','• '
    return $s.Trim()
}


function Split-CompactSummaryByUnicodeSymbol([string]$Text) {
    $parts=New-Object System.Collections.Generic.List[string]
    if([string]::IsNullOrWhiteSpace($Text)){ return @() }

    try {
        $elements=New-Object System.Collections.Generic.List[string]
        $enum=[System.Globalization.StringInfo]::GetTextElementEnumerator([string]$Text)
        while($enum.MoveNext()){ $elements.Add([string]$enum.GetTextElement()) }

        $buffer=New-Object System.Text.StringBuilder
        $markerSeen=0
        # WebView2 JS explicit marker contract: ▶ ▸ ● ■ ◆
        $explicitMarkers=@(0x25B6,0x25B8,0x25CF,0x25A0,0x25C6)

        for($i=0; $i -lt $elements.Count; $i++){
            $el=[string]$elements[$i]

            $cp=0
            try { $cp=[char]::ConvertToUtf32($el,0) } catch {
                if($el.Length -gt 0){ $cp=[int][char]$el[0] }
            }

            # Broad pictograph/symbol ranges used by emoji and common status icons.
            # Keep the explicit U+25xx markers in sync with the JavaScript
            # markerRe contract used by WebView2 extraction.
            $isPictograph=(
                ($cp -ge 0x1F000 -and $cp -le 0x1FAFF) -or
                ($cp -ge 0x2600 -and $cp -le 0x27BF) -or
                ($explicitMarkers -contains $cp)
            )

            $nextIsSpace=$false
            if($i+1 -lt $elements.Count){
                $next=[string]$elements[$i+1]
                $nextIsSpace=[string]::IsNullOrWhiteSpace($next)
            }

            $bufText=$buffer.ToString()
            $prevIsSpace=($bufText.Length -eq 0 -or [char]::IsWhiteSpace($bufText[$bufText.Length-1]))

            # A row-leading icon normally has whitespace on both sides.
            if($isPictograph -and $prevIsSpace -and $nextIsSpace){
                if($markerSeen -gt 0 -and -not [string]::IsNullOrWhiteSpace($bufText)){
                    $parts.Add($bufText.Trim())
                    [void]$buffer.Clear()
                }
                $markerSeen++
            }

            [void]$buffer.Append($el)
        }

        if($buffer.Length -gt 0){
            $tail=$buffer.ToString().Trim()
            if(-not [string]::IsNullOrWhiteSpace($tail)){ $parts.Add($tail) }
        }
    } catch {
        Log ('unicode summary split failed: ' + $_.Exception.Message)
    }

    return $parts.ToArray()
}

function Get-MainSummaryLines([string]$Raw) {
    $result=New-Object System.Collections.Generic.List[string]
    if([string]::IsNullOrWhiteSpace($Raw)){
        return @('아직 동기화된 노노 답변이 없습니다.')
    }

    $s=[string]$Raw
    $s=$s -replace "`r",' '

    # Only the area before "자세히 보기" belongs in the compact main panel.
    $detailIndex=$s.IndexOf('자세히 보기',[System.StringComparison]::OrdinalIgnoreCase)
    if($detailIndex -gt 0){
        $s=$s.Substring(0,$detailIndex)
    }

    # Remove ChatGPT/UI timestamp prefixes that can leak into copied innerText.
    $s=[regex]::Replace(
        $s,
        '^\s*(오전|오후)\s*\d{1,2}:\d{2}\s*',
        '',
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )

    # ChatGPT sometimes places all five summary rows inside one DOM paragraph.
    # Use a generic Unicode pictograph splitter rather than a fixed emoji list.
    $existingLines=@($s -split "`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if($existingLines.Count -lt 5){
        $genericParts=@(Split-CompactSummaryByUnicodeSymbol $s)
        if($genericParts.Count -gt $existingLines.Count){
            $s=$genericParts -join "`n"
        }
    }

    # Normalize newline/blank-line noise after the forced split.
    $s=$s -replace "`n[ \t]+","`n"
    $s=$s -replace "[ \t]+`n","`n"

    foreach($line in ($s -split "`n")){
        $clean=Remove-NonoBriefingMarker (Clean-NonoLine $line)
        if([string]::IsNullOrWhiteSpace($clean)){ continue }
        if($clean -eq '[상태판]'){ continue }
        if($clean -eq '```'){ continue }
        if($clean.StartsWith('> ')){ $clean=$clean.Substring(2).Trim() }

        $result.Add($clean)
        if($result.Count -ge [int]$script:BriefingSummaryPartLimit){ break }
    }

    # If the DOM gave us one giant line despite all fallbacks, keep the panel
    # compact rather than flooding it with the full answer.
    if($result.Count -eq 1 -and $result[0].Length -gt 180){
        $one=$result[0]
        $result.Clear()
        $result.Add($one.Substring(0,177) + '…')
    }

    if($result.Count -eq 0){ $result.Add('새 노노 메시지가 도착했습니다.') }
    return $result.ToArray()
}

function Linkify-EncodedHtml([string]$Encoded) {
    if([string]::IsNullOrEmpty($Encoded)){ return '' }
    return [regex]::Replace($Encoded,'(https?://[^\s&lt;&gt;]+)','<a href="$1">$1</a>')
}



function Convert-InlineNonoMarkupToHtml([string]$Text) {
    if($null -eq $Text){ return '' }

    # Encode first so arbitrary model text cannot inject HTML.
    $safe=Html-Encode ([string]$Text)
    $links=New-Object System.Collections.Generic.List[string]

    # Protect named links with temporary tokens before applying generic URL linkify.
    $matches=[regex]::Matches($safe,'\[([^\]]+)\]\((https?://[^\s\)]+)\)')
    for($i=$matches.Count-1; $i -ge 0; $i--){
        $m=$matches[$i]
        $label=[string]$m.Groups[1].Value
        $url=[string]$m.Groups[2].Value

        # Inline emphasis can exist inside link labels.
        $label=[regex]::Replace($label,'\*\*(.+?)\*\*','<strong>$1</strong>')
        $label=[regex]::Replace($label,'(?<!\*)\*([^*\r\n]+)\*(?!\*)','<em>$1</em>')

        $token='@@NONO_LINK_' + $links.Count + '@@'
        $links.Add('<a class="source-link" href="' + $url + '">' + $label + '</a>')
        $safe=$safe.Remove($m.Index,$m.Length).Insert($m.Index,$token)
    }

    # Bold / italic.
    $safe=[regex]::Replace($safe,'\*\*(.+?)\*\*','<strong>$1</strong>')
    $safe=[regex]::Replace($safe,'(?<!\*)\*([^*\r\n]+)\*(?!\*)','<em>$1</em>')

    # Bare URLs remain clickable too.
    $safe=Linkify-EncodedHtml $safe

    # Restore named links.
    for($i=0; $i -lt $links.Count; $i++){
        $safe=$safe.Replace('@@NONO_LINK_' + $i + '@@',$links[$i])
    }

    return $safe
}

function Get-MainDetailText([string]$Raw,[object[]]$SummaryLines=$null) {
    if([string]::IsNullOrWhiteSpace($Raw)){ return '' }

    $text=[string]$Raw
    $idx=$text.IndexOf('자세히 보기',[System.StringComparison]::OrdinalIgnoreCase)
    if($idx -ge 0){
        $after=$text.Substring($idx + '자세히 보기'.Length).Trim()
        return $after
    }

    # Fallback for an answer that does not literally contain "자세히 보기":
    # remove up to the five summary rows from the beginning if possible.
    $detail=$text
    foreach($s in @(Normalize-SummaryLines $SummaryLines)){
        if([string]::IsNullOrWhiteSpace($s)){ continue }
        $pos=$detail.IndexOf($s,[System.StringComparison]::Ordinal)
        if($pos -ge 0 -and $pos -lt 120){
            $detail=$detail.Remove($pos,$s.Length).TrimStart()
        }
    }
    return $detail.Trim()
}

function Build-MainDetailFragment([string]$Text) {
    if([string]::IsNullOrWhiteSpace($Text)){
        return '<div class="detail-empty">상세 내용이 없습니다.</div>'
    }

    $parts=New-Object System.Collections.Generic.List[string]
    $inCode=$false
    $codeLines=New-Object System.Collections.Generic.List[string]

    foreach($rawLine in ([string]$Text -split "`r?`n")){
        $line=[string]$rawLine
        $trim=$line.Trim()

        if($trim -eq '```'){
            if($inCode){
                $code=Html-Encode ($codeLines -join "`r`n")
                $parts.Add('<pre class="main-code">' + $code + '</pre>')
                $codeLines.Clear()
                $inCode=$false
            } else {
                $inCode=$true
            }
            continue
        }

        if($inCode){
            $codeLines.Add($line)
            continue
        }

        if([string]::IsNullOrWhiteSpace($trim)){
            $parts.Add('<div class="detail-gap"></div>')
            continue
        }

        if($trim -match '^#{1,6}\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="main-detail-title">' + $safe + '</div>')
            continue
        }

        if($trim -match '^[•*-]\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="main-detail-bullet"><span class="bulletmark">•</span><span>' + $safe + '</span></div>')
            continue
        }

        if($trim -match '^>\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="main-detail-quote">' + $safe + '</div>')
            continue
        }

        $safe=Convert-InlineNonoMarkupToHtml $trim
        $parts.Add('<div class="main-detail-paragraph">' + $safe + '</div>')
    }

    if($inCode -and $codeLines.Count -gt 0){
        $code=Html-Encode ($codeLines -join "`r`n")
        $parts.Add('<pre class="main-code">' + $code + '</pre>')
    }

    return ($parts -join "`r`n")
}

function Build-MainSummaryHtml(
    [string]$Raw,[string]$FontName,[double]$FontSize,[string]$BackColor,[string]$TextColor,[object[]]$SummaryOverride=$null,[bool]$ShowSummary=$true
) {
    $font=Css-EncodeFont $FontName
    $fs=[Math]::Max(8,[Math]::Min(24,[double]$FontSize))
    $scrollTheme=Current-Theme
    $scrollThumb=[string]$scrollTheme.Border
    $scrollMuted=[string]$scrollTheme.Muted

    $displayLines=@()
    $direct=@(Normalize-SummaryLines $SummaryOverride)
    if($direct.Count -gt 0){
        $displayLines=@($direct)
    } else {
        $displayLines=@(Get-MainSummaryLines $Raw)
    }

    $detailText=''
    if($ShowSummary){
        $detailText=Get-MainDetailText $Raw $displayLines
    } else {
        $detailText=[string]$Raw
        $detailText=$detailText -replace '(?m)^\[상태판\]\s*\r?\n?',''
        $detailText=$detailText.Trim()
    }

    # Ordinary one-line/short answer:
    # show the full sentence wrapped instead of clipping it with ellipsis.
    $singleReply = (
        $ShowSummary -and
        $displayLines.Count -eq 1 -and
        [string]::IsNullOrWhiteSpace($detailText)
    )

    $summaryBody=''
    if($ShowSummary){
        $rows=New-Object System.Collections.Generic.List[string]
        foreach($line in $displayLines){
            $safe=Convert-InlineNonoMarkupToHtml $line
            $cls=if($singleReply){'summary-row single-answer'}else{'summary-row'}
            $rows.Add('<div class="' + $cls + '">' + $safe + '</div>')
        }
        $summaryBody=$rows -join "`r`n"
    }

    $detailBody=Build-MainDetailFragment $detailText

    $detailSection=''
    if(-not $singleReply -and -not [string]::IsNullOrWhiteSpace($detailText)){
        if($ShowSummary){
            $detailSection='<div class="detail-separator">자세히 보기</div><div id="detail">' + $detailBody + '</div>'
        } else {
            $detailSection='<div id="detail" class="detail-only">' + $detailBody + '</div>'
        }
    }

    $summarySection=''
    if($ShowSummary -and -not [string]::IsNullOrWhiteSpace($summaryBody)){
        $summarySection='<div id="summary">' + $summaryBody + '</div>'
    }

    return @"
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<meta http-equiv="X-UA-Compatible" content="IE=edge">
<style>
html,body{
  margin:0;padding:0;width:100%;height:100%;
  background:$BackColor;color:$TextColor;overflow:hidden;
}
body{
  font-family:'$font','Segoe UI Emoji','Segoe UI Symbol','Malgun Gothic',sans-serif;
  font-size:${fs}pt;
}
#viewport{
  box-sizing:border-box;width:100%;height:100%;
  padding:9px 12px 14px 12px;
  overflow-y:auto;overflow-x:hidden;
  -ms-overflow-style:-ms-autohiding-scrollbar;
  scrollbar-base-color:$scrollThumb;
  scrollbar-face-color:$scrollThumb;
  scrollbar-track-color:$BackColor;
  scrollbar-arrow-color:$scrollMuted;
  scrollbar-highlight-color:$BackColor;
  scrollbar-shadow-color:$BackColor;
  scrollbar-3dlight-color:$BackColor;
  scrollbar-darkshadow-color:$BackColor;
  word-wrap:break-word;word-break:keep-all;
}
#summary{padding:0 0 7px 0;}
.summary-row{
  display:block;width:100%;
  white-space:nowrap;overflow:hidden;text-overflow:ellipsis;
  line-height:1.55em;min-height:1.55em;margin:0 0 3px 0;
}
.summary-row.single-answer{
  white-space:normal;
  overflow:visible;
  text-overflow:clip;
  height:auto;
  min-height:0;
  line-height:1.6em;
  word-break:keep-all;
  overflow-wrap:anywhere;
}
.detail-separator{
  margin:7px 0 8px 0;padding:8px 0 0 0;
  border-top:1px solid #D8DDE5;
  font-weight:700;
  line-height:1.45em;
}
#detail{padding-bottom:8px;}
.detail-only{padding-top:0;}
.main-detail-title{
  font-weight:700;font-size:1.05em;line-height:1.5em;
  margin:12px 0 4px 0;
}
.main-detail-paragraph{
  line-height:1.55em;margin:0 0 7px 0;
  white-space:normal;
}
.main-detail-bullet{
  display:flex;gap:7px;line-height:1.5em;margin:0 0 5px 0;
}
.bulletmark{flex:0 0 auto;font-weight:700;}
.main-detail-quote{
  margin:4px 0 8px 0;padding:5px 9px;
  border-left:3px solid #C8CDD6;line-height:1.5em;
}
.detail-gap{height:5px;}
.detail-empty{opacity:.65;line-height:1.5em;}
.main-code{
  white-space:pre-wrap;word-break:break-word;
  padding:7px 9px;margin:5px 0 8px 0;
  background:rgba(127,127,127,.08);
  border:1px solid rgba(127,127,127,.18);
  font-family:Consolas,'Malgun Gothic',monospace;
}
strong{font-weight:700;}
em{font-style:italic;}
a.source-link,a{
  color:#1565C0;
  text-decoration:underline;
  text-underline-offset:2px;
  cursor:pointer;
}
a.source-link:hover,a:hover{color:#0D47A1;}
</style>
</head>
<body>
<div id="viewport">
  $summarySection
  $detailSection
</div>
</body>
</html>
"@
}

function Set-MainSummaryHtml(
    [System.Windows.Forms.WebBrowser]$Browser,[string]$Raw,[string]$FontName,[double]$FontSize,[string]$BackColor,[string]$TextColor,[object[]]$SummaryOverride=$null,[bool]$ShowSummary=$true
) {
    try {
        if($null -eq $Browser -or $Browser.IsDisposed){ return }
        $Browser.DocumentText=Build-MainSummaryHtml $Raw $FontName $FontSize $BackColor $TextColor $SummaryOverride $ShowSummary
    } catch { Log ('main summary render failed: ' + $_.Exception.Message) }
}



function Test-HistoryRecordRegularBriefing($Record) {
    try {
        if($null -eq $Record){ return $false }
        $raw=[string]$Record.raw
        $sum=@()
        try{$sum=@($Record.summary)}catch{}
        return (Test-NonoBriefingContent $raw $sum)
    } catch {}
    return $false
}

function Get-HistoryTickerExcludedParts($Record) {
    $result=New-Object System.Collections.Generic.List[int]
    try{
        foreach($v in @($Record.tickerExcludedParts)){
            $n=0
            if([int]::TryParse([string]$v,[ref]$n)){
                if($n -ge 1 -and $n -le 7 -and -not $result.Contains($n)){$result.Add($n)}
            }
        }
    }catch{}
    return @($result.ToArray() | Sort-Object)
}


function Convert-NonoHistoryDate([object]$Value,[datetime]$Fallback=[datetime]::MinValue) {
    try{
        if($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)){return $Fallback}

        if($Value -is [datetime]){
            $dt=[datetime]$Value
            if($dt.Kind -eq [System.DateTimeKind]::Utc){return $dt.ToLocalTime()}
            if($dt.Kind -eq [System.DateTimeKind]::Local){return $dt}
            # A DateTime that originated from Get-Date but was stringified/parsing
            # loses Kind. Treat unspecified values as already-local; never +9h twice.
            return [datetime]::SpecifyKind($dt,[System.DateTimeKind]::Local)
        }

        $s=([string]$Value).Trim()
        if($s -match '(Z|[+-]\d{2}:\d{2})$'){
            $dto=[datetimeoffset]::Parse($s,[System.Globalization.CultureInfo]::InvariantCulture,[System.Globalization.DateTimeStyles]::AllowWhiteSpaces)
            return $dto.LocalDateTime
        }

        $dt=[datetime]::Parse($s)
        if($dt.Kind -eq [System.DateTimeKind]::Utc){return $dt.ToLocalTime()}
        if($dt.Kind -eq [System.DateTimeKind]::Local){return $dt}
        return [datetime]::SpecifyKind($dt,[System.DateTimeKind]::Local)
    }catch{}
    return $Fallback
}

function Get-HistoryRecordCapturedAt($Record,[datetime]$Fallback=[datetime]::MinValue) {
    try{
        if($null -ne $Record){
            $messageTs='';try{$messageTs=[string]$Record.messageTimestamp}catch{}
            if(-not [string]::IsNullOrWhiteSpace($messageTs)){
                $m=Convert-NonoHistoryDate $messageTs $Fallback
                if($m -gt [datetime]'2000-01-01'){return $m}
            }
            $captured='';try{$captured=[string]$Record.capturedAt}catch{}
            if(-not [string]::IsNullOrWhiteSpace($captured)){
                $c=Convert-NonoHistoryDate $captured $Fallback
                if($c -gt [datetime]'2000-01-01'){return $c}
            }
        }
    }catch{}
    return $Fallback
}

function Test-HistoryPinnedRecord($Record) {
    try{return [bool]$Record.historyPinned}catch{return $false}
}

function Set-HistoryPinned([string]$Path,[bool]$Pinned) {
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
    try{
        $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        if($o.PSObject.Properties.Name -contains 'historyPinned'){$o.historyPinned=[bool]$Pinned}
        else{$o | Add-Member -NotePropertyName historyPinned -NotePropertyValue ([bool]$Pinned)}
        $o | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Path -Encoding UTF8
    }catch{Log ('history pin save failed: '+$_.Exception.Message)}
}

function Repair-HistoryTimestamps {
    $fixed=0
    try{
        if(-not(Test-Path $HistoryDir)){return 0}
        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $source='';try{$source=[string]$o.source}catch{}
                $messageTs='';try{$messageTs=[string]$o.messageTimestamp}catch{}
                if($source -ne 'HistoryBoard-Current' -or [string]::IsNullOrWhiteSpace($messageTs)){continue}

                $correct=Convert-NonoHistoryDate $messageTs [datetime]::MinValue
                if($correct -le [datetime]'2000-01-01'){continue}
                $stored=Convert-NonoHistoryDate ([string]$o.capturedAt) $f.LastWriteTime
                if([Math]::Abs(($stored-$correct).TotalMinutes) -lt 2){continue}

                $o.capturedAt=$correct.ToString('o')
                $o | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $f.FullName -Encoding UTF8
                $fixed++
                Log ('history timestamp repaired file='+$f.Name+' -> '+$correct.ToString('yyyy-MM-dd HH:mm:ss'))
            }catch{Log ('history timestamp repair skipped '+$f.Name+': '+$_.Exception.Message)}
        }
    }catch{Log ('history timestamp repair failed: '+$_.Exception.Message)}
    return $fixed
}

function Invoke-HistoryRetentionCleanup([bool]$Force=$false) {
    try{
        if(-not [bool]$script:S.HistoryAutoDeleteEnabled){return 0}
        $now=Get-Date
        if(-not $Force -and $script:LastHistoryCleanupAt -ne [datetime]::MinValue){
            if(($now-$script:LastHistoryCleanupAt).TotalMinutes -lt 15){return 0}
        }
        $script:LastHistoryCleanupAt=$now

        $value=[Math]::Max(1,[Math]::Min(9999,[int]$script:S.HistoryAutoDeleteValue))
        $unit=[string]$script:S.HistoryAutoDeleteUnit
        $cutoff=if($unit -eq 'Days'){$now.AddDays(-$value)}else{$now.AddHours(-$value)}
        $deleted=0

        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if(Test-HistoryPinnedRecord $o){continue}
                $dt=Get-HistoryRecordCapturedAt $o $f.LastWriteTime
                if($dt -lt $cutoff){
                    Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                    $deleted++
                }
            }catch{Log ('history retention item skipped '+$f.Name+': '+$_.Exception.Message)}
        }

        if($deleted -gt 0){
            $script:TickerDirty=$true
            try{Clear-TickerPlaybackState}catch{}
            try{
                if(Get-Command Refresh-TickersAfterHistoryPreference -ErrorAction SilentlyContinue){
                    Refresh-TickersAfterHistoryPreference
                }
            }catch{}
            Log ('history retention deleted='+$deleted+' cutoff='+$cutoff.ToString('yyyy-MM-dd HH:mm:ss'))
        }
        return $deleted
    }catch{
        Log ('history retention cleanup failed: '+$_.Exception.Message)
        return 0
    }
}

function Set-HistoryTickerWholeExcluded([string]$Path,[bool]$Excluded) {
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
    $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if($o.PSObject.Properties.Name -contains 'tickerExcluded'){$o.tickerExcluded=[bool]$Excluded}
    else{$o | Add-Member -NotePropertyName tickerExcluded -NotePropertyValue ([bool]$Excluded)}
    $o | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Path -Encoding UTF8
}

function Set-HistoryTickerExcludedParts([string]$Path,[int[]]$Parts) {
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
    $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $clean=@($Parts | Where-Object {$_ -ge 1 -and $_ -le 7} | Sort-Object -Unique)
    if($o.PSObject.Properties.Name -contains 'tickerExcludedParts'){$o.tickerExcludedParts=$clean}
    else{$o | Add-Member -NotePropertyName tickerExcludedParts -NotePropertyValue $clean}
    $o | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Path -Encoding UTF8
}

function Get-LatestActiveBriefingRecord {
    try{
        if(-not(Test-Path $HistoryDir)){return $null}
        $candidates=New-Object System.Collections.Generic.List[object]

        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if(-not(Test-HistoryRecordRegularBriefing $o)){continue}
                $mainExcluded=$false
                try{$mainExcluded=[bool]$o.mainExcluded}catch{}
                if($mainExcluded){continue}

                $lines=@(Get-HistoryTickerSummaryLines $o)
                if($lines.Count -eq 0){continue}

                $dt=Get-HistoryRecordCapturedAt $o $f.LastWriteTime
                $candidates.Add([pscustomobject]@{Path=$f.FullName;Data=$o;CapturedAt=$dt})
            }catch{}
        }

        $arr=@($candidates.ToArray() | Sort-Object CapturedAt -Descending | Select-Object -First 1)
        if($arr.Count -eq 0){return $null}
        return $arr[0]
    }catch{
        return $null
    }
}

function Sync-MainPanelToLatestActiveBriefing {
    try{
        $rec=Get-LatestActiveBriefingRecord
        if($null -eq $rec){
            $script:MainRawText='표시할 활성 정기브리핑이 없습니다.'
            $script:MainSummaryLines=@()
            $t=Current-Theme
            Set-MainSummaryHtml $Body $script:MainRawText ([string]$script:S.FontName) ([double]$script:S.FontSize) $t.Back $t.Text $script:MainSummaryLines
            return
        }

        $o=$rec.Data
        $raw=[string]$o.raw
        if([string]::IsNullOrWhiteSpace($raw)){return}

        # Personal status-board visibility is independent from ticker whole/part exclusions.
        $summary=@(Get-HistoryTickerSummaryLines $o)
        if($summary.Count -eq 0){return}

        $script:MainRawText=$raw
        $script:MainSummaryLines=@($summary)

        $t=Current-Theme
        Set-MainSummaryHtml $Body $script:MainRawText ([string]$script:S.FontName) ([double]$script:S.FontSize) $t.Back $t.Text $script:MainSummaryLines
        Log ("main panel synced to active briefing: " + [string]$o.title)
    }catch{
        Log ("main active briefing sync failed: " + $_.Exception.Message)
    }
}

function Refresh-TickersAfterHistoryPreference {
    # Ticker visibility is independent from the personal status board.
    # Preference changes must invalidate the v2 continuous-strip queue before
    # rebuilding, otherwise removed items may remain visible until old state dies.
    $script:TickerDirty=$true
    Clear-TickerPlaybackState
    try{Refresh-BriefingTickerData $true}catch{}
    try{if($Form.Visible){Render-BriefingTicker}}catch{}
    try{if($script:TickerMiniState -ne 'Hidden' -and $script:TickerMiniState -ne 'Error'){Start-MiniTickerAnimation}}catch{}
    Log ('history preference ticker pool refreshed items='+@($script:TickerItems).Count)
}

function Refresh-TickersAfterLiveBriefing {
    # Live regular-briefing saves are the only trigger.  Do not add polling:
    # recovery/import paths may save many historical records in one batch.
    $oldPath=''
    $oldBriefingId=''
    $oldPart=0
    try{
        if($null -ne $script:TickerCurrentItem){
            $oldPath=[string]$script:TickerCurrentItem.HistoryPath
            $oldBriefingId=[string]$script:TickerCurrentItem.BriefingId
            $oldPart=[int]$script:TickerCurrentItem.PartIndex
        }
    }catch{}

    $script:TickerDirty=$true
    try{Refresh-BriefingTickerData $true}catch{Log ('live briefing pool rebuild failed: '+$_.Exception.Message)}

    $keepIndex=-1
    if($oldPart -gt 0 -and (-not [string]::IsNullOrWhiteSpace($oldPath) -or -not [string]::IsNullOrWhiteSpace($oldBriefingId))){
        for($i=0;$i -lt @($script:TickerItems).Count;$i++){
            $it=$script:TickerItems[$i]
            if($null -eq $it){continue}
            $samePart=([int]$it.PartIndex -eq $oldPart)
            $samePath=(-not [string]::IsNullOrWhiteSpace($oldPath) -and [string]::Equals([string]$it.HistoryPath,$oldPath,[System.StringComparison]::OrdinalIgnoreCase))
            $sameBriefing=(-not [string]::IsNullOrWhiteSpace($oldBriefingId) -and [string]::Equals([string]$it.BriefingId,$oldBriefingId,[System.StringComparison]::Ordinal))
            if($samePart -and ($samePath -or $sameBriefing)){$keepIndex=$i;break}
        }
    }

    if($keepIndex -ge 0){[void](Set-CurrentTickerIndex $keepIndex)}
    else{[void](Set-CurrentTickerIndex 0)}
    Clear-TickerPlaybackState

    try{if($Form.Visible){Render-BriefingTicker}}catch{Log ('live briefing main ticker render failed: '+$_.Exception.Message)}
    try{
        if($script:TickerMiniState -ne 'Hidden' -and $script:TickerMiniState -ne 'Error'){
            Start-MiniTickerAnimation
        }
    }catch{Log ('live briefing mini ticker render failed: '+$_.Exception.Message)}
    Log ('live briefing ticker pool refreshed items='+@($script:TickerItems).Count+' keepIndex='+$keepIndex+' recent='+[int]$script:S.TickerBriefingCount)
}

function Show-HistoryTickerPartSelector([string]$Path,[System.Windows.Forms.IWin32Window]$Owner) {
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return $false}
    $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $lines=@(Get-HistoryTickerSummaryLines $o)
    if($lines.Count -eq 0){return $false}
    $excluded=@(Get-HistoryTickerExcludedParts $o)

    $dlg=New-Object System.Windows.Forms.Form
    $dlg.Text='전광판 파트 선택'
    $dlg.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterParent
    $dlg.Size=New-Object System.Drawing.Size(720,430)
    $dlg.MinimumSize=New-Object System.Drawing.Size(600,360)
    $dlg.Font=Safe-Font ([string]$script:S.FontName) 9

    $root=New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock=[System.Windows.Forms.DockStyle]::Fill
    $root.RowCount=3;$root.ColumnCount=1
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,38)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,48)))
    $dlg.Controls.Add($root)

    $info=New-Object System.Windows.Forms.Label
    $info.Text='체크한 파트만 전광판에 표시합니다. 브리핑은 최대 7파트까지 지원합니다.'
    $info.Dock=[System.Windows.Forms.DockStyle]::Fill
    $info.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
    $info.Padding=New-Object System.Windows.Forms.Padding(8,0,0,0)
    $root.Controls.Add($info,0,0)

    $list=New-Object System.Windows.Forms.CheckedListBox
    $list.Dock=[System.Windows.Forms.DockStyle]::Fill
    $list.CheckOnClick=$true
    for($i=0;$i -lt $lines.Count;$i++){
        $display=('{0}. {1}' -f ($i+1),[string]$lines[$i])
        $idx=$list.Items.Add($display)
        $show=(-not ($excluded -contains ($i+1)))
        $list.SetItemChecked($idx,$show)
    }
    $root.Controls.Add($list,0,1)

    $buttons=New-Object System.Windows.Forms.FlowLayoutPanel
    $buttons.Dock=[System.Windows.Forms.DockStyle]::Fill
    $buttons.FlowDirection=[System.Windows.Forms.FlowDirection]::RightToLeft
    $ok=New-Object System.Windows.Forms.Button;$ok.Text='적용';$ok.Width=90
    $cancel=New-Object System.Windows.Forms.Button;$cancel.Text='취소';$cancel.Width=90
    $buttons.Controls.Add($ok);$buttons.Controls.Add($cancel)
    $root.Controls.Add($buttons,0,2)

    $ok.Add_Click({
        $dlg.DialogResult=[System.Windows.Forms.DialogResult]::OK
        $dlg.Close()
    })
    $cancel.Add_Click({
        $dlg.DialogResult=[System.Windows.Forms.DialogResult]::Cancel
        $dlg.Close()
    })

    $res=if($null -ne $Owner){$dlg.ShowDialog($Owner)}else{$dlg.ShowDialog()}
    if($res -ne [System.Windows.Forms.DialogResult]::OK){return $false}

    $newExcluded=New-Object System.Collections.Generic.List[int]
    for($i=0;$i -lt $list.Items.Count;$i++){
        if(-not $list.GetItemChecked($i)){$newExcluded.Add($i+1)}
    }
    Set-HistoryTickerExcludedParts $Path @($newExcluded.ToArray())
    Refresh-TickersAfterHistoryPreference
    return $true
}



function Get-HistoryTickerSummaryLines($Record) {
    $out=New-Object System.Collections.Generic.List[string]

    function Clean-TickerSummaryPiece([string]$Text) {
        if([string]::IsNullOrWhiteSpace($Text)){ return '' }
        $s=Remove-NonoBriefingMarker (([string]$Text).Trim())
        if([string]::IsNullOrWhiteSpace($s)){ return '' }
        $s=[regex]::Replace($s,'\s{2,}',' ').Trim()

        # Markdown-only separators / dangling formatting markers are not news.
        # Examples: **, ***, ---, ###, >, •*
        if([regex]::IsMatch($s,'^[\s\*\-_#>~·•]+$')){ return '' }

        if($s.Length -gt 220){ $s=$s.Substring(0,217)+'…' }
        return $s
    }

    function Add-TickerSummaryPiece([string]$Text) {
        if([string]::IsNullOrWhiteSpace($Text)){ return }
        foreach($piece in @(Split-NonoSummaryParts $Text)){
            $s=Clean-TickerSummaryPiece ([string]$piece)
            if([string]::IsNullOrWhiteSpace($s)){ continue }

            $exists=$false
            foreach($x in $out){
                if([string]::Equals([string]$x,$s,[System.StringComparison]::Ordinal)){
                    $exists=$true
                    break
                }
            }
            if(-not $exists){ $out.Add($s) }
            if($out.Count -ge 7){ break }
        }
    }

    # 1) Stored summary.
    try {
        $candidate=$Record.summary
        if($null -ne $candidate){
            foreach($v in @($candidate)){
                if($null -eq $v){ continue }
                Add-TickerSummaryPiece ([string]$v)
                if($out.Count -ge 7){ break }
            }
        }
    } catch {}

    # 2) Raw answer fallback: rows above "자세히 보기".
    if($out.Count -lt 7){
        try{
            $raw=[string]$Record.raw
            if(-not [string]::IsNullOrWhiteSpace($raw)){
                $head=$raw
                $p=$head.IndexOf('자세히 보기',[System.StringComparison]::OrdinalIgnoreCase)
                if($p -gt 0){ $head=$head.Substring(0,$p) }
                $rawParts=New-Object System.Collections.Generic.List[string]
                foreach($line in @(Split-NonoSummaryParts $head)){
                    $s=Clean-TickerSummaryPiece ([string]$line)
                    if([string]::IsNullOrWhiteSpace($s)){ continue }
                    if($s -match '^(오전|오후)\s*\d{1,2}:\d{2}$'){ continue }
                    if(-not $rawParts.Contains($s)){ $rawParts.Add($s) }
                    if($rawParts.Count -ge 7){ break }
                }
                if($rawParts.Count -gt $out.Count){
                    $out.Clear()
                    foreach($s in $rawParts){ $out.Add([string]$s) }
                }
            }
        }catch{}
    }

    # 3) Last-resort title.
    if($out.Count -eq 0){
        try{
            $s=Clean-TickerSummaryPiece ([string]$Record.title)
            if(-not [string]::IsNullOrWhiteSpace($s)){ $out.Add($s) }
        }catch{}
    }

    return @($out.ToArray() | Select-Object -First 7)
}


function Get-TickerBriefingRecords([bool]$IncludeWholeExcluded=$false) {
    $records=New-Object System.Collections.Generic.List[object]
    try{
        if(-not(Test-Path $HistoryDir)){return @()}
        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if(-not(Test-HistoryRecordRegularBriefing $o)){
                    Log ("ticker non-briefing skipped file=" + $f.Name)
                    continue
                }

                $wholeExcluded=$false
                try{$wholeExcluded=[bool]$o.tickerExcluded}catch{}
                if($wholeExcluded -and -not $IncludeWholeExcluded){
                    Log ("ticker user-excluded briefing file=" + $f.Name)
                    continue
                }

                $lines=@(Get-HistoryTickerSummaryLines $o)
                if($lines.Count -eq 0){
                    Log ("ticker history has no usable lines file=" + $f.Name)
                    continue
                }

                $dt=Get-HistoryRecordCapturedAt $o $f.LastWriteTime

                $briefingId=[string]$o.eventId
                if([string]::IsNullOrWhiteSpace($briefingId)){$briefingId=[string]$o.hash}
                if([string]::IsNullOrWhiteSpace($briefingId)){$briefingId=[IO.Path]::GetFileNameWithoutExtension($f.Name)}
                $rawHash=[string]$o.hash
                if([string]::IsNullOrWhiteSpace($rawHash)){
                    try{$rawHash=Get-NonoHash ([string]$o.raw)}catch{}
                }

                $records.Add([pscustomobject]@{
                    Path=$f.FullName
                    Data=$o
                    BriefingId=$briefingId
                    CapturedAt=$dt
                    RawHash=$rawHash
                    Lines=@($lines)
                    ExcludedParts=@(Get-HistoryTickerExcludedParts $o)
                    WholeExcluded=[bool]$wholeExcluded
                })
            }catch{
                Log ("ticker history parse skipped: " + $f.Name + " :: " + $_.Exception.ToString())
            }
        }

        $ordered=@($records.ToArray() | Sort-Object CapturedAt -Descending)
        $unique=New-Object System.Collections.Generic.List[object]
        foreach($rec in $ordered){
            $dupIndex=-1
            if(-not [string]::IsNullOrWhiteSpace([string]$rec.RawHash)){
                for($i=0;$i -lt $unique.Count;$i++){
                    $kept=$unique[$i]
                    if([string]$kept.RawHash -eq [string]$rec.RawHash -and [Math]::Abs((([datetime]$kept.CapturedAt)-([datetime]$rec.CapturedAt)).TotalSeconds) -le 120){
                        $dupIndex=$i
                        break
                    }
                }
            }
            if($dupIndex -lt 0){
                $unique.Add($rec)
            }else{
                # Candidate management may include excluded rows for context.
                # If a legacy duplicate exists, prefer the active copy so the
                # excluded clone never hides a playable briefing.
                if($IncludeWholeExcluded -and [bool]$unique[$dupIndex].WholeExcluded -and -not [bool]$rec.WholeExcluded){
                    $unique[$dupIndex]=$rec
                }
                Log ('ticker duplicate collapsed path=' + [IO.Path]::GetFileName([string]$rec.Path))
            }
        }
        return @($unique.ToArray())
    }catch{
        Log ('ticker briefing-record load failed: '+$_.Exception.ToString())
        return @()
    }
}

function Select-TickerBriefingWindow([object[]]$Entries) {
    $arr=@($Entries)
    if([string]$script:S.TickerSourceMode -eq 'Today'){
        $today=(Get-Date).Date
        return @($arr | Where-Object {$_.CapturedAt.Date -eq $today})
    }
    $n=[Math]::Max(1,[Math]::Min(20,[int]$script:S.TickerBriefingCount))
    return @($arr | Select-Object -First $n)
}

function Get-BriefingTickerItems {
    $result=@()
    try {
        if(-not(Test-Path $HistoryDir)){return @()}

        # Runtime and candidate management share the same active-record selector.
        # Whole-excluded/non-briefing records are removed before the recent-N
        # window is cut, so an excluded briefing never consumes one of N slots.
        $entries=@(Get-TickerBriefingRecords $false)
        $selected=@(Select-TickerBriefingWindow $entries)

        $tmp=New-Object System.Collections.Generic.List[object]
        foreach($entry in $selected){
            $part=0
            foreach($line in @($entry.Lines)){
                $s=([string]$line).Trim()
                if([string]::IsNullOrWhiteSpace($s)){continue}
                $part++
                if(@($entry.ExcludedParts) -contains $part){
                    Log ("ticker user-excluded part=" + $part + " file=" + [IO.Path]::GetFileName([string]$entry.Path))
                    continue
                }
                $tmp.Add([pscustomobject]@{
                    Text=$s
                    HistoryPath=[string]$entry.Path
                    BriefingId=[string]$entry.BriefingId
                    CapturedAt=[datetime]$entry.CapturedAt
                    PartIndex=$part
                })
                if($part -ge 7){break}
            }
        }

        $result=@($tmp.ToArray())
        $historyFiles=0
        try{$historyFiles=@(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue).Count}catch{}
        Log ("ticker item build historyFiles=" + $historyFiles + " accepted=" + $entries.Count + " selected=" + $selected.Count + " items=" + $result.Count)
    }catch{
        Log ("ticker items load failed: " + $_.Exception.ToString())
    }
    return $result
}


function Set-CurrentTickerIndex([int]$Index) {
    $count=@($script:TickerItems).Count
    if($count -le 0){
        $script:TickerIndex=0
        $script:TickerCurrentItem=$null
        $script:TickerCurrentHistoryPath=''
        return $null
    }
    if($Index -lt 0 -or $Index -ge $count){ $Index=0 }
    $script:TickerIndex=[int]$Index
    $script:TickerCurrentItem=$script:TickerItems[$script:TickerIndex]
    $script:TickerCurrentHistoryPath=[string]$script:TickerCurrentItem.HistoryPath
    return $script:TickerCurrentItem
}

function Get-NextTickerIndex([int]$CurrentIndex) {
    $count=@($script:TickerItems).Count
    if($count -le 1){ return 0 }

    if([string]$script:S.TickerOrderMode -eq 'Random'){
        $candidate=$CurrentIndex
        for($i=0;$i -lt 12 -and $candidate -eq $CurrentIndex;$i++){
            $candidate=Get-Random -Minimum 0 -Maximum $count
        }
        if($candidate -eq $CurrentIndex){
            $candidate=($CurrentIndex+1)%$count
        }
        return [int]$candidate
    }

    return [int](($CurrentIndex+1)%$count)
}

function Get-TickerSpeedValues {
    switch([string]$script:S.TickerSpeed){
        'Slow' { return [pscustomobject]@{PxPerSec=12.0;SlideMs=1800;FadeMs=1800} }
        'Fast' { return [pscustomobject]@{PxPerSec=28.0;SlideMs=1050;FadeMs=1050} }
        default { return [pscustomobject]@{PxPerSec=20.0;SlideMs=1400;FadeMs=1400} }
    }
}


function Get-TickerStreamKey {
    try{
        $parts=New-Object System.Collections.Generic.List[string]
        foreach($it in @($script:TickerItems)){
            if($null -eq $it){continue}
            $parts.Add(([string]$it.Text)+'|'+([string]$it.HistoryPath))
        }
        return (Get-NonoHash (($parts.ToArray()) -join [Environment]::NewLine))
    }catch{return ''}
}

function Get-TickerResumeJson {
    try{
        $raw=[string]$script:TickerPlaybackStateJson
        if([string]::IsNullOrWhiteSpace($raw)){return 'null'}
        $o=$raw | ConvertFrom-Json
        if($null -eq $o -or [string]$o.key -ne [string](Get-TickerStreamKey)){return 'null'}
        return $raw.Replace('</','<\/')
    }catch{return 'null'}
}

function Capture-TickerPlaybackState([System.Windows.Forms.WebBrowser]$Browser) {
    try{
        if($null -eq $Browser -or $Browser.IsDisposed -or $null -eq $Browser.Document){return $false}
        $raw=[string]$Browser.Document.InvokeScript('nonoGetState')
        if([string]::IsNullOrWhiteSpace($raw)){return $false}
        $o=$raw | ConvertFrom-Json
        if($null -eq $o -or [string]$o.key -ne [string](Get-TickerStreamKey)){return $false}
        $script:TickerPlaybackStateJson=$raw
        try{
            $idx=[int]$o.currentIndex
            if($idx -ge 0 -and $idx -lt @($script:TickerItems).Count){[void](Set-CurrentTickerIndex $idx)}
        }catch{}
        try{[void]$Browser.Document.InvokeScript('nonoFreeze')}catch{}
        return $true
    }catch{
        Log ('ticker playback capture skipped: '+$_.Exception.Message)
        return $false
    }
}

function Clear-TickerPlaybackState {
    $script:TickerPlaybackStateJson=''
}

function Get-TickerHtml($Current,$Next,[bool]$WindowChrome=$false) {
    $t=Current-Theme
    $accent=Get-AccentHex
    $font=Css-EncodeFont ([string]$script:S.FontName)
    $fs=[Math]::Max(8,[Math]::Min(20,[double]$script:S.TickerFontSize))
    $weight=if([bool]$script:S.TickerBold){'700'}else{'400'}
    $repeat=[Math]::Max(1,[Math]::Min(5,[int]$script:S.TickerRepeatCount))
    $holdMs=[Math]::Max(1,[Math]::Min(15,[int]$script:S.TickerHoldSeconds))*1000
    $spd=Get-TickerSpeedValues
    $mode=if([string]$script:S.TickerEffect -eq 'SlideDown'){'slide'}elseif([string]$script:S.TickerEffect -eq 'Fade'){'fade'}else{'scroll'}
    $order=if([string]$script:S.TickerOrderMode -eq 'Random'){'random'}else{'sequential'}
    $pauseOnHover=if([bool]$script:S.TickerPauseOnHover){'true'}else{'false'}
    $windowChromeJs=if($WindowChrome){'true'}else{'false'}
    $windowAnchorCss=if($WindowChrome){'.item{top:0;height:100%;align-items:center;padding-top:0;padding-bottom:0;}#empty{top:0;height:100%;align-items:center;padding-top:0;}'}else{''}

    $payload=New-Object System.Collections.Generic.List[object]
    foreach($it in @($script:TickerItems)){
        if($null -eq $it){continue}
        $safe=Convert-InlineNonoMarkupToHtml ([string]$it.Text)
        $path=''
        try{$path=[uri]::EscapeDataString([string]$it.HistoryPath)}catch{}
        $payload.Add([pscustomobject]@{h=$safe;p=$path})
    }
    $itemsJson='[]'
    try{
        $itemsJson=ConvertTo-Json -InputObject @($payload.ToArray()) -Compress -Depth 4
        if([string]::IsNullOrWhiteSpace($itemsJson)){$itemsJson='[]'}
        # Avoid accidentally terminating this local script block if a source
        # answer ever contains literal HTML-looking text.
        $itemsJson=$itemsJson.Replace('</','<\/')
    }catch{$itemsJson='[]'}
    $startIndex=0
    try{$startIndex=[Math]::Max(0,[Math]::Min([Math]::Max(0,$payload.Count-1),[int]$script:TickerIndex))}catch{}
    $streamKey=Get-TickerStreamKey
    $resumeJson=Get-TickerResumeJson

    return @"
<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge">
<style>
html,body{margin:0;padding:0;width:100%;height:100%;overflow:hidden;background:$($t.Head);color:$($t.Text);}
body{font-family:'$font','Segoe UI Emoji','Segoe UI Symbol','Malgun Gothic',sans-serif;font-size:${fs}pt;font-weight:$weight;}
#stage{position:relative;box-sizing:border-box;width:100%;height:100%;overflow:hidden;border-top:1px solid $($t.Border);border-bottom:1px solid $($t.Border);background:$($t.Head);}
#track{position:absolute;left:0;top:0;height:100%;display:none;align-items:center;white-space:nowrap;will-change:transform;backface-visibility:hidden;}
.trackItem{position:relative;left:auto;top:auto;height:100%;box-sizing:border-box;display:flex;align-items:center;white-space:nowrap;padding:0 10px;margin-right:18px;flex:0 0 auto;}
.item{position:absolute;left:0;top:0;height:100%;box-sizing:border-box;display:flex;align-items:center;white-space:nowrap;padding:0 10px;will-change:transform,opacity;backface-visibility:hidden;}
.item a,.trackItem a{color:$($t.Text);text-decoration:none;cursor:pointer;white-space:nowrap;}
.item a:hover,.trackItem a:hover{color:$accent;text-decoration:underline;}
#empty{position:absolute;left:10px;top:0;height:100%;display:flex;align-items:center;color:$($t.Muted);}
#moveZone{display:none;position:absolute;z-index:50;left:0;top:0;width:16px;height:100%;cursor:move;background:transparent;}
#sizeZone{display:none;position:absolute;z-index:51;right:0;bottom:0;width:18px;height:18px;cursor:nwse-resize;background:linear-gradient(135deg,transparent 45%,$accent 46%,$accent 52%,transparent 53%,transparent 64%,$accent 65%,$accent 71%,transparent 72%);}
$windowAnchorCss
</style></head><body>
<div id="stage"><div id="track"></div><div id="a" class="item"></div><div id="b" class="item"></div><div id="empty"></div><div id="moveZone" title="이동"></div><div id="sizeZone" title="크기 조절"></div></div>
<script>
(function(){
  var items=$itemsJson;
  if(!Array.isArray(items)) items=items?[items]:[];
  var streamKey='$streamKey', mode='$mode', resume=$resumeJson;
  var startIndex=$startIndex, order='$order', repeatCount=$repeat, pxPerSec=$($spd.PxPerSec), slideMs=$($spd.SlideMs), fadeMs=$($spd.FadeMs), holdMs=$holdMs;
  var pauseOnHover=$pauseOnHover, paused=false;
  function finiteNum(v){var n=Number(v);return v!==null&&v!==''&&!isNaN(n)&&isFinite(n);}
  function validResume(){return !!(resume&&resume.key===streamKey&&resume.mode===mode);}
  if(validResume()&&finiteNum(resume.currentIndex))startIndex=Math.max(0,Math.min(items.length-1,Number(resume.currentIndex)|0));
  window.nonoFreeze=function(){paused=true;return true;};
  var stage=document.getElementById('stage'), track=document.getElementById('track'), a=document.getElementById('a'), b=document.getElementById('b'), empty=document.getElementById('empty');
  var moveZone=document.getElementById('moveZone'),sizeZone=document.getElementById('sizeZone');
  if($windowChromeJs){
    moveZone.style.display='block';sizeZone.style.display='block';
    moveZone.onmousedown=function(e){if((e.button||0)===0){e.preventDefault();document.title='NONO_WINDOW:MOVE:'+Date.now();}};
    moveZone.ondblclick=function(e){e.preventDefault();document.title='NONO_WINDOW:RESET:'+Date.now();};
    sizeZone.onmousedown=function(e){if((e.button||0)===0){e.preventDefault();document.title='NONO_WINDOW:RESIZE:'+Date.now();}};
  }
  if(pauseOnHover){stage.onmouseenter=function(){paused=true;};stage.onmouseleave=function(){paused=false;};}
  if(!items.length){empty.textContent='브리핑 전광판 · 표시할 저장 브리핑이 없습니다.';a.style.display='none';b.style.display='none';return;}
  empty.style.display='none';
  if(startIndex<0||startIndex>=items.length)startIndex=0;

  // Both the main and mini WebBrowser instances run this exact engine.  The
  // deterministic PRNG keeps Random mode on the same sequence when both are
  // rendered from the same shared index.
  var rngState=(validResume()&&finiteNum(resume.rngState))?(Number(resume.rngState)>>>0):((0x6D2B79F5 ^ items.length ^ startIndex)>>>0);
  function random01(){rngState^=(rngState<<13);rngState^=(rngState>>>17);rngState^=(rngState<<5);rngState>>>=0;return rngState/4294967296;}
  function syncIndex(idx){try{document.title='NONO_TICKER:'+idx+':'+Date.now();}catch(e){}}

  function chooseNext(idx){
    if(items.length<=1)return 0;
    if(order==='random'){
      var n=idx,guard=0;
      while(n===idx&&guard++<20)n=Math.floor(random01()*items.length);
      return n===idx?((idx+1)%items.length):n;
    }
    return (idx+1)%items.length;
  }
  var genIndex=(validResume()&&finiteNum(resume.genIndex))?Math.max(0,Math.min(items.length-1,Number(resume.genIndex)|0)):startIndex;
  var genRepeat=(validResume()&&finiteNum(resume.genRepeat))?Math.max(1,Number(resume.genRepeat)|0):1;
  syncIndex(startIndex);
  function generateNext(){
    if(genRepeat<repeatCount){genRepeat++;return genIndex;}
    genIndex=chooseNext(genIndex);genRepeat=1;return genIndex;
  }
  function setNode(node,idx){
    var it=items[idx];
    node.innerHTML='<a data-path="'+(it.p||'')+'">'+(it.h||'')+'</a>';
    var link=node.querySelector('a');
    if(link){
      link.onclick=function(e){
        try{
          if(e&&e.preventDefault)e.preventDefault();
          var p=this.getAttribute('data-path')||'';
          if(p)document.title='NONO_OPEN:'+p+':'+Date.now();
        }catch(ex){}
        return false;
      };
    }
    node.setAttribute('data-index',String(idx));
  }
  function animateValue(duration,draw,done){var elapsed=0,last=null;function f(ts){if(last===null)last=ts;var dt=ts-last;last=ts;if(!paused)elapsed+=dt;var p=Math.min(1,elapsed/duration);draw(p);if(p<1)requestAnimationFrame(f);else if(done)done();}requestAnimationFrame(f);}
  function waitUnpaused(ms,done){var elapsed=0,last=Date.now();function tick(){var now=Date.now();if(!paused)elapsed+=(now-last);last=now;if(elapsed>=ms){done();return;}setTimeout(tick,50);}setTimeout(tick,50);}

  if(mode==='scroll'){
    // v2 continuous strip: all news items live in one flex track.  The old
    // two-element leader/follower engine repeatedly recalculated independent
    // X positions in legacy WebBrowser and could leave a blank area followed by
    // a sudden jump.  Moving one strip removes that entire failure mode.
    a.style.display='none';b.style.display='none';track.style.display='flex';
    var gap=18,last=null,targetBuffer=16;
    var useScrollResume=validResume()&&Number(resume.scrollV)===2&&finiteNum(resume.trackX)&&Array.isArray(resume.queue)&&resume.queue.length>0;
    var trackX=useScrollResume?Number(resume.trackX):8;

    function appendTrack(idx){
      idx=Math.max(0,Math.min(items.length-1,Number(idx)|0));
      var node=document.createElement('div');
      node.className='trackItem';
      setNode(node,idx);
      track.appendChild(node);
    }
    function firstTrackIndex(){
      try{
        var n=track.firstChild;
        if(!n)return startIndex;
        var v=Number(n.getAttribute('data-index'));
        return finiteNum(v)?Math.max(0,Math.min(items.length-1,v|0)):startIndex;
      }catch(e){return startIndex;}
    }
    function queueState(){
      var out=[],nodes=track.children;
      for(var i=0;i<nodes.length;i++){
        var v=Number(nodes[i].getAttribute('data-index'));
        if(finiteNum(v))out.push(Math.max(0,Math.min(items.length-1,v|0)));
      }
      return out;
    }
    function fillTrack(){
      var guard=0;
      while(track.children.length<targetBuffer&&guard++<targetBuffer+4)appendTrack(generateNext());
    }
    function placeTrack(){track.style.transform='translateX('+trackX+'px)';}

    if(useScrollResume){
      for(var qi=0;qi<resume.queue.length&&qi<targetBuffer;qi++){
        var qv=Number(resume.queue[qi]);
        if(finiteNum(qv))appendTrack(qv);
      }
    }
    if(!track.children.length)appendTrack(startIndex);
    fillTrack();
    var currentTrack=firstTrackIndex();
    syncIndex(currentTrack);
    placeTrack();

    window.nonoGetState=function(){
      return JSON.stringify({v:2,scrollV:2,key:streamKey,mode:mode,currentIndex:firstTrackIndex(),trackX:trackX,queue:queueState(),genIndex:genIndex,genRepeat:genRepeat,rngState:rngState});
    };

    function frame(ts){
      if(last===null)last=ts;
      var dt=Math.max(0.001,Math.min(0.080,(ts-last)/1000));last=ts;
      if(paused){requestAnimationFrame(frame);return;}
      trackX-=pxPerSec*dt;
      placeTrack();

      var guard=0;
      while(track.firstChild&&guard++<4){
        var first=track.firstChild;
        var span=Math.max(1,Number(first.offsetWidth)||1)+gap;
        if(trackX+span>-1)break;
        trackX+=span;
        track.removeChild(first);
        appendTrack(generateNext());
        var nowIndex=firstTrackIndex();
        if(nowIndex!==currentTrack){currentTrack=nowIndex;syncIndex(currentTrack);}
        placeTrack();
      }
      requestAnimationFrame(frame);
    }
    requestAnimationFrame(frame);return;
  }

  var current=startIndex;
  window.nonoGetState=function(){
    return JSON.stringify({v:1,key:streamKey,mode:mode,currentIndex:current,genIndex:genIndex,genRepeat:genRepeat,rngState:rngState});
  };
  setNode(a,current);a.style.display='flex';a.style.left='8px';a.style.width='calc(100% - 16px)';a.style.overflow='hidden';a.style.textOverflow='ellipsis';
  b.style.left='8px';b.style.width='calc(100% - 16px)';b.style.overflow='hidden';b.style.textOverflow='ellipsis';
  function nextCycle(){
    var ni=generateNext();setNode(b,ni);b.style.display='flex';
    if('$mode'==='slide'){
      a.style.transform='translateY(0)';b.style.transform='translateY(-100%)';
      waitUnpaused(holdMs,function(){animateValue(slideMs,function(p){a.style.transform='translateY('+(p*100)+'%)';b.style.transform='translateY('+(-100+p*100)+'%)';},function(){
        current=ni;syncIndex(current);a.innerHTML=b.innerHTML;a.setAttribute('data-index',String(current));a.style.transform='translateY(0)';b.style.display='none';waitUnpaused(holdMs,nextCycle);
      });});return;
    }
    a.style.opacity='1';b.style.opacity='0';
    waitUnpaused(holdMs,function(){animateValue(fadeMs,function(p){a.style.opacity=String(1-p);b.style.opacity=String(p);},function(){
      current=ni;syncIndex(current);a.innerHTML=b.innerHTML;a.setAttribute('data-index',String(current));a.style.opacity='1';b.style.display='none';waitUnpaused(holdMs,nextCycle);
    });});
  }
  waitUnpaused(holdMs,nextCycle);
})();
</script></body></html>
"@
}



function Initialize-TickerWebBrowser([System.Windows.Forms.WebBrowser]$Browser) {
    if($null -eq $Browser){return}
    $Browser.Dock=[System.Windows.Forms.DockStyle]::Fill
    $Browser.Margin=0
    $Browser.ScriptErrorsSuppressed=$true
    $Browser.IsWebBrowserContextMenuEnabled=$false
    $Browser.WebBrowserShortcutsEnabled=$false
    $Browser.AllowWebBrowserDrop=$false
    $Browser.TabStop=$false
    $Browser.Add_Navigating({
        param($sender,$e)
        try {
            if($null -eq $e.Url){return}
            $u=$e.Url
            if($u.AbsoluteUri -eq 'about:blank' -or $u.AbsoluteUri -like 'about:blank*'){return}
            if($u.Host -eq 'nono.local' -and $u.AbsolutePath -eq '/history'){
                $e.Cancel=$true
                $query=[string]$u.Query
                if($query.StartsWith('?file=')){
                    $path=[uri]::UnescapeDataString($query.Substring(6))
                    Open-TickerHistory $path
                }
                return
            }
            if($u.Scheme -match '^https?$'){$e.Cancel=$true;try{Start-Process $u.AbsoluteUri}catch{}}
        } catch {Log ('ticker navigation failed: '+$_.Exception.Message)}
    })
    $Browser.Add_DocumentTitleChanged({
        param($sender,$e)
        try{
            $title=[string]$sender.DocumentTitle
            if($title -match '^NONO_OPEN:(.+):\d+$'){
                $now=Get-Date
                if((($now-$script:TickerLastHistoryOpenAt).TotalMilliseconds) -ge 450){
                    $script:TickerLastHistoryOpenAt=$now
                    try{
                        $path=[uri]::UnescapeDataString([string]$Matches[1])
                        Open-TickerHistory $path
                    }catch{}
                }
                return
            }
            if($sender -eq $script:TickerMiniBrowser -and $title -match '^NONO_WINDOW:MOVE:'){
                Invoke-TickerMiniMove
                return
            }
            if($sender -eq $script:TickerMiniBrowser -and $title -match '^NONO_WINDOW:RESIZE:'){
                Invoke-TickerMiniResize
                return
            }
            if($sender -eq $script:TickerMiniBrowser -and $title -match '^NONO_WINDOW:RESET:'){
                Reset-TickerMiniDefaultSize
                return
            }
            if($title -match '^NONO_TICKER:(\d+):'){
                $idx=[int]$Matches[1]
                if($idx -ge 0 -and $idx -lt @($script:TickerItems).Count){[void](Set-CurrentTickerIndex $idx)}
            }
        }catch{}
    })
}

function Refresh-BriefingTickerData([bool]$Force=$false) {
    try {
        if(-not [bool]$script:S.TickerEnabled){$script:TickerItems=@();$script:TickerIndex=0;$script:TickerDirty=$false;return}
        $historyFiles=0
        try{$historyFiles=@(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue).Count}catch{}
        $emptyButHistory=($historyFiles -gt 0 -and @($script:TickerItems).Count -eq 0)
        if(-not $Force -and -not $emptyButHistory -and -not $script:TickerDirty -and ((Get-Date)-$script:TickerLastRefresh).TotalSeconds -lt 30){return}
        $script:TickerItems=@(Get-BriefingTickerItems)
        if($script:TickerIndex -ge $script:TickerItems.Count){$script:TickerIndex=0}
        [void](Set-CurrentTickerIndex $script:TickerIndex)
        $script:TickerLastRefresh=Get-Date;$script:TickerDirty=$false
        Log ('ticker refreshed items='+$script:TickerItems.Count)
    } catch {Log ('ticker refresh failed: '+$_.Exception.Message)}
}

function Schedule-MainTickerRender([int]$DelayMs=140) {
    try{
        if($null -ne $script:MainTickerRenderTimer){
            $script:MainTickerRenderTimer.Stop();$script:MainTickerRenderTimer.Dispose();$script:MainTickerRenderTimer=$null
        }
        if($null -eq $Form -or $Form.IsDisposed){return}
        $timer=New-Object System.Windows.Forms.Timer
        $timer.Interval=[Math]::Max(30,$DelayMs)
        $script:MainTickerRenderTimer=$timer
        $timer.Add_Tick({
            try{
                $script:MainTickerRenderTimer.Stop();$script:MainTickerRenderTimer.Dispose();$script:MainTickerRenderTimer=$null
                if($Form.Visible){
                    Update-BriefingTickerLayout
                    Refresh-BriefingTickerData $true
                    Render-BriefingTicker
                    Log ('main ticker post-show render items='+@($script:TickerItems).Count)
                }
            }catch{Log ('main ticker scheduled render failed: '+$_.Exception.Message)}
        })
        $timer.Start()
    }catch{Log ('main ticker schedule failed: '+$_.Exception.Message)}
}

function Render-BriefingTicker {
    try {
        if($null -eq $TickerBrowser -or $TickerBrowser.IsDisposed){return}
        Refresh-BriefingTickerData
        $current=$null;$next=$null
        if($script:TickerItems.Count -gt 0){
            if($script:TickerIndex -ge $script:TickerItems.Count){$script:TickerIndex=0}
            $current=Set-CurrentTickerIndex $script:TickerIndex
            $script:TickerPendingNextIndex=Get-NextTickerIndex $script:TickerIndex
            $next=$script:TickerItems[$script:TickerPendingNextIndex]
        } else {
            [void](Set-CurrentTickerIndex 0)
            $script:TickerPendingNextIndex=0
        }
        $TickerBrowser.DocumentText=Get-TickerHtml $current $next
    } catch {Log ('ticker render failed: '+$_.Exception.Message)}
}

function Advance-BriefingTicker {
    try {
        if(-not [bool]$script:S.TickerEnabled){return}
        Refresh-BriefingTickerData
        if($script:TickerItems.Count -gt 0){
            $next=[int]$script:TickerPendingNextIndex
            if($next -lt 0 -or $next -ge $script:TickerItems.Count -or ($script:TickerItems.Count -gt 1 -and $next -eq $script:TickerIndex)){
                $next=Get-NextTickerIndex $script:TickerIndex
            }
            [void](Set-CurrentTickerIndex $next)
        }
        Render-BriefingTicker
    } catch {Log ('ticker advance failed: '+$_.Exception.Message)}
}

function Update-BriefingTickerLayout {
    try {
        if(-not [bool]$script:S.TickerEnabled){$TickerTopRow.Height=0;$TickerBottomRow.Height=0;if($null-ne$TickerHost){$TickerHost.Visible=$false};return}
        $fontSize=[Math]::Max(8,[Math]::Min(20,[double]$script:S.TickerFontSize))
        $h=[int][Math]::Max(29,[Math]::Min(43,($fontSize*2.05)+11))
        if($Form.ClientSize.Height -lt 290){$h=[Math]::Min($h,31)}
        $TickerHost.Visible=$true
        if([string]$script:S.TickerPosition -eq 'Bottom'){$TickerTopRow.Height=0;$TickerBottomRow.Height=$h;$Root.SetRow($TickerHost,3)}else{$TickerTopRow.Height=$h;$TickerBottomRow.Height=0;$Root.SetRow($TickerHost,1)}
    } catch {Log ('ticker layout failed: '+$_.Exception.Message)}
}

function Restart-BriefingTickerTimer {
    try {
        if($null-ne$script:TickerTimer){$script:TickerTimer.Stop();$script:TickerTimer.Dispose();$script:TickerTimer=$null}
        $script:TickerDirty=$true;$script:TickerIndex=0
        Clear-TickerPlaybackState
        Update-BriefingTickerLayout
        Refresh-BriefingTickerData $true
        Render-BriefingTicker
    } catch {Log ('ticker restart failed: '+$_.Exception.Message)}
}

function Open-TickerHistory([string]$Path) {
    try{
        if([string]::IsNullOrWhiteSpace($Path)){ $Path=[string]$script:TickerCurrentHistoryPath }
        if([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)){ return }

        # Ignore every additional click while a history board is already open or queued.
        if($script:HistoryBoardBusy){ return }
        if($null -ne $script:HistoryOpenTimer){ return }

        $script:HistoryOpenPendingPath=[IO.Path]::GetFullPath([string]$Path)

        # Leave the WebBrowser navigation callback before opening a modal form.
        # IMPORTANT: stop/dispose via the Tick sender itself. A delayed PowerShell
        # event must not rely on the local $timer variable still existing.
        $timer=New-Object System.Windows.Forms.Timer
        $timer.Interval=60
        $script:HistoryOpenTimer=$timer
        $timer.Add_Tick({
            param($sender,$e)

            # Make this a guaranteed ONE-SHOT timer before any modal UI opens.
            try{
                $sender.Stop()
                $sender.Enabled=$false
            }catch{}
            if([object]::ReferenceEquals($script:HistoryOpenTimer,$sender)){
                $script:HistoryOpenTimer=$null
            }else{
                $script:HistoryOpenTimer=$null
            }

            $selected=[string]$script:HistoryOpenPendingPath
            $script:HistoryOpenPendingPath=''

            try{$sender.Dispose()}catch{}

            if($script:HistoryBoardBusy){ return }
            if([string]::IsNullOrWhiteSpace($selected) -or -not (Test-Path -LiteralPath $selected)){ return }

            $script:HistoryBoardBusy=$true
            try{
                Show-HistoryBoard $selected
            }catch{
                Log ("queued history open failed: " + $_.Exception.ToString())
            }finally{
                # Closing the board must leave no pending reopen request behind.
                $script:HistoryBoardBusy=$false
                $script:HistoryOpenPendingPath=''
                if($null -ne $script:HistoryOpenTimer){
                    try{$script:HistoryOpenTimer.Stop()}catch{}
                    try{$script:HistoryOpenTimer.Dispose()}catch{}
                    $script:HistoryOpenTimer=$null
                }
            }
        })
        $timer.Start()
    }catch{
        Log ("ticker history open failed: " + $_.Exception.ToString())
        $script:HistoryBoardBusy=$false
        $script:HistoryOpenPendingPath=''
        if($null -ne $script:HistoryOpenTimer){
            try{$script:HistoryOpenTimer.Stop()}catch{}
            try{$script:HistoryOpenTimer.Dispose()}catch{}
            $script:HistoryOpenTimer=$null
        }
    }
}


function Fill-HistoryBoardGrid([System.Windows.Forms.DataGridView]$Grid,[string]$Filter='',[object]$Theme=$null) {
    $records=New-Object System.Collections.Generic.List[object]
    foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
        try{
            $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $dt=Get-HistoryRecordCapturedAt $o $f.LastWriteTime
            $records.Add([pscustomobject]@{Path=$f.FullName;Data=$o;CapturedAt=$dt})
        }catch{Log ('history row parse skipped: '+$f.Name+' :: '+$_.Exception.Message)}
    }
    $ordered=@($records.ToArray() | Sort-Object CapturedAt -Descending)
    $unique=New-Object System.Collections.Generic.List[object]
    foreach($rec in $ordered){
        $rawHash=''
        try{$rawHash=[string]$rec.Data.hash}catch{}
        if([string]::IsNullOrWhiteSpace($rawHash)){try{$rawHash=Get-NonoHash ([string]$rec.Data.raw)}catch{}}
        $dup=$false
        if(-not [string]::IsNullOrWhiteSpace($rawHash)){
            foreach($kept in $unique){
                $kh='';try{$kh=[string]$kept.Data.hash}catch{}
                if([string]::IsNullOrWhiteSpace($kh)){try{$kh=Get-NonoHash ([string]$kept.Data.raw)}catch{}}
                if($kh -eq $rawHash -and [Math]::Abs((([datetime]$kept.CapturedAt)-([datetime]$rec.CapturedAt)).TotalSeconds) -le 120){$dup=$true;break}
            }
        }
        if(-not $dup){$unique.Add($rec)}else{Log ('history duplicate collapsed path=' + [IO.Path]::GetFileName([string]$rec.Path))}
    }
    # In the history board, whole-ticker-excluded briefings are grouped at the
    # very bottom. Active rows remain newest-first, so excluding a briefing
    # immediately exposes the next active briefing near the top.
    $displayRecords=@($unique.ToArray() | Sort-Object @{Expression={$x=$false;try{$x=[bool]$_.Data.tickerExcluded}catch{};if($x){1}else{0}};Ascending=$true}, @{Expression={[datetime]$_.CapturedAt};Descending=$true})
    $Grid.Rows.Clear()
    $regularCount=0
    foreach($rec in $displayRecords){
        $o=$rec.Data
        $regular=Test-HistoryRecordRegularBriefing $o
        $manual=([string]$o.kind -eq 'manual-current')
        if(-not $regular -and -not $manual){continue}
        if($regular){$regularCount++}
        if(-not [string]::IsNullOrWhiteSpace($Filter)){
            $hay=([string]$o.title)+"`n"+([string]$o.raw)
            if($hay.IndexOf($Filter,[System.StringComparison]::OrdinalIgnoreCase) -lt 0){continue}
        }
        $wholeExcluded=$false
        try{$wholeExcluded=[bool]$o.tickerExcluded}catch{}
        $partsExcluded=@(Get-HistoryTickerExcludedParts $o)
        $mainExcluded=$false
        try{$mainExcluded=[bool]$o.mainExcluded}catch{}
        $tickerStatus=if($manual){'-'}elseif($wholeExcluded){'X'}elseif($partsExcluded.Count -gt 0){'△'}else{'O'}
        $isCurrent=$false
        try{
            $recEvent='';try{$recEvent=[string]$o.eventId}catch{}
            $recHash='';try{$recHash=[string]$o.hash}catch{}
            if([string]::IsNullOrWhiteSpace($recHash)){$recHash=Get-NonoHash ([string]$o.raw)}
            $curHash=Get-NonoHash ([string]$script:MainRawText)
            $isCurrent=(((-not [string]::IsNullOrWhiteSpace($recEvent)) -and $recEvent -eq [string]$script:MainEventId) -or ($recHash -eq $curHash))
        }catch{}
        $mainStatus=if($mainExcluded){'X'}else{'O'}
        $dt=[datetime]$rec.CapturedAt
        $pinned=Test-HistoryPinnedRecord $o
        $displayTitle=(if($pinned){'★ '}else{''})+(Remove-NonoBriefingMarker ([string]$o.title))
        $n=$Grid.Rows.Add($dt.ToString('MM-dd'),$dt.ToString('HH:mm'),$displayTitle,$tickerStatus,$mainStatus)
        $Grid.Rows[$n].Tag=[string]$rec.Path
        if(($wholeExcluded -or $mainExcluded) -and $null -ne $Theme){
            try{$Grid.Rows[$n].DefaultCellStyle.ForeColor=C $Theme.Muted}catch{}
        }
    }
    return [pscustomobject]@{StoredCount=$ordered.Count;UniqueCount=$displayRecords.Count;DisplayedCount=$Grid.Rows.Count;RegularCount=$regularCount}
}

function Load-HistoryBoardLayout {
    $fallback=[pscustomobject]@{
        Width=[int]$script:S.HistoryBoardWidth
        Height=[int]$script:S.HistoryBoardHeight
        X=[int]$script:S.HistoryBoardX
        Y=[int]$script:S.HistoryBoardY
        Maximized=[bool]$script:S.HistoryBoardMaximized
        SplitDistance=[int]$script:S.HistoryBoardSplitDistance
        ColumnWeights=[string]$script:S.HistoryBoardColumnWeights
        ColumnOrder=[string]$script:S.HistoryBoardColumnOrder
    }
    try{
        if(Test-Path -LiteralPath $HistoryLayoutPath){
            $r=Get-Content -LiteralPath $HistoryLayoutPath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach($n in @('Width','Height','X','Y','Maximized','SplitDistance','ColumnWeights','ColumnOrder')){
                if($null -ne $r.$n){$fallback.$n=$r.$n}
            }
        }
    }catch{Log ('history layout load failed: '+$_.Exception.Message)}
    return $fallback
}

function Save-HistoryBoardLayout($Dlg,$Split,$Grid) {
    try{
        if($null -eq $Dlg -or $Dlg.IsDisposed){return}
        $bounds=if($Dlg.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal){$Dlg.Bounds}else{$Dlg.RestoreBounds}
        if($bounds.Width -lt 840 -or $bounds.Height -lt 540){return}

        $weights=New-Object System.Collections.Generic.List[string]
        foreach($name in @('date','time','title','ticker','main')){
            $v=[double]$Grid.Columns[$name].FillWeight
            $weights.Add($v.ToString('0.###',[System.Globalization.CultureInfo]::InvariantCulture))
        }
        $orderedCols=@($Grid.Columns | Sort-Object DisplayIndex)
        $order=New-Object System.Collections.Generic.List[string]
        foreach($col in $orderedCols){$order.Add([string]$col.Name)}

        $layout=[ordered]@{
            Width=[int]$bounds.Width
            Height=[int]$bounds.Height
            X=[int]$bounds.Left
            Y=[int]$bounds.Top
            Maximized=($Dlg.WindowState -eq [System.Windows.Forms.FormWindowState]::Maximized)
            SplitDistance=[int]$Split.SplitterDistance
            ColumnWeights=($weights.ToArray() -join ',')
            ColumnOrder=($order.ToArray() -join ',')
        }

        # Keep main settings in sync, but history_layout.json is the authoritative
        # board-layout store so later main-window saves cannot reset it.
        $script:S.HistoryBoardWidth=[int]$layout.Width
        $script:S.HistoryBoardHeight=[int]$layout.Height
        $script:S.HistoryBoardX=[int]$layout.X
        $script:S.HistoryBoardY=[int]$layout.Y
        $script:S.HistoryBoardMaximized=[bool]$layout.Maximized
        $script:S.HistoryBoardSplitDistance=[int]$layout.SplitDistance
        $script:S.HistoryBoardColumnWeights=[string]$layout.ColumnWeights
        $script:S.HistoryBoardColumnOrder=[string]$layout.ColumnOrder

        $tmp=$HistoryLayoutPath+'.tmp'
        $layout | ConvertTo-Json | Set-Content -LiteralPath $tmp -Encoding UTF8
        Move-Item -LiteralPath $tmp -Destination $HistoryLayoutPath -Force
    }catch{Log ('history layout save failed: '+$_.Exception.Message)}
}

function Show-HistoryBoard([string]$SelectPath='') {
    if([string]::IsNullOrWhiteSpace($SelectPath)){
        try{
            $currentPath=Save-CurrentAnswerForHistoryBoard
            if(-not [string]::IsNullOrWhiteSpace($currentPath)){$SelectPath=$currentPath}
        }catch{}
    }
    $t=Current-Theme
    $accent=C (Get-AccentHex)
    $historyLayout=Load-HistoryBoardLayout

    $dlg=New-Object System.Windows.Forms.Form
    $dlg.Text='노노 브리핑 모아보기'
    $dlg.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterParent
    $dlg.Size=[System.Drawing.Size]::new(
        [Math]::Max(840,[Math]::Min(1800,[int]$historyLayout.Width)),
        [Math]::Max(540,[Math]::Min(1200,[int]$historyLayout.Height))
    )
    $dlg.MinimumSize=New-Object System.Drawing.Size(840,540)
    try{
        if([bool]$historyLayout.Maximized){
            $dlg.WindowState=[System.Windows.Forms.FormWindowState]::Maximized
        }
    }catch{}
    try{
        $hx=[int]$historyLayout.X
        $hy=[int]$historyLayout.Y
        if($hx -ge 0 -and $hy -ge 0){
            $pt=[System.Drawing.Point]::new($hx,$hy)
            $scr=[System.Windows.Forms.Screen]::FromPoint($pt)
            $wa=$scr.WorkingArea
            $x=[Math]::Max($wa.Left,[Math]::Min($wa.Right-$dlg.Width,$hx))
            $y=[Math]::Max($wa.Top,[Math]::Min($wa.Bottom-$dlg.Height,$hy))
            $dlg.StartPosition=[System.Windows.Forms.FormStartPosition]::Manual
            $dlg.Location=[System.Drawing.Point]::new($x,$y)
        }
    }catch{}
    $dlg.Font=Safe-Font ([string]$script:S.FontName) 9
    $dlg.BackColor=C $t.Back
    $dlg.UseWaitCursor=$false
    $dlg.Cursor=[System.Windows.Forms.Cursors]::Default

    $root=New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock=[System.Windows.Forms.DockStyle]::Fill
    $root.RowCount=3
    $root.ColumnCount=1
    $root.Margin=0
    $root.Padding=0
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,44)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
    $dlg.Controls.Add($root)

    # 헤더: 고정 좌표로 작게. DPI에서도 아이콘/제목이 뭉개지지 않게 함.
    $head=New-Object System.Windows.Forms.Panel
    $head.Dock=[System.Windows.Forms.DockStyle]::Fill
    $head.BackColor=C $t.Head
    $root.Controls.Add($head,0,0)

    $iconFrame=New-Object System.Windows.Forms.Panel
    $iconFrame.BackColor=$accent
    $iconFrame.Padding=New-Object System.Windows.Forms.Padding(2)
    $head.Controls.Add($iconFrame)

    $hi=New-Object System.Windows.Forms.PictureBox
    $hi.Dock=[System.Windows.Forms.DockStyle]::Fill
    $hi.SizeMode=[System.Windows.Forms.PictureBoxSizeMode]::Zoom
    $img=Load-ImageUnlocked (Join-Path $PSScriptRoot 'nono.png')
    if($null -ne $img){$hi.Image=$img}
    $iconFrame.Controls.Add($hi)

    $ttl=New-Object System.Windows.Forms.Label
    $ttl.Text='노노 브리핑 모아보기'
    $ttl.Font=Safe-Font ([string]$script:S.FontName) 10.5 ([System.Drawing.FontStyle]::Bold)
    $ttl.ForeColor=C $t.Text
    $ttl.BackColor=C $t.Head
    $ttl.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
    $ttl.AutoEllipsis=$true
    $head.Controls.Add($ttl)

    $count=New-Object System.Windows.Forms.Label
    $count.Text='0개 저장'
    $count.ForeColor=C $t.Muted
    $count.BackColor=C $t.Head
    $count.TextAlign=[System.Drawing.ContentAlignment]::MiddleRight
    $head.Controls.Add($count)

    $layoutHeader={
        try{
            $hh=$head.ClientSize.Height
            $iw=30
            $iy=[Math]::Max(5,[int](($hh-$iw)/2))
            $iconFrame.SetBounds(8,$iy,$iw,$iw)
            $countW=165
            $count.SetBounds([Math]::Max(80,$head.ClientSize.Width-$countW-10),0,$countW,$hh)
            $ttl.SetBounds(46,0,[Math]::Max(100,$head.ClientSize.Width-46-$countW-16),$hh)
        }catch{}
    }.GetNewClosure()

    $head.Add_SizeChanged($layoutHeader)

    # 검색/버튼
    $top=New-Object System.Windows.Forms.TableLayoutPanel
    $top.Dock=[System.Windows.Forms.DockStyle]::Fill
    $top.ColumnCount=11
    $top.Margin=0
    $top.Padding=New-Object System.Windows.Forms.Padding(7,5,7,5)
    $top.BackColor=C $t.Foot
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,84)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,92)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,84)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,110)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,92)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,96)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,120)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,84)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,84)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,2)))
    $root.Controls.Add($top,0,1)

    $search=New-Object System.Windows.Forms.TextBox
    $search.Dock=[System.Windows.Forms.DockStyle]::Fill
    $search.BackColor=C $t.Button
    $search.ForeColor=C $t.Text
    $search.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
    $top.Controls.Add($search,0,0)

    function Style-HistoryButton($b){
        $b.Dock=[System.Windows.Forms.DockStyle]::Fill
        $b.Margin=New-Object System.Windows.Forms.Padding(4,0,0,0)
        $b.FlatStyle=[System.Windows.Forms.FlatStyle]::Flat
        $b.UseVisualStyleBackColor=$false
        $b.BackColor=C $t.Button
        $b.ForeColor=C $t.Text
        $b.FlatAppearance.BorderColor=C $t.Border
    }

    $refresh=New-Object System.Windows.Forms.Button;$refresh.Text='새로고침';Style-HistoryButton $refresh;$top.Controls.Add($refresh,1,0)
    $recover=New-Object System.Windows.Forms.Button;$recover.Text='누락 복구';Style-HistoryButton $recover;$top.Controls.Add($recover,2,0)
    $folder=New-Object System.Windows.Forms.Button;$folder.Text='저장 폴더';Style-HistoryButton $folder;$top.Controls.Add($folder,3,0)
    $poolPreview=New-Object System.Windows.Forms.Button;$poolPreview.Text='후보 미리보기';Style-HistoryButton $poolPreview;$top.Controls.Add($poolPreview,4,0)
    $pin=New-Object System.Windows.Forms.Button;$pin.Text='기록 보존';Style-HistoryButton $pin;$top.Controls.Add($pin,5,0)
    $tickerWhole=New-Object System.Windows.Forms.Button;$tickerWhole.Text='브리핑 제외';Style-HistoryButton $tickerWhole;$top.Controls.Add($tickerWhole,6,0)
    $mainWhole=New-Object System.Windows.Forms.Button;$mainWhole.Text='상태판 숨김';Style-HistoryButton $mainWhole;$top.Controls.Add($mainWhole,7,0)
    $tickerParts=New-Object System.Windows.Forms.Button;$tickerParts.Text='파트 선택';Style-HistoryButton $tickerParts;$top.Controls.Add($tickerParts,8,0)
    $del=New-Object System.Windows.Forms.Button;$del.Text='선택 삭제';Style-HistoryButton $del;$top.Controls.Add($del,9,0)

    $split=New-Object System.Windows.Forms.SplitContainer
    $split.Dock=[System.Windows.Forms.DockStyle]::Fill
    $split.Orientation=[System.Windows.Forms.Orientation]::Vertical
    $split.SplitterWidth=5
    $split.BackColor=C $t.Border
    $split.Panel1.BackColor=C $t.Back
    $split.Panel2.BackColor=C $t.Back
    $root.Controls.Add($split,0,2)

    $grid=New-Object System.Windows.Forms.DataGridView
    $grid.Dock=[System.Windows.Forms.DockStyle]::Fill
    $grid.ReadOnly=$true
    $grid.AllowUserToAddRows=$false
    $grid.AllowUserToDeleteRows=$false
    $grid.AllowUserToResizeRows=$false
    $grid.RowHeadersVisible=$false
    $grid.SelectionMode=[System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect
    $grid.MultiSelect=$false
    $grid.AllowUserToOrderColumns=$true
    $grid.AutoSizeColumnsMode=[System.Windows.Forms.DataGridViewAutoSizeColumnsMode]::Fill
    $grid.BorderStyle=[System.Windows.Forms.BorderStyle]::None
    $grid.BackgroundColor=C $t.Back
    $grid.GridColor=C $t.Border
    $grid.EnableHeadersVisualStyles=$false
    $grid.ColumnHeadersDefaultCellStyle.BackColor=C $t.Head
    $grid.ColumnHeadersDefaultCellStyle.ForeColor=C $t.Text
    $grid.ColumnHeadersDefaultCellStyle.Font=Safe-Font ([string]$script:S.FontName) 9 ([System.Drawing.FontStyle]::Bold)
    $grid.ColumnHeadersHeight=32
    $grid.DefaultCellStyle.BackColor=C $t.Back
    $grid.DefaultCellStyle.ForeColor=C $t.Text
    $grid.DefaultCellStyle.SelectionBackColor=$accent
    $grid.DefaultCellStyle.SelectionForeColor=[System.Drawing.Color]::White
    $grid.RowTemplate.Height=31
    [void]$grid.Columns.Add('date','날짜')
    [void]$grid.Columns.Add('time','시간')
    [void]$grid.Columns.Add('title','제목')
    [void]$grid.Columns.Add('ticker','전광판')
    [void]$grid.Columns.Add('main','상태판')
    $grid.Columns['date'].FillWeight=18
    $grid.Columns['time'].FillWeight=18
    $grid.Columns['title'].FillWeight=100
    $grid.Columns['ticker'].FillWeight=12
    $grid.Columns['main'].FillWeight=12
    $grid.Columns['ticker'].DefaultCellStyle.Alignment=[System.Windows.Forms.DataGridViewContentAlignment]::MiddleCenter
    $grid.Columns['main'].DefaultCellStyle.Alignment=[System.Windows.Forms.DataGridViewContentAlignment]::MiddleCenter

    # Restore user-sized columns and drag order.
    try{
        $weightParts=@(([string]$historyLayout.ColumnWeights) -split ',')
        $colNames=@('date','time','title','ticker','main')
        if($weightParts.Count -eq $colNames.Count){
            for($i=0;$i -lt $colNames.Count;$i++){
                $w=0.0
                if([double]::TryParse([string]$weightParts[$i],[System.Globalization.NumberStyles]::Float,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$w) -and $w -gt 0){
                    $grid.Columns[$colNames[$i]].FillWeight=[single]$w
                }
            }
        }
    }catch{}
    try{
        $order=@(([string]$historyLayout.ColumnOrder) -split ',')
        $seen=New-Object 'System.Collections.Generic.HashSet[string]'
        $display=0
        foreach($name in $order){
            $n=[string]$name
            if($grid.Columns.Contains($n) -and $seen.Add($n)){
                $grid.Columns[$n].DisplayIndex=$display
                $display++
            }
        }
    }catch{}

    $split.Panel1.Controls.Add($grid)

    $preview=New-Object System.Windows.Forms.WebBrowser
    $preview.Dock=[System.Windows.Forms.DockStyle]::Fill
    $preview.ScriptErrorsSuppressed=$true
    $preview.IsWebBrowserContextMenuEnabled=$true
    $preview.WebBrowserShortcutsEnabled=$true
    $split.Panel2.Controls.Add($preview)

    # WebBrowser can occasionally accept DocumentText before its child HWND is
    # fully ready when the dialog is opened from the ticker. Keep the requested
    # HTML and retry only while the preview is still blank.
    $previewState=[pscustomobject]@{Html='';Attempts=0}
    $previewBindTimer=New-Object System.Windows.Forms.Timer
    $previewBindTimer.Interval=160
    $previewBindTimer.Add_Tick({
        try{
            if($dlg.IsDisposed -or $preview.IsDisposed){$previewBindTimer.Stop();return}
            $hasText=$false
            try{$hasText=($null -ne $preview.Document -and $null -ne $preview.Document.Body -and -not [string]::IsNullOrWhiteSpace([string]$preview.Document.Body.InnerText))}catch{}
            if($hasText -or [string]::IsNullOrWhiteSpace([string]$previewState.Html)){
                $previewBindTimer.Stop()
                return
            }
            $previewState.Attempts=[int]$previewState.Attempts+1
            if([int]$previewState.Attempts -le 4){
                $preview.DocumentText=[string]$previewState.Html
            }else{
                $previewBindTimer.Stop()
            }
        }catch{try{$previewBindTimer.Stop()}catch{}}
    }.GetNewClosure())

    $preview.Add_Navigating({
        param($sender,$e)
        try{$dlg.Cursor=[System.Windows.Forms.Cursors]::Default}catch{}
        try{
            if($null -eq $e.Url){return}
            $u=[string]$e.Url.AbsoluteUri
            if($u -eq 'about:blank' -or $u -like 'about:blank*'){return}
            if($u -match '^https?://'){
                $e.Cancel=$true
                try{Start-Process $u}catch{}
            }
        }catch{}
    })

    $updateTickerControls={
        try{
            if($grid.SelectedRows.Count -eq 0){
                $pin.Enabled=$false
                $tickerWhole.Enabled=$false
                $mainWhole.Enabled=$false
                $tickerParts.Enabled=$false
                return
            }
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){
                $pin.Enabled=$false
                $tickerWhole.Enabled=$false
                $mainWhole.Enabled=$false
                $tickerParts.Enabled=$false
                return
            }
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $regular=Test-HistoryRecordRegularBriefing $o
            $manual=([string]$o.kind -eq 'manual-current')
            $pin.Enabled=$true
            $pin.Text=if(Test-HistoryPinnedRecord $o){'보존 해제'}else{'기록 보존'}
            $tickerWhole.Enabled=$regular
            $mainWhole.Enabled=($regular -or $manual)
            $tickerParts.Enabled=$regular
            $mainExcluded=$false;try{$mainExcluded=[bool]$o.mainExcluded}catch{}
            $mainWhole.Text=if($mainExcluded){if($manual){'현재 답변 표시'}else{'상태판 표시'}}elseif($manual){'현재 답변 숨김'}else{'상태판 숨김'}
            if(-not $regular){
                $tickerWhole.Text='브리핑 제외'
                return
            }
            $excluded=$false
            try{$excluded=[bool]$o.tickerExcluded}catch{}
            $tickerWhole.Text=if($excluded){'브리핑 포함'}else{'브리핑 제외'}
        }catch{}
    }.GetNewClosure()

    $showSelected={
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $sum=@($o.summary)
            $dlg.UseWaitCursor=$false
            $dlg.Cursor=[System.Windows.Forms.Cursors]::Default
            $previewState.Html=Build-MainSummaryHtml ([string]$o.raw) ([string]$script:S.FontName) ([double]$script:S.FontSize) $t.Back $t.Text $sum $true
            $previewState.Attempts=0
            $preview.DocumentText=[string]$previewState.Html
            $previewBindTimer.Stop()
            $previewBindTimer.Start()
            & $updateTickerControls
        }catch{
            Log ("history preview render failed: "+$_.Exception.Message)
        }
    }

    $loadRows={
        try{
            $filter=[string]$search.Text
            $stats=Fill-HistoryBoardGrid $grid $filter $t
            $count.Text=($stats.DisplayedCount.ToString()+'개 표시 · 정기브리핑 '+$stats.RegularCount+'개 · 전체 '+$stats.StoredCount+'개 저장')

            if($grid.Rows.Count -gt 0){
                $grid.ClearSelection()
                $target=$null
                if(-not [string]::IsNullOrWhiteSpace($SelectPath)){
                    foreach($row in $grid.Rows){
                        try{
                            $rowPath=[IO.Path]::GetFullPath([string]$row.Tag)
                            $wanted=[IO.Path]::GetFullPath([string]$SelectPath)
                            if([string]::Equals($rowPath,$wanted,[System.StringComparison]::OrdinalIgnoreCase)){
                                $target=$row
                                break
                            }
                        }catch{}
                    }
                }
                if($null -eq $target){$target=$grid.Rows[0]}
                $target.Selected=$true
                $grid.CurrentCell=$target.Cells[0]
                & $showSelected
            }else{
                $previewState.Html='<html><meta charset="utf-8"><body style="font-family:Malgun Gothic;padding:24px;">저장된 브리핑이 없습니다.</body></html>'
                $previewState.Attempts=0
                $preview.DocumentText=[string]$previewState.Html
            }
        }catch{
            Log ("history board load failed: "+$_.Exception.Message)
        }
    }


    $grid.Add_SelectionChanged($showSelected)
    $refresh.Add_Click($loadRows)
    $poolPreview.Add_Click({
        try{
            Show-TickerPoolPreview $dlg
            & $loadRows
            & $updateTickerControls
        }catch{Log ('history candidate preview failed: '+$_.Exception.Message)}
    })
    $recover.Add_Click({
        try{
            if(-not $script:WebView2Connected){
                [System.Windows.Forms.MessageBox]::Show(
                    '노노 채팅 연결 후 사용할 수 있습니다.',
                    '누락 브리핑 복구',
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Information
                ) | Out-Null
                return
            }

            $recover.Enabled=$false
            $recover.Text='복구 0/'+[int]$script:S.HistoryRecoveryCount
            $script:HistoryRecoveryCompletionCallback=$null
            $script:HistoryRecoveryProgressCallback=$null
            Stop-HistoryRecovery 'manual-restart'

            $script:HistoryRecoveryProgressCallback={
                param($seen,$target,$assistantCount,$scrolls)
                try{
                    if(-not $dlg.IsDisposed){$recover.Text=('복구 '+$seen+'/'+$target)}
                }catch{}
            }.GetNewClosure()

            $script:HistoryRecoveryCompletionCallback={
                param($reason,$seen,$target)
                try{
                    if(-not $dlg.IsDisposed){
                        $recover.Enabled=$true
                        $recover.Text='누락 복구'
                        & $loadRows
                    }
                }catch{}
            }.GetNewClosure()

            Start-HistoryRecovery
        }catch{
            $recover.Enabled=$true
            $recover.Text='누락 복구'
            Log ('history board recovery start failed: '+$_.Exception.Message)
        }
    })
    $search.Add_TextChanged($loadRows)
    $folder.Add_Click({try{Start-Process explorer.exe $HistoryDir}catch{}})
    $pin.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $newPinned=(-not (Test-HistoryPinnedRecord $o))
            Set-HistoryPinned $path $newPinned
            if(-not $newPinned){try{[void](Invoke-HistoryRetentionCleanup $true)}catch{}}
            & $loadRows
            & $updateTickerControls
        }catch{Log ('history pin toggle failed: '+$_.Exception.Message)}
    })
    $tickerWhole.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            if(-not (Test-HistoryRecordRegularBriefing $o)){return}
            $excluded=$false
            try{$excluded=[bool]$o.tickerExcluded}catch{}
            Set-HistoryTickerWholeExcluded $path (-not $excluded)
            Refresh-TickersAfterHistoryPreference
            & $loadRows
            & $updateTickerControls
        }catch{
            Log ("history whole ticker toggle failed: "+$_.Exception.Message)
        }
    })

    $mainWhole.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $regular=Test-HistoryRecordRegularBriefing $o
            $manual=([string]$o.kind -eq 'manual-current')
            if(-not $regular -and -not $manual){return}
            $mainExcluded=$false;try{$mainExcluded=[bool]$o.mainExcluded}catch{}
            $newHidden=(-not $mainExcluded)
            Set-HistoryMainExcluded $path $newHidden
            if($newHidden){
                Sync-MainPanelToLatestActiveBriefing
            }else{
                Show-MainPanelFromHistoryRecord $path
            }
            & $loadRows
            & $updateTickerControls
        }catch{
            Log ("history main-panel toggle failed: "+$_.Exception.Message)
        }
    })

    $tickerParts.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            if(-not (Test-HistoryRecordRegularBriefing $o)){return}
            if(Show-HistoryTickerPartSelector $path $dlg){
                & $loadRows
                & $updateTickerControls
            }
        }catch{
            Log ("history part selector failed: "+$_.Exception.Message)
        }
    })

    $del.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path)){return}
            $r=[System.Windows.Forms.MessageBox]::Show('선택한 기록을 삭제할까요?','노노 모아보기',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question)
            if($r -eq [System.Windows.Forms.DialogResult]::Yes){
                $wasCurrent=$false
                try{
                    $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
                    $recordEvent='';try{$recordEvent=[string]$o.eventId}catch{}
                    $recordHash='';try{$recordHash=[string]$o.hash}catch{}
                    if([string]::IsNullOrWhiteSpace($recordHash)){$recordHash=Get-NonoHash ([string]$o.raw)}
                    $currentHash=Get-NonoHash ([string]$script:MainRawText)
                    $wasCurrent=(((-not [string]::IsNullOrWhiteSpace($recordEvent)) -and $recordEvent -eq [string]$script:MainEventId) -or ($recordHash -eq $currentHash))
                }catch{}
                Remove-Item $path -Force -ErrorAction SilentlyContinue
                $script:TickerDirty=$true
                if($wasCurrent){try{Sync-MainPanelToLatestActiveBriefing}catch{}}
                & $loadRows
                Render-BriefingTicker
            }
        }catch{}
    })

    $applySplit={
        try{
            & $layoutHeader
            $available=[Math]::Max(1,$split.ClientSize.Width-$split.SplitterWidth)
            $max=[Math]::Max(220,$available-300)
            $savedDistance=[int]$historyLayout.SplitDistance
            if($savedDistance -gt 0){
                $desired=[Math]::Max(220,[Math]::Min($max,$savedDistance))
            }else{
                $pct=[Math]::Max(22,[Math]::Min(60,[int]$script:S.HistoryBoardSplitPercent))
                $desired=[int]($available*($pct/100.0))
                $desired=[Math]::Max(220,[Math]::Min($max,$desired))
            }
            if($desired -gt 0 -and $desired -lt $available){$split.SplitterDistance=$desired}
        }catch{}
    }.GetNewClosure()

    $historyLayoutState=[pscustomobject]@{Ready=$false}
    $historyLayoutSaveTimer=New-Object System.Windows.Forms.Timer
    $historyLayoutSaveTimer.Interval=350
    $historyLayoutSaveTimer.Add_Tick({
        try{
            $historyLayoutSaveTimer.Stop()
            if([bool]$historyLayoutState.Ready){
                Save-HistoryBoardLayout $dlg $split $grid
                Save-Settings
            }
        }catch{}
    }.GetNewClosure())

    $scheduleHistoryLayoutSave={
        try{
            if(-not [bool]$historyLayoutState.Ready){return}
            $historyLayoutSaveTimer.Stop()
            $historyLayoutSaveTimer.Start()
        }catch{}
    }.GetNewClosure()

    $onHistoryShown={
        try{
            $dlg.UseWaitCursor=$false
            $dlg.Cursor=[System.Windows.Forms.Cursors]::Default
            [System.Windows.Forms.Cursor]::Current=[System.Windows.Forms.Cursors]::Default
            & $layoutHeader
            & $applySplit
            & $loadRows
            & $showSelected
            $historyLayoutState.Ready=$true
        }catch{
            Log ("history shown failed: "+$_.Exception.Message)
        }
    }.GetNewClosure()
    $dlg.Add_Shown($onHistoryShown)

    $onHistoryResize={
        try{& $layoutHeader}catch{}
    }.GetNewClosure()
    $dlg.Add_Resize($onHistoryResize)
    $dlg.Add_ResizeEnd($scheduleHistoryLayoutSave)
    $dlg.Add_Move($scheduleHistoryLayoutSave)
    $split.Add_SplitterMoved($scheduleHistoryLayoutSave)
    $grid.Add_ColumnWidthChanged($scheduleHistoryLayoutSave)
    $grid.Add_ColumnDisplayIndexChanged($scheduleHistoryLayoutSave)

    $dlg.Add_FormClosing({
        try{
            try{$previewBindTimer.Stop();$previewBindTimer.Dispose()}catch{}
            try{$historyLayoutSaveTimer.Stop();$historyLayoutSaveTimer.Dispose()}catch{}
            $script:HistoryRecoveryCompletionCallback=$null
            $script:HistoryRecoveryProgressCallback=$null
            Save-HistoryBoardLayout $dlg $split $grid
            Save-Settings
        }catch{}
    })

    & $layoutHeader

    $miniWasTop=$false
    try{
        if((Test-TickerMiniShown) -and $null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){
            $miniWasTop=[bool]$script:TickerMiniForm.TopMost
            $script:TickerMiniForm.TopMost=$false
        }
    }catch{}

    try{
        if($Form.Visible){[void]$dlg.ShowDialog($Form)}
        else{[void]$dlg.ShowDialog()}
    }finally{
        try{
            if((Test-TickerMiniShown) -and $null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){
                $script:TickerMiniForm.TopMost=$miniWasTop
                if($miniWasTop){
                    [NonoNative]::ReassertTopMostNoActivate($script:TickerMiniForm)
                }
                # Do not rebuild the HTML here. The shared requestAnimationFrame
                # engine keeps its exact in-flight position while the dialog is open.
            }
        }catch{}
    }
}


function Build-NonoDetailHtml(
    [string]$Text,[string]$FontName,[double]$FontSize,[string]$BackColor,[string]$TextColor
) {
    $font=Css-EncodeFont $FontName
    $fs=[Math]::Max(8,[Math]::Min(24,[double]$FontSize))
    $parts=New-Object System.Collections.Generic.List[string]
    $inCode=$false
    $codeLines=New-Object System.Collections.Generic.List[string]
    $nonEmptyIndex=0

    foreach($rawLine in ([string]$Text -split "`r?`n")){
        $line=[string]$rawLine
        $trim=$line.Trim()

        if($trim -eq '```'){
            if($inCode){
                $code=Html-Encode ($codeLines -join "`r`n")
                $parts.Add('<pre>' + $code + '</pre>')
                $codeLines.Clear(); $inCode=$false
            } else { $inCode=$true }
            continue
        }
        if($inCode){ $codeLines.Add($line); continue }

        if([string]::IsNullOrWhiteSpace($trim)){
            $parts.Add('<div class="gap"></div>')
            continue
        }

        if($trim -eq '자세히 보기'){
            $parts.Add('<div class="detail-separator">자세히 보기</div>')
            $nonEmptyIndex++
            continue
        }

        if($trim -match '^#{1,6}\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="section-title">' + $safe + '</div>')
            $nonEmptyIndex++
            continue
        }

        if($trim -match '^[•*-]\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="bullet"><span class="bulletmark">•</span><span>' + $safe + '</span></div>')
            $nonEmptyIndex++
            continue
        }

        if($trim -match '^>\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="quote">' + $safe + '</div>')
            $nonEmptyIndex++
            continue
        }

        $safe=Convert-InlineNonoMarkupToHtml $trim
        $cls = if($nonEmptyIndex -lt 5){ 'summary' } else { 'paragraph' }
        $parts.Add('<div class="' + $cls + '">' + $safe + '</div>')
        $nonEmptyIndex++
    }

    if($inCode -and $codeLines.Count -gt 0){
        $code=Html-Encode ($codeLines -join "`r`n")
        $parts.Add('<pre>' + $code + '</pre>')
    }

    $body=$parts -join "`r`n"
    return @"
<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge">
<style>
html,body{margin:0;padding:0;width:100%;height:100%;background:$BackColor;color:$TextColor;overflow:hidden;}
body{font-family:'$font','Segoe UI Emoji','Segoe UI Symbol','Malgun Gothic',sans-serif;font-size:${fs}pt;}
#viewport{box-sizing:border-box;width:100%;height:100%;padding:8px 12px 14px 12px;overflow-y:auto;overflow-x:hidden;word-wrap:break-word;}
.summary{font-weight:600;line-height:1.55em;margin:0 0 5px 0;}
.detail-separator{font-weight:700;font-size:1.06em;line-height:1.5em;margin:14px 0 8px 0;padding-top:8px;border-top:1px solid #E1E4E8;}.section-title{font-weight:700;font-size:1.08em;line-height:1.5em;margin:13px 0 5px 0;padding-top:2px;}
.paragraph{line-height:1.58em;margin:0 0 8px 0;}
.bullet{display:flex;gap:7px;line-height:1.55em;margin:0 0 5px 0;}
.bulletmark{flex:0 0 auto;font-weight:700;}
.quote{border-left:3px solid #D8DCE4;padding:3px 0 3px 9px;margin:5px 0 8px 0;color:#555B66;line-height:1.55em;}
.gap{height:5px;}
pre{white-space:pre-wrap;background:#F5F6F8;border:1px solid #E3E5E9;padding:8px 10px;margin:6px 0 10px 0;font-family:Consolas,'Malgun Gothic',monospace;line-height:1.45em;}
strong{font-weight:700;} em{font-style:italic;} a{color:#1565C0;text-decoration:underline;text-underline-offset:2px;} a:hover{color:#0D47A1;}
</style></head><body><div id="viewport">$body</div></body></html>
"@
}

function Set-NonoDetailHtml(
    [System.Windows.Forms.WebBrowser]$Browser,[string]$Text,[string]$FontName,[double]$FontSize,[string]$BackColor,[string]$TextColor
) {
    try {
        if($null -eq $Browser -or $Browser.IsDisposed){ return }
        $Browser.DocumentText=Build-NonoDetailHtml $Text $FontName $FontSize $BackColor $TextColor
    } catch { Log ('detail structured render failed: ' + $_.Exception.Message) }
}

$script:MainRawText = '아직 동기화된 노노 답변이 없습니다.'
$script:MainSummaryLines = @()
$script:MainMessageId = ''
$script:MainConversationId = ''
$script:MainMessageTimestamp = ''
$script:MainEventId = ''


# Root layout
$Root = New-Object System.Windows.Forms.TableLayoutPanel
$Root.Dock = [System.Windows.Forms.DockStyle]::Fill
$Root.RowCount = 5
$Root.ColumnCount = 1
$Root.Margin = 0
$Root.Padding = New-Object System.Windows.Forms.Padding(1)
$HeaderRow = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,48)
$TickerTopRow = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,31)
$BodyRow   = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)
$TickerBottomRow = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,0)
$FooterRow = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,56)
[void]$Root.RowStyles.Add($HeaderRow)
[void]$Root.RowStyles.Add($TickerTopRow)
[void]$Root.RowStyles.Add($BodyRow)
[void]$Root.RowStyles.Add($TickerBottomRow)
[void]$Root.RowStyles.Add($FooterRow)
$Form.Controls.Add($Root)

# Header — explicit responsive layout.
$Header = New-Object System.Windows.Forms.Panel
$Header.Dock = [System.Windows.Forms.DockStyle]::Fill
$Header.Margin = 0
$Header.Padding = 0
$Root.Controls.Add($Header,0,0)

$Dot = New-Object System.Windows.Forms.Panel
$Dot.Padding = New-Object System.Windows.Forms.Padding(2)
$Header.Controls.Add($Dot)

$DotImage = New-Object System.Windows.Forms.PictureBox
$DotImage.Dock = [System.Windows.Forms.DockStyle]::Fill
$DotImage.Margin = 0
$DotImage.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
$mainNonoImage=Load-ImageUnlocked (Join-Path $PSScriptRoot 'nono.png')
if($null -ne $mainNonoImage){
    try { $DotImage.Image=New-Object System.Drawing.Bitmap($mainNonoImage,30,30) }
    catch { $DotImage.Image=$mainNonoImage }
}
$Dot.Controls.Add($DotImage)

$Title = New-Object System.Windows.Forms.Label
$Title.Text = '노노 개인 상태판'
$Title.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$Title.AutoEllipsis = $true
$Header.Controls.Add($Title)

$Sync = New-Object System.Windows.Forms.Label
$Sync.Text = 'WebView2 준비 중'
$Sync.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
$Sync.AutoEllipsis = $true
$Header.Controls.Add($Sync)

$TopBtn = New-Object System.Windows.Forms.Button
$TopBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$TopBtn.Margin = 0
$TopBtn.Text = if($Form.TopMost){'항상 위'}else{'일반'}
$Header.Controls.Add($TopBtn)

$CfgBtn = New-Object System.Windows.Forms.Button
$CfgBtn.Text = '⚙'
$CfgBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$CfgBtn.Margin = 0
$Header.Controls.Add($CfgBtn)

$CloseBtn = New-Object System.Windows.Forms.Button
$CloseBtn.Text = '×'
$CloseBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$CloseBtn.Margin = 0
$Header.Controls.Add($CloseBtn)

# Briefing ticker — recent regular briefing summary parts.
$TickerHost=New-Object System.Windows.Forms.Panel
$TickerHost.Dock=[System.Windows.Forms.DockStyle]::Fill
$TickerHost.Margin=0
$TickerHost.Padding=0
$Root.Controls.Add($TickerHost,0,1)

$TickerBrowser=New-Object System.Windows.Forms.WebBrowser
Initialize-TickerWebBrowser $TickerBrowser
$TickerHost.Controls.Add($TickerBrowser)

# Body - HTML renderer so original emoji such as 🎮 📈 ⚽ 🐶 remain visible.
$Body = New-Object System.Windows.Forms.WebBrowser
$Body.Dock = [System.Windows.Forms.DockStyle]::Fill
$Body.Margin = New-Object System.Windows.Forms.Padding(10,2,10,2)
$Body.ScriptErrorsSuppressed = $true
$Body.IsWebBrowserContextMenuEnabled = $true
$Body.WebBrowserShortcutsEnabled = $true
$Body.AllowWebBrowserDrop = $false
$Root.Controls.Add($Body,0,2)


# Load the separately cached five-line summary first.
try {
    if(Test-Path $WebView2SummaryPath){
        $cachedSummaryJson=Get-Content $WebView2SummaryPath -Raw -Encoding UTF8
        if(-not [string]::IsNullOrWhiteSpace($cachedSummaryJson)){
            $cachedSummaryObj=$cachedSummaryJson | ConvertFrom-Json
            $script:MainSummaryLines=@(Normalize-SummaryLines @($cachedSummaryObj))
            Log ("cached summary loaded summaryCount=" + $script:MainSummaryLines.Count)
        }
    }
} catch {
    $script:MainSummaryLines=@()
    Log ("cached summary load failed: " + $_.Exception.Message)
}

# Populate the main status panel immediately from the last successful
# WebView2 extraction. This avoids an empty panel while ChatGPT reloads.
try {
    if(Test-Path $WebView2LatestPath){
        $cachedRaw=Get-Content $WebView2LatestPath -Raw -Encoding UTF8
        if(-not [string]::IsNullOrWhiteSpace([string]$cachedRaw)){
            Accept-NonoRaw ([string]$cachedRaw) ([string]$script:S.NonoUrl) $false 'WebView2-cache' $script:MainSummaryLines $false
            $script:WebView2BaselineReady=$false
            Log ("cached WebView2 answer loaded length=" + ([string]$cachedRaw).Length)
        }
    }
} catch {
    Log ("cached WebView2 answer load failed: " + $_.Exception.Message)
}



# Footer responsive table
$Footer = New-Object System.Windows.Forms.TableLayoutPanel
$Footer.Dock = [System.Windows.Forms.DockStyle]::Fill
$Footer.RowCount = 1
$Footer.ColumnCount = 4
$Footer.Margin = 0
$Footer.Padding = New-Object System.Windows.Forms.Padding(10,9,8,9)
$ColOpen = New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,92)
$ColHistory = New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,92)
$ColHide = New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,82)
$ColHint = New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)
[void]$Footer.ColumnStyles.Add($ColOpen)
[void]$Footer.ColumnStyles.Add($ColHistory)
[void]$Footer.ColumnStyles.Add($ColHide)
[void]$Footer.ColumnStyles.Add($ColHint)
$Root.Controls.Add($Footer,0,4)

$Open = New-Object System.Windows.Forms.Button
$Open.Text = '노노 열기'
$Open.Dock = [System.Windows.Forms.DockStyle]::Fill
$Open.Margin = New-Object System.Windows.Forms.Padding(0,0,6,0)
$Open.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$Footer.Controls.Add($Open,0,0)

$HistoryBtn = New-Object System.Windows.Forms.Button
$HistoryBtn.Text = '모아보기'
$HistoryBtn.Dock = [System.Windows.Forms.DockStyle]::Fill
$HistoryBtn.Margin = New-Object System.Windows.Forms.Padding(0,0,6,0)
$HistoryBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$Footer.Controls.Add($HistoryBtn,1,0)

$Hide = New-Object System.Windows.Forms.Button
$Hide.Text = '트레이로'
$Hide.Dock = [System.Windows.Forms.DockStyle]::Fill
$Hide.Margin = New-Object System.Windows.Forms.Padding(0,0,8,0)
$Hide.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$Footer.Controls.Add($Hide,2,0)

$Hint = New-Object System.Windows.Forms.Label
$Hint.Text = '최신 노노 답변 상단 5줄 요약'
$Hint.Dock = [System.Windows.Forms.DockStyle]::Fill
$Hint.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$Hint.AutoEllipsis = $true
$Footer.Controls.Add($Hint,3,0)


# Explicit resize hit-zones for the MAIN black widget.
# Borderless WinForms child controls can otherwise swallow edge hit testing.
$MainResizeThickness = 8

$MainResizeMouseDown = {
    param($sender,$e)
    if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){
        try { [NonoNative]::BeginResize($Form,[int]$sender.Tag) }
        catch { Log ("main resize failed: " + $_.Exception.Message) }
    }
}

function New-MainResizeZone([int]$Hit,[System.Windows.Forms.Cursor]$Cursor) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Tag = $Hit
    $p.Cursor = $Cursor
    $p.TabStop = $false
    $p.BackColor = $Form.BackColor
    $p.Add_MouseDown($MainResizeMouseDown)
    $Form.Controls.Add($p)
    $p.BringToFront()
    return $p
}

$MRLeft        = New-MainResizeZone 10 ([System.Windows.Forms.Cursors]::SizeWE)
$MRRight       = New-MainResizeZone 11 ([System.Windows.Forms.Cursors]::SizeWE)
$MRTop         = New-MainResizeZone 12 ([System.Windows.Forms.Cursors]::SizeNS)
$MRTopLeft     = New-MainResizeZone 13 ([System.Windows.Forms.Cursors]::SizeNWSE)
$MRTopRight    = New-MainResizeZone 14 ([System.Windows.Forms.Cursors]::SizeNESW)
$MRBottom      = New-MainResizeZone 15 ([System.Windows.Forms.Cursors]::SizeNS)
$MRBottomLeft  = New-MainResizeZone 16 ([System.Windows.Forms.Cursors]::SizeNESW)
$MRBottomRight = New-MainResizeZone 17 ([System.Windows.Forms.Cursors]::SizeNWSE)
$MainResizeZones = @($MRLeft,$MRRight,$MRTop,$MRTopLeft,$MRTopRight,$MRBottom,$MRBottomLeft,$MRBottomRight)

function Layout-MainResizeZones {
    $t = [int]$MainResizeThickness
    $cw = [int]$Form.ClientSize.Width
    $ch = [int]$Form.ClientSize.Height
    if($cw -le ($t*2) -or $ch -le ($t*2)){ return }

    $MRTopLeft.SetBounds(0,0,$t,$t)
    $MRTopRight.SetBounds(($cw-$t),0,$t,$t)
    $MRBottomLeft.SetBounds(0,($ch-$t),$t,$t)
    $MRBottomRight.SetBounds(($cw-$t),($ch-$t),$t,$t)

    $MRTop.SetBounds($t,0,($cw-($t*2)),$t)
    $MRBottom.SetBounds($t,($ch-$t),($cw-($t*2)),$t)
    $MRLeft.SetBounds(0,$t,$t,($ch-($t*2)))
    $MRRight.SetBounds(($cw-$t),$t,$t,($ch-($t*2)))

    foreach($zone in $MainResizeZones){ $zone.BringToFront() }
}


# Tray
$Tray = New-Object System.Windows.Forms.NotifyIcon
$TrayIconPath = Join-Path $PSScriptRoot 'nono.ico'
if(Test-Path $TrayIconPath){
    try {
        $script:TrayIconObject = New-Object System.Drawing.Icon($TrayIconPath)
        $Tray.Icon = $script:TrayIconObject
    }
    catch {
        $script:TrayIconObject = [System.Drawing.SystemIcons]::Application
        $Tray.Icon = $script:TrayIconObject
    }
} else {
    $script:TrayIconObject = [System.Drawing.SystemIcons]::Application
    $Tray.Icon = $script:TrayIconObject
}
$Tray.Text = '노노 상태판'
$Tray.Visible = $true

$TrayMenu = New-Object System.Windows.Forms.ContextMenuStrip
$MenuToggle = $TrayMenu.Items.Add('상태판 열기 / 숨기기')
$MenuOpen = $TrayMenu.Items.Add('노노 내부 브라우저 열기')
$MenuTop = $TrayMenu.Items.Add('항상 위 켜기 / 끄기')
$MenuCfg = $TrayMenu.Items.Add('디자인 설정')
$MenuRead = $TrayMenu.Items.Add('최신 답변 다시 읽기')
$MenuHistory = $TrayMenu.Items.Add('브리핑 모아보기')
$MenuTickerOnly = $TrayMenu.Items.Add('전광판만 표시 / 숨기기')
$MenuOffice = $TrayMenu.Items.Add('어제 테스트판 로그인')
[void]$TrayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$MenuDiag = $TrayMenu.Items.Add('진단 상태')
$MenuPool = $TrayMenu.Items.Add('전광판 후보 미리보기')
$MenuUpdate = New-Object System.Windows.Forms.ToolStripMenuItem
$MenuUpdate.Text='업데이트'
$MenuUpdateCheck=$MenuUpdate.DropDownItems.Add('업데이트 확인')
$MenuUpdateAuto=$MenuUpdate.DropDownItems.Add('자동 확인 사용')
$MenuUpdateAuto.CheckOnClick=$true
$MenuUpdateAuto.Checked=[bool]$script:S.AutoUpdateCheck
$MenuUpdateServer=$MenuUpdate.DropDownItems.Add('업데이트 서버 설정')
[void]$TrayMenu.Items.Add($MenuUpdate)
[void]$TrayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$MenuExit = $TrayMenu.Items.Add('종료')
$Tray.ContextMenuStrip = $TrayMenu


function Save-Settings {
    try {
        [ordered]@{
            TopMost=$Form.TopMost
            X=$Form.Left
            Y=$Form.Top
            Width=$Form.ClientSize.Width
            Height=$Form.ClientSize.Height
            NonoUrl=$script:S.NonoUrl
            Opacity=[int][Math]::Round($Form.Opacity*100)
            Theme=$script:S.Theme
            AccentColor=[string]$script:S.AccentColor
            FontName=$script:S.FontName
            FontSize=$script:S.FontSize
            DetailPopupEnabled=[bool]$script:S.DetailPopupEnabled
            DetailAutoCloseSeconds=[int]$script:S.DetailAutoCloseSeconds
            DetailCloseEffect=[string]$script:S.DetailCloseEffect
            DetailFontName=[string]$script:S.DetailFontName
            DetailFontSize=[double]$script:S.DetailFontSize
            DetailPopupWidth=[int]$script:S.DetailPopupWidth
            DetailPopupHeight=[int]$script:S.DetailPopupHeight
            DetailCompactEnabled=[bool]$script:S.DetailCompactEnabled
            NotificationSoundEnabled=[bool]$script:S.NotificationSoundEnabled
            NotificationSoundType=[string]$script:S.NotificationSoundType
            SymbolCompatibilityEnabled=[bool]$script:S.SymbolCompatibilityEnabled
            KeywordFilterEnabled=[bool]$script:S.KeywordFilterEnabled
            AlertKeywords=[string]$script:S.AlertKeywords
            HistoryEnabled=[bool]$script:S.HistoryEnabled
            TickerEnabled=[bool]$script:S.TickerEnabled
            TickerPosition=[string]$script:S.TickerPosition
            TickerEffect=[string]$script:S.TickerEffect
            TickerIntervalSeconds=[int]$script:S.TickerIntervalSeconds
            TickerSourceMode=[string]$script:S.TickerSourceMode
            TickerBriefingCount=[int]$script:S.TickerBriefingCount
            TickerFontSize=[double]$script:S.TickerFontSize
            TickerBold=[bool]$script:S.TickerBold
            TickerSpeed=[string]$script:S.TickerSpeed
            TickerRepeatCount=[int]$script:S.TickerRepeatCount
            TickerHoldSeconds=[int]$script:S.TickerHoldSeconds
            TickerOrderMode=[string]$script:S.TickerOrderMode
            TickerPauseOnHover=[bool]$script:S.TickerPauseOnHover
            HistoryRecoveryCount=[int]$script:S.HistoryRecoveryCount
            HistoryAutoDeleteEnabled=[bool]$script:S.HistoryAutoDeleteEnabled
            HistoryAutoDeleteValue=[int]$script:S.HistoryAutoDeleteValue
            HistoryAutoDeleteUnit=[string]$script:S.HistoryAutoDeleteUnit
            TrayTickerEnabled=[bool]$script:S.TrayTickerEnabled
            TrayTickerMode=[string]$script:S.TrayTickerMode
            TrayTickerDocked=[bool]$script:S.TrayTickerDocked
            TrayTickerWidth=[int]$script:S.TrayTickerWidth
            TrayTickerHeight=[int]$script:S.TrayTickerHeight
            TrayTickerOpacity=[int]$script:S.TrayTickerOpacity
            TrayTickerTopMost=[bool]$script:S.TrayTickerTopMost
            TrayTickerX=[int]$script:S.TrayTickerX
            TrayTickerY=[int]$script:S.TrayTickerY
            TrayTickerTaskbarAlign=[string]$script:S.TrayTickerTaskbarAlign
            HistoryBoardWidth=[int]$script:S.HistoryBoardWidth
            HistoryBoardHeight=[int]$script:S.HistoryBoardHeight
            HistoryBoardX=[int]$script:S.HistoryBoardX
            HistoryBoardY=[int]$script:S.HistoryBoardY
            HistoryBoardSplitPercent=[int]$script:S.HistoryBoardSplitPercent
            HistoryBoardSplitDistance=[int]$script:S.HistoryBoardSplitDistance
            HistoryBoardMaximized=[bool]$script:S.HistoryBoardMaximized
            HistoryBoardColumnWeights=[string]$script:S.HistoryBoardColumnWeights
            HistoryBoardColumnOrder=[string]$script:S.HistoryBoardColumnOrder
            TrayTickerRightMargin=[int]$script:S.TrayTickerRightMargin
            UpdateManifestUrl=[string]$script:S.UpdateManifestUrl
            AutoUpdateCheck=[bool]$script:S.AutoUpdateCheck
            UpdateCheckHours=[int]$script:S.UpdateCheckHours
        } | ConvertTo-Json | Set-Content -Path $SettingsPath -Encoding UTF8
    } catch { Log ("settings save failed: " + $_.Exception.Message) }
}


function Schedule-SettingsSave([int]$DelayMs=700){
    try{
        if($null -ne $script:SettingsSaveTimer){
            $script:SettingsSaveTimer.Stop()
            $script:SettingsSaveTimer.Dispose()
            $script:SettingsSaveTimer=$null
        }
        $timer=New-Object System.Windows.Forms.Timer
        $timer.Interval=[Math]::Max(150,$DelayMs)
        $script:SettingsSaveTimer=$timer
        $timer.Add_Tick({
            try{
                $script:SettingsSaveTimer.Stop()
                $script:SettingsSaveTimer.Dispose()
                $script:SettingsSaveTimer=$null
                Save-Settings
            }catch{}
        })
        $timer.Start()
    }catch{}
}

function Format-NonoDiagTime([datetime]$Value){
    if($Value -eq [datetime]::MinValue){ return '-' }
    return $Value.ToString('yyyy-MM-dd HH:mm:ss')
}

function Get-TickerPoolManageRows {
    $rows=New-Object System.Collections.Generic.List[object]
    try{
        # Active pool is calculated by exactly the same functions as playback.
        $activeRecords=@(Get-TickerBriefingRecords $false)
        $selected=@(Select-TickerBriefingWindow $activeRecords)

        $rankByPath=@{}
        for($i=0;$i -lt $selected.Count;$i++){
            $rankByPath[[string]$selected[$i].Path]=($i+1)
        }

        # Keep whole-excluded briefings visible as context so the user can see
        # "제외" and re-include them, but they do not consume a recent-N rank.
        $allRecords=@(Get-TickerBriefingRecords $true)
        if([string]$script:S.TickerSourceMode -eq 'Today'){
            $today=(Get-Date).Date
            $context=@($allRecords | Where-Object {$_.CapturedAt.Date -eq $today})
        }else{
            $n=[Math]::Max(1,[Math]::Min(20,[int]$script:S.TickerBriefingCount))
            if($selected.Count -ge $n -and $selected.Count -gt 0){
                $cutoff=[datetime]$selected[$selected.Count-1].CapturedAt
                $context=@($allRecords | Where-Object {$_.CapturedAt -ge $cutoff})
            }else{
                $context=@($allRecords)
            }
        }

        # Active recent-N briefings stay on top; whole-excluded briefings are
        # kept for easy re-inclusion but grouped at the bottom.
        $activeContext=@($context | Where-Object {-not [bool]$_.WholeExcluded} | Sort-Object @{Expression={if($rankByPath.ContainsKey([string]$_.Path)){[int]$rankByPath[[string]$_.Path]}else{9999}};Ascending=$true}, @{Expression={[datetime]$_.CapturedAt};Descending=$true})
        $excludedContext=@($context | Where-Object {[bool]$_.WholeExcluded} | Sort-Object CapturedAt -Descending)
        $context=@($activeContext + $excludedContext)

        foreach($rec in $context){
            $path=[string]$rec.Path
            $inPool=$rankByPath.ContainsKey($path)
            $rankText=if($inPool){('#'+[int]$rankByPath[$path])}elseif([bool]$rec.WholeExcluded){'제외'}else{'대기'}
            $parts=@($rec.Lines)
            for($i=0;$i -lt $parts.Count -and $i -lt 7;$i++){
                $partNo=$i+1
                $rows.Add([pscustomobject]@{
                    Enabled=($inPool -and -not [bool]$rec.WholeExcluded -and -not(@($rec.ExcludedParts) -contains $partNo))
                    WindowRank=$rankText
                    InPool=[bool]$inPool
                    WholeExcluded=[bool]$rec.WholeExcluded
                    Path=$path
                    CapturedAt=[datetime]$rec.CapturedAt
                    PartIndex=$partNo
                    Text=[string]$parts[$i]
                })
            }
        }
    }catch{Log ('ticker pool management rows failed: '+$_.Exception.Message)}
    return @($rows.ToArray())
}


function Show-TickerPoolPreview($Owner=$null) {
    try{
        $rows=@(Get-TickerPoolManageRows)
        $f=New-Object System.Windows.Forms.Form
        $f.Text='노노 전광판 후보 관리'
        $f.Font=Safe-Font 'Malgun Gothic' 9
        $f.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterParent
        $f.ClientSize=New-Object System.Drawing.Size(980,560)
        $f.MinimumSize=New-Object System.Drawing.Size(760,430)

        $root=New-Object System.Windows.Forms.TableLayoutPanel
        $root.Dock=[System.Windows.Forms.DockStyle]::Fill;$root.RowCount=3;$root.ColumnCount=1;$root.Padding=New-Object System.Windows.Forms.Padding(8)
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,34)))
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
        $f.Controls.Add($root)

        $mode=if([string]$script:S.TickerSourceMode -eq 'Today'){'오늘 브리핑'}else{"최근 $([int]$script:S.TickerBriefingCount)회"}
        $activePaths=@($rows | Where-Object {$_.InPool} | Select-Object -ExpandProperty Path -Unique)
        $excludedPaths=@($rows | Where-Object {$_.WholeExcluded} | Select-Object -ExpandProperty Path -Unique)
        $playParts=@($rows | Where-Object {$_.Enabled}).Count
        $info=New-Object System.Windows.Forms.Label
        $info.Text=("$mode · 실제 브리핑 "+$activePaths.Count+"개 · 재생 파트 "+$playParts+"개 · 제외 브리핑 "+$excludedPaths.Count+"개")
        $info.Dock=[System.Windows.Forms.DockStyle]::Fill;$info.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
        $root.Controls.Add($info,0,0)

        $grid=New-Object System.Windows.Forms.DataGridView
        $grid.Dock=[System.Windows.Forms.DockStyle]::Fill;$grid.AllowUserToAddRows=$false;$grid.AllowUserToDeleteRows=$false;$grid.RowHeadersVisible=$false
        $grid.SelectionMode=[System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect;$grid.MultiSelect=$false;$grid.AutoSizeColumnsMode=[System.Windows.Forms.DataGridViewAutoSizeColumnsMode]::Fill
        $check=New-Object System.Windows.Forms.DataGridViewCheckBoxColumn;$check.Name='enabled';$check.HeaderText='재생';$check.FillWeight=11;[void]$grid.Columns.Add($check)
        [void]$grid.Columns.Add('rank','순번');$grid.Columns['rank'].FillWeight=14
        [void]$grid.Columns.Add('time','시간');$grid.Columns['time'].FillWeight=22
        [void]$grid.Columns.Add('part','파트');$grid.Columns['part'].FillWeight=12
        [void]$grid.Columns.Add('text','내용');$grid.Columns['text'].FillWeight=120
        foreach($r in $rows){
            $n=$grid.Rows.Add([bool]$r.Enabled,[string]$r.WindowRank,([datetime]$r.CapturedAt).ToString('MM-dd HH:mm'),('P'+[int]$r.PartIndex),[string]$r.Text)
            $grid.Rows[$n].Tag=$r
            if([bool]$r.WholeExcluded){$grid.Rows[$n].DefaultCellStyle.ForeColor=[System.Drawing.Color]::DimGray}
        }
        $root.Controls.Add($grid,0,1)

        $bar=New-Object System.Windows.Forms.FlowLayoutPanel
        $bar.Dock=[System.Windows.Forms.DockStyle]::Fill;$bar.FlowDirection=[System.Windows.Forms.FlowDirection]::RightToLeft;$bar.WrapContents=$false
        $apply=New-Object System.Windows.Forms.Button;$apply.Text='적용';$apply.Width=90;$apply.Height=30
        $cancel=New-Object System.Windows.Forms.Button;$cancel.Text='취소';$cancel.Width=90;$cancel.Height=30
        $allOn=New-Object System.Windows.Forms.Button;$allOn.Text='모두 선택';$allOn.Width=90;$allOn.Height=30
        $allOff=New-Object System.Windows.Forms.Button;$allOff.Text='모두 제외';$allOff.Width=90;$allOff.Height=30
        $briefToggle=New-Object System.Windows.Forms.Button;$briefToggle.Text='선택 브리핑 반전';$briefToggle.Width=120;$briefToggle.Height=30
        foreach($b in @($apply,$cancel,$allOn,$allOff,$briefToggle)){[void]$bar.Controls.Add($b)}
        $root.Controls.Add($bar,0,2)
        $allOn.Add_Click({foreach($row in $grid.Rows){$row.Cells['enabled'].Value=$true}})
        $allOff.Add_Click({foreach($row in $grid.Rows){$row.Cells['enabled'].Value=$false}})
        $briefToggle.Add_Click({
            if($grid.SelectedRows.Count -eq 0){return}
            $sel=$grid.SelectedRows[0].Tag
            foreach($row in $grid.Rows){
                if([string]$row.Tag.Path -eq [string]$sel.Path){
                    $row.Cells['enabled'].Value=(-not [bool]$row.Cells['enabled'].Value)
                }
            }
        })
        $cancel.Add_Click({$f.DialogResult=[System.Windows.Forms.DialogResult]::Cancel;$f.Close()})
        $apply.Add_Click({
            try{
                try{$grid.EndEdit()}catch{}
                $byPath=@{}
                foreach($row in $grid.Rows){
                    $r=$row.Tag;$path=[string]$r.Path
                    if(-not $byPath.ContainsKey($path)){$byPath[$path]=New-Object System.Collections.Generic.List[object]}
                    $byPath[$path].Add([pscustomobject]@{Part=[int]$r.PartIndex;Enabled=[bool]$row.Cells['enabled'].Value})
                }
                foreach($path in $byPath.Keys){
                    $vals=@($byPath[$path].ToArray())
                    $enabled=@($vals | Where-Object {$_.Enabled})
                    if($enabled.Count -eq 0){
                        Set-HistoryTickerWholeExcluded $path $true
                        Set-HistoryTickerExcludedParts $path @()
                    }else{
                        Set-HistoryTickerWholeExcluded $path $false
                        $ex=@($vals | Where-Object {-not $_.Enabled} | ForEach-Object {[int]$_.Part})
                        Set-HistoryTickerExcludedParts $path $ex
                    }
                }
                Refresh-TickersAfterHistoryPreference
                $f.DialogResult=[System.Windows.Forms.DialogResult]::OK;$f.Close()
            }catch{[System.Windows.Forms.MessageBox]::Show('후보 적용 실패: '+$_.Exception.Message,'노노 전광판')|Out-Null}
        })
        if($null -ne $Owner -and -not $Owner.IsDisposed){[void]$f.ShowDialog($Owner)}
        else{[void]$f.ShowDialog($Form)}
    }catch{Log ('ticker preview failed: '+$_.Exception.ToString())}
}


function Show-NonoDiagnostics {
    try{
        $f=New-Object System.Windows.Forms.Form
        $f.Text='노노 진단 상태'
        $f.Font=Safe-Font 'Malgun Gothic' 9
        $f.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterParent
        $f.ClientSize=New-Object System.Drawing.Size(760,640)
        $box=New-Object System.Windows.Forms.TextBox
        $box.Multiline=$true;$box.ReadOnly=$true;$box.ScrollBars=[System.Windows.Forms.ScrollBars]::Vertical;$box.Dock=[System.Windows.Forms.DockStyle]::Fill
        $refresh=New-Object System.Windows.Forms.Button;$refresh.Text='새로고침';$refresh.Dock=[System.Windows.Forms.DockStyle]::Bottom;$refresh.Height=36
        $fill={
            $historyCount=0;try{$historyCount=@(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue).Count}catch{}
            $tickerCount=0;try{$tickerCount=@(Get-BriefingTickerItems).Count}catch{}
            $miniVisible=$false;try{$miniVisible=(Test-TickerMiniShown)}catch{}
            $miniState='';try{$miniState=[NonoNative]::DescribeFormState($script:TickerMiniForm)}catch{$miniState='state-error: '+$_.Exception.Message}
            $miniPlayback='browser=missing'
            try{
                if($null -ne $script:TickerMiniBrowser -and -not $script:TickerMiniBrowser.IsDisposed){
                    $miniPlayback=('browser=ready document='+($null -ne $script:TickerMiniBrowser.Document)+' items='+@($script:TickerItems).Count+' index='+$script:TickerIndex)
                }
            }catch{$miniPlayback='browser=error '+$_.Exception.Message}
            $recentMini=''
            try{
                $recentMini=@(Get-Content $LogPath -Tail 120 -Encoding UTF8 -ErrorAction SilentlyContinue |
                    Where-Object {$_ -match 'mini ticker'} |
                    Select-Object -Last 12) -join "`r`n"
            }catch{}
            if([string]::IsNullOrWhiteSpace($recentMini)){$recentMini='(기록 없음)'}
            $box.Text=@"
노노 위젯 v$($script:AppVersion) 진단

연결
- WebView2 준비: $($script:WebView2Ready)
- WebView2 연결: $($script:WebView2Connected)
- Observer 설치: $($script:WebViewObserverInstalled)
- 마지막 답변 감지: $(Format-NonoDiagTime $script:WebViewLastObserverAt)`r`n- Observer heartbeat: $(Format-NonoDiagTime $script:WebViewObserverHeartbeatAt)
- Watchdog 실패 횟수: $($script:WebViewWatchdogFailures)

수집/알림
- 마지막 새 답변 수신: $(Format-NonoDiagTime $script:LastAcceptedAt)
- 마지막 히스토리 저장: $(Format-NonoDiagTime $script:LastBriefingSavedAt)
- 마지막 알림: $(Format-NonoDiagTime $script:LastNotificationAt)
- 마지막 알림 결과: $($script:LastNotificationResult)
- 메인 상태판 표시: $($Form.Visible)
- 플로팅 표시: $miniVisible
- 플로팅 상태: $($script:TickerMiniState)
- 도킹 모드: $(if($script:TickerMiniState -eq 'Docked'){'작업표시줄 인접 top-level'}else{'일반 top-level'})
- 마지막 Show 이유: $($script:TickerMiniLastShowReason)
- 마지막 Hide 사유: $($script:TickerMiniLastHideReason)
- 마지막 Move: $($script:TickerMiniLastMove)
- 마지막 Resize: $($script:TickerMiniLastResize)
- 마지막 Dock: $($script:TickerMiniLastDock)
- 마지막 Undock: $($script:TickerMiniLastUndock)
- 마지막 오류: $($script:TickerMiniLastError)
- 복구 횟수: $($script:TickerMiniRecoveryCount)
- 상태 변화 횟수: $($script:TickerMiniStateTransitions)
- Native 상태: $miniState
- 재생 엔진: $miniPlayback

최근 플로팅 이벤트
$recentMini

전광판/기록
- 저장 파일: $historyCount 개
- 현재 전광판 후보: $tickerCount 파트
- 최근 범위: $([int]$script:S.TickerBriefingCount)회
- 재생 순서: $([string]$script:S.TickerOrderMode)
- 속도: $([string]$script:S.TickerSpeed)

파일
- 설정: $SettingsPath
- 로그: $LogPath
"@
        }
        $refresh.Add_Click($fill)
        $f.Controls.Add($box);$f.Controls.Add($refresh)
        & $fill
        [void]$f.ShowDialog($Form)
    }catch{Log ('diagnostics failed: '+$_.Exception.ToString())}
}

function Convert-NonoVersion([string]$Value){
    $v=([string]$Value).Trim()
    $v=$v -replace '^[vV]',''
    $v=$v -replace '[^0-9\.].*$',''
    try{return [version]$v}catch{return [version]'0.0.0'}
}

function Get-NonoUpdateManifestUrl {
    $u=[string]$script:S.UpdateManifestUrl
    if(-not [string]::IsNullOrWhiteSpace($u)){return $u.Trim()}
    $file=Join-Path $AppDir 'update_manifest_url.txt'
    if(Test-Path $file){
        try{$u=(Get-Content $file -Raw -Encoding UTF8).Trim()}catch{}
    }
    return [string]$u
}

function Set-NonoUpdateServer {
    $current=Get-NonoUpdateManifestUrl
    $value=[Microsoft.VisualBasic.Interaction]::InputBox(
        '보조 latest.json 주소입니다. 평소에는 GitHub 최신 Release를 직접 확인하며, API 실패 시에만 이 주소를 사용합니다.',
        '노노 업데이트 서버',
        $current
    )
    if([string]::IsNullOrWhiteSpace($value)){return}
    $script:S.UpdateManifestUrl=$value.Trim()
    Save-Settings
    [System.Windows.Forms.MessageBox]::Show('보조 업데이트 서버 주소를 저장했습니다.','노노 업데이트')|Out-Null
}

function Get-NonoLatestReleaseInfo {
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
    $api='https://api.github.com/repos/ngh0703-gif/Nono-Widget-Updates/releases/latest'
    $apiUrl=$api+'?nono_cache_bust='+([guid]::NewGuid().ToString('N'))
    $headers=@{
        'Accept'='application/vnd.github+json'
        'User-Agent'=('NonoWidget/'+$script:AppVersion)
        'Cache-Control'='no-cache'
        'Pragma'='no-cache'
    }
    $release=Invoke-RestMethod -Uri $apiUrl -TimeoutSec 20 -Headers $headers
    $latest=([string]$release.tag_name).Trim() -replace '^[vV]',''
    $assets=@($release.assets)
    $asset=$assets | Where-Object { [string]$_.name -match '^Nono_Widget_v.*_FULL\.zip$' } | Select-Object -First 1
    if([string]::IsNullOrWhiteSpace($latest) -or $null -eq $asset){
        throw 'GitHub 최신 Release에 FULL ZIP이 없습니다.'
    }

    $sha=''
    $digest=[string]$asset.digest
    if($digest -match '(?i)^sha256:([0-9a-f]{64})$'){
        $sha=$matches[1]
    }

    return [pscustomobject]@{
        version=$latest
        packageUrl=[string]$asset.browser_download_url
        sha256=$sha
        notes=[string]$release.body
        source='github-release-api'
    }
}

function Get-NonoFallbackManifestInfo {
    $url=Get-NonoUpdateManifestUrl
    if([string]::IsNullOrWhiteSpace($url)){
        throw '보조 업데이트 manifest 주소가 없습니다.'
    }
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
    $sep=if($url.Contains('?')){'&'}else{'?'}
    $manifestUrl=$url+$sep+'nono_cache_bust='+([guid]::NewGuid().ToString('N'))
    $manifest=Invoke-RestMethod -Uri $manifestUrl -TimeoutSec 20 -Headers @{
        'Cache-Control'='no-cache'
        'Pragma'='no-cache'
        'User-Agent'=('NonoWidget/'+$script:AppVersion)
    }
    $latest=[string]$manifest.version
    $packageUrl=[string]$manifest.packageUrl
    if([string]::IsNullOrWhiteSpace($latest) -or [string]::IsNullOrWhiteSpace($packageUrl)){
        throw '보조 manifest에 version/packageUrl이 없습니다.'
    }
    return [pscustomobject]@{
        version=$latest
        packageUrl=$packageUrl
        sha256=[string]$manifest.sha256
        notes=[string]$manifest.notes
        source='fallback-manifest'
    }
}

function Resolve-NonoLatestUpdateInfo {
    try{
        return Get-NonoLatestReleaseInfo
    }catch{
        Log ('github latest release lookup failed; fallback manifest: '+$_.Exception.Message)
        return Get-NonoFallbackManifestInfo
    }
}

function Invoke-NonoUpdateCheck([bool]$Silent=$false){
    try{
        $info=Resolve-NonoLatestUpdateInfo
        $latest=[string]$info.version
        $packageUrl=[string]$info.packageUrl
        $sha=[string]$info.sha256
        $notes=[string]$info.notes

        if((Convert-NonoVersion $latest) -le (Convert-NonoVersion $script:AppVersion)){
            if(-not $Silent){
                [System.Windows.Forms.MessageBox]::Show(
                    "현재 v$($script:AppVersion)이 최신 버전입니다.",
                    '노노 업데이트'
                )|Out-Null
            }
            return
        }

        $body="새 버전 v$latest 을(를) 설치할까요?`r`n`r`n$notes`r`n`r`n설정/브리핑은 그대로 유지됩니다."
        $ans=[System.Windows.Forms.MessageBox]::Show(
            $body,
            '노노 업데이트',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
        if($ans -ne [System.Windows.Forms.DialogResult]::Yes){return}

        # A release may be published while the confirmation dialog is open.
        # Re-resolve immediately before download and silently advance to it.
        $fresh=Resolve-NonoLatestUpdateInfo
        if((Convert-NonoVersion ([string]$fresh.version)) -gt (Convert-NonoVersion $latest)){
            $latest=[string]$fresh.version
            $packageUrl=[string]$fresh.packageUrl
            $sha=[string]$fresh.sha256
            $notes=[string]$fresh.notes
            Log ('update confirmation refreshed to newer release v'+$latest)
        }
        $updates=Join-Path $AppDir 'updates'
        New-Item -ItemType Directory -Path $updates -Force | Out-Null
        $zip=Join-Path $updates ("NonoUpdate_$latest.zip")
        Invoke-WebRequest -Uri $packageUrl -OutFile $zip -UseBasicParsing -TimeoutSec 120

        if(-not [string]::IsNullOrWhiteSpace($sha)){
            $actual=(Get-FileHash $zip -Algorithm SHA256).Hash
            if(-not [string]::Equals($actual,$sha,[System.StringComparison]::OrdinalIgnoreCase)){
                throw "SHA-256 불일치`r`n예상: $sha`r`n실제: $actual"
            }
        }

        $updater=Join-Path $AppDir 'NonoUpdater.ps1'
        if(-not(Test-Path $updater)){
            throw 'NonoUpdater.ps1이 설치되어 있지 않습니다.'
        }
        $args=@(
            '-NoProfile','-ExecutionPolicy','Bypass',
            '-File',$updater,
            '-Package',$zip,
            '-InstallDir',$AppDir,
            '-TargetVersion',$latest,
            '-ParentPid',[string]$PID
        )
        $pw=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        Start-Process -FilePath $pw -ArgumentList $args -WindowStyle Hidden | Out-Null

        # v1.4.20: graceful update shutdown.  Do not call Environment.Exit(0)
        # from inside the WinForms/WebView2 event handler: that can tear down
        # PowerShell while native/COM callbacks are still unwinding and surface
        # a Windows "PowerShell stopped working" crash dialog.
        $script:ReallyExit=$true
        $script:ExitInProgress=$true
        try { if($null -ne $script:MainTimer){ $script:MainTimer.Stop() } } catch {}
        try { if($null -ne $script:TickerMiniOcclusionTimer){ $script:TickerMiniOcclusionTimer.Stop() } } catch {}
        try { if($null -ne $script:TickerMiniZRepairTimer){ $script:TickerMiniZRepairTimer.Stop() } } catch {}
        try { if($null -ne $script:SettingsSaveTimer){ $script:SettingsSaveTimer.Stop() } } catch {}
        try { if($null -ne $script:TickerTimer){ $script:TickerTimer.Stop() } } catch {}
        try { Stop-HistoryRecovery 'update' } catch {}
        try { Stop-MiniTickerAnimation } catch {}
        try { if($null -ne $script:TickerMiniStartupTimer){ $script:TickerMiniStartupTimer.Stop() } } catch {}
        try { if($null -ne $script:TickerMiniShellRefreshTimer){ $script:TickerMiniShellRefreshTimer.Stop() } } catch {}
        try { if($null -ne $script:MainTickerRenderTimer){ $script:MainTickerRenderTimer.Stop() } } catch {}
        try { Close-DetailImmediate } catch {}
        try { Stop-WebViewBaselineRetry } catch {}
        try { Stop-WebViewObserverInstallTimer } catch {}
        try { Shutdown-InternalWebView } catch {}
        try { Save-Settings } catch {}
        try { if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){ $script:TickerMiniForm.Hide(); $script:TickerMiniForm.Dispose() } } catch {}
        try { if($null -ne $Tray){ $Tray.Visible=$false } } catch {}
        try { if($null -ne $Form -and -not $Form.IsDisposed){ $Form.Close() } } catch {}
        try { [System.Windows.Forms.Application]::ExitThread() } catch {}
        Log 'update handoff complete; waiting for normal PowerShell shutdown'
    }catch{
        Log ('update check/apply failed: '+$_.Exception.ToString())
        if(-not $Silent){
            [System.Windows.Forms.MessageBox]::Show(
                '업데이트 실패: '+$_.Exception.Message,
                '노노 업데이트'
            )|Out-Null
        }
    }
}

function Apply-Theme {
    $t = Current-Theme

    $Form.BackColor = C $t.Border
    $Root.BackColor = C $t.Border
    $Header.BackColor = C $t.Head
    $Footer.BackColor = C $t.Foot
    if($null -ne $TickerHost){ $TickerHost.BackColor=C $t.Head }

    $Title.BackColor = C $t.Head
    $Sync.BackColor = C $t.Head
    $Title.ForeColor = C $t.Text
    $Hint.ForeColor = C $t.Muted
    $Sync.ForeColor = C $t.Muted

    if($script:Unread){ $Dot.BackColor=[System.Drawing.Color]::FromArgb(255,92,92) }
    else { $Dot.BackColor=C (Get-AccentHex) }

    foreach($b in @($TopBtn,$CfgBtn,$CloseBtn,$Open,$HistoryBtn,$Hide)){
        $b.UseVisualStyleBackColor=$false
        $b.BackColor=C $t.Button
        $b.ForeColor=C $t.Text
        $b.FlatAppearance.BorderColor=C $t.Border
        $b.FlatAppearance.BorderSize=1
    }
    $DotImage.BackColor=C $t.Head
    if($null -ne $MainResizeZones){
        foreach($zone in $MainResizeZones){ $zone.BackColor=C $t.Border }
    }

    $fs = [single][Math]::Max(8,[Math]::Min(24,[double]$script:S.FontSize))
    $fn = [string]$script:S.FontName

    $Title.Font = Safe-Font $fn ([single][Math]::Max(9,$fs)) ([System.Drawing.FontStyle]::Bold)
    $Sync.Font = Safe-Font $fn ([single][Math]::Max(8,($fs-1)))
    $Hint.Font = Safe-Font $fn ([single][Math]::Max(8,($fs-1)))

    foreach($b in @($TopBtn,$CfgBtn,$CloseBtn,$Open,$HistoryBtn,$Hide)){
        $b.Font = Safe-Font $fn ([single][Math]::Max(8,($fs-1)))
    }

    # Re-render the main answer with the current theme/font.
    try {
        Set-MainSummaryHtml $Body $script:MainRawText $fn $fs $t.Back $t.Text $script:MainSummaryLines
    } catch {}
    try { Render-BriefingTicker } catch {}
}


function Get-ResponsiveConnectionText([string]$SizeClass) {
    if($script:WebView2Connected){
        switch($SizeClass){
            'tiny'   { return '연결' }
            'small'  { return '연결됨' }
            'medium' { return 'WebView2 연결됨' }
            default  { return 'WebView2 연결됨' }
        }
    }

    if($script:WebView2AuthRequired){
        switch($SizeClass){
            'tiny'   { return '로그인' }
            'small'  { return '로그인 필요' }
            'medium' { return 'WebView2 로그인' }
            default  { return 'WebView2 로그인 필요' }
        }
    }

    if($script:WebView2Ready){
        switch($SizeClass){
            'tiny'   { return '연결 중' }
            'small'  { return '연결 중' }
            'medium' { return 'WebView2 연결 중' }
            default  { return 'WebView2 연결 중' }
        }
    }

    switch($SizeClass){
        'tiny'   { return '대기' }
        'small'  { return '연결 대기' }
        'medium' { return '연결 대기' }
        default  { return '연결 대기' }
    }
}

function Apply-ResponsiveLayout {
    $w=[int]$Form.ClientSize.Width;$h=[int]$Form.ClientSize.Height
    if($h -lt 260){$HeaderRow.Height=42;$FooterRow.Height=46;$Footer.Padding=New-Object System.Windows.Forms.Padding(7,7,6,7)}else{$HeaderRow.Height=48;$FooterRow.Height=56;$Footer.Padding=New-Object System.Windows.Forms.Padding(10,9,8,9)}

    $hh=[int]$HeaderRow.Height;$iconOuter=34;$iconX=6;$iconY=[Math]::Max(4,[int](($hh-$iconOuter)/2));$Dot.SetBounds($iconX,$iconY,$iconOuter,$iconOuter)
    $btnH=[Math]::Max(28,[Math]::Min(32,$hh-10));$btnY=[Math]::Max(4,[int](($hh-$btnH)/2));$gap=4;$right=$w-7;$closeW=34;$cfgW=36

    if($w -lt 360){$syncW=52;$topW=48;$Title.Text='노노';$Sync.Text=Get-ResponsiveConnectionText 'tiny';$TopBtn.Text=if($Form.TopMost){'TOP'}else{'FREE'};$ColOpen.Width=62;$ColHistory.Width=62;$ColHide.Width=56;$Open.Text='노노';$HistoryBtn.Text='모아';$Hide.Text='숨김';$Hint.Visible=$false}
    elseif($w -lt 470){$syncW=76;$topW=58;$Title.Text='노노';$Sync.Text=Get-ResponsiveConnectionText 'small';$TopBtn.Text=if($Form.TopMost){'TOP'}else{'FREE'};$ColOpen.Width=78;$ColHistory.Width=78;$ColHide.Width=70;$Open.Text='노노';$HistoryBtn.Text='모아보기';$Hide.Text='트레이';$Hint.Visible=$false}
    elseif($w -lt 620){$syncW=100;$topW=72;$Title.Text='노노 개인 상태판';$Sync.Text=Get-ResponsiveConnectionText 'medium';$TopBtn.Text=if($Form.TopMost){'항상 위'}else{'일반'};$ColOpen.Width=92;$ColHistory.Width=92;$ColHide.Width=82;$Open.Text='노노 열기';$HistoryBtn.Text='모아보기';$Hide.Text='트레이로';$Hint.Visible=$false}
    else{$syncW=116;$topW=88;$Title.Text='노노 개인 상태판';$Sync.Text=Get-ResponsiveConnectionText 'wide';$TopBtn.Text=if($Form.TopMost){'항상 위 ON'}else{'항상 위 OFF'};$ColOpen.Width=92;$ColHistory.Width=92;$ColHide.Width=82;$Open.Text='노노 열기';$HistoryBtn.Text='모아보기';$Hide.Text='트레이로';$Hint.Visible=$true}

    $CloseBtn.SetBounds(($right-$closeW),$btnY,$closeW,$btnH);$right=$right-$closeW-$gap
    $CfgBtn.SetBounds(($right-$cfgW),$btnY,$cfgW,$btnH);$right=$right-$cfgW-$gap
    $TopBtn.SetBounds(($right-$topW),$btnY,$topW,$btnH);$right=$right-$topW-$gap
    $Sync.SetBounds(($right-$syncW),0,$syncW,$hh);$right=$right-$syncW-$gap
    $titleX=$iconX+$iconOuter+7;$titleW=[Math]::Max(28,$right-$titleX);$Title.SetBounds($titleX,0,$titleW,$hh)
    foreach($ctl in @($Dot,$Title,$Sync,$TopBtn,$CfgBtn,$CloseBtn)){$ctl.Visible=$true}
    Update-BriefingTickerLayout
}

function Set-Unread([bool]$v) {
    $script:Unread=$v
    $t=Current-Theme

    if($v){
        $Dot.BackColor=[System.Drawing.Color]::FromArgb(255,92,92)
        $Tray.Text='노노 상태판 - 새 답변 있음'
    } else {
        $Dot.BackColor=C (Get-AccentHex)
        $Tray.Text='노노 상태판'
    }
}



function Escape-Xml([string]$Text) {
    if($null -eq $Text){ return '' }
    return [System.Security.SecurityElement]::Escape($Text)
}

function Split-ToastPreview([string]$Raw) {
    $lines = @()
    if(-not [string]::IsNullOrWhiteSpace($Raw)){
        $lines = @(
            $Raw -split "`r?`n" |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -ne '' -and $_ -ne '[상태판]' }
        )
    }

    $clean = New-Object System.Collections.Generic.List[string]
    foreach($line in $lines){
        $s = Clean-NonoLine $line
        if($s.Length -gt 80){ $s = $s.Substring(0,77) + '...' }
        $clean.Add($s)
        if($clean.Count -ge 6){ break }
    }

    if($clean.Count -eq 0){
        return [pscustomobject]@{ Part1='새 노노 메시지가 도착했습니다.'; Part2='' }
    }

    # Windows toast content normally gives us roughly 4 descriptive lines.
    # Feed up to 6 logical lines; Windows will display as much as fits.
    $p1 = New-Object System.Collections.Generic.List[string]
    $p2 = New-Object System.Collections.Generic.List[string]
    for($i=0;$i -lt $clean.Count;$i++){
        if($i -lt 3){ $p1.Add($clean[$i]) } else { $p2.Add($clean[$i]) }
    }

    $a = ($p1 -join "`n")
    $b = ($p2 -join "`n")
    if($a.Length -gt 230){ $a = $a.Substring(0,227) + '...' }
    if($b.Length -gt 230){ $b = $b.Substring(0,227) + '...' }

    return [pscustomobject]@{ Part1=$a; Part2=$b }
}


function Build-DetailedPreview([string]$Raw) {
    if([string]::IsNullOrWhiteSpace($Raw)){ return @('새 노노 메시지가 도착했습니다.') }

    $lines = @(
        $Raw -split "`r?`n" |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -ne '' -and $_ -ne '[상태판]' }
    )

    $result = New-Object System.Collections.Generic.List[string]
    foreach($line in $lines){
        $s = Clean-NonoLine $line
        if($s.Length -gt 92){ $s = $s.Substring(0,89) + '...' }
        $result.Add($s)
        if($result.Count -ge 8){ break }
    }
    if($result.Count -eq 0){ $result.Add('새 노노 메시지가 도착했습니다.') }
    return $result.ToArray()
}



function Normalize-DisplaySymbols([string]$Text) {
    if([string]::IsNullOrEmpty($Text)){ return $Text }

    # Default: keep the exact original emoji/symbols from Nono/ChatGPT.
    if(-not [bool]$script:S.SymbolCompatibilityEnabled){
        return [string]$Text
    }

    # Optional fallback only for PCs where the RichTextBox shows tofu boxes.
    $s=[string]$Text
    $s=$s.Replace([string][char]0xFE0F,'')
    $s=$s.Replace([string][char]0xFE0E,'')
    $s=$s.Replace([string][char]0x200D,'')
    $pairs=@(
        @('🎮','◆'), @('📈','▲'), @('📉','▼'), @('⚽','●'), @('⚾','●'),
        @('🐶','♥'), @('🐾','♥'), @('🔔','♪'), @('📌','▶'), @('📍','▶'),
        @('✅','✓'), @('❌','×'), @('🔥','★'), @('⭐','★')
    )
    foreach($p in $pairs){ $s=$s.Replace($p[0],$p[1]) }
    return $s
}

function Get-DetailDisplayText([string]$Raw) {
    if([string]::IsNullOrWhiteSpace($Raw)){
        return '새 노노 메시지가 도착했습니다.'
    }

    $full=[string]$Raw
    $full=$full -replace '(?m)^\[상태판\]\s*\r?\n?',''
    return (Normalize-DisplaySymbols $full.Trim())
}

function Play-NotificationSound {
    try {
        if(-not [bool]$script:S.NotificationSoundEnabled){ return }

        try {
            if($null -ne $script:ActiveSoundPlayer){
                $script:ActiveSoundPlayer.Stop()
                $script:ActiveSoundPlayer.Dispose()
                $script:ActiveSoundPlayer = $null
            }
        } catch {}

        $key = [string]$script:S.NotificationSoundType
        $soundDir = Join-Path $PSScriptRoot 'sounds'
        $wav = Join-Path $soundDir ($key + '.wav')

        if(Test-Path $wav){
            $script:ActiveSoundPlayer = New-Object System.Media.SoundPlayer($wav)
            $script:ActiveSoundPlayer.Load()
            $script:ActiveSoundPlayer.Play()
            return
        }

        # Compatibility with old saved settings / missing WAV fallback.
        switch($key){
            'Exclamation' { [System.Media.SystemSounds]::Exclamation.Play(); break }
            'Beep'        { [System.Media.SystemSounds]::Beep.Play(); break }
            'Hand'        { [System.Media.SystemSounds]::Hand.Play(); break }
            default       { [System.Media.SystemSounds]::Asterisk.Play(); break }
        }
    } catch {
        Log ("notification sound failed: " + $_.Exception.Message)
        try { [System.Media.SystemSounds]::Asterisk.Play() } catch {}
    }
}

function Apply-EmojiFallback([System.Windows.Forms.RichTextBox]$Box,[string]$BaseName,[single]$Size) {
    try {
        $Box.SelectAll()
        $Box.SelectionFont = Safe-Font $BaseName $Size

        $text=[string]$Box.Text
        if([string]::IsNullOrEmpty($text)){ $Box.Select(0,0); return }

        $enum=[System.Globalization.StringInfo]::GetTextElementEnumerator($text)
        while($enum.MoveNext()){
            $elem=[string]$enum.GetTextElement()
            $idx=[int]$enum.ElementIndex
            if([string]::IsNullOrEmpty($elem)){ continue }

            try { $cp=[char]::ConvertToUtf32($elem,0) } catch { $cp=0 }
            $isEmoji=(
                ($cp -ge 0x1F000 -and $cp -le 0x1FAFF) -or
                ($cp -ge 0x2600 -and $cp -le 0x27BF)
            )

            if($isEmoji){
                # Keep the original character and only switch its font.
                $Box.Select($idx,$elem.Length)
                $Box.SelectionFont=Safe-Font 'Segoe UI Emoji' $Size
            }
        }
        $Box.Select(0,0)
    } catch {
        Log ('emoji fallback failed: ' + $_.Exception.Message)
    }
}

function Stop-DetailTimers {
    try {
        if($null -ne $script:ActiveDetailTimer){
            $script:ActiveDetailTimer.Stop()
            $script:ActiveDetailTimer.Dispose()
            $script:ActiveDetailTimer = $null
        }
    } catch {}
    try {
        if($null -ne $script:ActiveDetailFadeTimer){
            $script:ActiveDetailFadeTimer.Stop()
            $script:ActiveDetailFadeTimer.Dispose()
            $script:ActiveDetailFadeTimer = $null
        }
    } catch {}
}

function Close-DetailImmediate {
    Stop-DetailTimers
    try {
        if($null -ne $script:ActiveDetailPopup -and -not $script:ActiveDetailPopup.IsDisposed){
            $script:ActiveDetailPopup.Close()
        }
    } catch {}
}

function Start-DetailFade([System.Windows.Forms.Form]$Popup) {
    try {
        if($null -eq $Popup -or $Popup.IsDisposed){ return }

        try {
            if($null -ne $script:ActiveDetailFadeTimer){
                $script:ActiveDetailFadeTimer.Stop()
                $script:ActiveDetailFadeTimer.Dispose()
            }
        } catch {}

        $script:ActiveDetailFadeTimer = New-Object System.Windows.Forms.Timer
        $script:ActiveDetailFadeTimer.Interval = 35
        $script:ActiveDetailFadeTimer.Add_Tick({
            try {
                $p = $script:ActiveDetailPopup
                $t = $script:ActiveDetailFadeTimer

                if($null -eq $t){ return }

                if($null -eq $p -or $p.IsDisposed){
                    $t.Stop()
                    $t.Dispose()
                    $script:ActiveDetailFadeTimer = $null
                    return
                }

                $nextOpacity = [double]$p.Opacity - 0.08
                if($nextOpacity -le 0.08){
                    $t.Stop()
                    $t.Dispose()
                    $script:ActiveDetailFadeTimer = $null
                    try { $p.Close() } catch {}
                } else {
                    $p.Opacity = $nextOpacity
                }
            } catch {
                try {
                    if($null -ne $script:ActiveDetailFadeTimer){
                        $script:ActiveDetailFadeTimer.Stop()
                        $script:ActiveDetailFadeTimer.Dispose()
                    }
                } catch {}
                $script:ActiveDetailFadeTimer = $null
                try {
                    if($null -ne $script:ActiveDetailPopup -and -not $script:ActiveDetailPopup.IsDisposed){
                        $script:ActiveDetailPopup.Close()
                    }
                } catch {}
            }
        })
        $script:ActiveDetailFadeTimer.Start()
    } catch {
        Log ("fade failed: " + $_.Exception.Message)
        try { $Popup.Close() } catch {}
    }
}

function Show-DetailedPopup([string]$Title,[string]$Raw) {
    try {
        Close-DetailImmediate
        $script:ActiveDetailPopup = $null

        $displayText = Get-DetailDisplayText $Raw

        # FIXED/SAVED size. Text length never changes popup dimensions.
        $popupWidth = [int][Math]::Max(360,[Math]::Min(1200,[int]$script:S.DetailPopupWidth))
        $popupHeight = [int][Math]::Max(220,[Math]::Min(900,[int]$script:S.DetailPopupHeight))

        $popup = New-Object System.Windows.Forms.Form
        $script:ActiveDetailPopup = $popup
        $popup.Text = ''
        $popup.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
        $popup.ShowInTaskbar = $false
        $popup.TopMost = $true
        $popup.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
        $popup.MinimumSize = New-Object System.Drawing.Size(360,220)
        $popup.MaximumSize = New-Object System.Drawing.Size(1200,900)
        $popup.BackColor = [System.Drawing.Color]::White
        $popup.ForeColor = [System.Drawing.Color]::FromArgb(30,32,38)
        $popup.ClientSize = New-Object System.Drawing.Size($popupWidth,$popupHeight)
        $popup.Opacity = 1.0

        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $bottomReserve = 18
        $px = [Math]::Max($wa.Left,($wa.Right - $popup.Width - 18))
        $py = [Math]::Max($wa.Top,($wa.Bottom - $popup.Height - $bottomReserve))
        $popup.Location = New-Object System.Drawing.Point($px,$py)

        # One uniform white surface.
        $root = New-Object System.Windows.Forms.TableLayoutPanel
        $root.Dock = [System.Windows.Forms.DockStyle]::Fill
        $root.RowCount = 3
        $root.ColumnCount = 1
        $root.Margin = 0
        $root.Padding = New-Object System.Windows.Forms.Padding(12)
        $root.BackColor = [System.Drawing.Color]::White
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,68)))
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
        $popup.Controls.Add($root)

        $header = New-Object System.Windows.Forms.TableLayoutPanel
        $header.Dock = [System.Windows.Forms.DockStyle]::Fill
        $header.RowCount = 1
        $header.ColumnCount = 4
        $header.Margin = 0
        $header.BackColor = [System.Drawing.Color]::White
        [void]$header.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,64)))
        [void]$header.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
        [void]$header.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,64)))
        [void]$header.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,40)))
        $root.Controls.Add($header,0,0)

        $icon = New-Object System.Windows.Forms.PictureBox
        $icon.Dock = [System.Windows.Forms.DockStyle]::Fill
        $icon.Margin = New-Object System.Windows.Forms.Padding(2,4,8,4)
        $icon.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
        $pngPath = Join-Path $PSScriptRoot 'nono.png'
        if(Test-Path $pngPath){
            try { $icon.Image = [System.Drawing.Image]::FromFile($pngPath) } catch {}
        }
        $header.Controls.Add($icon,0,0)

        $titlePanel = New-Object System.Windows.Forms.TableLayoutPanel
        $titlePanel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $titlePanel.RowCount = 2
        $titlePanel.ColumnCount = 1
        $titlePanel.BackColor = [System.Drawing.Color]::White
        [void]$titlePanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,26)))
        [void]$titlePanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
        $header.Controls.Add($titlePanel,1,0)

        $detailFontName = [string]$script:S.DetailFontName
        if([string]::IsNullOrWhiteSpace($detailFontName)){ $detailFontName='Malgun Gothic' }
        $detailFontSize = [single][Math]::Max(8,[Math]::Min(24,[double]$script:S.DetailFontSize))

        $app = New-Object System.Windows.Forms.Label
        $app.Text = '노노 상태판'
        $app.Font = Safe-Font $detailFontName ([single][Math]::Max(8,($detailFontSize-1)))
        $app.ForeColor = [System.Drawing.Color]::FromArgb(90,95,106)
        $app.Dock = [System.Windows.Forms.DockStyle]::Fill
        $app.TextAlign = [System.Drawing.ContentAlignment]::BottomLeft
        $titlePanel.Controls.Add($app,0,0)

        $titleLabel = New-Object System.Windows.Forms.Label
        $titleLabel.Text = $Title
        $titleLabel.Font = Safe-Font $detailFontName ([single][Math]::Min(28,($detailFontSize+2))) ([System.Drawing.FontStyle]::Bold)
        $titleLabel.ForeColor = [System.Drawing.Color]::FromArgb(20,23,29)
        $titleLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $titleLabel.TextAlign = [System.Drawing.ContentAlignment]::TopLeft
        $titleLabel.AutoEllipsis = $true
        $titlePanel.Controls.Add($titleLabel,0,1)

        $countLabel = New-Object System.Windows.Forms.Label
        $autoSeconds = [int][Math]::Max(0,[Math]::Min(120,[int]$script:S.DetailAutoCloseSeconds))
        $countLabel.Text = if($autoSeconds -gt 0){ "$autoSeconds초 후" } else { '고정' }
        $countLabel.Font = Safe-Font $detailFontName ([single][Math]::Max(8,($detailFontSize-2)))
        $countLabel.ForeColor = [System.Drawing.Color]::FromArgb(115,120,130)
        $countLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $countLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
        $header.Controls.Add($countLabel,2,0)

        $close = New-Object System.Windows.Forms.Button
        $close.Text = '×'
        $close.Font = Safe-Font 'Segoe UI' 12
        $close.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $close.FlatAppearance.BorderSize = 0
        $close.BackColor = [System.Drawing.Color]::White
        $close.ForeColor = [System.Drawing.Color]::FromArgb(95,100,110)
        $close.Dock = [System.Windows.Forms.DockStyle]::Fill
        $close.Margin = New-Object System.Windows.Forms.Padding(1,6,1,20)
        $header.Controls.Add($close,3,0)

        $body = New-Object System.Windows.Forms.WebBrowser
        $body.Dock = [System.Windows.Forms.DockStyle]::Fill
        $body.Margin = New-Object System.Windows.Forms.Padding(6,3,6,3)
        $body.ScriptErrorsSuppressed = $true
        $body.IsWebBrowserContextMenuEnabled = $true
        $body.WebBrowserShortcutsEnabled = $true
        $body.AllowWebBrowserDrop = $false
        $body.Visible = $true
        $root.Controls.Add($body,0,1)

        # Alert popup mirrors the main status panel:
        # optional five-line summary at top + full detailed answer below, scrollable.
        $popupSummary=@()
        if([string]$Raw -eq [string]$script:MainRawText -and $script:MainSummaryLines.Count -gt 0){
            $popupSummary=@($script:MainSummaryLines)
        } else {
            $popupSummary=@(Get-MainSummaryLines $Raw)
        }

        if([string]::IsNullOrWhiteSpace($displayText)){$displayText=[string]$Raw}
        $bodyHtml=Build-MainSummaryHtml `
            $displayText `
            $detailFontName `
            $detailFontSize `
            '#FFFFFF' `
            '#262A32' `
            $popupSummary `
            ([bool]$script:S.DetailCompactEnabled)
        $body.DocumentText=$bodyHtml

        # Some IE/WebBrowser hosts occasionally swallow the first DocumentText
        # assignment when a borderless TopMost popup is shown. Keep the body
        # visible and retry only while it is genuinely blank.
        $bodyBindState=[pscustomobject]@{Html=$bodyHtml;Attempts=0}
        $bodyBindTimer=New-Object System.Windows.Forms.Timer
        $bodyBindTimer.Interval=160
        $bodyBindTick={
            try{
                if($popup.IsDisposed -or $body.IsDisposed){$bodyBindTimer.Stop();return}
                $hasText=$false
                try{$hasText=($null -ne $body.Document -and $null -ne $body.Document.Body -and -not [string]::IsNullOrWhiteSpace([string]$body.Document.Body.InnerText))}catch{}
                if($hasText){$bodyBindTimer.Stop();return}
                $bodyBindState.Attempts=[int]$bodyBindState.Attempts+1
                if([int]$bodyBindState.Attempts -le 4){$body.DocumentText=[string]$bodyBindState.Html}else{$bodyBindTimer.Stop()}
            }catch{try{$bodyBindTimer.Stop()}catch{}}
        }.GetNewClosure()
        $bodyBindTimer.Add_Tick($bodyBindTick)
        $bodyBindTimer.Start()

        $footer = New-Object System.Windows.Forms.TableLayoutPanel
        $footer.Dock = [System.Windows.Forms.DockStyle]::Fill
        $footer.RowCount = 1
        $footer.ColumnCount = 2
        $footer.Margin = 0
        $footer.BackColor = [System.Drawing.Color]::White
        [void]$footer.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
        [void]$footer.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,120)))
        $root.Controls.Add($footer,0,2)

        $hint = New-Object System.Windows.Forms.Label
        $effectText = if([string]$script:S.DetailCloseEffect -eq 'Fade'){'페이드'}else{'즉시'}
        $modeText = if([bool]$script:S.DetailCompactEnabled){'5줄 요약 + 전체 내용'}else{'전체 내용'}
        $hint.Text = if($autoSeconds -gt 0){"$modeText · $autoSeconds초 후 $effectText 종료"}else{"$modeText · 자동 종료 안 함"}
        $hint.Font = Safe-Font $detailFontName ([single][Math]::Max(8,($detailFontSize-2)))
        $hint.ForeColor = [System.Drawing.Color]::FromArgb(125,130,140)
        $hint.Dock = [System.Windows.Forms.DockStyle]::Fill
        $hint.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
        $footer.Controls.Add($hint,0,0)

        $more = New-Object System.Windows.Forms.Button
        $more.Text = '자세히 보기'
        $more.Font = Safe-Font $detailFontName ([single][Math]::Max(8,($detailFontSize-1))) ([System.Drawing.FontStyle]::Bold)
        $more.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $more.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(215,218,224)
        $more.BackColor = [System.Drawing.Color]::White
        $more.ForeColor = [System.Drawing.Color]::FromArgb(70,75,85)
        $more.Dock = [System.Windows.Forms.DockStyle]::Fill
        $more.Margin = New-Object System.Windows.Forms.Padding(4,2,0,2)
        $footer.Controls.Add($more,1,0)

        # Reliable 10px resize hit-zones. Handler finds its owning Form instead of
        # capturing a local $popup variable that can disappear after this function returns.
        $rt = 10
        $detailResizeHandler = {
            param($sender,$e)
            if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){
                try {
                    $owner = $sender.FindForm()
                    if($null -ne $owner){ [NonoNative]::BeginResize($owner,[int]$sender.Tag) }
                } catch { Log ("detail resize begin failed: " + $_.Exception.Message) }
            }
        }

        function New-DetailResizeZone([int]$Hit,[System.Windows.Forms.Cursor]$Cursor){
            $z = New-Object System.Windows.Forms.Panel
            $z.Tag = $Hit
            $z.Cursor = $Cursor
            $z.BackColor = [System.Drawing.Color]::White
            $z.Add_MouseDown($detailResizeHandler)
            $popup.Controls.Add($z)
            $z.BringToFront()
            return $z
        }

        $DL=New-DetailResizeZone 10 ([System.Windows.Forms.Cursors]::SizeWE)
        $DR=New-DetailResizeZone 11 ([System.Windows.Forms.Cursors]::SizeWE)
        $DT=New-DetailResizeZone 12 ([System.Windows.Forms.Cursors]::SizeNS)
        $DTL=New-DetailResizeZone 13 ([System.Windows.Forms.Cursors]::SizeNWSE)
        $DTR=New-DetailResizeZone 14 ([System.Windows.Forms.Cursors]::SizeNESW)
        $DB=New-DetailResizeZone 15 ([System.Windows.Forms.Cursors]::SizeNS)
        $DBL=New-DetailResizeZone 16 ([System.Windows.Forms.Cursors]::SizeNESW)
        $DBR=New-DetailResizeZone 17 ([System.Windows.Forms.Cursors]::SizeNWSE)
        $detailZones=@($DL,$DR,$DT,$DTL,$DTR,$DB,$DBL,$DBR)

        if($null -eq $popup.Tag){ $popup.Tag = [pscustomobject]@{} }
        $popup.Tag | Add-Member -NotePropertyName ResizeThickness -NotePropertyValue ([int]$rt) -Force
        $popup.Tag | Add-Member -NotePropertyName BodyBindTimer -NotePropertyValue $bodyBindTimer -Force
        $popup.Tag | Add-Member -NotePropertyName ResizeZones -NotePropertyValue ([pscustomobject]@{
            Left=$DL; Right=$DR; Top=$DT; Bottom=$DB
            TopLeft=$DTL; TopRight=$DTR; BottomLeft=$DBL; BottomRight=$DBR
            All=$detailZones
        }) -Force

        # Safe header dragging.
        $detailMoveHandler = {
            param($sender,$e)
            if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){
                try {
                    $owner = $sender.FindForm()
                    if($null -ne $owner){ [NonoNative]::BeginMove($owner) }
                } catch {}
            }
        }
        foreach($ctl in @($header,$icon,$app,$titleLabel)){
            $ctl.Add_MouseDown($detailMoveHandler)
        }

        $close.Add_Click({ Close-DetailImmediate })

        $more.Add_Click({
            Close-DetailImmediate
            if(-not $Form.Visible){ $Form.Show() }
            $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
            $Form.Activate()
            Set-Unread $false
        })

        $body.Add_Navigating({
            param($sender,$e)
            try {
                if($null -eq $e.Url){ return }
                $u=[string]$e.Url.AbsoluteUri
                if($u -eq 'about:blank' -or $u -like 'about:blank*'){ return }
                if($u -match '^https?://'){
                    $e.Cancel=$true
                    try { Start-Process $u } catch {}
                }
            } catch {
                Log ("detail browser navigation handler failed: " + $_.Exception.Message)
            }
        })

        # Absolute-deadline timer. No captured countdown variable.
        if($autoSeconds -gt 0){
            $deadline = (Get-Date).AddSeconds($autoSeconds)
            $popup.Tag | Add-Member -NotePropertyName AutoCloseDeadline -NotePropertyValue $deadline -Force
            $popup.Tag | Add-Member -NotePropertyName CountLabel -NotePropertyValue $countLabel -Force
            $popup.Tag | Add-Member -NotePropertyName CloseEffect -NotePropertyValue ([string]$script:S.DetailCloseEffect) -Force
            $popup.Tag | Add-Member -NotePropertyName HintLabel -NotePropertyValue $hint -Force
            $popup.Tag | Add-Member -NotePropertyName ModeText -NotePropertyValue $modeText -Force
            $popup.Tag | Add-Member -NotePropertyName EffectText -NotePropertyValue $effectText -Force

            $script:ActiveDetailTimer = New-Object System.Windows.Forms.Timer
            $script:ActiveDetailTimer.Interval = 250
            $script:ActiveDetailTimer.Add_Tick({
                try {
                    $p = $script:ActiveDetailPopup
                    $t = $script:ActiveDetailTimer
                    if($null -eq $t){ return }

                    if($null -eq $p -or $p.IsDisposed){
                        $t.Stop(); $t.Dispose(); $script:ActiveDetailTimer=$null
                        return
                    }

                    $st=$p.Tag
                    if($null -eq $st -or $null -eq $st.AutoCloseDeadline){
                        $t.Stop(); $t.Dispose(); $script:ActiveDetailTimer=$null
                        try { $p.Close() } catch {}
                        return
                    }

                    $msLeft=([datetime]$st.AutoCloseDeadline-(Get-Date)).TotalMilliseconds
                    $secLeft=[int][Math]::Ceiling([Math]::Max(0,$msLeft)/1000.0)
                    try {
                        if($null -ne $st.CountLabel -and -not $st.CountLabel.IsDisposed){
                            $st.CountLabel.Text="$secLeft초 후"
                        }
                        if($null -ne $st.HintLabel -and -not $st.HintLabel.IsDisposed){
                            if($secLeft -gt 0){
                                $st.HintLabel.Text=([string]$st.ModeText + ' · ' + $secLeft + '초 후 ' + [string]$st.EffectText + ' 종료')
                            } else {
                                $st.HintLabel.Text=([string]$st.ModeText + ' · 종료 중…')
                            }
                        }
                    } catch {}

                    if($msLeft -le 0){
                        $t.Stop(); $t.Dispose(); $script:ActiveDetailTimer=$null
                        if([string]$st.CloseEffect -eq 'Fade'){ Start-DetailFade $p }
                        else { try { $p.Close() } catch {} }
                    }
                } catch {
                    Log ("detail auto-close tick failed: " + $_.Exception.Message)
                    try {
                        if($null -ne $script:ActiveDetailTimer){
                            $script:ActiveDetailTimer.Stop()
                            $script:ActiveDetailTimer.Dispose()
                        }
                    } catch {}
                    $script:ActiveDetailTimer=$null
                    try {
                        if($null -ne $script:ActiveDetailPopup -and -not $script:ActiveDetailPopup.IsDisposed){
                            $script:ActiveDetailPopup.Close()
                        }
                    } catch {}
                }
            })
        }

        $popup.Add_SizeChanged({
            param($sender,$e)
            try {
                $p=[System.Windows.Forms.Form]$sender
                $st=$p.Tag
                if($null -eq $st -or $null -eq $st.ResizeZones){ return }
                $t=[int]$st.ResizeThickness
                $z=$st.ResizeZones
                $cw=[int]$p.ClientSize.Width
                $ch=[int]$p.ClientSize.Height
                if($cw -gt ($t*2) -and $ch -gt ($t*2)){
                    $z.TopLeft.SetBounds(0,0,$t,$t)
                    $z.TopRight.SetBounds(($cw-$t),0,$t,$t)
                    $z.BottomLeft.SetBounds(0,($ch-$t),$t,$t)
                    $z.BottomRight.SetBounds(($cw-$t),($ch-$t),$t,$t)
                    $z.Top.SetBounds($t,0,($cw-($t*2)),$t)
                    $z.Bottom.SetBounds($t,($ch-$t),($cw-($t*2)),$t)
                    $z.Left.SetBounds(0,$t,$t,($ch-($t*2)))
                    $z.Right.SetBounds(($cw-$t),$t,$t,($ch-($t*2)))
                    foreach($zone in $z.All){ $zone.BringToFront() }
                }
            } catch { Log ("detail resize layout failed: " + $_.Exception.Message) }
        })

        $popup.Add_FormClosed({
            param($sender,$e)
            try {
                $p=[System.Windows.Forms.Form]$sender
                if($p.ClientSize.Width -ge 360 -and $p.ClientSize.Height -ge 220){
                    $script:S.DetailPopupWidth=[int]$p.ClientSize.Width
                    $script:S.DetailPopupHeight=[int]$p.ClientSize.Height

                    # 샘플 알림에서 바꾼 크기를 설정창 숫자칸에도 즉시 반영.
                    try {
                        if($null -ne $script:PreviewWidthControl -and -not $script:PreviewWidthControl.IsDisposed){
                            $v=[Math]::Max([int]$script:PreviewWidthControl.Minimum,[Math]::Min([int]$script:PreviewWidthControl.Maximum,[int]$p.ClientSize.Width))
                            $script:PreviewWidthControl.Value=[decimal]$v
                        }
                        if($null -ne $script:PreviewHeightControl -and -not $script:PreviewHeightControl.IsDisposed){
                            $v=[Math]::Max([int]$script:PreviewHeightControl.Minimum,[Math]::Min([int]$script:PreviewHeightControl.Maximum,[int]$p.ClientSize.Height))
                            $script:PreviewHeightControl.Value=[decimal]$v
                        }
                    } catch {}

                    Save-Settings
                }
            } catch {
                Log ('detail size save failed: ' + $_.Exception.Message)
            }

            try{if($null -ne $sender.Tag -and $null -ne $sender.Tag.BodyBindTimer){$sender.Tag.BodyBindTimer.Stop();$sender.Tag.BodyBindTimer.Dispose()}}catch{}
            Stop-DetailTimers
            if($script:ActiveDetailPopup -eq $sender){ $script:ActiveDetailPopup=$null }
            try {
                if($null -ne $icon.Image){ $icon.Image.Dispose(); $icon.Image=$null }
            } catch {}
        })

        $popup.Add_Shown({
            param($sender,$e)
            try {
                $p=[System.Windows.Forms.Form]$sender
                $st=$p.Tag
                if($null -ne $st -and $null -ne $st.ResizeZones){
                    $t=[int]$st.ResizeThickness
                    $z=$st.ResizeZones
                    $cw=[int]$p.ClientSize.Width
                    $ch=[int]$p.ClientSize.Height
                    if($cw -gt ($t*2) -and $ch -gt ($t*2)){
                        $z.TopLeft.SetBounds(0,0,$t,$t)
                        $z.TopRight.SetBounds(($cw-$t),0,$t,$t)
                        $z.BottomLeft.SetBounds(0,($ch-$t),$t,$t)
                        $z.BottomRight.SetBounds(($cw-$t),($ch-$t),$t,$t)
                        $z.Top.SetBounds($t,0,($cw-($t*2)),$t)
                        $z.Bottom.SetBounds($t,($ch-$t),($cw-($t*2)),$t)
                        $z.Left.SetBounds(0,$t,$t,($ch-($t*2)))
                        $z.Right.SetBounds(($cw-$t),$t,$t,($ch-($t*2)))
                        foreach($zone in $z.All){ $zone.BringToFront() }
                    }
                }
                if($null -ne $script:ActiveDetailTimer){ $script:ActiveDetailTimer.Start() }
            } catch {
                Log ("detail shown init failed: " + $_.Exception.Message)
                try { if($null -ne $script:ActiveDetailTimer){$script:ActiveDetailTimer.Start()} } catch {}
            }
        })

        $popup.Show()
        Log 'detail popup shown: fixed remembered size + reliable resize'
        return $true
    }
    catch {
        Log ("detailed popup failed: " + $_.Exception.ToString())
        return $false
    }
}

function Show-CustomFallbackToast([string]$Title,[string]$Body) {
    try {
        $popup = New-Object System.Windows.Forms.Form
        $popup.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
        $popup.ShowInTaskbar = $false
        $popup.TopMost = $true
        $popup.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
        $popup.BackColor = [System.Drawing.Color]::White
        $popup.ForeColor = [System.Drawing.Color]::FromArgb(40,40,40)
        $popup.ClientSize = New-Object System.Drawing.Size(420,150)

        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $popup.Location = New-Object System.Drawing.Point(
            ($wa.Right - $popup.Width - 18),
            ($wa.Bottom - $popup.Height - 18)
        )

        $panel = New-Object System.Windows.Forms.Panel
        $panel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $popup.Controls.Add($panel)

        $icon = New-Object System.Windows.Forms.PictureBox
        $icon.Size = New-Object System.Drawing.Size(46,46)
        $icon.Location = New-Object System.Drawing.Point(18,22)
        $icon.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
        $pngPath = Join-Path $PSScriptRoot 'nono.png'
        if(Test-Path $pngPath){
            try { $icon.Image = [System.Drawing.Image]::FromFile($pngPath) } catch {}
        }
        $panel.Controls.Add($icon)

        $app = New-Object System.Windows.Forms.Label
        $app.Text = '노노 상태판'
        $app.Font = Safe-Font 'Malgun Gothic' 9 ([System.Drawing.FontStyle]::Bold)
        $app.AutoSize = $true
        $app.Location = New-Object System.Drawing.Point(78,16)
        $panel.Controls.Add($app)

        $titleLabel = New-Object System.Windows.Forms.Label
        $titleLabel.Text = $Title
        $titleLabel.Font = Safe-Font 'Malgun Gothic' 10 ([System.Drawing.FontStyle]::Bold)
        $titleLabel.AutoSize = $true
        $titleLabel.Location = New-Object System.Drawing.Point(78,40)
        $panel.Controls.Add($titleLabel)

        $bodyLabel = New-Object System.Windows.Forms.Label
        $bodyLabel.Text = $Body
        $bodyLabel.Font = Safe-Font 'Malgun Gothic' 9
        $bodyLabel.Location = New-Object System.Drawing.Point(78,66)
        $bodyLabel.Size = New-Object System.Drawing.Size(322,66)
        $bodyLabel.AutoEllipsis = $true
        $panel.Controls.Add($bodyLabel)

        $clickOpen = {
            try { $popup.Close() } catch {}
            if(-not $Form.Visible){ $Form.Show() }
            $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
            $Form.Activate()
            Set-Unread $false
        }
        $panel.Add_Click($clickOpen)
        $app.Add_Click($clickOpen)
        $titleLabel.Add_Click($clickOpen)
        $bodyLabel.Add_Click($clickOpen)
        $icon.Add_Click($clickOpen)

        $timer = New-Object System.Windows.Forms.Timer
        $timer.Interval = 8000
        $timer.Add_Tick({
            $timer.Stop()
            try { $popup.Close() } catch {}
            $timer.Dispose()
        })
        $popup.Add_Shown({ $timer.Start() })
        $popup.Show()
    } catch {
        Log ("custom fallback toast failed: " + $_.Exception.Message)
    }
}

function Build-NotificationPreview([string]$Raw) {
    if([string]::IsNullOrWhiteSpace($Raw)){ return '새 노노 메시지가 도착했습니다.' }

    $lines = @($Raw -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })

    $picked = New-Object System.Collections.Generic.List[string]
    foreach($line in $lines){
        $s = $line
        if($s -eq '[상태판]'){ continue }
        if($s.Length -gt 70){ $s = $s.Substring(0,67) + '...' }
        $picked.Add($s)
        if($picked.Count -ge [int]$script:BriefingSummaryPartLimit){ break }
    }

    if($picked.Count -eq 0){ return '새 노노 메시지가 도착했습니다.' }

    $text = ($picked -join "`r`n")
    if($text.Length -gt 220){ $text = $text.Substring(0,217) + '...' }
    return $text
}


function Test-AlertKeywordMatch([string]$Raw) {
    # Filter OFF = preserve old behavior: every new Nono answer can alert.
    if(-not [bool]$script:S.KeywordFilterEnabled){ return $true }

    if([string]::IsNullOrWhiteSpace($Raw)){ return $false }

    $source = [string]$script:S.AlertKeywords
    if([string]::IsNullOrWhiteSpace($source)){ return $false }

    $keywords = @(
        $source -split '[,;\r\n|]' |
        ForEach-Object { $_.Trim() } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    if($keywords.Count -eq 0){ return $false }

    # Treat a configured briefing keyword as a semantic briefing filter, not
    # only a literal substring. This keeps alerts working after the visible
    # [정기브리핑] tag was removed from Nono's message format.
    $briefingFilter=$false
    foreach($keyword in $keywords){
        if([regex]::IsMatch([string]$keyword,'정기\s*브리핑|^브리핑$',[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)){
            $briefingFilter=$true
            break
        }
    }
    if($briefingFilter -and (Test-NonoBriefingContent $Raw)){ return $true }

    foreach($keyword in $keywords){
        if($Raw.IndexOf(
            [string]$keyword,
            [System.StringComparison]::OrdinalIgnoreCase
        ) -ge 0){
            return $true
        }
    }

    return $false
}

function Show-NewAnswerNotification([string]$Raw) {
    if(-not (Test-AlertKeywordMatch $Raw)){
        Log 'notification suppressed by keyword filter'
        return
    }

    $isBriefing = $false
    if(-not [string]::IsNullOrWhiteSpace($Raw)){
        if((Test-NonoBriefingContent $Raw) -or $Raw -match '브리핑|90분|단신'){ $isBriefing = $true }
    }

    $title = if($isBriefing){ '새 브리핑' } else { '새 알림' }

    $attempted = 0
    $succeeded = 0

    # One sound and one visual alert path only.
    if([bool]$script:S.DetailPopupEnabled){
        Play-NotificationSound
        $attempted=1
        if(Show-DetailedPopup $title $Raw){$succeeded=1}
        if($succeeded -eq 0){
            $parts=Split-ToastPreview $Raw
            $fallbackBody=$parts.Part1
            if(-not [string]::IsNullOrWhiteSpace($parts.Part2)){$fallbackBody += [Environment]::NewLine + $parts.Part2}
            Show-CustomFallbackToast $title $fallbackBody
            $script:LastNotificationResult='대체 알림 사용'
        }else{$script:LastNotificationResult='정상 1/1'}
    }else{$script:LastNotificationResult='시각 알림 비활성'}
    $script:LastNotificationAt=Get-Date
}

function Update-Connection {
    try {
        $state=if($script:WebView2Connected){'connected'}elseif($script:WebView2AuthRequired){'auth'}elseif($script:WebView2Ready){'ready'}else{'waiting'}
        if([string]$script:LastConnectionUiState -eq $state){return}
        $script:LastConnectionUiState=$state
        $theme=Current-Theme
        switch($state){
            'connected'{$Sync.ForeColor=C $theme.Success}
            'auth'{$Sync.ForeColor=[System.Drawing.Color]::DarkOrange}
            default{$Sync.ForeColor=C $theme.Muted}
        }
        Apply-ResponsiveLayout
    } catch {
        $Sync.Text='연결 확인 중'
    }
}

function Ensure-Tray {
    try {
        $Tray.Visible = $true
    } catch {}
}


function Stop-MiniTickerAnimation {
    # The mini window has no independent timer or drawing state. Replacing its
    # browser document is sufficient to stop/restart the shared HTML engine.
    return
}

function Start-MiniTickerAnimation {
    Stop-MiniTickerAnimation
    if($script:TickerMiniState -eq 'Hidden' -or $script:TickerMiniState -eq 'Error'){return}
    try{
        try{if($null -ne $script:TickerMiniStartupTimer){$script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null}}catch{}
        Refresh-BriefingTickerData $true
        if($null -eq $script:TickerMiniBrowser -or $script:TickerMiniBrowser.IsDisposed){return}
        $current=$null;$next=$null
        if(@($script:TickerItems).Count -gt 0){
            if($script:TickerIndex -lt 0 -or $script:TickerIndex -ge $script:TickerItems.Count){$script:TickerIndex=0}
            $current=Set-CurrentTickerIndex $script:TickerIndex
            $nextIndex=Get-NextTickerIndex $script:TickerIndex
            $next=$script:TickerItems[$nextIndex]
        }
        # This is the same document generator used by the main ticker.
        $miniHtml=Get-TickerHtml $current $next $true
        $script:TickerMiniBrowser.DocumentText=$miniHtml

        # A WinForms WebBrowser created while the main form is being hidden can
        # occasionally accept DocumentText before its child HWND is ready. The
        # former native ticker did not have this lifecycle. Retry only while the
        # rendered body is still empty; never run a permanent polling loop.
        $script:TickerMiniBindAttempts=0
        $bindTimer=New-Object System.Windows.Forms.Timer
        $bindTimer.Interval=450
        $script:TickerMiniStartupTimer=$bindTimer
        $bindTick={
            try{
                $hasText=$false
                try{$hasText=($null -ne $script:TickerMiniBrowser.Document -and $null -ne $script:TickerMiniBrowser.Document.Body -and -not [string]::IsNullOrWhiteSpace([string]$script:TickerMiniBrowser.Document.Body.InnerText))}catch{}
                if($hasText -or $script:TickerMiniState -eq 'Hidden' -or $script:TickerMiniState -eq 'Error'){
                    $script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null
                    return
                }
                $script:TickerMiniBindAttempts++
                if($script:TickerMiniBindAttempts -le 3){
                    $script:TickerMiniBrowser.DocumentText=$miniHtml
                    Log ('mini ticker HTML bind retry '+$script:TickerMiniBindAttempts)
                }else{
                    $script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null
                    Log 'mini ticker HTML bind failed after 3 retries'
                }
            }catch{try{$script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null}catch{}}
        }.GetNewClosure()
        $bindTimer.Add_Tick($bindTick)
        $bindTimer.Start()
        Log ('mini ticker HTML engine started items='+@($script:TickerItems).Count+' speed='+[string]$script:S.TickerSpeed+' effect='+[string]$script:S.TickerEffect)
    }catch{
        Log ('mini ticker HTML engine failed: '+$_.Exception.ToString())
    }
}

function Apply-MiniTickerVisuals {
    try{
        $theme=Current-Theme
        if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){
            $script:TickerMiniForm.BackColor=C $theme.Head
            $script:TickerMiniForm.Opacity=[Math]::Max(0.25,[Math]::Min(1.0,([double]$script:S.TrayTickerOpacity/100.0)))
        }
        if($null -ne $script:TickerMiniStage -and -not $script:TickerMiniStage.IsDisposed){
            $script:TickerMiniStage.BackColor=C $theme.Head
        }
        if($null -ne $script:TickerMiniDrag -and -not $script:TickerMiniDrag.IsDisposed){
            $script:TickerMiniDrag.BackColor=C $theme.Head
            $script:TickerMiniDrag.Invalidate()
        }
    }catch{Log ('mini ticker visual apply failed: '+$_.Exception.Message)}
}


function Set-TickerMiniState([string]$State,[string]$Reason='') {
    $valid=@('Hidden','Floating','Docked','Moving','Resizing','Error')
    if($valid -notcontains $State){throw ('invalid ticker mini state: '+$State)}
    $before=[string]$script:TickerMiniState
    if($before -ne $State){
        $script:TickerMiniState=$State
        $script:TickerMiniStateTransitions++
        Log ('mini ticker state '+$before+' -> '+$State+' reason='+$Reason)
    }
}

function Test-TickerMiniShown {
    if($script:TickerMiniState -eq 'Hidden' -or $script:TickerMiniState -eq 'Error'){return $false}
    try{return ($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed -and $script:TickerMiniForm.Visible)}
    catch{return $false}
}

function Test-NonoTickerNearTaskbar([System.Drawing.Rectangle]$Task,[System.Drawing.Rectangle]$Rect,[int]$Margin=28) {
    if($Task.Width -le 0 -or $Task.Height -le 0 -or $Rect.Width -le 0 -or $Rect.Height -le 0){return $false}
    $expanded=[System.Drawing.Rectangle]::Inflate($Task,$Margin,$Margin)
    if($expanded.IntersectsWith($Rect)){return $true}
    try{if($expanded.Contains([System.Windows.Forms.Cursor]::Position)){return $true}}catch{}
    return $false
}

function Get-NonoDockedBounds([System.Drawing.Rectangle]$Task,[System.Drawing.Rectangle]$Current) {
    $screen=[System.Windows.Forms.Screen]::PrimaryScreen
    try{
        if($Task.Width -gt 0 -and $Task.Height -gt 0){
            $screen=[System.Windows.Forms.Screen]::FromPoint([System.Drawing.Point]::new(
                ($Task.Left+[int]($Task.Width/2)),($Task.Top+[int]($Task.Height/2))))
        }
    }catch{}
    $bounds=$screen.Bounds
    $wa=$screen.WorkingArea
    $w=[Math]::Max(220,[Math]::Min([Math]::Min(1600,$bounds.Width),$Current.Width))
    $h=[Math]::Max(26,[Math]::Min([Math]::Min(120,$bounds.Height),$Current.Height))
    $horizontal=($Task.Width -ge $Task.Height)

    if($Task.Width -le 0 -or $Task.Height -le 0){
        $x=[Math]::Max($wa.Left,[Math]::Min($wa.Right-$w,$Current.Left))
        return [System.Drawing.Rectangle]::new([int]$x,[int]($wa.Bottom-$h),[int]$w,[int]$h)
    }

    if($horizontal){
        $x=[Math]::Max($bounds.Left,[Math]::Min($bounds.Right-$w,$Current.Left))
        if($Task.Top -le $bounds.Top+4){$y=$Task.Bottom}else{$y=$Task.Top-$h}
    }else{
        $y=[Math]::Max($bounds.Top,[Math]::Min($bounds.Bottom-$h,$Current.Top))
        if($Task.Left -le $bounds.Left+4){$x=$Task.Right}else{$x=$Task.Left-$w}
    }
    return [System.Drawing.Rectangle]::new([int]$x,[int]$y,[int]$w,[int]$h)
}

function Save-TickerMiniGeometry {
    try{
        if($null -eq $script:TickerMiniForm -or $script:TickerMiniForm.IsDisposed){return}
        $rr=[NonoNative]::GetFormScreenRect($script:TickerMiniForm)
        if($rr.Width -le 0 -or $rr.Height -le 0){return}
        $script:S.TrayTickerX=$rr.Left
        $script:S.TrayTickerY=$rr.Top
        $script:S.TrayTickerWidth=$rr.Width
        $script:S.TrayTickerHeight=$rr.Height
        $script:S.TrayTickerDocked=($script:TickerMiniState -eq 'Docked')
    }catch{}
}

function Update-TickerAutoDockState([bool]$FromPointer=$false,[bool]$Persist=$true) {
    try{
        if($null -eq $script:TickerMiniForm -or $script:TickerMiniForm.IsDisposed){return}
        $f=$script:TickerMiniForm
        $rr=[NonoNative]::GetFormScreenRect($f)
        if($rr.Width -le 0 -or $rr.Height -le 0){return}
        $task=[NonoNative]::GetTaskbarRect()
        $wasDocked=($script:TickerMiniStateBeforeGeometry -eq 'Docked' -or $script:TickerMiniState -eq 'Docked')
        $dock=Test-NonoTickerNearTaskbar $task $rr 28

        if($dock){
            $snap=Get-NonoDockedBounds $task $rr
            $script:TickerMiniGeometryInternal=$true
            try{$f.SetBounds($snap.Left,$snap.Top,$snap.Width,$snap.Height)}finally{$script:TickerMiniGeometryInternal=$false}
            Set-TickerMiniState 'Docked' 'geometry-near-taskbar'
            $script:TickerMiniLastDock=(Get-Date).ToString('o')
        }else{
            Set-TickerMiniState 'Floating' 'geometry-away-from-taskbar'
            if($wasDocked){$script:TickerMiniLastUndock=(Get-Date).ToString('o')}
        }

        Save-TickerMiniGeometry
        if($Persist){Save-Settings}
    }catch{
        $script:TickerMiniLastError=('dock decision: '+$_.Exception.Message)
        Set-TickerMiniState 'Error' 'dock-decision-failed'
        Log ('ticker top-level dock decision failed: '+$_.Exception.ToString())
    }
}

function Invoke-TickerMiniMove {
    if(-not (Test-TickerMiniShown)){return}
    try{
        $script:TickerMiniStateBeforeGeometry=if($script:TickerMiniState -eq 'Docked'){'Docked'}else{'Floating'}
        Set-TickerMiniState 'Moving' 'user-drag'
        [NonoNative]::BeginMove($script:TickerMiniForm)
        if($script:TickerMiniState -eq 'Moving'){Update-TickerAutoDockState $true $true}
        $script:TickerMiniLastMove=(Get-Date).ToString('o')
    }catch{
        $script:TickerMiniLastError=('move: '+$_.Exception.Message)
        Set-TickerMiniState 'Error' 'move-failed'
        Log ('mini ticker move failed: '+$_.Exception.ToString())
    }
}

function Invoke-TickerMiniResize {
    if(-not (Test-TickerMiniShown)){return}
    try{
        $script:TickerMiniStateBeforeGeometry=if($script:TickerMiniState -eq 'Docked'){'Docked'}else{'Floating'}
        Set-TickerMiniState 'Resizing' 'user-resize'
        [NonoNative]::BeginResize($script:TickerMiniForm,17)
        if($script:TickerMiniState -eq 'Resizing'){Update-TickerAutoDockState $true $true}
        $script:TickerMiniLastResize=(Get-Date).ToString('o')
    }catch{
        $script:TickerMiniLastError=('resize: '+$_.Exception.Message)
        Set-TickerMiniState 'Error' 'resize-failed'
        Log ('mini ticker resize failed: '+$_.Exception.ToString())
    }
}

function Reset-TickerMiniDefaultSize {
    try{
        if($null -eq $script:TickerMiniForm -or $script:TickerMiniForm.IsDisposed){return}
        $f=$script:TickerMiniForm
        $rr=[NonoNative]::GetFormScreenRect($f)
        $x=if($rr.Width -gt 0){$rr.Left}else{[int]$script:S.TrayTickerX}
        $y=if($rr.Height -gt 0){$rr.Top}else{[int]$script:S.TrayTickerY}
        $script:TickerMiniGeometryInternal=$true
        try{$f.SetBounds($x,$y,620,38)}finally{$script:TickerMiniGeometryInternal=$false}
        if($script:TickerMiniState -eq 'Docked'){
            $task=[NonoNative]::GetTaskbarRect()
            $snap=Get-NonoDockedBounds $task ([NonoNative]::GetFormScreenRect($f))
            $script:TickerMiniGeometryInternal=$true
            try{$f.SetBounds($snap.Left,$snap.Top,$snap.Width,$snap.Height)}finally{$script:TickerMiniGeometryInternal=$false}
        }
        Save-TickerMiniGeometry
        Save-Settings
        Log 'mini ticker reset to default 620x38'
    }catch{
        $script:TickerMiniLastError=('reset: '+$_.Exception.Message)
        Log ('mini ticker reset failed: '+$_.Exception.Message)
    }
}

function Ensure-TickerMiniWindow {
    if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){return}
    if($null -ne $script:TickerMiniForm){$script:TickerMiniRecoveryCount++}

    $f=New-Object NonoTickerForm
    $f.Text=''
    $f.FormBorderStyle=[System.Windows.Forms.FormBorderStyle]::None
    $f.ShowInTaskbar=$false
    $f.StartPosition=[System.Windows.Forms.FormStartPosition]::Manual
    $f.MinimumSize=New-Object System.Drawing.Size(220,26)
    $f.MaximumSize=New-Object System.Drawing.Size(1600,120)
    $f.TopMost=[bool]$script:S.TrayTickerTopMost
    $f.Opacity=[Math]::Max(0.25,[Math]::Min(1.0,([double]$script:S.TrayTickerOpacity/100.0)))
    $f.Cursor=[System.Windows.Forms.Cursors]::Default

    $root=New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock=[System.Windows.Forms.DockStyle]::Fill
    $root.Margin=0
    $root.Padding=0
    $root.ColumnCount=2
    $root.RowCount=1
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
    [void]$root.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,18)))
    [void]$root.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
    $f.Controls.Add($root)

    $drag=New-Object System.Windows.Forms.Panel
    $drag.Dock=[System.Windows.Forms.DockStyle]::Fill
    $drag.Cursor=[System.Windows.Forms.Cursors]::SizeAll
    $root.Controls.Add($drag,0,0)

    $stage=New-Object System.Windows.Forms.Panel
    $stage.Dock=[System.Windows.Forms.DockStyle]::Fill
    $stage.Margin=0
    $stage.Padding=0
    $stage.AutoScroll=$false
    $stage.Cursor=[System.Windows.Forms.Cursors]::Hand
    $root.Controls.Add($stage,1,0)

    $miniBrowser=New-Object System.Windows.Forms.WebBrowser
    Initialize-TickerWebBrowser $miniBrowser
    $stage.Controls.Add($miniBrowser)

    $resize=New-Object System.Windows.Forms.Panel
    $resize.Size=New-Object System.Drawing.Size(14,14)
    $resize.Anchor=([System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Bottom)
    $resize.Cursor=[System.Windows.Forms.Cursors]::SizeNWSE
    $resize.BackColor=[System.Drawing.Color]::Transparent
    $f.Controls.Add($resize)
    $resize.BringToFront()

    $resize.Add_MouseDown({
        param($sender,$e)
        if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){Invoke-TickerMiniResize}
    })
    $resize.Add_Paint({
        param($sender,$e)
        try{
            $pen=New-Object System.Drawing.Pen((C (Get-AccentHex)),1)
            try{
                $e.Graphics.DrawLine($pen,5,13,13,5)
                $e.Graphics.DrawLine($pen,9,13,13,9)
            }finally{$pen.Dispose()}
        }catch{}
    })

    $drag.Add_MouseDown({
        param($sender,$e)
        if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){Invoke-TickerMiniMove}
    })
    $drag.Add_DoubleClick({Reset-TickerMiniDefaultSize})
    $drag.Add_Paint({
        param($sender,$e)
        try{
            $t=Current-Theme
            $e.Graphics.Clear((C $t.Head))
            $pen=New-Object System.Drawing.Pen((C (Get-AccentHex)),1)
            try{for($y=7;$y -lt $sender.Height-5;$y+=5){$e.Graphics.DrawEllipse($pen,7,$y,2,2)}}
            finally{$pen.Dispose()}
        }catch{}
    })

    $f.Add_LocationChanged({
        if($script:TickerMiniGeometryInternal -or $script:TickerMiniState -eq 'Moving'){return}
        try{
            if($script:TickerMiniState -eq 'Floating' -or $script:TickerMiniState -eq 'Docked'){Save-TickerMiniGeometry}
        }catch{}
    })

    $f.Add_FormClosing({
        param($sender,$e)
        try{
            if($script:TickerMiniState -ne 'Hidden' -and -not $script:ReallyExit){
                $e.Cancel=$true
                Log 'mini ticker unexpected close blocked'
            }
        }catch{}
    })

    $f.Add_VisibleChanged({
        param($sender,$e)
        try{
            $native=[NonoNative]::IsFormNativeVisible($sender)
            Log ('mini ticker VisibleChanged state='+$script:TickerMiniState+' wf='+$sender.Visible+' native='+$native)
            if(-not $sender.Visible -and $script:TickerMiniState -ne 'Hidden' -and -not $script:ReallyExit){
                $script:TickerMiniLastError='unexpected Visible=false'
                Set-TickerMiniState 'Error' 'unexpected-hide'
            }
        }catch{}
    })

    $f.Add_SizeChanged({
        try{
            if($null -ne $script:TickerMiniResize){
                $script:TickerMiniResize.Left=[Math]::Max(0,$script:TickerMiniForm.ClientSize.Width-$script:TickerMiniResize.Width)
                $script:TickerMiniResize.Top=[Math]::Max(0,$script:TickerMiniForm.ClientSize.Height-$script:TickerMiniResize.Height)
            }
            if($null -ne $script:TickerMiniStage){
                $script:TickerMiniStage.PerformLayout()
                if($null -ne $script:TickerMiniBrowser -and -not $script:TickerMiniBrowser.IsDisposed){
                    $cw=[Math]::Max(1,$script:TickerMiniStage.ClientSize.Width)
                    $ch=[Math]::Max(1,$script:TickerMiniStage.ClientSize.Height)
                    $script:TickerMiniBrowser.SetBounds(0,0,$cw,$ch)
                    $script:TickerMiniBrowser.PerformLayout()
                }
            }
        }catch{}
    })

    $f.Add_ResizeEnd({
        try{if($script:TickerMiniState -eq 'Resizing'){Update-TickerAutoDockState $true $true}}
        catch{Log ('mini ticker resize completion failed: '+$_.Exception.Message)}
    })

    $script:TickerMiniForm=$f
    $script:TickerMiniStage=$stage
    $script:TickerMiniDrag=$drag
    $script:TickerMiniResize=$resize
    $script:TickerMiniBrowser=$miniBrowser
    Apply-MiniTickerVisuals
}

function Position-TickerMiniWindow {
    Ensure-TickerMiniWindow
    $f=$script:TickerMiniForm
    $w=[Math]::Max(220,[Math]::Min(1600,[int]$script:S.TrayTickerWidth))
    $h=[Math]::Max(26,[Math]::Min(120,[int]$script:S.TrayTickerHeight))
    $x=[int]$script:S.TrayTickerX
    $y=[int]$script:S.TrayTickerY

    $screen=[System.Windows.Forms.Screen]::PrimaryScreen
    try{if($x -ge 0 -and $y -ge 0){$screen=[System.Windows.Forms.Screen]::FromPoint([System.Drawing.Point]::new($x,$y))}}catch{}
    $bounds=$screen.Bounds
    $wa=$screen.WorkingArea
    if($x -lt $bounds.Left -or $x -gt $bounds.Right-80){$x=$wa.Right-$w-20}
    if($y -lt $bounds.Top -or $y -gt $bounds.Bottom-20){$y=$wa.Bottom-$h-8}

    $intended=[System.Drawing.Rectangle]::new([int]$x,[int]$y,[int]$w,[int]$h)
    $task=[NonoNative]::GetTaskbarRect()
    $dock=Test-NonoTickerNearTaskbar $task $intended 28
    if($dock){
        $intended=Get-NonoDockedBounds $task $intended
        Set-TickerMiniState 'Docked' 'restore-geometry-near-taskbar'
        $script:TickerMiniLastDock=(Get-Date).ToString('o')
    }else{
        Set-TickerMiniState 'Floating' 'restore-floating-geometry'
    }

    $script:TickerMiniGeometryInternal=$true
    try{$f.SetBounds($intended.Left,$intended.Top,$intended.Width,$intended.Height)}finally{$script:TickerMiniGeometryInternal=$false}
    $f.TopMost=[bool]$script:S.TrayTickerTopMost
    $f.Opacity=[Math]::Max(0.25,[Math]::Min(1.0,([double]$script:S.TrayTickerOpacity/100.0)))
    Save-TickerMiniGeometry
}

function Show-TickerMiniWindow([string]$Reason='tray-main-hidden') {
    if(-not [bool]$script:S.TrayTickerEnabled){return}
    try{
        Ensure-TickerMiniWindow
        Position-TickerMiniWindow
        $script:TickerMiniLastShowReason=[string]$Reason
        if(-not $script:TickerMiniForm.Visible){$script:TickerMiniForm.Show()}
        $script:TickerMiniForm.PerformLayout()
        Apply-MiniTickerVisuals
        if($script:TickerMiniForm.TopMost){[NonoNative]::KeepTopMostNoActivate($script:TickerMiniForm)}
        Start-MiniTickerAnimation
        Log ('mini ticker shown state='+$script:TickerMiniState+' reason='+$Reason)
    }catch{
        $script:TickerMiniLastError=('show: '+$_.Exception.Message)
        Set-TickerMiniState 'Error' 'show-failed'
        Log ('mini ticker show failed without stopping app: '+$_.Exception.ToString())
    }
}

function Hide-TickerMiniWindow([string]$Reason='unspecified') {
    $script:TickerMiniLastHideReason=[string]$Reason
    try{[void](Capture-TickerPlaybackState $script:TickerMiniBrowser)}catch{}
    try{Save-TickerMiniGeometry}catch{}
    Set-TickerMiniState 'Hidden' $Reason
    try{if($null -ne $script:TickerMiniStartupTimer){$script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null}}catch{}
    Stop-MiniTickerAnimation
    try{
        if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed -and $script:TickerMiniForm.Visible){
            $script:TickerMiniForm.Hide()
        }
    }catch{
        $script:TickerMiniLastError=('hide: '+$_.Exception.Message)
        Log ('mini ticker hide failed without stopping app: '+$_.Exception.ToString())
    }
    Log ('mini ticker hidden reason='+$Reason)
}

function Hide-ToTray {
    Ensure-Tray
    try{[void](Capture-TickerPlaybackState $TickerBrowser)}catch{}
    $Form.Hide()
    # Tray button hides only the main board.  The floating/docked ticker is the
    # compact replacement view: if enabled and not already visible, create/show
    # it now.  If it is already visible, leave it untouched so the current HTML
    # animation position is not restarted.  Notifications remain active in this compact tray state; only the full main board suppresses them.
    try{
        if([bool]$script:S.TrayTickerEnabled){
            $miniVisible=$false
            try{
                $miniVisible=(Test-TickerMiniShown)
            }catch{}
            if(-not $miniVisible){ Show-TickerMiniWindow }
        }
    }catch{ Log ('tray ticker show failed: '+$_.Exception.Message) }

    # Show the "still running" hint only the first time per process.
    if(-not $script:TrayHintShown){
        $script:TrayHintShown = $true
        try {
            $Tray.BalloonTipTitle = '노노 상태판'
            $Tray.BalloonTipText = '메인 상태판은 트레이로 숨겼습니다. 전광판이 켜져 있으면 그대로 유지되며, 메인 상태판이 숨겨진 트레이 상태에서는 전광판 표시 여부와 관계없이 새 브리핑 알림이 표시됩니다.'
            $Tray.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
            $Tray.ShowBalloonTip(2200)
        } catch {}
    }
}

function Toggle-Window {
    if($Form.Visible){
        Hide-ToTray
    }
    else {
        Ensure-Tray
        Hide-TickerMiniWindow 'toggle-open-main'
        $Form.Show()
        $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
        $Form.Activate()
        Set-Unread $false
        Schedule-MainTickerRender 90
    }
}

function Toggle-Top {
    $Form.TopMost=-not $Form.TopMost
    Apply-ResponsiveLayout
    Save-Settings
}

function Begin-Move {
    try { [NonoNative]::BeginMove($Form) }
    catch { Log ("main move failed: " + $_.Exception.Message) }
}

function Get-NonoCenteredPoint([System.Drawing.Rectangle]$Area,[int]$Width,[int]$Height) {
    # Keep all geometry operands strongly typed. Older settings code allowed a
    # PowerShell Object[] to reach the + operator and raised op_Addition.
    $left=[int]$Area.Left
    $top=[int]$Area.Top
    $aw=[int]$Area.Width
    $ah=[int]$Area.Height
    $dx=[int][Math]::Floor(([double]($aw-$Width))/2.0)
    $dy=[int][Math]::Floor(([double]($ah-$Height))/2.0)
    return [System.Drawing.Point]::new(($left+$dx),($top+$dy))
}

function Invoke-ShowSettingsSafe {
    try {
        Show-Settings
    } catch {
        $line=''
        try { $line=[string]$_.InvocationInfo.ScriptLineNumber } catch {}
        Log ('settings open failed line=' + $line + ' :: ' + $_.Exception.ToString())
        try {
            [void][System.Windows.Forms.MessageBox]::Show(
                '설정창을 열지 못했습니다. 오류는 로그에 기록되었습니다.',
                '노노 위젯 설정',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            )
        } catch {}
    }
}

function Show-Settings {
    $dlg=New-Object System.Windows.Forms.Form
    $dlg.Text='노노 위젯 설정'
    $dlg.Font=Safe-Font 'Malgun Gothic' 9
    $dlg.FormBorderStyle=[System.Windows.Forms.FormBorderStyle]::Sizable
    $dlg.StartPosition=[System.Windows.Forms.FormStartPosition]::Manual
    $settingsScreen=[System.Windows.Forms.Screen]::FromControl($Form)
    if($null -eq $settingsScreen){$settingsScreen=[System.Windows.Forms.Screen]::PrimaryScreen}
    $settingsWA=[System.Drawing.Rectangle]$settingsScreen.WorkingArea
    $settingsW=[int][Math]::Max(700,[Math]::Min(900,[int]$settingsWA.Width-24))
    $settingsH=[int][Math]::Max(540,[Math]::Min(820,[int]$settingsWA.Height-24))
    $dlg.Size=[System.Drawing.Size]::new($settingsW,$settingsH)
    $dlg.MinimumSize=[System.Drawing.Size]::new(
        [int][Math]::Min(760,$settingsW),
        [int][Math]::Min(620,$settingsH)
    )
    $dlg.Location=Get-NonoCenteredPoint $settingsWA $settingsW $settingsH
    $dlg.AutoScroll=$false
    $dlg.MaximizeBox=$false
    $dlg.MinimizeBox=$false
    $dlg.ShowInTaskbar=$false

    # Snapshot alert settings so Cancel can restore values used by Preview.
    $oldDetailFontName=[string]$script:S.DetailFontName
    $oldDetailFontSize=[double]$script:S.DetailFontSize
    $oldDetailPopupWidth=[int]$script:S.DetailPopupWidth
    $oldDetailPopupHeight=[int]$script:S.DetailPopupHeight
    $oldDetailAutoCloseSeconds=[int]$script:S.DetailAutoCloseSeconds
    $oldDetailCloseEffect=[string]$script:S.DetailCloseEffect
    $oldDetailCompactEnabled=[bool]$script:S.DetailCompactEnabled
    $oldSymbolCompatibilityEnabled=[bool]$script:S.SymbolCompatibilityEnabled
    $oldNotificationSoundEnabled=[bool]$script:S.NotificationSoundEnabled
    $oldNotificationSoundType=[string]$script:S.NotificationSoundType
    $oldDetailPopupEnabled=[bool]$script:S.DetailPopupEnabled
    $oldKeywordFilterEnabled=[bool]$script:S.KeywordFilterEnabled
    $oldAlertKeywords=[string]$script:S.AlertKeywords
    $oldAccentColor=[string]$script:S.AccentColor
    $oldTickerEnabled=[bool]$script:S.TickerEnabled
    $oldTickerPosition=[string]$script:S.TickerPosition
    $oldTickerEffect=[string]$script:S.TickerEffect
    $oldTickerIntervalSeconds=[int]$script:S.TickerIntervalSeconds
    $oldTickerSourceMode=[string]$script:S.TickerSourceMode
    $oldTickerBriefingCount=[int]$script:S.TickerBriefingCount
    $oldTickerFontSize=[double]$script:S.TickerFontSize
    $oldTickerBold=[bool]$script:S.TickerBold
    $oldTickerSpeed=[string]$script:S.TickerSpeed
    $oldTickerRepeatCount=[int]$script:S.TickerRepeatCount
    $oldTickerHoldSeconds=[int]$script:S.TickerHoldSeconds
    $oldTickerOrderMode=[string]$script:S.TickerOrderMode
    $oldTickerPauseOnHover=[bool]$script:S.TickerPauseOnHover
    $oldHistoryRecoveryCount=[int]$script:S.HistoryRecoveryCount
    $oldHistoryAutoDeleteEnabled=[bool]$script:S.HistoryAutoDeleteEnabled
    $oldHistoryAutoDeleteValue=[int]$script:S.HistoryAutoDeleteValue
    $oldHistoryAutoDeleteUnit=[string]$script:S.HistoryAutoDeleteUnit
    $oldTrayTickerEnabled=[bool]$script:S.TrayTickerEnabled
    $oldTrayTickerMode=[string]$script:S.TrayTickerMode
    $oldTrayTickerDocked=[bool]$script:S.TrayTickerDocked
    $oldTrayTickerWidth=[int]$script:S.TrayTickerWidth
    $oldTrayTickerHeight=[int]$script:S.TrayTickerHeight
    $oldTrayTickerOpacity=[int]$script:S.TrayTickerOpacity
    $oldTrayTickerTopMost=[bool]$script:S.TrayTickerTopMost
    $oldTrayTickerTaskbarAlign=[string]$script:S.TrayTickerTaskbarAlign
    $oldTrayTickerRightMargin=[int]$script:S.TrayTickerRightMargin

    $settingsRoot=New-Object System.Windows.Forms.Panel
    $settingsRoot.Dock=[System.Windows.Forms.DockStyle]::Fill
    $settingsRoot.Margin=0
    $settingsRoot.Padding=0
    $dlg.Controls.Add($settingsRoot)

    $settingsFooter=New-Object System.Windows.Forms.Panel
    $settingsFooter.Dock=[System.Windows.Forms.DockStyle]::Bottom
    $settingsFooter.Height=76
    $settingsFooter.Margin=0
    $settingsFooter.Padding=0

    $settingsScroll=New-Object System.Windows.Forms.Panel
    $settingsScroll.Dock=[System.Windows.Forms.DockStyle]::Fill
    $settingsScroll.AutoScroll=$true
    $settingsScroll.Padding=New-Object System.Windows.Forms.Padding(0,0,0,16)

    $settingsRoot.Controls.Add($settingsScroll)
    $settingsRoot.Controls.Add($settingsFooter)
    $settingsFooter.BringToFront()

    $table=New-Object System.Windows.Forms.TableLayoutPanel
    $table.Dock=[System.Windows.Forms.DockStyle]::Top
    $table.AutoSize=$true
    $table.AutoSizeMode=[System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $table.Padding=New-Object System.Windows.Forms.Padding(18,18,18,54)
    $settingsScroll.AutoScrollMargin=New-Object System.Drawing.Size(0,40)
    $table.ColumnCount=2
    $table.RowCount=16
    [void]$table.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,165)))
    [void]$table.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
    foreach($rh in @(42,58,42,42,42,42,42,44,44,76,64,90,100,132,200,160)){
        [void]$table.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,$rh)))
    }
    $settingsScroll.Controls.Add($table)

    function Add-Label([string]$text,[int]$row){
        $l=New-Object System.Windows.Forms.Label
        $l.Text=$text
        $l.Dock=[System.Windows.Forms.DockStyle]::Fill
        $l.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
        $table.Controls.Add($l,0,$row)
    }

    $fontPairs=@(
        [pscustomobject]@{D='맑은 고딕';N='Malgun Gothic'},
        [pscustomobject]@{D='맑은 고딕 Semilight';N='Malgun Gothic Semilight'},
        [pscustomobject]@{D='돋움';N='Dotum'},
        [pscustomobject]@{D='굴림';N='Gulim'},
        [pscustomobject]@{D='바탕';N='Batang'},
        [pscustomobject]@{D='궁서';N='Gungsuh'},
        [pscustomobject]@{D='나눔고딕';N='NanumGothic'},
        [pscustomobject]@{D='나눔명조';N='NanumMyeongjo'},
        [pscustomobject]@{D='Noto Sans KR';N='Noto Sans KR'},
        [pscustomobject]@{D='Noto Serif KR';N='Noto Serif KR'}
    )

    Add-Label '테마 / 강조색' 0
    $ThemeAccentPanel=New-Object System.Windows.Forms.TableLayoutPanel
    $ThemeAccentPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $ThemeAccentPanel.ColumnCount=3
    $ThemeAccentPanel.RowCount=1
    $ThemeAccentPanel.Margin=0
    [void]$ThemeAccentPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,58)))
    [void]$ThemeAccentPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,66)))
    [void]$ThemeAccentPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,42)))

    $ThemeBox=New-Object System.Windows.Forms.ComboBox
    $ThemeBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $ThemeBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $themePairs=@(
        [pscustomobject]@{K='Dark';D='다크'},
        [pscustomobject]@{K='Light';D='라이트'},
        [pscustomobject]@{K='Navy';D='네이비'},
        [pscustomobject]@{K='Forest';D='포레스트'},
        [pscustomobject]@{K='Wine';D='와인'},
        [pscustomobject]@{K='PastelSky';D='파스텔 스카이'},
        [pscustomobject]@{K='PastelMint';D='파스텔 민트'},
        [pscustomobject]@{K='PastelLavender';D='파스텔 라벤더'}
    )
    $tsel=0
    for($i=0;$i -lt $themePairs.Count;$i++){
        [void]$ThemeBox.Items.Add($themePairs[$i].D)
        if($themePairs[$i].K -eq [string]$script:S.Theme){$tsel=$i}
    }
    $ThemeBox.SelectedIndex=$tsel
    $ThemeAccentPanel.Controls.Add($ThemeBox,0,0)

    $AccentLabel=New-Object System.Windows.Forms.Label
    $AccentLabel.Text='강조색'
    $AccentLabel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $AccentLabel.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
    $ThemeAccentPanel.Controls.Add($AccentLabel,1,0)

    $AccentBox=New-Object System.Windows.Forms.ComboBox
    $AccentBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $AccentBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $accentPairs=@(
        [pscustomobject]@{K='Theme';D='테마 기본'},
        [pscustomobject]@{K='Lavender';D='라벤더'},
        [pscustomobject]@{K='Sky';D='스카이'},
        [pscustomobject]@{K='Mint';D='민트'},
        [pscustomobject]@{K='Coral';D='코랄'},
        [pscustomobject]@{K='Pink';D='핑크'}
    )
    $asel=0
    for($i=0;$i -lt $accentPairs.Count;$i++){
        [void]$AccentBox.Items.Add($accentPairs[$i].D)
        if($accentPairs[$i].K -eq [string]$script:S.AccentColor){$asel=$i}
    }
    $AccentBox.SelectedIndex=$asel
    $ThemeAccentPanel.Controls.Add($AccentBox,2,0)
    $table.Controls.Add($ThemeAccentPanel,1,0)

    Add-Label '메인 투명도' 1
    $OpacityPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $OpacityPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $OpacityPanel.WrapContents=$false
    $Opacity=New-Object System.Windows.Forms.TrackBar
    $Opacity.Minimum=35
    $Opacity.Maximum=100
    $Opacity.Value=[Math]::Max(35,[Math]::Min(100,[int]$script:S.Opacity))
    $Opacity.Width=220
    $Opacity.TickFrequency=5
    $OpacityValue=New-Object System.Windows.Forms.Label
    $OpacityValue.Text=("$($Opacity.Value)%")
    $OpacityValue.AutoSize=$true
    $OpacityValue.Padding=New-Object System.Windows.Forms.Padding(4,8,0,0)
    $OpacityPanel.Controls.Add($Opacity)
    $OpacityPanel.Controls.Add($OpacityValue)
    $table.Controls.Add($OpacityPanel,1,1)

    Add-Label '메인 폰트' 2
    $FontBox=New-Object System.Windows.Forms.ComboBox
    $FontBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $FontBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $fsel=0
    for($i=0;$i -lt $fontPairs.Count;$i++){
        [void]$FontBox.Items.Add($fontPairs[$i].D)
        if($fontPairs[$i].N -eq [string]$script:S.FontName){$fsel=$i}
    }
    $FontBox.SelectedIndex=$fsel
    $table.Controls.Add($FontBox,1,2)

    Add-Label '메인 글자 크기' 3
    $FontSize=New-Object System.Windows.Forms.NumericUpDown
    $FontSize.Minimum=8; $FontSize.Maximum=24; $FontSize.DecimalPlaces=1; $FontSize.Increment=[decimal]0.5
    $FontSize.Value=[decimal][Math]::Max(8,[Math]::Min(24,[double]$script:S.FontSize))
    $table.Controls.Add($FontSize,1,3)

    Add-Label '메인 창' 4
    $TopCheck=New-Object System.Windows.Forms.CheckBox
    $TopCheck.Text='항상 위'
    $TopCheck.Checked=$Form.TopMost
    $TopCheck.AutoSize=$true
    $TopCheck.Dock=[System.Windows.Forms.DockStyle]::Fill
    $table.Controls.Add($TopCheck,1,4)

    Add-Label '알림창 폰트' 5
    $DetailFontBox=New-Object System.Windows.Forms.ComboBox
    $DetailFontBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $DetailFontBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $dfsel=0
    for($i=0;$i -lt $fontPairs.Count;$i++){
        [void]$DetailFontBox.Items.Add($fontPairs[$i].D)
        if($fontPairs[$i].N -eq [string]$script:S.DetailFontName){$dfsel=$i}
    }
    $DetailFontBox.SelectedIndex=$dfsel
    $table.Controls.Add($DetailFontBox,1,5)

    Add-Label '알림창 글자 크기' 6
    $DetailFontSize=New-Object System.Windows.Forms.NumericUpDown
    $DetailFontSize.Minimum=8; $DetailFontSize.Maximum=24; $DetailFontSize.DecimalPlaces=1; $DetailFontSize.Increment=[decimal]0.5
    $DetailFontSize.Value=[decimal][Math]::Max(8,[Math]::Min(24,[double]$script:S.DetailFontSize))
    $table.Controls.Add($DetailFontSize,1,6)

    Add-Label '알림창 크기' 7
    $SizePanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $SizePanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $SizePanel.WrapContents=$false
    $PopupWidth=New-Object System.Windows.Forms.NumericUpDown
    $PopupWidth.Minimum=360; $PopupWidth.Maximum=1200; $PopupWidth.Value=[decimal][Math]::Max(360,[Math]::Min(1200,[int]$script:S.DetailPopupWidth))
    $PopupWidth.Width=85
    $xLabel=New-Object System.Windows.Forms.Label
    $xLabel.Text=' × '; $xLabel.AutoSize=$true; $xLabel.Padding=New-Object System.Windows.Forms.Padding(4,5,4,0)
    $PopupHeight=New-Object System.Windows.Forms.NumericUpDown
    $PopupHeight.Minimum=220; $PopupHeight.Maximum=900; $PopupHeight.Value=[decimal][Math]::Max(220,[Math]::Min(900,[int]$script:S.DetailPopupHeight))
    $PopupHeight.Width=85
    $sizeHint=New-Object System.Windows.Forms.Label
    $sizeHint.Text='px · 실제 알림창에서 조절한 크기도 기억'; $sizeHint.AutoSize=$true; $sizeHint.Padding=New-Object System.Windows.Forms.Padding(8,5,0,0)
    $SizePanel.Controls.Add($PopupWidth); $SizePanel.Controls.Add($xLabel); $SizePanel.Controls.Add($PopupHeight); $SizePanel.Controls.Add($sizeHint)
    $table.Controls.Add($SizePanel,1,7)

    Add-Label '자동 종료' 8
    $AutoPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $AutoPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $AutoPanel.WrapContents=$false
    $AutoSeconds=New-Object System.Windows.Forms.NumericUpDown
    $AutoSeconds.Minimum=0; $AutoSeconds.Maximum=120
    $AutoSeconds.Value=[decimal][Math]::Max(0,[Math]::Min(120,[int]$script:S.DetailAutoCloseSeconds))
    $AutoSeconds.Width=75
    $secLabel=New-Object System.Windows.Forms.Label
    $secLabel.Text='초 (0 = 안 닫힘)'; $secLabel.AutoSize=$true; $secLabel.Padding=New-Object System.Windows.Forms.Padding(5,5,16,0)
    $EffectBox=New-Object System.Windows.Forms.ComboBox
    $EffectBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $EffectBox.Width=140
    [void]$EffectBox.Items.Add('스르르 사라짐')
    [void]$EffectBox.Items.Add('바로 닫기')
    $EffectBox.SelectedIndex=if([string]$script:S.DetailCloseEffect -eq 'Instant'){1}else{0}
    $AutoPanel.Controls.Add($AutoSeconds); $AutoPanel.Controls.Add($secLabel); $AutoPanel.Controls.Add($EffectBox)
    $table.Controls.Add($AutoPanel,1,8)

    Add-Label '알림 내용' 9
    $ContentPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $ContentPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $ContentPanel.FlowDirection=[System.Windows.Forms.FlowDirection]::TopDown
    $ContentPanel.WrapContents=$false
    $ContentPanel.AutoScroll=$false
    $ContentPanel.Padding=New-Object System.Windows.Forms.Padding(0,4,0,0)

    $CompactCheck=New-Object System.Windows.Forms.CheckBox
    $CompactCheck.Text='알림창 상단 5줄 요약 표시 — 아래에는 전체 답변을 스크롤로 표시'
    $CompactCheck.Checked=[bool]$script:S.DetailCompactEnabled
    $CompactCheck.AutoSize=$true
    $CompactCheck.Margin=New-Object System.Windows.Forms.Padding(0,0,0,7)

    # User-facing setting is phrased positively: original emoji is the default.
    $OriginalEmojiCheck=New-Object System.Windows.Forms.CheckBox
    $OriginalEmojiCheck.Text='원본 이모지 그대로 표시 (🎮 📈 ⚽ 🐶)'
    $OriginalEmojiCheck.Checked=(-not [bool]$script:S.SymbolCompatibilityEnabled)
    $OriginalEmojiCheck.AutoSize=$true
    $OriginalEmojiCheck.Margin=New-Object System.Windows.Forms.Padding(0,0,0,0)

    $ContentPanel.Controls.Add($CompactCheck)
    $ContentPanel.Controls.Add($OriginalEmojiCheck)
    $table.Controls.Add($ContentPanel,1,9)

    Add-Label '알림음' 10
    $SoundPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $SoundPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $SoundPanel.WrapContents=$false
    $SoundCheck=New-Object System.Windows.Forms.CheckBox
    $SoundCheck.Text='알림음 재생'; $SoundCheck.Checked=[bool]$script:S.NotificationSoundEnabled; $SoundCheck.AutoSize=$true
    $SoundBox=New-Object System.Windows.Forms.ComboBox
    $SoundBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $SoundBox.Width=205

    # Actual bundled WAV files: each choice is a genuinely different sound.
    $soundPairs=@(
        [pscustomobject]@{K='ClassicDingDong';D='딩동 클래식'},
        [pscustomobject]@{K='SparkleChime';D='반짝 차임'},
        [pscustomobject]@{K='TokTok';D='톡톡 메신저'},
        [pscustomobject]@{K='BubblePop';D='버블 팝'},
        [pscustomobject]@{K='RetroLogin';D='레트로 로그인'},
        [pscustomobject]@{K='GlassDrop';D='유리방울'},
        [pscustomobject]@{K='FreshArrival';D='산뜻한 도착'},
        [pscustomobject]@{K='SoftBell';D='포근한 벨'},
        [pscustomobject]@{K='QuickAlert';D='빠른 알림'},
        [pscustomobject]@{K='CalmTwoTone';D='잔잔한 두음'}
    )

    $soundSel=0
    for($i=0;$i -lt $soundPairs.Count;$i++){
        [void]$SoundBox.Items.Add($soundPairs[$i].D)
        if($soundPairs[$i].K -eq [string]$script:S.NotificationSoundType){
            $soundSel=$i
        }
    }
    $SoundBox.SelectedIndex=$soundSel
    $SoundTest=New-Object System.Windows.Forms.Button
    $SoundTest.Text='소리 테스트'; $SoundTest.Width=95; $SoundTest.Height=28
    $SoundPanel.Controls.Add($SoundCheck); $SoundPanel.Controls.Add($SoundBox); $SoundPanel.Controls.Add($SoundTest)
    $table.Controls.Add($SoundPanel,1,10)

    Add-Label '알림 표시' 11
    $NotifyPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $NotifyPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $NotifyPanel.FlowDirection=[System.Windows.Forms.FlowDirection]::TopDown
    $NotifyPanel.WrapContents=$false
    $DetailCheck=New-Object System.Windows.Forms.CheckBox
    $DetailCheck.Text='긴 상세 알림창 표시'; $DetailCheck.Checked=[bool]$script:S.DetailPopupEnabled; $DetailCheck.AutoSize=$true
    $NotifyModeHint=New-Object System.Windows.Forms.Label
    $NotifyModeHint.Text='※ 실제 새 답변 알림은 메인 상태판이 트레이로 숨겨진 동안 표시됩니다. 플로팅/도킹 전광판은 알림을 막지 않습니다.'
    $NotifyModeHint.AutoSize=$true
    $NotifyModeHint.ForeColor=[System.Drawing.Color]::DimGray
    $NotifyPanel.Controls.Add($DetailCheck); $NotifyPanel.Controls.Add($NotifyModeHint)
    $table.Controls.Add($NotifyPanel,1,11)

    Add-Label '알림 조건' 12
    $KeywordPanel=New-Object System.Windows.Forms.TableLayoutPanel
    $KeywordPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $KeywordPanel.RowCount=3
    $KeywordPanel.ColumnCount=1
    $KeywordPanel.Margin=0
    [void]$KeywordPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,26)))
    [void]$KeywordPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,30)))
    [void]$KeywordPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))

    $KeywordCheck=New-Object System.Windows.Forms.CheckBox
    $KeywordCheck.Text='특정 키워드가 있는 답변만 알림'
    $KeywordCheck.Checked=[bool]$script:S.KeywordFilterEnabled
    $KeywordCheck.AutoSize=$true
    $KeywordCheck.Dock=[System.Windows.Forms.DockStyle]::Fill

    $KeywordBox=New-Object System.Windows.Forms.TextBox
    $KeywordBox.Text=[string]$script:S.AlertKeywords
    $KeywordBox.Dock=[System.Windows.Forms.DockStyle]::Fill

    $KeywordHint=New-Object System.Windows.Forms.Label
    $KeywordHint.Text='쉼표로 여러 개 입력 · 하나라도 포함되면 알림  (예: 브리핑, TSLL, 원스휴먼)'
    $KeywordHint.ForeColor=[System.Drawing.Color]::DimGray
    $KeywordHint.AutoSize=$true
    $KeywordHint.Dock=[System.Windows.Forms.DockStyle]::Fill
    $KeywordHint.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft

    $KeywordPanel.Controls.Add($KeywordCheck,0,0)
    $KeywordPanel.Controls.Add($KeywordBox,0,1)
    $KeywordPanel.Controls.Add($KeywordHint,0,2)
    $table.Controls.Add($KeywordPanel,1,12)

    Add-Label '누락 브리핑 복구' 13
    $RecoveryWrap=New-Object System.Windows.Forms.TableLayoutPanel
    $RecoveryWrap.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RecoveryWrap.ColumnCount=1
    $RecoveryWrap.RowCount=3
    $RecoveryWrap.Margin=0
    [void]$RecoveryWrap.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
    [void]$RecoveryWrap.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
    [void]$RecoveryWrap.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
    $RecoveryPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $RecoveryPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RecoveryPanel.WrapContents=$false
    $RecoveryLabel=New-Object System.Windows.Forms.Label
    $RecoveryLabel.Text='수동 복구 · 최근'
    $RecoveryLabel.AutoSize=$true
    $RecoveryLabel.Padding=New-Object System.Windows.Forms.Padding(0,10,3,0)
    $RecoveryPanel.Controls.Add($RecoveryLabel)
    $RecoveryCount=New-Object System.Windows.Forms.NumericUpDown
    $RecoveryCount.Minimum=1
    $RecoveryCount.Maximum=50
    $RecoveryCount.Value=[decimal][Math]::Max(1,[Math]::Min(50,[int]$script:S.HistoryRecoveryCount))
    $RecoveryCount.Width=58
    $RecoveryPanel.Controls.Add($RecoveryCount)
    $RecoverySuffix=New-Object System.Windows.Forms.Label
    $RecoverySuffix.Text='회'
    $RecoverySuffix.AutoSize=$true
    $RecoverySuffix.Padding=New-Object System.Windows.Forms.Padding(2,10,8,0)
    $RecoveryPanel.Controls.Add($RecoverySuffix)
    $RecoveryNow=New-Object System.Windows.Forms.Button
    $RecoveryNow.Text='지금 복구 실행'
    $RecoveryNow.AutoSize=$true
    $RecoveryPanel.Controls.Add($RecoveryNow)

    $RetentionPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $RetentionPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RetentionPanel.WrapContents=$false
    $RetentionCheck=New-Object System.Windows.Forms.CheckBox
    $RetentionCheck.Text='기록 자동삭제'
    $RetentionCheck.Checked=[bool]$script:S.HistoryAutoDeleteEnabled
    $RetentionCheck.AutoSize=$true
    $RetentionCheck.Padding=New-Object System.Windows.Forms.Padding(0,7,8,0)
    $RetentionValue=New-Object System.Windows.Forms.NumericUpDown
    $RetentionValue.Minimum=1
    $RetentionValue.Maximum=9999
    $RetentionValue.Value=[decimal][Math]::Max(1,[Math]::Min(9999,[int]$script:S.HistoryAutoDeleteValue))
    $RetentionValue.Width=64
    $RetentionUnit=New-Object System.Windows.Forms.ComboBox
    $RetentionUnit.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $RetentionUnit.Width=62
    [void]$RetentionUnit.Items.Add('시간')
    [void]$RetentionUnit.Items.Add('일')
    $RetentionUnit.SelectedIndex=if([string]$script:S.HistoryAutoDeleteUnit -eq 'Days'){1}else{0}
    $RetentionHint=New-Object System.Windows.Forms.Label
    $RetentionHint.Text='지난 기록 삭제 · ★ 보존 기록 제외'
    $RetentionHint.AutoSize=$true
    $RetentionHint.Padding=New-Object System.Windows.Forms.Padding(8,9,0,0)
    $RetentionHint.ForeColor=[System.Drawing.Color]::DimGray
    $RetentionPanel.Controls.Add($RetentionCheck)
    $RetentionPanel.Controls.Add($RetentionValue)
    $RetentionPanel.Controls.Add($RetentionUnit)
    $RetentionPanel.Controls.Add($RetentionHint)

    $RecoveryStatus=New-Object System.Windows.Forms.Label
    $RecoveryStatus.Text=[string]$script:HistoryRecoveryStatusText
    $RecoveryStatus.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RecoveryStatus.ForeColor=[System.Drawing.Color]::DimGray
    $RecoveryStatus.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft

    $RecoveryWrap.Controls.Add($RecoveryPanel,0,0)
    $RecoveryWrap.Controls.Add($RetentionPanel,0,1)
    $RecoveryWrap.Controls.Add($RecoveryStatus,0,2)
    $table.Controls.Add($RecoveryWrap,1,13)
    $script:HistoryRecoveryStatusLabel=$RecoveryStatus

    $RecoveryNow.Add_Click({
        try{
            $script:S.HistoryRecoveryCount=[int]$RecoveryCount.Value
            $script:HistoryRecoveryTarget=[Math]::Max(1,[Math]::Min(50,[int]$script:S.HistoryRecoveryCount))
            Stop-HistoryRecovery 'manual-restart'
            $script:HistoryRecoveryStarted=$false
            if($script:WebView2Connected){
                Start-HistoryRecovery
            }else{
                Set-HistoryRecoveryStatus 'WebView2 연결 후 실행 가능'
            }
        }catch{
            Set-HistoryRecoveryStatus ('복구 실행 오류: '+$_.Exception.Message)
        }
    })

    Add-Label '브리핑 전광판' 14
    $TickerSettings=New-Object System.Windows.Forms.TableLayoutPanel
    $TickerSettings.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.ColumnCount=4
    $TickerSettings.RowCount=4
    $TickerSettings.Margin=0
    [void]$TickerSettings.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,25)))
    [void]$TickerSettings.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,25)))
    [void]$TickerSettings.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,25)))
    [void]$TickerSettings.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,25)))

    $TickerCheck=New-Object System.Windows.Forms.CheckBox
    $TickerCheck.Text='메인 전광판 사용'
    $TickerCheck.Checked=[bool]$script:S.TickerEnabled
    $TickerCheck.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerCheck,0,0)

    $TickerPositionBox=New-Object System.Windows.Forms.ComboBox
    $TickerPositionBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerPositionBox.Items.Add('상단')
    [void]$TickerPositionBox.Items.Add('하단')
    $TickerPositionBox.SelectedIndex=if([string]$script:S.TickerPosition -eq 'Bottom'){1}else{0}
    $TickerPositionBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerPositionBox,1,0)

    $TickerEffectBox=New-Object System.Windows.Forms.ComboBox
    $TickerEffectBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerEffectBox.Items.Add('우→좌 뉴스')
    [void]$TickerEffectBox.Items.Add('위→아래 롤링')
    [void]$TickerEffectBox.Items.Add('페이드 전환')
    $TickerEffectBox.SelectedIndex=switch([string]$script:S.TickerEffect){'SlideDown'{1};'Fade'{2};default{0}}
    $TickerEffectBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerEffectBox,2,0)

    $TickerSourceBox=New-Object System.Windows.Forms.ComboBox
    $TickerSourceBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerSourceBox.Items.Add('최근 N회')
    [void]$TickerSourceBox.Items.Add('오늘 브리핑')
    $TickerSourceBox.SelectedIndex=if([string]$script:S.TickerSourceMode -eq 'Today'){1}else{0}
    $TickerSourceBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerSourceBox,3,0)

    $TickerCountPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $TickerCountPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerCountPanel.WrapContents=$false
    $TickerCountLabel=New-Object System.Windows.Forms.Label
    $TickerCountLabel.Text='최근'
    $TickerCountLabel.AutoSize=$true
    $TickerCountLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,2,0)
    $TickerCount=New-Object System.Windows.Forms.NumericUpDown
    $TickerCount.Minimum=1
    $TickerCount.Maximum=20
    $TickerCount.Value=[decimal][Math]::Max(1,[Math]::Min(20,[int]$script:S.TickerBriefingCount))
    $TickerCount.Width=52
    $TickerCountSuffix=New-Object System.Windows.Forms.Label
    $TickerCountSuffix.Text='회'
    $TickerCountSuffix.AutoSize=$true
    $TickerCountSuffix.Padding=New-Object System.Windows.Forms.Padding(2,7,0,0)
    $TickerCountPanel.Controls.Add($TickerCountLabel)
    $TickerCountPanel.Controls.Add($TickerCount)
    $TickerCountPanel.Controls.Add($TickerCountSuffix)
    $TickerSettings.Controls.Add($TickerCountPanel,0,1)

    $TickerFontPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $TickerFontPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerFontPanel.WrapContents=$false
    $TickerFontLabel=New-Object System.Windows.Forms.Label
    $TickerFontLabel.Text='글자'
    $TickerFontLabel.AutoSize=$true
    $TickerFontLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,3,0)
    $TickerFontSize=New-Object System.Windows.Forms.NumericUpDown
    $TickerFontSize.Minimum=8
    $TickerFontSize.Maximum=20
    $TickerFontSize.DecimalPlaces=1
    $TickerFontSize.Increment=[decimal]0.5
    $TickerFontSize.Value=[decimal][Math]::Max(8,[Math]::Min(20,[double]$script:S.TickerFontSize))
    $TickerFontSize.Width=58
    $TickerBoldCheck=New-Object System.Windows.Forms.CheckBox
    $TickerBoldCheck.Text='굵게'
    $TickerBoldCheck.Checked=[bool]$script:S.TickerBold
    $TickerBoldCheck.AutoSize=$true
    $TickerBoldCheck.Padding=New-Object System.Windows.Forms.Padding(7,4,0,0)
    $TickerFontPanel.Controls.Add($TickerFontLabel)
    $TickerFontPanel.Controls.Add($TickerFontSize)
    $TickerFontPanel.Controls.Add($TickerBoldCheck)
    $TickerSettings.Controls.Add($TickerFontPanel,1,1)

    $TickerSpeedBox=New-Object System.Windows.Forms.ComboBox
    $TickerSpeedBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerSpeedBox.Items.Add('속도: 느림')
    [void]$TickerSpeedBox.Items.Add('속도: 보통')
    [void]$TickerSpeedBox.Items.Add('속도: 빠름')
    $TickerSpeedBox.SelectedIndex=switch([string]$script:S.TickerSpeed){'Slow'{0};'Fast'{2};default{1}}
    $TickerSpeedBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerSpeedBox,2,1)

    $RepeatPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $RepeatPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RepeatPanel.WrapContents=$false
    $RepeatLabel=New-Object System.Windows.Forms.Label
    $RepeatLabel.Text='뉴스 반복'
    $RepeatLabel.AutoSize=$true
    $RepeatLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,3,0)
    $TickerRepeat=New-Object System.Windows.Forms.NumericUpDown
    $TickerRepeat.Minimum=1
    $TickerRepeat.Maximum=5
    $TickerRepeat.Value=[decimal][Math]::Max(1,[Math]::Min(5,[int]$script:S.TickerRepeatCount))
    $TickerRepeat.Width=48
    $RepeatPanel.Controls.Add($RepeatLabel)
    $RepeatPanel.Controls.Add($TickerRepeat)
    $TickerSettings.Controls.Add($RepeatPanel,3,1)

    $HoldPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $HoldPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $HoldPanel.WrapContents=$false
    $HoldLabel=New-Object System.Windows.Forms.Label
    $HoldLabel.Text='롤링/페이드 유지'
    $HoldLabel.AutoSize=$true
    $HoldLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,3,0)
    $TickerHold=New-Object System.Windows.Forms.NumericUpDown
    $TickerHold.Minimum=1
    $TickerHold.Maximum=15
    $TickerHold.Value=[decimal][Math]::Max(1,[Math]::Min(15,[int]$script:S.TickerHoldSeconds))
    $TickerHold.Width=48
    $HoldSuffix=New-Object System.Windows.Forms.Label
    $HoldSuffix.Text='초'
    $HoldSuffix.AutoSize=$true
    $HoldSuffix.Padding=New-Object System.Windows.Forms.Padding(2,7,0,0)
    $HoldPanel.Controls.Add($HoldLabel)
    $HoldPanel.Controls.Add($TickerHold)
    $HoldPanel.Controls.Add($HoldSuffix)
    $TickerSettings.SetColumnSpan($HoldPanel,2)
    $TickerSettings.Controls.Add($HoldPanel,0,2)

    $TickerOrderBox=New-Object System.Windows.Forms.ComboBox
    $TickerOrderBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerOrderBox.Items.Add('순환: 순서대로')
    [void]$TickerOrderBox.Items.Add('순환: 랜덤')
    $TickerOrderBox.SelectedIndex=if([string]$script:S.TickerOrderMode -eq 'Random'){1}else{0}
    $TickerOrderBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.SetColumnSpan($TickerOrderBox,2)
    $TickerSettings.Controls.Add($TickerOrderBox,2,2)

    $TickerHelp=New-Object System.Windows.Forms.Label
    $TickerHelp.Text='최근 N회는 최신 N개 브리핑의 모든 표시 파트를 롤링 풀로 사용합니다. 새 브리핑이 들어오면 가장 오래된 브리핑은 자동 제외 · 랜덤은 직전 파트 중복 없이 무작위.'
    $TickerHelp.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerHelp.AutoSize=$false
    $TickerHelp.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
    $TickerHelp.ForeColor=[System.Drawing.Color]::DimGray
    $TickerSettings.SetColumnSpan($TickerHelp,4)
    $TickerSettings.Controls.Add($TickerHelp,0,3)
    $table.Controls.Add($TickerSettings,1,14)

    $TickerCount.Enabled=($TickerSourceBox.SelectedIndex -eq 0)
    $TickerSourceBox.Add_SelectedIndexChanged({$TickerCount.Enabled=($TickerSourceBox.SelectedIndex -eq 0)})

    Add-Label '플로팅 전광판' 15
    $TrayTickerPanel=New-Object System.Windows.Forms.TableLayoutPanel
    $TrayTickerPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayTickerPanel.ColumnCount=5
    $TrayTickerPanel.RowCount=2
    $TrayTickerPanel.Margin=0
    [void]$TrayTickerPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
    [void]$TrayTickerPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,112)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,130)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,145)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,145)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,145)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))

    $TrayTickerCheck=New-Object System.Windows.Forms.CheckBox
    $TrayTickerCheck.Text='플로팅 전광판 사용'
    $TrayTickerCheck.Checked=[bool]$script:S.TrayTickerEnabled
    $TrayTickerCheck.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayTickerPanel.Controls.Add($TrayTickerCheck,0,0)

    $TrayModeInfo=New-Object System.Windows.Forms.Label
    $TrayModeInfo.Text='자동 도킹'
    $TrayModeInfo.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayModeInfo.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
    $TrayModeInfo.ForeColor=[System.Drawing.Color]::DimGray
    $TrayTickerPanel.Controls.Add($TrayModeInfo,1,0)

    $TrayDockInfo=New-Object System.Windows.Forms.Label
    $TrayDockInfo.Text='놓은 위치 유지'
    $TrayDockInfo.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayDockInfo.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
    $TrayDockInfo.ForeColor=[System.Drawing.Color]::DimGray
    $TrayTickerPanel.Controls.Add($TrayDockInfo,2,0)

    $TraySizePanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $TraySizePanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TraySizePanel.WrapContents=$false
    $TrayW=New-Object System.Windows.Forms.NumericUpDown
    $TrayW.Minimum=220;$TrayW.Maximum=1600;$TrayW.Value=[decimal][Math]::Max(220,[Math]::Min(1600,[int]$script:S.TrayTickerWidth));$TrayW.Width=62
    $TrayX=New-Object System.Windows.Forms.Label;$TrayX.Text='×';$TrayX.AutoSize=$true;$TrayX.Padding=New-Object System.Windows.Forms.Padding(2,7,2,0)
    $TrayH=New-Object System.Windows.Forms.NumericUpDown
    $TrayH.Minimum=26;$TrayH.Maximum=120;$TrayH.Value=[decimal][Math]::Max(26,[Math]::Min(120,[int]$script:S.TrayTickerHeight));$TrayH.Width=56
    $TraySizePanel.Controls.Add($TrayW);$TraySizePanel.Controls.Add($TrayX);$TraySizePanel.Controls.Add($TrayH)
    $TrayTickerPanel.Controls.Add($TraySizePanel,3,0)

    $TrayOpacityPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $TrayOpacityPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayOpacityPanel.WrapContents=$false
    $TrayOpacityLabel=New-Object System.Windows.Forms.Label;$TrayOpacityLabel.Text='투명';$TrayOpacityLabel.AutoSize=$true;$TrayOpacityLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,3,0)
    $TrayOpacity=New-Object System.Windows.Forms.NumericUpDown
    $TrayOpacity.Minimum=25;$TrayOpacity.Maximum=100;$TrayOpacity.Value=[decimal][Math]::Max(25,[Math]::Min(100,[int]$script:S.TrayTickerOpacity));$TrayOpacity.Width=55
    $TrayOpacityPanel.Controls.Add($TrayOpacityLabel);$TrayOpacityPanel.Controls.Add($TrayOpacity)
    $TrayTickerPanel.Controls.Add($TrayOpacityPanel,4,0)

    $TrayTopCheck=New-Object System.Windows.Forms.CheckBox
    $TrayTopCheck.Text='항상 위'
    $TrayTopCheck.Checked=[bool]$script:S.TrayTickerTopMost
    $TrayTopCheck.AutoSize=$true
    $TrayTopCheck.Padding=New-Object System.Windows.Forms.Padding(0,7,12,0)
    $TrayTickerPanel.Controls.Add($TrayTopCheck,0,1)

    $PauseHoverCheck=New-Object System.Windows.Forms.CheckBox
    $PauseHoverCheck.Text='마우스 올리면 일시정지'
    $PauseHoverCheck.Checked=[bool]$script:S.TickerPauseOnHover
    $PauseHoverCheck.AutoSize=$true
    $PauseHoverCheck.Padding=New-Object System.Windows.Forms.Padding(0,7,12,0)
    $TrayTickerPanel.Controls.Add($PauseHoverCheck,1,1)

    $TrayHelp=New-Object System.Windows.Forms.Label
    $TrayHelp.Text='점=이동 · 더블클릭=기본크기 · 작업표시줄에 놓으면 바로 위에 고정 · 밖으로 빼면 해제 · 우하단=크기조절'
    $TrayHelp.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayHelp.AutoSize=$false
    $TrayHelp.Padding=New-Object System.Windows.Forms.Padding(0,4,0,0)
    $TrayHelp.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
    $TrayHelp.ForeColor=[System.Drawing.Color]::DimGray
    $TrayTickerPanel.SetColumnSpan($TrayHelp,3)
    $TrayTickerPanel.Controls.Add($TrayHelp,2,1)
    $table.Controls.Add($TrayTickerPanel,1,15)


    $Buttons=New-Object System.Windows.Forms.TableLayoutPanel
    $Buttons.Dock=[System.Windows.Forms.DockStyle]::Fill
    $Buttons.Margin=0
    $Buttons.Padding=New-Object System.Windows.Forms.Padding(10,8,18,8)
    $Buttons.ColumnCount=3
    [void]$Buttons.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
    [void]$Buttons.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,95)))
    [void]$Buttons.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,95)))
    $LeftActions=New-Object System.Windows.Forms.FlowLayoutPanel
    $LeftActions.Dock=[System.Windows.Forms.DockStyle]::Fill
    $LeftActions.WrapContents=$false
    $LeftActions.Margin=0
    $Preview=New-Object System.Windows.Forms.Button
    $Preview.Text='샘플 알림 보기'; $Preview.Width=125; $Preview.Height=34
    $UpdateCheck=New-Object System.Windows.Forms.Button
    $UpdateCheck.Text='업데이트 확인'; $UpdateCheck.Width=115; $UpdateCheck.Height=34
    $LeftActions.Controls.Add($Preview); $LeftActions.Controls.Add($UpdateCheck)
    $Cancel=New-Object System.Windows.Forms.Button
    $Cancel.Text='취소'; $Cancel.Width=88; $Cancel.Height=34; $Cancel.Anchor=[System.Windows.Forms.AnchorStyles]::None
    $Apply=New-Object System.Windows.Forms.Button
    $Apply.Text='적용'; $Apply.Width=88; $Apply.Height=34; $Apply.Anchor=[System.Windows.Forms.AnchorStyles]::None
    $Buttons.Controls.Add($LeftActions,0,0); $Buttons.Controls.Add($Cancel,1,0); $Buttons.Controls.Add($Apply,2,0)
    $settingsFooter.Controls.Add($Buttons)
    $TrayW.Enabled=[bool]$TrayTickerCheck.Checked
    $TrayH.Enabled=[bool]$TrayTickerCheck.Checked
    $TrayOpacity.Enabled=[bool]$TrayTickerCheck.Checked
    $TrayTopCheck.Enabled=[bool]$TrayTickerCheck.Checked
    $PauseHoverCheck.Enabled=[bool]$TrayTickerCheck.Checked
    $TrayTickerCheck.Add_CheckedChanged({
        $v=[bool]$TrayTickerCheck.Checked
        $TrayW.Enabled=$v;$TrayH.Enabled=$v;$TrayOpacity.Enabled=$v;$TrayTopCheck.Enabled=$v;$PauseHoverCheck.Enabled=$v
    })

    $KeywordBox.Enabled=[bool]$KeywordCheck.Checked
    $KeywordCheck.Add_CheckedChanged({
        $KeywordBox.Enabled=[bool]$KeywordCheck.Checked
    })

    $oldOpacity=$Form.Opacity
    $Opacity.Add_ValueChanged({
        $OpacityValue.Text=("$($Opacity.Value)%")
        $Form.Opacity=[double]$Opacity.Value/100.0
    })

    $SoundTest.Add_Click({
        $script:S.NotificationSoundEnabled=[bool]$SoundCheck.Checked
        $script:S.NotificationSoundType=$soundPairs[$SoundBox.SelectedIndex].K
        Play-NotificationSound
    })

    $UpdateCheck.Add_Click({ Invoke-NonoUpdateCheck $false })

    $Preview.Add_Click({
        # Apply CURRENT controls only to the live preview; no Nono message needed.
        $script:S.DetailFontName=$fontPairs[$DetailFontBox.SelectedIndex].N
        $script:S.DetailFontSize=[double]$DetailFontSize.Value
        $script:S.DetailPopupWidth=[int]$PopupWidth.Value
        $script:S.DetailPopupHeight=[int]$PopupHeight.Value
        $script:S.DetailAutoCloseSeconds=[int]$AutoSeconds.Value
        $script:S.DetailCloseEffect=if($EffectBox.SelectedIndex -eq 1){'Instant'}else{'Fade'}
        $script:S.DetailCompactEnabled=[bool]$CompactCheck.Checked
        $script:S.SymbolCompatibilityEnabled=(-not [bool]$OriginalEmojiCheck.Checked)
        $script:S.NotificationSoundEnabled=[bool]$SoundCheck.Checked
        $script:S.NotificationSoundType=$soundPairs[$SoundBox.SelectedIndex].K

        if($script:S.NotificationSoundEnabled){ Play-NotificationSound }

        $sample=@"
🎮 원스휴먼 오늘 점검 보상: 스타크롬 1,000개
📈 테슬라 주총 관련 새 소식과 장중 움직임 체크
⚽ 아스날 경기 전 부상자·선발 변화 업데이트
🐶 뚜뚜 일정: 내일 오후 미용 예약 확인
📰 오늘의 커뮤니티·핫이슈 한 줄 추가 확인

자세히 보기 · 샘플 알림
이 버튼은 노노에게 메시지를 보내지 않고 현재 알림창의 크기, 폰트, 글자크기,
자동 종료 방식과 '내용 간략화 ON/OFF'를 바로 확인하기 위한 테스트입니다.
간략화를 끄면 이런 긴 문장도 잘리지 않고 전체 내용이 스크롤로 표시됩니다.
"@
        $script:PreviewWidthControl=$PopupWidth
        $script:PreviewHeightControl=$PopupHeight
        Show-DetailedPopup '샘플 알림' $sample | Out-Null
    })

    $Cancel.Add_Click({
        $Form.Opacity=$oldOpacity
        $script:S.DetailFontName=$oldDetailFontName
        $script:S.DetailFontSize=$oldDetailFontSize
        $script:S.DetailPopupWidth=$oldDetailPopupWidth
        $script:S.DetailPopupHeight=$oldDetailPopupHeight
        $script:S.DetailAutoCloseSeconds=$oldDetailAutoCloseSeconds
        $script:S.DetailCloseEffect=$oldDetailCloseEffect
        $script:S.DetailCompactEnabled=$oldDetailCompactEnabled
        $script:S.SymbolCompatibilityEnabled=$oldSymbolCompatibilityEnabled
        $script:S.NotificationSoundEnabled=$oldNotificationSoundEnabled
        $script:S.NotificationSoundType=$oldNotificationSoundType
        $script:S.DetailPopupEnabled=$oldDetailPopupEnabled
        $script:S.KeywordFilterEnabled=$oldKeywordFilterEnabled
        $script:S.AlertKeywords=$oldAlertKeywords
        $script:S.AccentColor=$oldAccentColor
        $script:S.TickerEnabled=$oldTickerEnabled
        $script:S.TickerPosition=$oldTickerPosition
        $script:S.TickerEffect=$oldTickerEffect
        $script:S.TickerIntervalSeconds=$oldTickerIntervalSeconds
        $script:S.TickerSourceMode=$oldTickerSourceMode
        $script:S.TickerBriefingCount=$oldTickerBriefingCount
        $script:S.TickerFontSize=$oldTickerFontSize
        $script:S.TickerBold=$oldTickerBold
        $script:S.TickerSpeed=$oldTickerSpeed
        $script:S.TickerRepeatCount=$oldTickerRepeatCount
        $script:S.TickerHoldSeconds=$oldTickerHoldSeconds
        $script:S.TickerOrderMode=$oldTickerOrderMode
        $script:S.TickerPauseOnHover=$oldTickerPauseOnHover
        $script:S.HistoryRecoveryCount=$oldHistoryRecoveryCount
        $script:S.HistoryAutoDeleteEnabled=$oldHistoryAutoDeleteEnabled
        $script:S.HistoryAutoDeleteValue=$oldHistoryAutoDeleteValue
        $script:S.HistoryAutoDeleteUnit=$oldHistoryAutoDeleteUnit
        $script:S.TrayTickerEnabled=$oldTrayTickerEnabled
        $script:S.TrayTickerMode=$oldTrayTickerMode
        $script:S.TrayTickerDocked=$oldTrayTickerDocked
        $script:S.TrayTickerWidth=$oldTrayTickerWidth
        $script:S.TrayTickerHeight=$oldTrayTickerHeight
        $script:S.TrayTickerOpacity=$oldTrayTickerOpacity
        $script:S.TrayTickerTopMost=$oldTrayTickerTopMost
        $script:S.TrayTickerTaskbarAlign=$oldTrayTickerTaskbarAlign
        $script:S.TrayTickerRightMargin=$oldTrayTickerRightMargin
        Restart-BriefingTickerTimer
        Close-DetailImmediate
        $script:PreviewWidthControl=$null
        $script:PreviewHeightControl=$null
        $dlg.Close()
    })

    $Apply.Add_Click({
        $script:S.Theme=$themePairs[$ThemeBox.SelectedIndex].K
        $script:S.AccentColor=$accentPairs[$AccentBox.SelectedIndex].K
        $script:S.TickerEnabled=[bool]$TickerCheck.Checked
        $script:S.TickerPosition=if($TickerPositionBox.SelectedIndex -eq 1){'Bottom'}else{'Top'}
        $script:S.TickerEffect=switch($TickerEffectBox.SelectedIndex){1{'SlideDown'};2{'Fade'};default{'ScrollLeft'}}
        $script:S.TickerSourceMode=if($TickerSourceBox.SelectedIndex -eq 1){'Today'}else{'Recent'}
        $script:S.TickerBriefingCount=[int]$TickerCount.Value
        $script:S.TickerFontSize=[double]$TickerFontSize.Value
        $script:S.TickerBold=[bool]$TickerBoldCheck.Checked
        $script:S.TickerSpeed=switch($TickerSpeedBox.SelectedIndex){0{'Slow'};2{'Fast'};default{'Normal'}}
        $script:S.TickerRepeatCount=[int]$TickerRepeat.Value
        $script:S.TickerHoldSeconds=[int]$TickerHold.Value
        $script:S.TickerOrderMode=if($TickerOrderBox.SelectedIndex -eq 1){'Random'}else{'Sequential'}
        $script:S.TickerPauseOnHover=[bool]$PauseHoverCheck.Checked
        $script:S.HistoryRecoveryCount=[int]$RecoveryCount.Value
        $script:S.HistoryAutoDeleteEnabled=[bool]$RetentionCheck.Checked
        $script:S.HistoryAutoDeleteValue=[int]$RetentionValue.Value
        $script:S.HistoryAutoDeleteUnit=if($RetentionUnit.SelectedIndex -eq 1){'Days'}else{'Hours'}
        $script:S.TrayTickerEnabled=[bool]$TrayTickerCheck.Checked
        $script:S.TrayTickerMode='AutoDock'
        $script:S.TrayTickerWidth=[int]$TrayW.Value
        $script:S.TrayTickerHeight=[int]$TrayH.Value
        $script:S.TrayTickerOpacity=[int]$TrayOpacity.Value
        $script:S.TrayTickerTopMost=[bool]$TrayTopCheck.Checked
        $script:S.Opacity=[int]$Opacity.Value
        $script:S.FontName=$fontPairs[$FontBox.SelectedIndex].N
        $script:S.FontSize=[double]$FontSize.Value
        $script:S.DetailFontName=$fontPairs[$DetailFontBox.SelectedIndex].N
        $script:S.DetailFontSize=[double]$DetailFontSize.Value
        $script:S.DetailPopupWidth=[int]$PopupWidth.Value
        $script:S.DetailPopupHeight=[int]$PopupHeight.Value
        $script:S.DetailAutoCloseSeconds=[int]$AutoSeconds.Value
        $script:S.DetailCloseEffect=if($EffectBox.SelectedIndex -eq 1){'Instant'}else{'Fade'}
        $script:S.DetailCompactEnabled=[bool]$CompactCheck.Checked
        $script:S.SymbolCompatibilityEnabled=(-not [bool]$OriginalEmojiCheck.Checked)
        $script:S.NotificationSoundEnabled=[bool]$SoundCheck.Checked
        $script:S.NotificationSoundType=$soundPairs[$SoundBox.SelectedIndex].K
        $script:S.DetailPopupEnabled=[bool]$DetailCheck.Checked
        $script:S.KeywordFilterEnabled=[bool]$KeywordCheck.Checked
        $script:S.AlertKeywords=[string]$KeywordBox.Text

        $Form.TopMost=$TopCheck.Checked
        Apply-Theme
        Apply-ResponsiveLayout
        Restart-BriefingTickerTimer
        if(Test-TickerMiniShown){
            if([bool]$script:S.TrayTickerEnabled){ Show-TickerMiniWindow }
            else { Hide-TickerMiniWindow 'settings-disabled' }
        }
        Layout-MainResizeZones
        Save-Settings
        try{[void](Invoke-HistoryRetentionCleanup $true)}catch{}
        Close-DetailImmediate
        $script:PreviewWidthControl=$null
        $script:PreviewHeightControl=$null
        $dlg.Close()
    })

    $dlg.Add_Shown({
        try{
            $scr=[System.Windows.Forms.Screen]::FromControl($dlg)
            if($null -eq $scr){$scr=[System.Windows.Forms.Screen]::PrimaryScreen}
            $wa=[System.Drawing.Rectangle]$scr.WorkingArea
            $edge=16
            $bottomEdge=40
            $maxW=[int][Math]::Max(640,([int]$wa.Width-($edge*2)))
            $maxH=[int][Math]::Max(480,([int]$wa.Height-$edge-$bottomEdge))
            $w=[int][Math]::Min([int]$dlg.Width,$maxW)
            $h=[int][Math]::Min([int]$dlg.Height,$maxH)
            $p=Get-NonoCenteredPoint $wa $w $h
            $x=[int][Math]::Max(([int]$wa.Left+$edge),[int]$p.X)
            $y=[int][Math]::Max(([int]$wa.Top+$edge),[int]$p.Y)
            if(($x+$w) -gt ([int]$wa.Right-$edge)){$x=[int]$wa.Right-$edge-$w}
            if(($y+$h) -gt ([int]$wa.Bottom-$bottomEdge)){$y=[int]$wa.Bottom-$bottomEdge-$h}
            $dlg.MaximumSize=[System.Drawing.Size]::new($maxW,$maxH)
            $dlg.SetBounds($x,$y,$w,$h)
            $settingsFooter.BringToFront()
        }catch{}
    })
    $dlg.Add_FormClosed({ $script:HistoryRecoveryStatusLabel=$null })
    [void]$dlg.ShowDialog($Form)
}

# Drag from ordinary WinForms controls only.
# WebBrowser is an ActiveX control and does not support Add_MouseDown safely.
foreach($ctl in @($Form,$Root,$Header,$Title,$Dot,$DotImage,$Sync,$Footer,$Hint)){
    try {
        $ctl.Add_MouseDown({
            param($sender,$e)
            if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){ Begin-Move }
        })
    } catch {
        Log ("drag hook skipped: " + $_.Exception.Message)
    }
}

$TopBtn.Add_Click({ Toggle-Top })
$CfgBtn.Add_Click({ Invoke-ShowSettingsSafe })
$CloseBtn.Add_Click({ Exit-NonoWidget })
$Open.Add_Click({ Open-NonoConnection })
$HistoryBtn.Add_Click({ Show-HistoryBoard })
$Hide.Add_Click({ Hide-ToTray })
$Dot.Add_Click({ Set-Unread $false })
$DotImage.Add_Click({ Set-Unread $false })
$Body.Add_Navigating({
    param($sender,$e)
    try {
        if($null -eq $e.Url){ return }

        $u = [string]$e.Url.AbsoluteUri

        # Allow the internally generated about:blank document to load.
        if($u -eq 'about:blank' -or $u -like 'about:blank*'){ return }

        if($u -match '^https?://'){
            $e.Cancel = $true
            try { Start-Process $u } catch {}
        }
    } catch {
        Log ("main browser navigation handler failed: " + $_.Exception.Message)
    }
})

$Form.Add_SizeChanged({
    Apply-ResponsiveLayout
    Layout-MainResizeZones
    Schedule-SettingsSave 700
})
$Form.Add_Move({ Schedule-SettingsSave 700 })

$Form.Add_FormClosing({
    param($s,$e)
    if(-not $script:ReallyExit){
        $e.Cancel=$true
        Exit-NonoWidget
    }
})

$Tray.Add_DoubleClick({ Toggle-Window })
$Tray.Add_BalloonTipClicked({
    Ensure-Tray
    Hide-TickerMiniWindow 'tray-balloon-click'
    if(-not $Form.Visible){ $Form.Show() }
    $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
    $Form.Activate()
    Set-Unread $false
})
$MenuToggle.Add_Click({ Toggle-Window })
$MenuOpen.Add_Click({ Open-NonoConnection })
$MenuTop.Add_Click({ Toggle-Top })
$MenuCfg.Add_Click({ Invoke-ShowSettingsSafe })
$MenuRead.Add_Click({ [void](Read-WebViewLatest $false) })
$MenuHistory.Add_Click({ Show-HistoryBoard })
$MenuTickerOnly.Add_Click({ if(Test-TickerMiniShown){Hide-TickerMiniWindow 'tray-menu-toggle-off'}else{$Form.Hide();Show-TickerMiniWindow 'tray-menu-toggle-on'} })
$MenuDiag.Add_Click({ Show-NonoDiagnostics })
$MenuUpdateCheck.Add_Click({Invoke-NonoUpdateCheck $false})
$MenuUpdateAuto.Add_Click({$script:S.AutoUpdateCheck=[bool]$MenuUpdateAuto.Checked;Save-Settings})
$MenuUpdateServer.Add_Click({Set-NonoUpdateServer})
$MenuPool.Add_Click({ Show-TickerPoolPreview })
$MenuOffice.Add_Click({ Start-WebView2LoginHelper })
$MenuExit.Add_Click({ Exit-NonoWidget })

# WebView2 is the only collection path.
try { Save-Settings } catch {}
try{[void](Repair-HistoryTimestamps)}catch{}
try{[void](Invoke-HistoryRetentionCleanup $true)}catch{}
Initialize-WebView2Bridge $false
Update-Connection

$Timer=New-Object System.Windows.Forms.Timer
$script:MainTimer=$Timer
$Timer.Interval=3000
$Timer.Add_Tick({
    Apply-CleanLoginProfileIfReady
    Check-LoginHelperFailure
    Update-Connection

    # MutationObserver is the fast path. The cheap heartbeat proves the observer
    # is alive; full DOM extraction runs only after the heartbeat becomes stale.
    try{[void](Invoke-HistoryRetentionCleanup)}catch{}

    try{
        $now=Get-Date
        $heartbeatAge=if($script:WebViewObserverHeartbeatAt -eq [datetime]::MinValue){999999}else{($now-$script:WebViewObserverHeartbeatAt).TotalSeconds}
        $watchdogAge=if($script:LastWebViewWatchdogAt -eq [datetime]::MinValue){999999}else{($now-$script:LastWebViewWatchdogAt).TotalSeconds}
        $needsWatchdog=(-not $script:WebViewObserverInstalled -or $heartbeatAge -gt 100)
        if($needsWatchdog -and $watchdogAge -ge 45 -and $script:WebView2Ready -and $script:WebView2BaselineReady -and -not $script:WebViewReadBusy){
            $script:LastWebViewWatchdogAt=$now
            $target=$false
            try{$target=Is-NonoTargetUrl ([string]$script:WebView.Source.AbsoluteUri)}catch{}
            if($target){
                $script:WebViewReadBusy=$true
                try{
                    if(Read-WebViewLatest $true 6000){
                        $script:WebViewWatchdogFailures=0
                        $script:WebViewObserverInstalled=$false
                        Install-WebViewObserver
                    }else{
                        $script:WebViewWatchdogFailures++
                    }
                }catch{
                    $script:WebViewWatchdogFailures++
                    Log ('adaptive WebView2 watchdog failed: '+$_.Exception.Message)
                }finally{$script:WebViewReadBusy=$false}
            }
        }
    }catch{}

    if(Test-Path $ShowFlagPath){
        try { Remove-Item $ShowFlagPath -Force -ErrorAction SilentlyContinue } catch {}
        Hide-TickerMiniWindow 'second-instance-show-flag'
        if(-not $Form.Visible){ $Form.Show() }
        $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
        $Form.Activate()
        Set-Unread $false
        Schedule-MainTickerRender 90
    }
})
$Timer.Start()

$UpdateTimer=New-Object System.Windows.Forms.Timer
$UpdateTimer.Interval=3600000
$UpdateTimer.Add_Tick({
    try{
        if(-not [bool]$script:S.AutoUpdateCheck){return}
        $stamp=Join-Path $AppDir 'last_update_check.txt'
        $last=[datetime]::MinValue
        try{if(Test-Path $stamp){$last=[datetime]::Parse((Get-Content $stamp -Raw -Encoding UTF8).Trim())}}catch{}
        $hours=[Math]::Max(1,[Math]::Min(168,[int]$script:S.UpdateCheckHours))
        if(((Get-Date)-$last).TotalHours -lt $hours){return}
        Set-Content $stamp (Get-Date).ToString('o') -Encoding UTF8
        Invoke-NonoUpdateCheck $true
    }catch{}
})
$UpdateTimer.Start()

Apply-Theme
Update-Connection
Apply-ResponsiveLayout
Restart-BriefingTickerTimer
Layout-MainResizeZones
Trace 'READY'

$Form.Add_Shown({
    Ensure-Tray
    Set-Unread $false
    $script:StartupComplete = $true
    try{
        if(-[regex]::IsMatch([string]$script:MainRawText,'\[\s*정기\s*브리핑\s*\]',[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)){
            Sync-MainPanelToLatestActiveBriefing
        }
    }catch{}

    # Startup Render-BriefingTicker above runs before Application.Run and can
    # hit an uncreated WebBrowser HWND. Always bind again after Shown.
    Schedule-MainTickerRender 80
})

# IMPORTANT:
# Use the normal WinForms application message loop, not ShowDialog().
# Hiding a modal ShowDialog form can terminate the modal loop, causing the
# script to continue to `$Tray.Visible = $false` and exit. Application.Run()
# keeps the process and NotifyIcon alive while the main form is hidden.
[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($Form)
# Reached only after the user explicitly chooses Tray -> Exit
# (ReallyExit=true and Form.Close()).
$Tray.Visible=$false
try { if($null -ne $script:BrowserForm -and -not $script:BrowserForm.IsDisposed){ $script:BrowserForm.Dispose() } } catch {}
try { $Tray.Dispose() } catch {}
try {
    if($null -ne $script:TrayIconObject -and
       $script:TrayIconObject -is [System.IDisposable] -and
       $script:TrayIconObject -ne [System.Drawing.SystemIcons]::Application) {
        $script:TrayIconObject.Dispose()
    }
} catch {}
){
            $dto=[datetimeoffset]::Parse($s,[System.Globalization.CultureInfo]::InvariantCulture,[System.Globalization.DateTimeStyles]::AllowWhiteSpaces)
            return $dto.LocalDateTime
        }

        $dt=[datetime]::Parse($s)
        if($dt.Kind -eq [System.DateTimeKind]::Utc){return $dt.ToLocalTime()}
        if($dt.Kind -eq [System.DateTimeKind]::Local){return $dt}
        return [datetime]::SpecifyKind($dt,[System.DateTimeKind]::Local)
    }catch{}
    return $Fallback
}

function Get-HistoryRecordCapturedAt($Record,[datetime]$Fallback=[datetime]::MinValue) {
    try{
        if($null -ne $Record){
            $messageTs='';try{$messageTs=[string]$Record.messageTimestamp}catch{}
            if(-not [string]::IsNullOrWhiteSpace($messageTs)){
                $m=Convert-NonoHistoryDate $messageTs $Fallback
                if($m -gt [datetime]'2000-01-01'){return $m}
            }
            $captured='';try{$captured=[string]$Record.capturedAt}catch{}
            if(-not [string]::IsNullOrWhiteSpace($captured)){
                $c=Convert-NonoHistoryDate $captured $Fallback
                if($c -gt [datetime]'2000-01-01'){return $c}
            }
        }
    }catch{}
    return $Fallback
}

function Test-HistoryPinnedRecord($Record) {
    try{return [bool]$Record.historyPinned}catch{return $false}
}

function Set-HistoryPinned([string]$Path,[bool]$Pinned) {
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
    try{
        $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        if($o.PSObject.Properties.Name -contains 'historyPinned'){$o.historyPinned=[bool]$Pinned}
        else{$o | Add-Member -NotePropertyName historyPinned -NotePropertyValue ([bool]$Pinned)}
        $o | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Path -Encoding UTF8
    }catch{Log ('history pin save failed: '+$_.Exception.Message)}
}

function Repair-HistoryTimestamps {
    $fixed=0
    try{
        if(-not(Test-Path $HistoryDir)){return 0}
        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $source='';try{$source=[string]$o.source}catch{}
                $messageTs='';try{$messageTs=[string]$o.messageTimestamp}catch{}
                if($source -ne 'HistoryBoard-Current' -or [string]::IsNullOrWhiteSpace($messageTs)){continue}

                $correct=Convert-NonoHistoryDate $messageTs [datetime]::MinValue
                if($correct -le [datetime]'2000-01-01'){continue}
                $stored=Get-HistoryRecordCapturedAt ([pscustomobject]@{capturedAt=[string]$o.capturedAt}) $f.LastWriteTime
                if([Math]::Abs(($stored-$correct).TotalMinutes) -lt 2){continue}

                $o.capturedAt=$correct.ToString('o')
                $o | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $f.FullName -Encoding UTF8
                $fixed++
                Log ('history timestamp repaired file='+$f.Name+' -> '+$correct.ToString('yyyy-MM-dd HH:mm:ss'))
            }catch{Log ('history timestamp repair skipped '+$f.Name+': '+$_.Exception.Message)}
        }
    }catch{Log ('history timestamp repair failed: '+$_.Exception.Message)}
    return $fixed
}

function Invoke-HistoryRetentionCleanup([bool]$Force=$false) {
    try{
        if(-not [bool]$script:S.HistoryAutoDeleteEnabled){return 0}
        $now=Get-Date
        if(-not $Force -and $script:LastHistoryCleanupAt -ne [datetime]::MinValue){
            if(($now-$script:LastHistoryCleanupAt).TotalMinutes -lt 15){return 0}
        }
        $script:LastHistoryCleanupAt=$now

        $value=[Math]::Max(1,[Math]::Min(9999,[int]$script:S.HistoryAutoDeleteValue))
        $unit=[string]$script:S.HistoryAutoDeleteUnit
        $cutoff=if($unit -eq 'Days'){$now.AddDays(-$value)}else{$now.AddHours(-$value)}
        $deleted=0

        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if(Test-HistoryPinnedRecord $o){continue}
                $dt=Get-HistoryRecordCapturedAt $o $f.LastWriteTime
                if($dt -lt $cutoff){
                    Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                    $deleted++
                }
            }catch{Log ('history retention item skipped '+$f.Name+': '+$_.Exception.Message)}
        }

        if($deleted -gt 0){
            $script:TickerDirty=$true
            try{Clear-TickerPlaybackState}catch{}
            try{
                if(Get-Command Refresh-TickersAfterHistoryPreference -ErrorAction SilentlyContinue){
                    Refresh-TickersAfterHistoryPreference
                }
            }catch{}
            Log ('history retention deleted='+$deleted+' cutoff='+$cutoff.ToString('yyyy-MM-dd HH:mm:ss'))
        }
        return $deleted
    }catch{
        Log ('history retention cleanup failed: '+$_.Exception.Message)
        return 0
    }
}

function Set-HistoryTickerWholeExcluded([string]$Path,[bool]$Excluded) {
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
    $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if($o.PSObject.Properties.Name -contains 'tickerExcluded'){$o.tickerExcluded=[bool]$Excluded}
    else{$o | Add-Member -NotePropertyName tickerExcluded -NotePropertyValue ([bool]$Excluded)}
    $o | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Path -Encoding UTF8
}

function Set-HistoryTickerExcludedParts([string]$Path,[int[]]$Parts) {
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return}
    $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $clean=@($Parts | Where-Object {$_ -ge 1 -and $_ -le 7} | Sort-Object -Unique)
    if($o.PSObject.Properties.Name -contains 'tickerExcludedParts'){$o.tickerExcludedParts=$clean}
    else{$o | Add-Member -NotePropertyName tickerExcludedParts -NotePropertyValue $clean}
    $o | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $Path -Encoding UTF8
}

function Get-LatestActiveBriefingRecord {
    try{
        if(-not(Test-Path $HistoryDir)){return $null}
        $candidates=New-Object System.Collections.Generic.List[object]

        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if(-not(Test-HistoryRecordRegularBriefing $o)){continue}
                $mainExcluded=$false
                try{$mainExcluded=[bool]$o.mainExcluded}catch{}
                if($mainExcluded){continue}

                $lines=@(Get-HistoryTickerSummaryLines $o)
                if($lines.Count -eq 0){continue}

                $dt=$f.LastWriteTime
                try{
                    if(-not [string]::IsNullOrWhiteSpace([string]$o.capturedAt)){
                        $dt=[datetime]::Parse([string]$o.capturedAt)
                    }
                }catch{}
                $candidates.Add([pscustomobject]@{Path=$f.FullName;Data=$o;CapturedAt=$dt})
            }catch{}
        }

        $arr=@($candidates.ToArray() | Sort-Object CapturedAt -Descending | Select-Object -First 1)
        if($arr.Count -eq 0){return $null}
        return $arr[0]
    }catch{
        return $null
    }
}

function Sync-MainPanelToLatestActiveBriefing {
    try{
        $rec=Get-LatestActiveBriefingRecord
        if($null -eq $rec){
            $script:MainRawText='표시할 활성 정기브리핑이 없습니다.'
            $script:MainSummaryLines=@()
            $t=Current-Theme
            Set-MainSummaryHtml $Body $script:MainRawText ([string]$script:S.FontName) ([double]$script:S.FontSize) $t.Back $t.Text $script:MainSummaryLines
            return
        }

        $o=$rec.Data
        $raw=[string]$o.raw
        if([string]::IsNullOrWhiteSpace($raw)){return}

        # Personal status-board visibility is independent from ticker whole/part exclusions.
        $summary=@(Get-HistoryTickerSummaryLines $o)
        if($summary.Count -eq 0){return}

        $script:MainRawText=$raw
        $script:MainSummaryLines=@($summary)

        $t=Current-Theme
        Set-MainSummaryHtml $Body $script:MainRawText ([string]$script:S.FontName) ([double]$script:S.FontSize) $t.Back $t.Text $script:MainSummaryLines
        Log ("main panel synced to active briefing: " + [string]$o.title)
    }catch{
        Log ("main active briefing sync failed: " + $_.Exception.Message)
    }
}

function Refresh-TickersAfterHistoryPreference {
    # Ticker visibility is independent from the personal status board.
    # Preference changes must invalidate the v2 continuous-strip queue before
    # rebuilding, otherwise removed items may remain visible until old state dies.
    $script:TickerDirty=$true
    Clear-TickerPlaybackState
    try{Refresh-BriefingTickerData $true}catch{}
    try{if($Form.Visible){Render-BriefingTicker}}catch{}
    try{if($script:TickerMiniState -ne 'Hidden' -and $script:TickerMiniState -ne 'Error'){Start-MiniTickerAnimation}}catch{}
    Log ('history preference ticker pool refreshed items='+@($script:TickerItems).Count)
}

function Refresh-TickersAfterLiveBriefing {
    # Live regular-briefing saves are the only trigger.  Do not add polling:
    # recovery/import paths may save many historical records in one batch.
    $oldPath=''
    $oldBriefingId=''
    $oldPart=0
    try{
        if($null -ne $script:TickerCurrentItem){
            $oldPath=[string]$script:TickerCurrentItem.HistoryPath
            $oldBriefingId=[string]$script:TickerCurrentItem.BriefingId
            $oldPart=[int]$script:TickerCurrentItem.PartIndex
        }
    }catch{}

    $script:TickerDirty=$true
    try{Refresh-BriefingTickerData $true}catch{Log ('live briefing pool rebuild failed: '+$_.Exception.Message)}

    $keepIndex=-1
    if($oldPart -gt 0 -and (-not [string]::IsNullOrWhiteSpace($oldPath) -or -not [string]::IsNullOrWhiteSpace($oldBriefingId))){
        for($i=0;$i -lt @($script:TickerItems).Count;$i++){
            $it=$script:TickerItems[$i]
            if($null -eq $it){continue}
            $samePart=([int]$it.PartIndex -eq $oldPart)
            $samePath=(-not [string]::IsNullOrWhiteSpace($oldPath) -and [string]::Equals([string]$it.HistoryPath,$oldPath,[System.StringComparison]::OrdinalIgnoreCase))
            $sameBriefing=(-not [string]::IsNullOrWhiteSpace($oldBriefingId) -and [string]::Equals([string]$it.BriefingId,$oldBriefingId,[System.StringComparison]::Ordinal))
            if($samePart -and ($samePath -or $sameBriefing)){$keepIndex=$i;break}
        }
    }

    if($keepIndex -ge 0){[void](Set-CurrentTickerIndex $keepIndex)}
    else{[void](Set-CurrentTickerIndex 0)}
    Clear-TickerPlaybackState

    try{if($Form.Visible){Render-BriefingTicker}}catch{Log ('live briefing main ticker render failed: '+$_.Exception.Message)}
    try{
        if($script:TickerMiniState -ne 'Hidden' -and $script:TickerMiniState -ne 'Error'){
            Start-MiniTickerAnimation
        }
    }catch{Log ('live briefing mini ticker render failed: '+$_.Exception.Message)}
    Log ('live briefing ticker pool refreshed items='+@($script:TickerItems).Count+' keepIndex='+$keepIndex+' recent='+[int]$script:S.TickerBriefingCount)
}

function Show-HistoryTickerPartSelector([string]$Path,[System.Windows.Forms.IWin32Window]$Owner) {
    if([string]::IsNullOrWhiteSpace($Path) -or -not(Test-Path -LiteralPath $Path)){return $false}
    $o=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    $lines=@(Get-HistoryTickerSummaryLines $o)
    if($lines.Count -eq 0){return $false}
    $excluded=@(Get-HistoryTickerExcludedParts $o)

    $dlg=New-Object System.Windows.Forms.Form
    $dlg.Text='전광판 파트 선택'
    $dlg.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterParent
    $dlg.Size=New-Object System.Drawing.Size(720,430)
    $dlg.MinimumSize=New-Object System.Drawing.Size(600,360)
    $dlg.Font=Safe-Font ([string]$script:S.FontName) 9

    $root=New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock=[System.Windows.Forms.DockStyle]::Fill
    $root.RowCount=3;$root.ColumnCount=1
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,38)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,48)))
    $dlg.Controls.Add($root)

    $info=New-Object System.Windows.Forms.Label
    $info.Text='체크한 파트만 전광판에 표시합니다. 브리핑은 최대 7파트까지 지원합니다.'
    $info.Dock=[System.Windows.Forms.DockStyle]::Fill
    $info.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
    $info.Padding=New-Object System.Windows.Forms.Padding(8,0,0,0)
    $root.Controls.Add($info,0,0)

    $list=New-Object System.Windows.Forms.CheckedListBox
    $list.Dock=[System.Windows.Forms.DockStyle]::Fill
    $list.CheckOnClick=$true
    for($i=0;$i -lt $lines.Count;$i++){
        $display=('{0}. {1}' -f ($i+1),[string]$lines[$i])
        $idx=$list.Items.Add($display)
        $show=(-not ($excluded -contains ($i+1)))
        $list.SetItemChecked($idx,$show)
    }
    $root.Controls.Add($list,0,1)

    $buttons=New-Object System.Windows.Forms.FlowLayoutPanel
    $buttons.Dock=[System.Windows.Forms.DockStyle]::Fill
    $buttons.FlowDirection=[System.Windows.Forms.FlowDirection]::RightToLeft
    $ok=New-Object System.Windows.Forms.Button;$ok.Text='적용';$ok.Width=90
    $cancel=New-Object System.Windows.Forms.Button;$cancel.Text='취소';$cancel.Width=90
    $buttons.Controls.Add($ok);$buttons.Controls.Add($cancel)
    $root.Controls.Add($buttons,0,2)

    $ok.Add_Click({
        $dlg.DialogResult=[System.Windows.Forms.DialogResult]::OK
        $dlg.Close()
    })
    $cancel.Add_Click({
        $dlg.DialogResult=[System.Windows.Forms.DialogResult]::Cancel
        $dlg.Close()
    })

    $res=if($null -ne $Owner){$dlg.ShowDialog($Owner)}else{$dlg.ShowDialog()}
    if($res -ne [System.Windows.Forms.DialogResult]::OK){return $false}

    $newExcluded=New-Object System.Collections.Generic.List[int]
    for($i=0;$i -lt $list.Items.Count;$i++){
        if(-not $list.GetItemChecked($i)){$newExcluded.Add($i+1)}
    }
    Set-HistoryTickerExcludedParts $Path @($newExcluded.ToArray())
    Refresh-TickersAfterHistoryPreference
    return $true
}



function Get-HistoryTickerSummaryLines($Record) {
    $out=New-Object System.Collections.Generic.List[string]

    function Clean-TickerSummaryPiece([string]$Text) {
        if([string]::IsNullOrWhiteSpace($Text)){ return '' }
        $s=Remove-NonoBriefingMarker (([string]$Text).Trim())
        if([string]::IsNullOrWhiteSpace($s)){ return '' }
        $s=[regex]::Replace($s,'\s{2,}',' ').Trim()

        # Markdown-only separators / dangling formatting markers are not news.
        # Examples: **, ***, ---, ###, >, •*
        if([regex]::IsMatch($s,'^[\s\*\-_#>~·•]+$')){ return '' }

        if($s.Length -gt 220){ $s=$s.Substring(0,217)+'…' }
        return $s
    }

    function Add-TickerSummaryPiece([string]$Text) {
        if([string]::IsNullOrWhiteSpace($Text)){ return }
        foreach($piece in @(Split-NonoSummaryParts $Text)){
            $s=Clean-TickerSummaryPiece ([string]$piece)
            if([string]::IsNullOrWhiteSpace($s)){ continue }

            $exists=$false
            foreach($x in $out){
                if([string]::Equals([string]$x,$s,[System.StringComparison]::Ordinal)){
                    $exists=$true
                    break
                }
            }
            if(-not $exists){ $out.Add($s) }
            if($out.Count -ge 7){ break }
        }
    }

    # 1) Stored summary.
    try {
        $candidate=$Record.summary
        if($null -ne $candidate){
            foreach($v in @($candidate)){
                if($null -eq $v){ continue }
                Add-TickerSummaryPiece ([string]$v)
                if($out.Count -ge 7){ break }
            }
        }
    } catch {}

    # 2) Raw answer fallback: rows above "자세히 보기".
    if($out.Count -lt 7){
        try{
            $raw=[string]$Record.raw
            if(-not [string]::IsNullOrWhiteSpace($raw)){
                $head=$raw
                $p=$head.IndexOf('자세히 보기',[System.StringComparison]::OrdinalIgnoreCase)
                if($p -gt 0){ $head=$head.Substring(0,$p) }
                $rawParts=New-Object System.Collections.Generic.List[string]
                foreach($line in @(Split-NonoSummaryParts $head)){
                    $s=Clean-TickerSummaryPiece ([string]$line)
                    if([string]::IsNullOrWhiteSpace($s)){ continue }
                    if($s -match '^(오전|오후)\s*\d{1,2}:\d{2}$'){ continue }
                    if(-not $rawParts.Contains($s)){ $rawParts.Add($s) }
                    if($rawParts.Count -ge 7){ break }
                }
                if($rawParts.Count -gt $out.Count){
                    $out.Clear()
                    foreach($s in $rawParts){ $out.Add([string]$s) }
                }
            }
        }catch{}
    }

    # 3) Last-resort title.
    if($out.Count -eq 0){
        try{
            $s=Clean-TickerSummaryPiece ([string]$Record.title)
            if(-not [string]::IsNullOrWhiteSpace($s)){ $out.Add($s) }
        }catch{}
    }

    return @($out.ToArray() | Select-Object -First 7)
}


function Get-TickerBriefingRecords([bool]$IncludeWholeExcluded=$false) {
    $records=New-Object System.Collections.Generic.List[object]
    try{
        if(-not(Test-Path $HistoryDir)){return @()}
        foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
            try{
                $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                if(-not(Test-HistoryRecordRegularBriefing $o)){
                    Log ("ticker non-briefing skipped file=" + $f.Name)
                    continue
                }

                $wholeExcluded=$false
                try{$wholeExcluded=[bool]$o.tickerExcluded}catch{}
                if($wholeExcluded -and -not $IncludeWholeExcluded){
                    Log ("ticker user-excluded briefing file=" + $f.Name)
                    continue
                }

                $lines=@(Get-HistoryTickerSummaryLines $o)
                if($lines.Count -eq 0){
                    Log ("ticker history has no usable lines file=" + $f.Name)
                    continue
                }

                $dt=$f.LastWriteTime
                try{
                    if(-not [string]::IsNullOrWhiteSpace([string]$o.capturedAt)){
                        $dt=[datetime]::Parse([string]$o.capturedAt)
                    }
                }catch{}

                $briefingId=[string]$o.eventId
                if([string]::IsNullOrWhiteSpace($briefingId)){$briefingId=[string]$o.hash}
                if([string]::IsNullOrWhiteSpace($briefingId)){$briefingId=[IO.Path]::GetFileNameWithoutExtension($f.Name)}
                $rawHash=[string]$o.hash
                if([string]::IsNullOrWhiteSpace($rawHash)){
                    try{$rawHash=Get-NonoHash ([string]$o.raw)}catch{}
                }

                $records.Add([pscustomobject]@{
                    Path=$f.FullName
                    Data=$o
                    BriefingId=$briefingId
                    CapturedAt=$dt
                    RawHash=$rawHash
                    Lines=@($lines)
                    ExcludedParts=@(Get-HistoryTickerExcludedParts $o)
                    WholeExcluded=[bool]$wholeExcluded
                })
            }catch{
                Log ("ticker history parse skipped: " + $f.Name + " :: " + $_.Exception.ToString())
            }
        }

        $ordered=@($records.ToArray() | Sort-Object CapturedAt -Descending)
        $unique=New-Object System.Collections.Generic.List[object]
        foreach($rec in $ordered){
            $dupIndex=-1
            if(-not [string]::IsNullOrWhiteSpace([string]$rec.RawHash)){
                for($i=0;$i -lt $unique.Count;$i++){
                    $kept=$unique[$i]
                    if([string]$kept.RawHash -eq [string]$rec.RawHash -and [Math]::Abs((([datetime]$kept.CapturedAt)-([datetime]$rec.CapturedAt)).TotalSeconds) -le 120){
                        $dupIndex=$i
                        break
                    }
                }
            }
            if($dupIndex -lt 0){
                $unique.Add($rec)
            }else{
                # Candidate management may include excluded rows for context.
                # If a legacy duplicate exists, prefer the active copy so the
                # excluded clone never hides a playable briefing.
                if($IncludeWholeExcluded -and [bool]$unique[$dupIndex].WholeExcluded -and -not [bool]$rec.WholeExcluded){
                    $unique[$dupIndex]=$rec
                }
                Log ('ticker duplicate collapsed path=' + [IO.Path]::GetFileName([string]$rec.Path))
            }
        }
        return @($unique.ToArray())
    }catch{
        Log ('ticker briefing-record load failed: '+$_.Exception.ToString())
        return @()
    }
}

function Select-TickerBriefingWindow([object[]]$Entries) {
    $arr=@($Entries)
    if([string]$script:S.TickerSourceMode -eq 'Today'){
        $today=(Get-Date).Date
        return @($arr | Where-Object {$_.CapturedAt.Date -eq $today})
    }
    $n=[Math]::Max(1,[Math]::Min(20,[int]$script:S.TickerBriefingCount))
    return @($arr | Select-Object -First $n)
}

function Get-BriefingTickerItems {
    $result=@()
    try {
        if(-not(Test-Path $HistoryDir)){return @()}

        # Runtime and candidate management share the same active-record selector.
        # Whole-excluded/non-briefing records are removed before the recent-N
        # window is cut, so an excluded briefing never consumes one of N slots.
        $entries=@(Get-TickerBriefingRecords $false)
        $selected=@(Select-TickerBriefingWindow $entries)

        $tmp=New-Object System.Collections.Generic.List[object]
        foreach($entry in $selected){
            $part=0
            foreach($line in @($entry.Lines)){
                $s=([string]$line).Trim()
                if([string]::IsNullOrWhiteSpace($s)){continue}
                $part++
                if(@($entry.ExcludedParts) -contains $part){
                    Log ("ticker user-excluded part=" + $part + " file=" + [IO.Path]::GetFileName([string]$entry.Path))
                    continue
                }
                $tmp.Add([pscustomobject]@{
                    Text=$s
                    HistoryPath=[string]$entry.Path
                    BriefingId=[string]$entry.BriefingId
                    CapturedAt=[datetime]$entry.CapturedAt
                    PartIndex=$part
                })
                if($part -ge 7){break}
            }
        }

        $result=@($tmp.ToArray())
        $historyFiles=0
        try{$historyFiles=@(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue).Count}catch{}
        Log ("ticker item build historyFiles=" + $historyFiles + " accepted=" + $entries.Count + " selected=" + $selected.Count + " items=" + $result.Count)
    }catch{
        Log ("ticker items load failed: " + $_.Exception.ToString())
    }
    return $result
}


function Set-CurrentTickerIndex([int]$Index) {
    $count=@($script:TickerItems).Count
    if($count -le 0){
        $script:TickerIndex=0
        $script:TickerCurrentItem=$null
        $script:TickerCurrentHistoryPath=''
        return $null
    }
    if($Index -lt 0 -or $Index -ge $count){ $Index=0 }
    $script:TickerIndex=[int]$Index
    $script:TickerCurrentItem=$script:TickerItems[$script:TickerIndex]
    $script:TickerCurrentHistoryPath=[string]$script:TickerCurrentItem.HistoryPath
    return $script:TickerCurrentItem
}

function Get-NextTickerIndex([int]$CurrentIndex) {
    $count=@($script:TickerItems).Count
    if($count -le 1){ return 0 }

    if([string]$script:S.TickerOrderMode -eq 'Random'){
        $candidate=$CurrentIndex
        for($i=0;$i -lt 12 -and $candidate -eq $CurrentIndex;$i++){
            $candidate=Get-Random -Minimum 0 -Maximum $count
        }
        if($candidate -eq $CurrentIndex){
            $candidate=($CurrentIndex+1)%$count
        }
        return [int]$candidate
    }

    return [int](($CurrentIndex+1)%$count)
}

function Get-TickerSpeedValues {
    switch([string]$script:S.TickerSpeed){
        'Slow' { return [pscustomobject]@{PxPerSec=12.0;SlideMs=1800;FadeMs=1800} }
        'Fast' { return [pscustomobject]@{PxPerSec=28.0;SlideMs=1050;FadeMs=1050} }
        default { return [pscustomobject]@{PxPerSec=20.0;SlideMs=1400;FadeMs=1400} }
    }
}


function Get-TickerStreamKey {
    try{
        $parts=New-Object System.Collections.Generic.List[string]
        foreach($it in @($script:TickerItems)){
            if($null -eq $it){continue}
            $parts.Add(([string]$it.Text)+'|'+([string]$it.HistoryPath))
        }
        return (Get-NonoHash (($parts.ToArray()) -join [Environment]::NewLine))
    }catch{return ''}
}

function Get-TickerResumeJson {
    try{
        $raw=[string]$script:TickerPlaybackStateJson
        if([string]::IsNullOrWhiteSpace($raw)){return 'null'}
        $o=$raw | ConvertFrom-Json
        if($null -eq $o -or [string]$o.key -ne [string](Get-TickerStreamKey)){return 'null'}
        return $raw.Replace('</','<\/')
    }catch{return 'null'}
}

function Capture-TickerPlaybackState([System.Windows.Forms.WebBrowser]$Browser) {
    try{
        if($null -eq $Browser -or $Browser.IsDisposed -or $null -eq $Browser.Document){return $false}
        $raw=[string]$Browser.Document.InvokeScript('nonoGetState')
        if([string]::IsNullOrWhiteSpace($raw)){return $false}
        $o=$raw | ConvertFrom-Json
        if($null -eq $o -or [string]$o.key -ne [string](Get-TickerStreamKey)){return $false}
        $script:TickerPlaybackStateJson=$raw
        try{
            $idx=[int]$o.currentIndex
            if($idx -ge 0 -and $idx -lt @($script:TickerItems).Count){[void](Set-CurrentTickerIndex $idx)}
        }catch{}
        try{[void]$Browser.Document.InvokeScript('nonoFreeze')}catch{}
        return $true
    }catch{
        Log ('ticker playback capture skipped: '+$_.Exception.Message)
        return $false
    }
}

function Clear-TickerPlaybackState {
    $script:TickerPlaybackStateJson=''
}

function Get-TickerHtml($Current,$Next,[bool]$WindowChrome=$false) {
    $t=Current-Theme
    $accent=Get-AccentHex
    $font=Css-EncodeFont ([string]$script:S.FontName)
    $fs=[Math]::Max(8,[Math]::Min(20,[double]$script:S.TickerFontSize))
    $weight=if([bool]$script:S.TickerBold){'700'}else{'400'}
    $repeat=[Math]::Max(1,[Math]::Min(5,[int]$script:S.TickerRepeatCount))
    $holdMs=[Math]::Max(1,[Math]::Min(15,[int]$script:S.TickerHoldSeconds))*1000
    $spd=Get-TickerSpeedValues
    $mode=if([string]$script:S.TickerEffect -eq 'SlideDown'){'slide'}elseif([string]$script:S.TickerEffect -eq 'Fade'){'fade'}else{'scroll'}
    $order=if([string]$script:S.TickerOrderMode -eq 'Random'){'random'}else{'sequential'}
    $pauseOnHover=if([bool]$script:S.TickerPauseOnHover){'true'}else{'false'}
    $windowChromeJs=if($WindowChrome){'true'}else{'false'}
    $windowAnchorCss=if($WindowChrome){'.item{top:0;height:100%;align-items:center;padding-top:0;padding-bottom:0;}#empty{top:0;height:100%;align-items:center;padding-top:0;}'}else{''}

    $payload=New-Object System.Collections.Generic.List[object]
    foreach($it in @($script:TickerItems)){
        if($null -eq $it){continue}
        $safe=Convert-InlineNonoMarkupToHtml ([string]$it.Text)
        $path=''
        try{$path=[uri]::EscapeDataString([string]$it.HistoryPath)}catch{}
        $payload.Add([pscustomobject]@{h=$safe;p=$path})
    }
    $itemsJson='[]'
    try{
        $itemsJson=ConvertTo-Json -InputObject @($payload.ToArray()) -Compress -Depth 4
        if([string]::IsNullOrWhiteSpace($itemsJson)){$itemsJson='[]'}
        # Avoid accidentally terminating this local script block if a source
        # answer ever contains literal HTML-looking text.
        $itemsJson=$itemsJson.Replace('</','<\/')
    }catch{$itemsJson='[]'}
    $startIndex=0
    try{$startIndex=[Math]::Max(0,[Math]::Min([Math]::Max(0,$payload.Count-1),[int]$script:TickerIndex))}catch{}
    $streamKey=Get-TickerStreamKey
    $resumeJson=Get-TickerResumeJson

    return @"
<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge">
<style>
html,body{margin:0;padding:0;width:100%;height:100%;overflow:hidden;background:$($t.Head);color:$($t.Text);}
body{font-family:'$font','Segoe UI Emoji','Segoe UI Symbol','Malgun Gothic',sans-serif;font-size:${fs}pt;font-weight:$weight;}
#stage{position:relative;box-sizing:border-box;width:100%;height:100%;overflow:hidden;border-top:1px solid $($t.Border);border-bottom:1px solid $($t.Border);background:$($t.Head);}
#track{position:absolute;left:0;top:0;height:100%;display:none;align-items:center;white-space:nowrap;will-change:transform;backface-visibility:hidden;}
.trackItem{position:relative;left:auto;top:auto;height:100%;box-sizing:border-box;display:flex;align-items:center;white-space:nowrap;padding:0 10px;margin-right:18px;flex:0 0 auto;}
.item{position:absolute;left:0;top:0;height:100%;box-sizing:border-box;display:flex;align-items:center;white-space:nowrap;padding:0 10px;will-change:transform,opacity;backface-visibility:hidden;}
.item a,.trackItem a{color:$($t.Text);text-decoration:none;cursor:pointer;white-space:nowrap;}
.item a:hover,.trackItem a:hover{color:$accent;text-decoration:underline;}
#empty{position:absolute;left:10px;top:0;height:100%;display:flex;align-items:center;color:$($t.Muted);}
#moveZone{display:none;position:absolute;z-index:50;left:0;top:0;width:16px;height:100%;cursor:move;background:transparent;}
#sizeZone{display:none;position:absolute;z-index:51;right:0;bottom:0;width:18px;height:18px;cursor:nwse-resize;background:linear-gradient(135deg,transparent 45%,$accent 46%,$accent 52%,transparent 53%,transparent 64%,$accent 65%,$accent 71%,transparent 72%);}
$windowAnchorCss
</style></head><body>
<div id="stage"><div id="track"></div><div id="a" class="item"></div><div id="b" class="item"></div><div id="empty"></div><div id="moveZone" title="이동"></div><div id="sizeZone" title="크기 조절"></div></div>
<script>
(function(){
  var items=$itemsJson;
  if(!Array.isArray(items)) items=items?[items]:[];
  var streamKey='$streamKey', mode='$mode', resume=$resumeJson;
  var startIndex=$startIndex, order='$order', repeatCount=$repeat, pxPerSec=$($spd.PxPerSec), slideMs=$($spd.SlideMs), fadeMs=$($spd.FadeMs), holdMs=$holdMs;
  var pauseOnHover=$pauseOnHover, paused=false;
  function finiteNum(v){var n=Number(v);return v!==null&&v!==''&&!isNaN(n)&&isFinite(n);}
  function validResume(){return !!(resume&&resume.key===streamKey&&resume.mode===mode);}
  if(validResume()&&finiteNum(resume.currentIndex))startIndex=Math.max(0,Math.min(items.length-1,Number(resume.currentIndex)|0));
  window.nonoFreeze=function(){paused=true;return true;};
  var stage=document.getElementById('stage'), track=document.getElementById('track'), a=document.getElementById('a'), b=document.getElementById('b'), empty=document.getElementById('empty');
  var moveZone=document.getElementById('moveZone'),sizeZone=document.getElementById('sizeZone');
  if($windowChromeJs){
    moveZone.style.display='block';sizeZone.style.display='block';
    moveZone.onmousedown=function(e){if((e.button||0)===0){e.preventDefault();document.title='NONO_WINDOW:MOVE:'+Date.now();}};
    moveZone.ondblclick=function(e){e.preventDefault();document.title='NONO_WINDOW:RESET:'+Date.now();};
    sizeZone.onmousedown=function(e){if((e.button||0)===0){e.preventDefault();document.title='NONO_WINDOW:RESIZE:'+Date.now();}};
  }
  if(pauseOnHover){stage.onmouseenter=function(){paused=true;};stage.onmouseleave=function(){paused=false;};}
  if(!items.length){empty.textContent='브리핑 전광판 · 표시할 저장 브리핑이 없습니다.';a.style.display='none';b.style.display='none';return;}
  empty.style.display='none';
  if(startIndex<0||startIndex>=items.length)startIndex=0;

  // Both the main and mini WebBrowser instances run this exact engine.  The
  // deterministic PRNG keeps Random mode on the same sequence when both are
  // rendered from the same shared index.
  var rngState=(validResume()&&finiteNum(resume.rngState))?(Number(resume.rngState)>>>0):((0x6D2B79F5 ^ items.length ^ startIndex)>>>0);
  function random01(){rngState^=(rngState<<13);rngState^=(rngState>>>17);rngState^=(rngState<<5);rngState>>>=0;return rngState/4294967296;}
  function syncIndex(idx){try{document.title='NONO_TICKER:'+idx+':'+Date.now();}catch(e){}}

  function chooseNext(idx){
    if(items.length<=1)return 0;
    if(order==='random'){
      var n=idx,guard=0;
      while(n===idx&&guard++<20)n=Math.floor(random01()*items.length);
      return n===idx?((idx+1)%items.length):n;
    }
    return (idx+1)%items.length;
  }
  var genIndex=(validResume()&&finiteNum(resume.genIndex))?Math.max(0,Math.min(items.length-1,Number(resume.genIndex)|0)):startIndex;
  var genRepeat=(validResume()&&finiteNum(resume.genRepeat))?Math.max(1,Number(resume.genRepeat)|0):1;
  syncIndex(startIndex);
  function generateNext(){
    if(genRepeat<repeatCount){genRepeat++;return genIndex;}
    genIndex=chooseNext(genIndex);genRepeat=1;return genIndex;
  }
  function setNode(node,idx){
    var it=items[idx];
    node.innerHTML='<a data-path="'+(it.p||'')+'">'+(it.h||'')+'</a>';
    var link=node.querySelector('a');
    if(link){
      link.onclick=function(e){
        try{
          if(e&&e.preventDefault)e.preventDefault();
          var p=this.getAttribute('data-path')||'';
          if(p)document.title='NONO_OPEN:'+p+':'+Date.now();
        }catch(ex){}
        return false;
      };
    }
    node.setAttribute('data-index',String(idx));
  }
  function animateValue(duration,draw,done){var elapsed=0,last=null;function f(ts){if(last===null)last=ts;var dt=ts-last;last=ts;if(!paused)elapsed+=dt;var p=Math.min(1,elapsed/duration);draw(p);if(p<1)requestAnimationFrame(f);else if(done)done();}requestAnimationFrame(f);}
  function waitUnpaused(ms,done){var elapsed=0,last=Date.now();function tick(){var now=Date.now();if(!paused)elapsed+=(now-last);last=now;if(elapsed>=ms){done();return;}setTimeout(tick,50);}setTimeout(tick,50);}

  if(mode==='scroll'){
    // v2 continuous strip: all news items live in one flex track.  The old
    // two-element leader/follower engine repeatedly recalculated independent
    // X positions in legacy WebBrowser and could leave a blank area followed by
    // a sudden jump.  Moving one strip removes that entire failure mode.
    a.style.display='none';b.style.display='none';track.style.display='flex';
    var gap=18,last=null,targetBuffer=16;
    var useScrollResume=validResume()&&Number(resume.scrollV)===2&&finiteNum(resume.trackX)&&Array.isArray(resume.queue)&&resume.queue.length>0;
    var trackX=useScrollResume?Number(resume.trackX):8;

    function appendTrack(idx){
      idx=Math.max(0,Math.min(items.length-1,Number(idx)|0));
      var node=document.createElement('div');
      node.className='trackItem';
      setNode(node,idx);
      track.appendChild(node);
    }
    function firstTrackIndex(){
      try{
        var n=track.firstChild;
        if(!n)return startIndex;
        var v=Number(n.getAttribute('data-index'));
        return finiteNum(v)?Math.max(0,Math.min(items.length-1,v|0)):startIndex;
      }catch(e){return startIndex;}
    }
    function queueState(){
      var out=[],nodes=track.children;
      for(var i=0;i<nodes.length;i++){
        var v=Number(nodes[i].getAttribute('data-index'));
        if(finiteNum(v))out.push(Math.max(0,Math.min(items.length-1,v|0)));
      }
      return out;
    }
    function fillTrack(){
      var guard=0;
      while(track.children.length<targetBuffer&&guard++<targetBuffer+4)appendTrack(generateNext());
    }
    function placeTrack(){track.style.transform='translateX('+trackX+'px)';}

    if(useScrollResume){
      for(var qi=0;qi<resume.queue.length&&qi<targetBuffer;qi++){
        var qv=Number(resume.queue[qi]);
        if(finiteNum(qv))appendTrack(qv);
      }
    }
    if(!track.children.length)appendTrack(startIndex);
    fillTrack();
    var currentTrack=firstTrackIndex();
    syncIndex(currentTrack);
    placeTrack();

    window.nonoGetState=function(){
      return JSON.stringify({v:2,scrollV:2,key:streamKey,mode:mode,currentIndex:firstTrackIndex(),trackX:trackX,queue:queueState(),genIndex:genIndex,genRepeat:genRepeat,rngState:rngState});
    };

    function frame(ts){
      if(last===null)last=ts;
      var dt=Math.max(0.001,Math.min(0.080,(ts-last)/1000));last=ts;
      if(paused){requestAnimationFrame(frame);return;}
      trackX-=pxPerSec*dt;
      placeTrack();

      var guard=0;
      while(track.firstChild&&guard++<4){
        var first=track.firstChild;
        var span=Math.max(1,Number(first.offsetWidth)||1)+gap;
        if(trackX+span>-1)break;
        trackX+=span;
        track.removeChild(first);
        appendTrack(generateNext());
        var nowIndex=firstTrackIndex();
        if(nowIndex!==currentTrack){currentTrack=nowIndex;syncIndex(currentTrack);}
        placeTrack();
      }
      requestAnimationFrame(frame);
    }
    requestAnimationFrame(frame);return;
  }

  var current=startIndex;
  window.nonoGetState=function(){
    return JSON.stringify({v:1,key:streamKey,mode:mode,currentIndex:current,genIndex:genIndex,genRepeat:genRepeat,rngState:rngState});
  };
  setNode(a,current);a.style.display='flex';a.style.left='8px';a.style.width='calc(100% - 16px)';a.style.overflow='hidden';a.style.textOverflow='ellipsis';
  b.style.left='8px';b.style.width='calc(100% - 16px)';b.style.overflow='hidden';b.style.textOverflow='ellipsis';
  function nextCycle(){
    var ni=generateNext();setNode(b,ni);b.style.display='flex';
    if('$mode'==='slide'){
      a.style.transform='translateY(0)';b.style.transform='translateY(-100%)';
      waitUnpaused(holdMs,function(){animateValue(slideMs,function(p){a.style.transform='translateY('+(p*100)+'%)';b.style.transform='translateY('+(-100+p*100)+'%)';},function(){
        current=ni;syncIndex(current);a.innerHTML=b.innerHTML;a.setAttribute('data-index',String(current));a.style.transform='translateY(0)';b.style.display='none';waitUnpaused(holdMs,nextCycle);
      });});return;
    }
    a.style.opacity='1';b.style.opacity='0';
    waitUnpaused(holdMs,function(){animateValue(fadeMs,function(p){a.style.opacity=String(1-p);b.style.opacity=String(p);},function(){
      current=ni;syncIndex(current);a.innerHTML=b.innerHTML;a.setAttribute('data-index',String(current));a.style.opacity='1';b.style.display='none';waitUnpaused(holdMs,nextCycle);
    });});
  }
  waitUnpaused(holdMs,nextCycle);
})();
</script></body></html>
"@
}



function Initialize-TickerWebBrowser([System.Windows.Forms.WebBrowser]$Browser) {
    if($null -eq $Browser){return}
    $Browser.Dock=[System.Windows.Forms.DockStyle]::Fill
    $Browser.Margin=0
    $Browser.ScriptErrorsSuppressed=$true
    $Browser.IsWebBrowserContextMenuEnabled=$false
    $Browser.WebBrowserShortcutsEnabled=$false
    $Browser.AllowWebBrowserDrop=$false
    $Browser.TabStop=$false
    $Browser.Add_Navigating({
        param($sender,$e)
        try {
            if($null -eq $e.Url){return}
            $u=$e.Url
            if($u.AbsoluteUri -eq 'about:blank' -or $u.AbsoluteUri -like 'about:blank*'){return}
            if($u.Host -eq 'nono.local' -and $u.AbsolutePath -eq '/history'){
                $e.Cancel=$true
                $query=[string]$u.Query
                if($query.StartsWith('?file=')){
                    $path=[uri]::UnescapeDataString($query.Substring(6))
                    Open-TickerHistory $path
                }
                return
            }
            if($u.Scheme -match '^https?$'){$e.Cancel=$true;try{Start-Process $u.AbsoluteUri}catch{}}
        } catch {Log ('ticker navigation failed: '+$_.Exception.Message)}
    })
    $Browser.Add_DocumentTitleChanged({
        param($sender,$e)
        try{
            $title=[string]$sender.DocumentTitle
            if($title -match '^NONO_OPEN:(.+):\d+$'){
                $now=Get-Date
                if((($now-$script:TickerLastHistoryOpenAt).TotalMilliseconds) -ge 450){
                    $script:TickerLastHistoryOpenAt=$now
                    try{
                        $path=[uri]::UnescapeDataString([string]$Matches[1])
                        Open-TickerHistory $path
                    }catch{}
                }
                return
            }
            if($sender -eq $script:TickerMiniBrowser -and $title -match '^NONO_WINDOW:MOVE:'){
                Invoke-TickerMiniMove
                return
            }
            if($sender -eq $script:TickerMiniBrowser -and $title -match '^NONO_WINDOW:RESIZE:'){
                Invoke-TickerMiniResize
                return
            }
            if($sender -eq $script:TickerMiniBrowser -and $title -match '^NONO_WINDOW:RESET:'){
                Reset-TickerMiniDefaultSize
                return
            }
            if($title -match '^NONO_TICKER:(\d+):'){
                $idx=[int]$Matches[1]
                if($idx -ge 0 -and $idx -lt @($script:TickerItems).Count){[void](Set-CurrentTickerIndex $idx)}
            }
        }catch{}
    })
}

function Refresh-BriefingTickerData([bool]$Force=$false) {
    try {
        if(-not [bool]$script:S.TickerEnabled){$script:TickerItems=@();$script:TickerIndex=0;$script:TickerDirty=$false;return}
        $historyFiles=0
        try{$historyFiles=@(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue).Count}catch{}
        $emptyButHistory=($historyFiles -gt 0 -and @($script:TickerItems).Count -eq 0)
        if(-not $Force -and -not $emptyButHistory -and -not $script:TickerDirty -and ((Get-Date)-$script:TickerLastRefresh).TotalSeconds -lt 30){return}
        $script:TickerItems=@(Get-BriefingTickerItems)
        if($script:TickerIndex -ge $script:TickerItems.Count){$script:TickerIndex=0}
        [void](Set-CurrentTickerIndex $script:TickerIndex)
        $script:TickerLastRefresh=Get-Date;$script:TickerDirty=$false
        Log ('ticker refreshed items='+$script:TickerItems.Count)
    } catch {Log ('ticker refresh failed: '+$_.Exception.Message)}
}

function Schedule-MainTickerRender([int]$DelayMs=140) {
    try{
        if($null -ne $script:MainTickerRenderTimer){
            $script:MainTickerRenderTimer.Stop();$script:MainTickerRenderTimer.Dispose();$script:MainTickerRenderTimer=$null
        }
        if($null -eq $Form -or $Form.IsDisposed){return}
        $timer=New-Object System.Windows.Forms.Timer
        $timer.Interval=[Math]::Max(30,$DelayMs)
        $script:MainTickerRenderTimer=$timer
        $timer.Add_Tick({
            try{
                $script:MainTickerRenderTimer.Stop();$script:MainTickerRenderTimer.Dispose();$script:MainTickerRenderTimer=$null
                if($Form.Visible){
                    Update-BriefingTickerLayout
                    Refresh-BriefingTickerData $true
                    Render-BriefingTicker
                    Log ('main ticker post-show render items='+@($script:TickerItems).Count)
                }
            }catch{Log ('main ticker scheduled render failed: '+$_.Exception.Message)}
        })
        $timer.Start()
    }catch{Log ('main ticker schedule failed: '+$_.Exception.Message)}
}

function Render-BriefingTicker {
    try {
        if($null -eq $TickerBrowser -or $TickerBrowser.IsDisposed){return}
        Refresh-BriefingTickerData
        $current=$null;$next=$null
        if($script:TickerItems.Count -gt 0){
            if($script:TickerIndex -ge $script:TickerItems.Count){$script:TickerIndex=0}
            $current=Set-CurrentTickerIndex $script:TickerIndex
            $script:TickerPendingNextIndex=Get-NextTickerIndex $script:TickerIndex
            $next=$script:TickerItems[$script:TickerPendingNextIndex]
        } else {
            [void](Set-CurrentTickerIndex 0)
            $script:TickerPendingNextIndex=0
        }
        $TickerBrowser.DocumentText=Get-TickerHtml $current $next
    } catch {Log ('ticker render failed: '+$_.Exception.Message)}
}

function Advance-BriefingTicker {
    try {
        if(-not [bool]$script:S.TickerEnabled){return}
        Refresh-BriefingTickerData
        if($script:TickerItems.Count -gt 0){
            $next=[int]$script:TickerPendingNextIndex
            if($next -lt 0 -or $next -ge $script:TickerItems.Count -or ($script:TickerItems.Count -gt 1 -and $next -eq $script:TickerIndex)){
                $next=Get-NextTickerIndex $script:TickerIndex
            }
            [void](Set-CurrentTickerIndex $next)
        }
        Render-BriefingTicker
    } catch {Log ('ticker advance failed: '+$_.Exception.Message)}
}

function Update-BriefingTickerLayout {
    try {
        if(-not [bool]$script:S.TickerEnabled){$TickerTopRow.Height=0;$TickerBottomRow.Height=0;if($null-ne$TickerHost){$TickerHost.Visible=$false};return}
        $fontSize=[Math]::Max(8,[Math]::Min(20,[double]$script:S.TickerFontSize))
        $h=[int][Math]::Max(29,[Math]::Min(43,($fontSize*2.05)+11))
        if($Form.ClientSize.Height -lt 290){$h=[Math]::Min($h,31)}
        $TickerHost.Visible=$true
        if([string]$script:S.TickerPosition -eq 'Bottom'){$TickerTopRow.Height=0;$TickerBottomRow.Height=$h;$Root.SetRow($TickerHost,3)}else{$TickerTopRow.Height=$h;$TickerBottomRow.Height=0;$Root.SetRow($TickerHost,1)}
    } catch {Log ('ticker layout failed: '+$_.Exception.Message)}
}

function Restart-BriefingTickerTimer {
    try {
        if($null-ne$script:TickerTimer){$script:TickerTimer.Stop();$script:TickerTimer.Dispose();$script:TickerTimer=$null}
        $script:TickerDirty=$true;$script:TickerIndex=0
        Clear-TickerPlaybackState
        Update-BriefingTickerLayout
        Refresh-BriefingTickerData $true
        Render-BriefingTicker
    } catch {Log ('ticker restart failed: '+$_.Exception.Message)}
}

function Open-TickerHistory([string]$Path) {
    try{
        if([string]::IsNullOrWhiteSpace($Path)){ $Path=[string]$script:TickerCurrentHistoryPath }
        if([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)){ return }

        # Ignore every additional click while a history board is already open or queued.
        if($script:HistoryBoardBusy){ return }
        if($null -ne $script:HistoryOpenTimer){ return }

        $script:HistoryOpenPendingPath=[IO.Path]::GetFullPath([string]$Path)

        # Leave the WebBrowser navigation callback before opening a modal form.
        # IMPORTANT: stop/dispose via the Tick sender itself. A delayed PowerShell
        # event must not rely on the local $timer variable still existing.
        $timer=New-Object System.Windows.Forms.Timer
        $timer.Interval=60
        $script:HistoryOpenTimer=$timer
        $timer.Add_Tick({
            param($sender,$e)

            # Make this a guaranteed ONE-SHOT timer before any modal UI opens.
            try{
                $sender.Stop()
                $sender.Enabled=$false
            }catch{}
            if([object]::ReferenceEquals($script:HistoryOpenTimer,$sender)){
                $script:HistoryOpenTimer=$null
            }else{
                $script:HistoryOpenTimer=$null
            }

            $selected=[string]$script:HistoryOpenPendingPath
            $script:HistoryOpenPendingPath=''

            try{$sender.Dispose()}catch{}

            if($script:HistoryBoardBusy){ return }
            if([string]::IsNullOrWhiteSpace($selected) -or -not (Test-Path -LiteralPath $selected)){ return }

            $script:HistoryBoardBusy=$true
            try{
                Show-HistoryBoard $selected
            }catch{
                Log ("queued history open failed: " + $_.Exception.ToString())
            }finally{
                # Closing the board must leave no pending reopen request behind.
                $script:HistoryBoardBusy=$false
                $script:HistoryOpenPendingPath=''
                if($null -ne $script:HistoryOpenTimer){
                    try{$script:HistoryOpenTimer.Stop()}catch{}
                    try{$script:HistoryOpenTimer.Dispose()}catch{}
                    $script:HistoryOpenTimer=$null
                }
            }
        })
        $timer.Start()
    }catch{
        Log ("ticker history open failed: " + $_.Exception.ToString())
        $script:HistoryBoardBusy=$false
        $script:HistoryOpenPendingPath=''
        if($null -ne $script:HistoryOpenTimer){
            try{$script:HistoryOpenTimer.Stop()}catch{}
            try{$script:HistoryOpenTimer.Dispose()}catch{}
            $script:HistoryOpenTimer=$null
        }
    }
}


function Fill-HistoryBoardGrid([System.Windows.Forms.DataGridView]$Grid,[string]$Filter='',[object]$Theme=$null) {
    $records=New-Object System.Collections.Generic.List[object]
    foreach($f in @(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue)){
        try{
            $o=Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $dt=$f.LastWriteTime
            try{$dt=[datetime]::Parse([string]$o.capturedAt)}catch{}
            $records.Add([pscustomobject]@{Path=$f.FullName;Data=$o;CapturedAt=$dt})
        }catch{Log ('history row parse skipped: '+$f.Name+' :: '+$_.Exception.Message)}
    }
    $ordered=@($records.ToArray() | Sort-Object CapturedAt -Descending)
    $unique=New-Object System.Collections.Generic.List[object]
    foreach($rec in $ordered){
        $rawHash=''
        try{$rawHash=[string]$rec.Data.hash}catch{}
        if([string]::IsNullOrWhiteSpace($rawHash)){try{$rawHash=Get-NonoHash ([string]$rec.Data.raw)}catch{}}
        $dup=$false
        if(-not [string]::IsNullOrWhiteSpace($rawHash)){
            foreach($kept in $unique){
                $kh='';try{$kh=[string]$kept.Data.hash}catch{}
                if([string]::IsNullOrWhiteSpace($kh)){try{$kh=Get-NonoHash ([string]$kept.Data.raw)}catch{}}
                if($kh -eq $rawHash -and [Math]::Abs((([datetime]$kept.CapturedAt)-([datetime]$rec.CapturedAt)).TotalSeconds) -le 120){$dup=$true;break}
            }
        }
        if(-not $dup){$unique.Add($rec)}else{Log ('history duplicate collapsed path=' + [IO.Path]::GetFileName([string]$rec.Path))}
    }
    # In the history board, whole-ticker-excluded briefings are grouped at the
    # very bottom. Active rows remain newest-first, so excluding a briefing
    # immediately exposes the next active briefing near the top.
    $displayRecords=@($unique.ToArray() | Sort-Object @{Expression={$x=$false;try{$x=[bool]$_.Data.tickerExcluded}catch{};if($x){1}else{0}};Ascending=$true}, @{Expression={[datetime]$_.CapturedAt};Descending=$true})
    $Grid.Rows.Clear()
    $regularCount=0
    foreach($rec in $displayRecords){
        $o=$rec.Data
        $regular=Test-HistoryRecordRegularBriefing $o
        $manual=([string]$o.kind -eq 'manual-current')
        if(-not $regular -and -not $manual){continue}
        if($regular){$regularCount++}
        if(-not [string]::IsNullOrWhiteSpace($Filter)){
            $hay=([string]$o.title)+"`n"+([string]$o.raw)
            if($hay.IndexOf($Filter,[System.StringComparison]::OrdinalIgnoreCase) -lt 0){continue}
        }
        $wholeExcluded=$false
        try{$wholeExcluded=[bool]$o.tickerExcluded}catch{}
        $partsExcluded=@(Get-HistoryTickerExcludedParts $o)
        $mainExcluded=$false
        try{$mainExcluded=[bool]$o.mainExcluded}catch{}
        $tickerStatus=if($manual){'-'}elseif($wholeExcluded){'X'}elseif($partsExcluded.Count -gt 0){'△'}else{'O'}
        $isCurrent=$false
        try{
            $recEvent='';try{$recEvent=[string]$o.eventId}catch{}
            $recHash='';try{$recHash=[string]$o.hash}catch{}
            if([string]::IsNullOrWhiteSpace($recHash)){$recHash=Get-NonoHash ([string]$o.raw)}
            $curHash=Get-NonoHash ([string]$script:MainRawText)
            $isCurrent=(((-not [string]::IsNullOrWhiteSpace($recEvent)) -and $recEvent -eq [string]$script:MainEventId) -or ($recHash -eq $curHash))
        }catch{}
        $mainStatus=if($mainExcluded){'X'}else{'O'}
        $dt=[datetime]$rec.CapturedAt
        $displayTitle=Remove-NonoBriefingMarker ([string]$o.title)
        $n=$Grid.Rows.Add($dt.ToString('MM-dd'),$dt.ToString('HH:mm'),$displayTitle,$tickerStatus,$mainStatus)
        $Grid.Rows[$n].Tag=[string]$rec.Path
        if(($wholeExcluded -or $mainExcluded) -and $null -ne $Theme){
            try{$Grid.Rows[$n].DefaultCellStyle.ForeColor=C $Theme.Muted}catch{}
        }
    }
    return [pscustomobject]@{StoredCount=$ordered.Count;UniqueCount=$displayRecords.Count;DisplayedCount=$Grid.Rows.Count;RegularCount=$regularCount}
}

function Load-HistoryBoardLayout {
    $fallback=[pscustomobject]@{
        Width=[int]$script:S.HistoryBoardWidth
        Height=[int]$script:S.HistoryBoardHeight
        X=[int]$script:S.HistoryBoardX
        Y=[int]$script:S.HistoryBoardY
        Maximized=[bool]$script:S.HistoryBoardMaximized
        SplitDistance=[int]$script:S.HistoryBoardSplitDistance
        ColumnWeights=[string]$script:S.HistoryBoardColumnWeights
        ColumnOrder=[string]$script:S.HistoryBoardColumnOrder
    }
    try{
        if(Test-Path -LiteralPath $HistoryLayoutPath){
            $r=Get-Content -LiteralPath $HistoryLayoutPath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach($n in @('Width','Height','X','Y','Maximized','SplitDistance','ColumnWeights','ColumnOrder')){
                if($null -ne $r.$n){$fallback.$n=$r.$n}
            }
        }
    }catch{Log ('history layout load failed: '+$_.Exception.Message)}
    return $fallback
}

function Save-HistoryBoardLayout($Dlg,$Split,$Grid) {
    try{
        if($null -eq $Dlg -or $Dlg.IsDisposed){return}
        $bounds=if($Dlg.WindowState -eq [System.Windows.Forms.FormWindowState]::Normal){$Dlg.Bounds}else{$Dlg.RestoreBounds}
        if($bounds.Width -lt 840 -or $bounds.Height -lt 540){return}

        $weights=New-Object System.Collections.Generic.List[string]
        foreach($name in @('date','time','title','ticker','main')){
            $v=[double]$Grid.Columns[$name].FillWeight
            $weights.Add($v.ToString('0.###',[System.Globalization.CultureInfo]::InvariantCulture))
        }
        $orderedCols=@($Grid.Columns | Sort-Object DisplayIndex)
        $order=New-Object System.Collections.Generic.List[string]
        foreach($col in $orderedCols){$order.Add([string]$col.Name)}

        $layout=[ordered]@{
            Width=[int]$bounds.Width
            Height=[int]$bounds.Height
            X=[int]$bounds.Left
            Y=[int]$bounds.Top
            Maximized=($Dlg.WindowState -eq [System.Windows.Forms.FormWindowState]::Maximized)
            SplitDistance=[int]$Split.SplitterDistance
            ColumnWeights=($weights.ToArray() -join ',')
            ColumnOrder=($order.ToArray() -join ',')
        }

        # Keep main settings in sync, but history_layout.json is the authoritative
        # board-layout store so later main-window saves cannot reset it.
        $script:S.HistoryBoardWidth=[int]$layout.Width
        $script:S.HistoryBoardHeight=[int]$layout.Height
        $script:S.HistoryBoardX=[int]$layout.X
        $script:S.HistoryBoardY=[int]$layout.Y
        $script:S.HistoryBoardMaximized=[bool]$layout.Maximized
        $script:S.HistoryBoardSplitDistance=[int]$layout.SplitDistance
        $script:S.HistoryBoardColumnWeights=[string]$layout.ColumnWeights
        $script:S.HistoryBoardColumnOrder=[string]$layout.ColumnOrder

        $tmp=$HistoryLayoutPath+'.tmp'
        $layout | ConvertTo-Json | Set-Content -LiteralPath $tmp -Encoding UTF8
        Move-Item -LiteralPath $tmp -Destination $HistoryLayoutPath -Force
    }catch{Log ('history layout save failed: '+$_.Exception.Message)}
}

function Show-HistoryBoard([string]$SelectPath='') {
    if([string]::IsNullOrWhiteSpace($SelectPath)){
        try{
            $currentPath=Save-CurrentAnswerForHistoryBoard
            if(-not [string]::IsNullOrWhiteSpace($currentPath)){$SelectPath=$currentPath}
        }catch{}
    }
    $t=Current-Theme
    $accent=C (Get-AccentHex)
    $historyLayout=Load-HistoryBoardLayout

    $dlg=New-Object System.Windows.Forms.Form
    $dlg.Text='노노 브리핑 모아보기'
    $dlg.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterParent
    $dlg.Size=[System.Drawing.Size]::new(
        [Math]::Max(840,[Math]::Min(1800,[int]$historyLayout.Width)),
        [Math]::Max(540,[Math]::Min(1200,[int]$historyLayout.Height))
    )
    $dlg.MinimumSize=New-Object System.Drawing.Size(840,540)
    try{
        if([bool]$historyLayout.Maximized){
            $dlg.WindowState=[System.Windows.Forms.FormWindowState]::Maximized
        }
    }catch{}
    try{
        $hx=[int]$historyLayout.X
        $hy=[int]$historyLayout.Y
        if($hx -ge 0 -and $hy -ge 0){
            $pt=[System.Drawing.Point]::new($hx,$hy)
            $scr=[System.Windows.Forms.Screen]::FromPoint($pt)
            $wa=$scr.WorkingArea
            $x=[Math]::Max($wa.Left,[Math]::Min($wa.Right-$dlg.Width,$hx))
            $y=[Math]::Max($wa.Top,[Math]::Min($wa.Bottom-$dlg.Height,$hy))
            $dlg.StartPosition=[System.Windows.Forms.FormStartPosition]::Manual
            $dlg.Location=[System.Drawing.Point]::new($x,$y)
        }
    }catch{}
    $dlg.Font=Safe-Font ([string]$script:S.FontName) 9
    $dlg.BackColor=C $t.Back
    $dlg.UseWaitCursor=$false
    $dlg.Cursor=[System.Windows.Forms.Cursors]::Default

    $root=New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock=[System.Windows.Forms.DockStyle]::Fill
    $root.RowCount=3
    $root.ColumnCount=1
    $root.Margin=0
    $root.Padding=0
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,44)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
    $dlg.Controls.Add($root)

    # 헤더: 고정 좌표로 작게. DPI에서도 아이콘/제목이 뭉개지지 않게 함.
    $head=New-Object System.Windows.Forms.Panel
    $head.Dock=[System.Windows.Forms.DockStyle]::Fill
    $head.BackColor=C $t.Head
    $root.Controls.Add($head,0,0)

    $iconFrame=New-Object System.Windows.Forms.Panel
    $iconFrame.BackColor=$accent
    $iconFrame.Padding=New-Object System.Windows.Forms.Padding(2)
    $head.Controls.Add($iconFrame)

    $hi=New-Object System.Windows.Forms.PictureBox
    $hi.Dock=[System.Windows.Forms.DockStyle]::Fill
    $hi.SizeMode=[System.Windows.Forms.PictureBoxSizeMode]::Zoom
    $img=Load-ImageUnlocked (Join-Path $PSScriptRoot 'nono.png')
    if($null -ne $img){$hi.Image=$img}
    $iconFrame.Controls.Add($hi)

    $ttl=New-Object System.Windows.Forms.Label
    $ttl.Text='노노 브리핑 모아보기'
    $ttl.Font=Safe-Font ([string]$script:S.FontName) 10.5 ([System.Drawing.FontStyle]::Bold)
    $ttl.ForeColor=C $t.Text
    $ttl.BackColor=C $t.Head
    $ttl.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
    $ttl.AutoEllipsis=$true
    $head.Controls.Add($ttl)

    $count=New-Object System.Windows.Forms.Label
    $count.Text='0개 저장'
    $count.ForeColor=C $t.Muted
    $count.BackColor=C $t.Head
    $count.TextAlign=[System.Drawing.ContentAlignment]::MiddleRight
    $head.Controls.Add($count)

    $layoutHeader={
        try{
            $hh=$head.ClientSize.Height
            $iw=30
            $iy=[Math]::Max(5,[int](($hh-$iw)/2))
            $iconFrame.SetBounds(8,$iy,$iw,$iw)
            $countW=165
            $count.SetBounds([Math]::Max(80,$head.ClientSize.Width-$countW-10),0,$countW,$hh)
            $ttl.SetBounds(46,0,[Math]::Max(100,$head.ClientSize.Width-46-$countW-16),$hh)
        }catch{}
    }.GetNewClosure()

    $head.Add_SizeChanged($layoutHeader)

    # 검색/버튼
    $top=New-Object System.Windows.Forms.TableLayoutPanel
    $top.Dock=[System.Windows.Forms.DockStyle]::Fill
    $top.ColumnCount=10
    $top.Margin=0
    $top.Padding=New-Object System.Windows.Forms.Padding(7,5,7,5)
    $top.BackColor=C $t.Foot
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,84)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,92)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,84)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,110)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,96)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,120)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,84)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,84)))
    [void]$top.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,2)))
    $root.Controls.Add($top,0,1)

    $search=New-Object System.Windows.Forms.TextBox
    $search.Dock=[System.Windows.Forms.DockStyle]::Fill
    $search.BackColor=C $t.Button
    $search.ForeColor=C $t.Text
    $search.BorderStyle=[System.Windows.Forms.BorderStyle]::FixedSingle
    $top.Controls.Add($search,0,0)

    function Style-HistoryButton($b){
        $b.Dock=[System.Windows.Forms.DockStyle]::Fill
        $b.Margin=New-Object System.Windows.Forms.Padding(4,0,0,0)
        $b.FlatStyle=[System.Windows.Forms.FlatStyle]::Flat
        $b.UseVisualStyleBackColor=$false
        $b.BackColor=C $t.Button
        $b.ForeColor=C $t.Text
        $b.FlatAppearance.BorderColor=C $t.Border
    }

    $refresh=New-Object System.Windows.Forms.Button;$refresh.Text='새로고침';Style-HistoryButton $refresh;$top.Controls.Add($refresh,1,0)
    $recover=New-Object System.Windows.Forms.Button;$recover.Text='누락 복구';Style-HistoryButton $recover;$top.Controls.Add($recover,2,0)
    $folder=New-Object System.Windows.Forms.Button;$folder.Text='저장 폴더';Style-HistoryButton $folder;$top.Controls.Add($folder,3,0)
    $poolPreview=New-Object System.Windows.Forms.Button;$poolPreview.Text='후보 미리보기';Style-HistoryButton $poolPreview;$top.Controls.Add($poolPreview,4,0)
    $tickerWhole=New-Object System.Windows.Forms.Button;$tickerWhole.Text='브리핑 제외';Style-HistoryButton $tickerWhole;$top.Controls.Add($tickerWhole,5,0)
    $mainWhole=New-Object System.Windows.Forms.Button;$mainWhole.Text='상태판 숨김';Style-HistoryButton $mainWhole;$top.Controls.Add($mainWhole,6,0)
    $tickerParts=New-Object System.Windows.Forms.Button;$tickerParts.Text='파트 선택';Style-HistoryButton $tickerParts;$top.Controls.Add($tickerParts,7,0)
    $del=New-Object System.Windows.Forms.Button;$del.Text='선택 삭제';Style-HistoryButton $del;$top.Controls.Add($del,8,0)

    $split=New-Object System.Windows.Forms.SplitContainer
    $split.Dock=[System.Windows.Forms.DockStyle]::Fill
    $split.Orientation=[System.Windows.Forms.Orientation]::Vertical
    $split.SplitterWidth=5
    $split.BackColor=C $t.Border
    $split.Panel1.BackColor=C $t.Back
    $split.Panel2.BackColor=C $t.Back
    $root.Controls.Add($split,0,2)

    $grid=New-Object System.Windows.Forms.DataGridView
    $grid.Dock=[System.Windows.Forms.DockStyle]::Fill
    $grid.ReadOnly=$true
    $grid.AllowUserToAddRows=$false
    $grid.AllowUserToDeleteRows=$false
    $grid.AllowUserToResizeRows=$false
    $grid.RowHeadersVisible=$false
    $grid.SelectionMode=[System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect
    $grid.MultiSelect=$false
    $grid.AllowUserToOrderColumns=$true
    $grid.AutoSizeColumnsMode=[System.Windows.Forms.DataGridViewAutoSizeColumnsMode]::Fill
    $grid.BorderStyle=[System.Windows.Forms.BorderStyle]::None
    $grid.BackgroundColor=C $t.Back
    $grid.GridColor=C $t.Border
    $grid.EnableHeadersVisualStyles=$false
    $grid.ColumnHeadersDefaultCellStyle.BackColor=C $t.Head
    $grid.ColumnHeadersDefaultCellStyle.ForeColor=C $t.Text
    $grid.ColumnHeadersDefaultCellStyle.Font=Safe-Font ([string]$script:S.FontName) 9 ([System.Drawing.FontStyle]::Bold)
    $grid.ColumnHeadersHeight=32
    $grid.DefaultCellStyle.BackColor=C $t.Back
    $grid.DefaultCellStyle.ForeColor=C $t.Text
    $grid.DefaultCellStyle.SelectionBackColor=$accent
    $grid.DefaultCellStyle.SelectionForeColor=[System.Drawing.Color]::White
    $grid.RowTemplate.Height=31
    [void]$grid.Columns.Add('date','날짜')
    [void]$grid.Columns.Add('time','시간')
    [void]$grid.Columns.Add('title','제목')
    [void]$grid.Columns.Add('ticker','전광판')
    [void]$grid.Columns.Add('main','상태판')
    $grid.Columns['date'].FillWeight=18
    $grid.Columns['time'].FillWeight=18
    $grid.Columns['title'].FillWeight=100
    $grid.Columns['ticker'].FillWeight=12
    $grid.Columns['main'].FillWeight=12
    $grid.Columns['ticker'].DefaultCellStyle.Alignment=[System.Windows.Forms.DataGridViewContentAlignment]::MiddleCenter
    $grid.Columns['main'].DefaultCellStyle.Alignment=[System.Windows.Forms.DataGridViewContentAlignment]::MiddleCenter

    # Restore user-sized columns and drag order.
    try{
        $weightParts=@(([string]$historyLayout.ColumnWeights) -split ',')
        $colNames=@('date','time','title','ticker','main')
        if($weightParts.Count -eq $colNames.Count){
            for($i=0;$i -lt $colNames.Count;$i++){
                $w=0.0
                if([double]::TryParse([string]$weightParts[$i],[System.Globalization.NumberStyles]::Float,[System.Globalization.CultureInfo]::InvariantCulture,[ref]$w) -and $w -gt 0){
                    $grid.Columns[$colNames[$i]].FillWeight=[single]$w
                }
            }
        }
    }catch{}
    try{
        $order=@(([string]$historyLayout.ColumnOrder) -split ',')
        $seen=New-Object 'System.Collections.Generic.HashSet[string]'
        $display=0
        foreach($name in $order){
            $n=[string]$name
            if($grid.Columns.Contains($n) -and $seen.Add($n)){
                $grid.Columns[$n].DisplayIndex=$display
                $display++
            }
        }
    }catch{}

    $split.Panel1.Controls.Add($grid)

    $preview=New-Object System.Windows.Forms.WebBrowser
    $preview.Dock=[System.Windows.Forms.DockStyle]::Fill
    $preview.ScriptErrorsSuppressed=$true
    $preview.IsWebBrowserContextMenuEnabled=$true
    $preview.WebBrowserShortcutsEnabled=$true
    $split.Panel2.Controls.Add($preview)

    # WebBrowser can occasionally accept DocumentText before its child HWND is
    # fully ready when the dialog is opened from the ticker. Keep the requested
    # HTML and retry only while the preview is still blank.
    $previewState=[pscustomobject]@{Html='';Attempts=0}
    $previewBindTimer=New-Object System.Windows.Forms.Timer
    $previewBindTimer.Interval=160
    $previewBindTimer.Add_Tick({
        try{
            if($dlg.IsDisposed -or $preview.IsDisposed){$previewBindTimer.Stop();return}
            $hasText=$false
            try{$hasText=($null -ne $preview.Document -and $null -ne $preview.Document.Body -and -not [string]::IsNullOrWhiteSpace([string]$preview.Document.Body.InnerText))}catch{}
            if($hasText -or [string]::IsNullOrWhiteSpace([string]$previewState.Html)){
                $previewBindTimer.Stop()
                return
            }
            $previewState.Attempts=[int]$previewState.Attempts+1
            if([int]$previewState.Attempts -le 4){
                $preview.DocumentText=[string]$previewState.Html
            }else{
                $previewBindTimer.Stop()
            }
        }catch{try{$previewBindTimer.Stop()}catch{}}
    }.GetNewClosure())

    $preview.Add_Navigating({
        param($sender,$e)
        try{$dlg.Cursor=[System.Windows.Forms.Cursors]::Default}catch{}
        try{
            if($null -eq $e.Url){return}
            $u=[string]$e.Url.AbsoluteUri
            if($u -eq 'about:blank' -or $u -like 'about:blank*'){return}
            if($u -match '^https?://'){
                $e.Cancel=$true
                try{Start-Process $u}catch{}
            }
        }catch{}
    })

    $updateTickerControls={
        try{
            if($grid.SelectedRows.Count -eq 0){
                $tickerWhole.Enabled=$false
                $mainWhole.Enabled=$false
                $tickerParts.Enabled=$false
                return
            }
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){
                $tickerWhole.Enabled=$false
                $mainWhole.Enabled=$false
                $tickerParts.Enabled=$false
                return
            }
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $regular=Test-HistoryRecordRegularBriefing $o
            $manual=([string]$o.kind -eq 'manual-current')
            $tickerWhole.Enabled=$regular
            $mainWhole.Enabled=($regular -or $manual)
            $tickerParts.Enabled=$regular
            $mainExcluded=$false;try{$mainExcluded=[bool]$o.mainExcluded}catch{}
            $mainWhole.Text=if($mainExcluded){if($manual){'현재 답변 표시'}else{'상태판 표시'}}elseif($manual){'현재 답변 숨김'}else{'상태판 숨김'}
            if(-not $regular){
                $tickerWhole.Text='브리핑 제외'
                return
            }
            $excluded=$false
            try{$excluded=[bool]$o.tickerExcluded}catch{}
            $tickerWhole.Text=if($excluded){'브리핑 포함'}else{'브리핑 제외'}
        }catch{}
    }.GetNewClosure()

    $showSelected={
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $sum=@($o.summary)
            $dlg.UseWaitCursor=$false
            $dlg.Cursor=[System.Windows.Forms.Cursors]::Default
            $previewState.Html=Build-MainSummaryHtml ([string]$o.raw) ([string]$script:S.FontName) ([double]$script:S.FontSize) $t.Back $t.Text $sum $true
            $previewState.Attempts=0
            $preview.DocumentText=[string]$previewState.Html
            $previewBindTimer.Stop()
            $previewBindTimer.Start()
            & $updateTickerControls
        }catch{
            Log ("history preview render failed: "+$_.Exception.Message)
        }
    }

    $loadRows={
        try{
            $filter=[string]$search.Text
            $stats=Fill-HistoryBoardGrid $grid $filter $t
            $count.Text=($stats.DisplayedCount.ToString()+'개 표시 · 정기브리핑 '+$stats.RegularCount+'개 · 전체 '+$stats.StoredCount+'개 저장')

            if($grid.Rows.Count -gt 0){
                $grid.ClearSelection()
                $target=$null
                if(-not [string]::IsNullOrWhiteSpace($SelectPath)){
                    foreach($row in $grid.Rows){
                        try{
                            $rowPath=[IO.Path]::GetFullPath([string]$row.Tag)
                            $wanted=[IO.Path]::GetFullPath([string]$SelectPath)
                            if([string]::Equals($rowPath,$wanted,[System.StringComparison]::OrdinalIgnoreCase)){
                                $target=$row
                                break
                            }
                        }catch{}
                    }
                }
                if($null -eq $target){$target=$grid.Rows[0]}
                $target.Selected=$true
                $grid.CurrentCell=$target.Cells[0]
                & $showSelected
            }else{
                $previewState.Html='<html><meta charset="utf-8"><body style="font-family:Malgun Gothic;padding:24px;">저장된 브리핑이 없습니다.</body></html>'
                $previewState.Attempts=0
                $preview.DocumentText=[string]$previewState.Html
            }
        }catch{
            Log ("history board load failed: "+$_.Exception.Message)
        }
    }


    $grid.Add_SelectionChanged($showSelected)
    $refresh.Add_Click($loadRows)
    $poolPreview.Add_Click({
        try{
            Show-TickerPoolPreview $dlg
            & $loadRows
            & $updateTickerControls
        }catch{Log ('history candidate preview failed: '+$_.Exception.Message)}
    })
    $recover.Add_Click({
        try{
            if(-not $script:WebView2Connected){
                [System.Windows.Forms.MessageBox]::Show(
                    '노노 채팅 연결 후 사용할 수 있습니다.',
                    '누락 브리핑 복구',
                    [System.Windows.Forms.MessageBoxButtons]::OK,
                    [System.Windows.Forms.MessageBoxIcon]::Information
                ) | Out-Null
                return
            }

            $recover.Enabled=$false
            $recover.Text='복구 0/'+[int]$script:S.HistoryRecoveryCount
            $script:HistoryRecoveryCompletionCallback=$null
            $script:HistoryRecoveryProgressCallback=$null
            Stop-HistoryRecovery 'manual-restart'

            $script:HistoryRecoveryProgressCallback={
                param($seen,$target,$assistantCount,$scrolls)
                try{
                    if(-not $dlg.IsDisposed){$recover.Text=('복구 '+$seen+'/'+$target)}
                }catch{}
            }.GetNewClosure()

            $script:HistoryRecoveryCompletionCallback={
                param($reason,$seen,$target)
                try{
                    if(-not $dlg.IsDisposed){
                        $recover.Enabled=$true
                        $recover.Text='누락 복구'
                        & $loadRows
                    }
                }catch{}
            }.GetNewClosure()

            Start-HistoryRecovery
        }catch{
            $recover.Enabled=$true
            $recover.Text='누락 복구'
            Log ('history board recovery start failed: '+$_.Exception.Message)
        }
    })
    $search.Add_TextChanged($loadRows)
    $folder.Add_Click({try{Start-Process explorer.exe $HistoryDir}catch{}})
    $tickerWhole.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            if(-not (Test-HistoryRecordRegularBriefing $o)){return}
            $excluded=$false
            try{$excluded=[bool]$o.tickerExcluded}catch{}
            Set-HistoryTickerWholeExcluded $path (-not $excluded)
            Refresh-TickersAfterHistoryPreference
            & $loadRows
            & $updateTickerControls
        }catch{
            Log ("history whole ticker toggle failed: "+$_.Exception.Message)
        }
    })

    $mainWhole.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $regular=Test-HistoryRecordRegularBriefing $o
            $manual=([string]$o.kind -eq 'manual-current')
            if(-not $regular -and -not $manual){return}
            $mainExcluded=$false;try{$mainExcluded=[bool]$o.mainExcluded}catch{}
            $newHidden=(-not $mainExcluded)
            Set-HistoryMainExcluded $path $newHidden
            if($newHidden){
                Sync-MainPanelToLatestActiveBriefing
            }else{
                Show-MainPanelFromHistoryRecord $path
            }
            & $loadRows
            & $updateTickerControls
        }catch{
            Log ("history main-panel toggle failed: "+$_.Exception.Message)
        }
    })

    $tickerParts.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path) -or -not(Test-Path -LiteralPath $path)){return}
            $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            if(-not (Test-HistoryRecordRegularBriefing $o)){return}
            if(Show-HistoryTickerPartSelector $path $dlg){
                & $loadRows
                & $updateTickerControls
            }
        }catch{
            Log ("history part selector failed: "+$_.Exception.Message)
        }
    })

    $del.Add_Click({
        try{
            if($grid.SelectedRows.Count -eq 0){return}
            $path=[string]$grid.SelectedRows[0].Tag
            if([string]::IsNullOrWhiteSpace($path)){return}
            $r=[System.Windows.Forms.MessageBox]::Show('선택한 기록을 삭제할까요?','노노 모아보기',[System.Windows.Forms.MessageBoxButtons]::YesNo,[System.Windows.Forms.MessageBoxIcon]::Question)
            if($r -eq [System.Windows.Forms.DialogResult]::Yes){
                $wasCurrent=$false
                try{
                    $o=Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
                    $recordEvent='';try{$recordEvent=[string]$o.eventId}catch{}
                    $recordHash='';try{$recordHash=[string]$o.hash}catch{}
                    if([string]::IsNullOrWhiteSpace($recordHash)){$recordHash=Get-NonoHash ([string]$o.raw)}
                    $currentHash=Get-NonoHash ([string]$script:MainRawText)
                    $wasCurrent=(((-not [string]::IsNullOrWhiteSpace($recordEvent)) -and $recordEvent -eq [string]$script:MainEventId) -or ($recordHash -eq $currentHash))
                }catch{}
                Remove-Item $path -Force -ErrorAction SilentlyContinue
                $script:TickerDirty=$true
                if($wasCurrent){try{Sync-MainPanelToLatestActiveBriefing}catch{}}
                & $loadRows
                Render-BriefingTicker
            }
        }catch{}
    })

    $applySplit={
        try{
            & $layoutHeader
            $available=[Math]::Max(1,$split.ClientSize.Width-$split.SplitterWidth)
            $max=[Math]::Max(220,$available-300)
            $savedDistance=[int]$historyLayout.SplitDistance
            if($savedDistance -gt 0){
                $desired=[Math]::Max(220,[Math]::Min($max,$savedDistance))
            }else{
                $pct=[Math]::Max(22,[Math]::Min(60,[int]$script:S.HistoryBoardSplitPercent))
                $desired=[int]($available*($pct/100.0))
                $desired=[Math]::Max(220,[Math]::Min($max,$desired))
            }
            if($desired -gt 0 -and $desired -lt $available){$split.SplitterDistance=$desired}
        }catch{}
    }.GetNewClosure()

    $historyLayoutState=[pscustomobject]@{Ready=$false}
    $historyLayoutSaveTimer=New-Object System.Windows.Forms.Timer
    $historyLayoutSaveTimer.Interval=350
    $historyLayoutSaveTimer.Add_Tick({
        try{
            $historyLayoutSaveTimer.Stop()
            if([bool]$historyLayoutState.Ready){
                Save-HistoryBoardLayout $dlg $split $grid
                Save-Settings
            }
        }catch{}
    }.GetNewClosure())

    $scheduleHistoryLayoutSave={
        try{
            if(-not [bool]$historyLayoutState.Ready){return}
            $historyLayoutSaveTimer.Stop()
            $historyLayoutSaveTimer.Start()
        }catch{}
    }.GetNewClosure()

    $onHistoryShown={
        try{
            $dlg.UseWaitCursor=$false
            $dlg.Cursor=[System.Windows.Forms.Cursors]::Default
            [System.Windows.Forms.Cursor]::Current=[System.Windows.Forms.Cursors]::Default
            & $layoutHeader
            & $applySplit
            & $loadRows
            & $showSelected
            $historyLayoutState.Ready=$true
        }catch{
            Log ("history shown failed: "+$_.Exception.Message)
        }
    }.GetNewClosure()
    $dlg.Add_Shown($onHistoryShown)

    $onHistoryResize={
        try{& $layoutHeader}catch{}
    }.GetNewClosure()
    $dlg.Add_Resize($onHistoryResize)
    $dlg.Add_ResizeEnd($scheduleHistoryLayoutSave)
    $dlg.Add_Move($scheduleHistoryLayoutSave)
    $split.Add_SplitterMoved($scheduleHistoryLayoutSave)
    $grid.Add_ColumnWidthChanged($scheduleHistoryLayoutSave)
    $grid.Add_ColumnDisplayIndexChanged($scheduleHistoryLayoutSave)

    $dlg.Add_FormClosing({
        try{
            try{$previewBindTimer.Stop();$previewBindTimer.Dispose()}catch{}
            try{$historyLayoutSaveTimer.Stop();$historyLayoutSaveTimer.Dispose()}catch{}
            $script:HistoryRecoveryCompletionCallback=$null
            $script:HistoryRecoveryProgressCallback=$null
            Save-HistoryBoardLayout $dlg $split $grid
            Save-Settings
        }catch{}
    })

    & $layoutHeader

    $miniWasTop=$false
    try{
        if((Test-TickerMiniShown) -and $null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){
            $miniWasTop=[bool]$script:TickerMiniForm.TopMost
            $script:TickerMiniForm.TopMost=$false
        }
    }catch{}

    try{
        if($Form.Visible){[void]$dlg.ShowDialog($Form)}
        else{[void]$dlg.ShowDialog()}
    }finally{
        try{
            if((Test-TickerMiniShown) -and $null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){
                $script:TickerMiniForm.TopMost=$miniWasTop
                if($miniWasTop){
                    [NonoNative]::ReassertTopMostNoActivate($script:TickerMiniForm)
                }
                # Do not rebuild the HTML here. The shared requestAnimationFrame
                # engine keeps its exact in-flight position while the dialog is open.
            }
        }catch{}
    }
}


function Build-NonoDetailHtml(
    [string]$Text,[string]$FontName,[double]$FontSize,[string]$BackColor,[string]$TextColor
) {
    $font=Css-EncodeFont $FontName
    $fs=[Math]::Max(8,[Math]::Min(24,[double]$FontSize))
    $parts=New-Object System.Collections.Generic.List[string]
    $inCode=$false
    $codeLines=New-Object System.Collections.Generic.List[string]
    $nonEmptyIndex=0

    foreach($rawLine in ([string]$Text -split "`r?`n")){
        $line=[string]$rawLine
        $trim=$line.Trim()

        if($trim -eq '```'){
            if($inCode){
                $code=Html-Encode ($codeLines -join "`r`n")
                $parts.Add('<pre>' + $code + '</pre>')
                $codeLines.Clear(); $inCode=$false
            } else { $inCode=$true }
            continue
        }
        if($inCode){ $codeLines.Add($line); continue }

        if([string]::IsNullOrWhiteSpace($trim)){
            $parts.Add('<div class="gap"></div>')
            continue
        }

        if($trim -eq '자세히 보기'){
            $parts.Add('<div class="detail-separator">자세히 보기</div>')
            $nonEmptyIndex++
            continue
        }

        if($trim -match '^#{1,6}\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="section-title">' + $safe + '</div>')
            $nonEmptyIndex++
            continue
        }

        if($trim -match '^[•*-]\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="bullet"><span class="bulletmark">•</span><span>' + $safe + '</span></div>')
            $nonEmptyIndex++
            continue
        }

        if($trim -match '^>\s*(.+)$'){
            $safe=Convert-InlineNonoMarkupToHtml $Matches[1].Trim()
            $parts.Add('<div class="quote">' + $safe + '</div>')
            $nonEmptyIndex++
            continue
        }

        $safe=Convert-InlineNonoMarkupToHtml $trim
        $cls = if($nonEmptyIndex -lt 5){ 'summary' } else { 'paragraph' }
        $parts.Add('<div class="' + $cls + '">' + $safe + '</div>')
        $nonEmptyIndex++
    }

    if($inCode -and $codeLines.Count -gt 0){
        $code=Html-Encode ($codeLines -join "`r`n")
        $parts.Add('<pre>' + $code + '</pre>')
    }

    $body=$parts -join "`r`n"
    return @"
<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="X-UA-Compatible" content="IE=edge">
<style>
html,body{margin:0;padding:0;width:100%;height:100%;background:$BackColor;color:$TextColor;overflow:hidden;}
body{font-family:'$font','Segoe UI Emoji','Segoe UI Symbol','Malgun Gothic',sans-serif;font-size:${fs}pt;}
#viewport{box-sizing:border-box;width:100%;height:100%;padding:8px 12px 14px 12px;overflow-y:auto;overflow-x:hidden;word-wrap:break-word;}
.summary{font-weight:600;line-height:1.55em;margin:0 0 5px 0;}
.detail-separator{font-weight:700;font-size:1.06em;line-height:1.5em;margin:14px 0 8px 0;padding-top:8px;border-top:1px solid #E1E4E8;}.section-title{font-weight:700;font-size:1.08em;line-height:1.5em;margin:13px 0 5px 0;padding-top:2px;}
.paragraph{line-height:1.58em;margin:0 0 8px 0;}
.bullet{display:flex;gap:7px;line-height:1.55em;margin:0 0 5px 0;}
.bulletmark{flex:0 0 auto;font-weight:700;}
.quote{border-left:3px solid #D8DCE4;padding:3px 0 3px 9px;margin:5px 0 8px 0;color:#555B66;line-height:1.55em;}
.gap{height:5px;}
pre{white-space:pre-wrap;background:#F5F6F8;border:1px solid #E3E5E9;padding:8px 10px;margin:6px 0 10px 0;font-family:Consolas,'Malgun Gothic',monospace;line-height:1.45em;}
strong{font-weight:700;} em{font-style:italic;} a{color:#1565C0;text-decoration:underline;text-underline-offset:2px;} a:hover{color:#0D47A1;}
</style></head><body><div id="viewport">$body</div></body></html>
"@
}

function Set-NonoDetailHtml(
    [System.Windows.Forms.WebBrowser]$Browser,[string]$Text,[string]$FontName,[double]$FontSize,[string]$BackColor,[string]$TextColor
) {
    try {
        if($null -eq $Browser -or $Browser.IsDisposed){ return }
        $Browser.DocumentText=Build-NonoDetailHtml $Text $FontName $FontSize $BackColor $TextColor
    } catch { Log ('detail structured render failed: ' + $_.Exception.Message) }
}

$script:MainRawText = '아직 동기화된 노노 답변이 없습니다.'
$script:MainSummaryLines = @()
$script:MainMessageId = ''
$script:MainConversationId = ''
$script:MainMessageTimestamp = ''
$script:MainEventId = ''


# Root layout
$Root = New-Object System.Windows.Forms.TableLayoutPanel
$Root.Dock = [System.Windows.Forms.DockStyle]::Fill
$Root.RowCount = 5
$Root.ColumnCount = 1
$Root.Margin = 0
$Root.Padding = New-Object System.Windows.Forms.Padding(1)
$HeaderRow = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,48)
$TickerTopRow = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,31)
$BodyRow   = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)
$TickerBottomRow = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,0)
$FooterRow = New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,56)
[void]$Root.RowStyles.Add($HeaderRow)
[void]$Root.RowStyles.Add($TickerTopRow)
[void]$Root.RowStyles.Add($BodyRow)
[void]$Root.RowStyles.Add($TickerBottomRow)
[void]$Root.RowStyles.Add($FooterRow)
$Form.Controls.Add($Root)

# Header — explicit responsive layout.
$Header = New-Object System.Windows.Forms.Panel
$Header.Dock = [System.Windows.Forms.DockStyle]::Fill
$Header.Margin = 0
$Header.Padding = 0
$Root.Controls.Add($Header,0,0)

$Dot = New-Object System.Windows.Forms.Panel
$Dot.Padding = New-Object System.Windows.Forms.Padding(2)
$Header.Controls.Add($Dot)

$DotImage = New-Object System.Windows.Forms.PictureBox
$DotImage.Dock = [System.Windows.Forms.DockStyle]::Fill
$DotImage.Margin = 0
$DotImage.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
$mainNonoImage=Load-ImageUnlocked (Join-Path $PSScriptRoot 'nono.png')
if($null -ne $mainNonoImage){
    try { $DotImage.Image=New-Object System.Drawing.Bitmap($mainNonoImage,30,30) }
    catch { $DotImage.Image=$mainNonoImage }
}
$Dot.Controls.Add($DotImage)

$Title = New-Object System.Windows.Forms.Label
$Title.Text = '노노 개인 상태판'
$Title.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$Title.AutoEllipsis = $true
$Header.Controls.Add($Title)

$Sync = New-Object System.Windows.Forms.Label
$Sync.Text = 'WebView2 준비 중'
$Sync.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
$Sync.AutoEllipsis = $true
$Header.Controls.Add($Sync)

$TopBtn = New-Object System.Windows.Forms.Button
$TopBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$TopBtn.Margin = 0
$TopBtn.Text = if($Form.TopMost){'항상 위'}else{'일반'}
$Header.Controls.Add($TopBtn)

$CfgBtn = New-Object System.Windows.Forms.Button
$CfgBtn.Text = '⚙'
$CfgBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$CfgBtn.Margin = 0
$Header.Controls.Add($CfgBtn)

$CloseBtn = New-Object System.Windows.Forms.Button
$CloseBtn.Text = '×'
$CloseBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$CloseBtn.Margin = 0
$Header.Controls.Add($CloseBtn)

# Briefing ticker — recent regular briefing summary parts.
$TickerHost=New-Object System.Windows.Forms.Panel
$TickerHost.Dock=[System.Windows.Forms.DockStyle]::Fill
$TickerHost.Margin=0
$TickerHost.Padding=0
$Root.Controls.Add($TickerHost,0,1)

$TickerBrowser=New-Object System.Windows.Forms.WebBrowser
Initialize-TickerWebBrowser $TickerBrowser
$TickerHost.Controls.Add($TickerBrowser)

# Body - HTML renderer so original emoji such as 🎮 📈 ⚽ 🐶 remain visible.
$Body = New-Object System.Windows.Forms.WebBrowser
$Body.Dock = [System.Windows.Forms.DockStyle]::Fill
$Body.Margin = New-Object System.Windows.Forms.Padding(10,2,10,2)
$Body.ScriptErrorsSuppressed = $true
$Body.IsWebBrowserContextMenuEnabled = $true
$Body.WebBrowserShortcutsEnabled = $true
$Body.AllowWebBrowserDrop = $false
$Root.Controls.Add($Body,0,2)


# Load the separately cached five-line summary first.
try {
    if(Test-Path $WebView2SummaryPath){
        $cachedSummaryJson=Get-Content $WebView2SummaryPath -Raw -Encoding UTF8
        if(-not [string]::IsNullOrWhiteSpace($cachedSummaryJson)){
            $cachedSummaryObj=$cachedSummaryJson | ConvertFrom-Json
            $script:MainSummaryLines=@(Normalize-SummaryLines @($cachedSummaryObj))
            Log ("cached summary loaded summaryCount=" + $script:MainSummaryLines.Count)
        }
    }
} catch {
    $script:MainSummaryLines=@()
    Log ("cached summary load failed: " + $_.Exception.Message)
}

# Populate the main status panel immediately from the last successful
# WebView2 extraction. This avoids an empty panel while ChatGPT reloads.
try {
    if(Test-Path $WebView2LatestPath){
        $cachedRaw=Get-Content $WebView2LatestPath -Raw -Encoding UTF8
        if(-not [string]::IsNullOrWhiteSpace([string]$cachedRaw)){
            Accept-NonoRaw ([string]$cachedRaw) ([string]$script:S.NonoUrl) $false 'WebView2-cache' $script:MainSummaryLines $false
            $script:WebView2BaselineReady=$false
            Log ("cached WebView2 answer loaded length=" + ([string]$cachedRaw).Length)
        }
    }
} catch {
    Log ("cached WebView2 answer load failed: " + $_.Exception.Message)
}



# Footer responsive table
$Footer = New-Object System.Windows.Forms.TableLayoutPanel
$Footer.Dock = [System.Windows.Forms.DockStyle]::Fill
$Footer.RowCount = 1
$Footer.ColumnCount = 4
$Footer.Margin = 0
$Footer.Padding = New-Object System.Windows.Forms.Padding(10,9,8,9)
$ColOpen = New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,92)
$ColHistory = New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,92)
$ColHide = New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,82)
$ColHint = New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)
[void]$Footer.ColumnStyles.Add($ColOpen)
[void]$Footer.ColumnStyles.Add($ColHistory)
[void]$Footer.ColumnStyles.Add($ColHide)
[void]$Footer.ColumnStyles.Add($ColHint)
$Root.Controls.Add($Footer,0,4)

$Open = New-Object System.Windows.Forms.Button
$Open.Text = '노노 열기'
$Open.Dock = [System.Windows.Forms.DockStyle]::Fill
$Open.Margin = New-Object System.Windows.Forms.Padding(0,0,6,0)
$Open.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$Footer.Controls.Add($Open,0,0)

$HistoryBtn = New-Object System.Windows.Forms.Button
$HistoryBtn.Text = '모아보기'
$HistoryBtn.Dock = [System.Windows.Forms.DockStyle]::Fill
$HistoryBtn.Margin = New-Object System.Windows.Forms.Padding(0,0,6,0)
$HistoryBtn.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$Footer.Controls.Add($HistoryBtn,1,0)

$Hide = New-Object System.Windows.Forms.Button
$Hide.Text = '트레이로'
$Hide.Dock = [System.Windows.Forms.DockStyle]::Fill
$Hide.Margin = New-Object System.Windows.Forms.Padding(0,0,8,0)
$Hide.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$Footer.Controls.Add($Hide,2,0)

$Hint = New-Object System.Windows.Forms.Label
$Hint.Text = '최신 노노 답변 상단 5줄 요약'
$Hint.Dock = [System.Windows.Forms.DockStyle]::Fill
$Hint.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
$Hint.AutoEllipsis = $true
$Footer.Controls.Add($Hint,3,0)


# Explicit resize hit-zones for the MAIN black widget.
# Borderless WinForms child controls can otherwise swallow edge hit testing.
$MainResizeThickness = 8

$MainResizeMouseDown = {
    param($sender,$e)
    if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){
        try { [NonoNative]::BeginResize($Form,[int]$sender.Tag) }
        catch { Log ("main resize failed: " + $_.Exception.Message) }
    }
}

function New-MainResizeZone([int]$Hit,[System.Windows.Forms.Cursor]$Cursor) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Tag = $Hit
    $p.Cursor = $Cursor
    $p.TabStop = $false
    $p.BackColor = $Form.BackColor
    $p.Add_MouseDown($MainResizeMouseDown)
    $Form.Controls.Add($p)
    $p.BringToFront()
    return $p
}

$MRLeft        = New-MainResizeZone 10 ([System.Windows.Forms.Cursors]::SizeWE)
$MRRight       = New-MainResizeZone 11 ([System.Windows.Forms.Cursors]::SizeWE)
$MRTop         = New-MainResizeZone 12 ([System.Windows.Forms.Cursors]::SizeNS)
$MRTopLeft     = New-MainResizeZone 13 ([System.Windows.Forms.Cursors]::SizeNWSE)
$MRTopRight    = New-MainResizeZone 14 ([System.Windows.Forms.Cursors]::SizeNESW)
$MRBottom      = New-MainResizeZone 15 ([System.Windows.Forms.Cursors]::SizeNS)
$MRBottomLeft  = New-MainResizeZone 16 ([System.Windows.Forms.Cursors]::SizeNESW)
$MRBottomRight = New-MainResizeZone 17 ([System.Windows.Forms.Cursors]::SizeNWSE)
$MainResizeZones = @($MRLeft,$MRRight,$MRTop,$MRTopLeft,$MRTopRight,$MRBottom,$MRBottomLeft,$MRBottomRight)

function Layout-MainResizeZones {
    $t = [int]$MainResizeThickness
    $cw = [int]$Form.ClientSize.Width
    $ch = [int]$Form.ClientSize.Height
    if($cw -le ($t*2) -or $ch -le ($t*2)){ return }

    $MRTopLeft.SetBounds(0,0,$t,$t)
    $MRTopRight.SetBounds(($cw-$t),0,$t,$t)
    $MRBottomLeft.SetBounds(0,($ch-$t),$t,$t)
    $MRBottomRight.SetBounds(($cw-$t),($ch-$t),$t,$t)

    $MRTop.SetBounds($t,0,($cw-($t*2)),$t)
    $MRBottom.SetBounds($t,($ch-$t),($cw-($t*2)),$t)
    $MRLeft.SetBounds(0,$t,$t,($ch-($t*2)))
    $MRRight.SetBounds(($cw-$t),$t,$t,($ch-($t*2)))

    foreach($zone in $MainResizeZones){ $zone.BringToFront() }
}


# Tray
$Tray = New-Object System.Windows.Forms.NotifyIcon
$TrayIconPath = Join-Path $PSScriptRoot 'nono.ico'
if(Test-Path $TrayIconPath){
    try {
        $script:TrayIconObject = New-Object System.Drawing.Icon($TrayIconPath)
        $Tray.Icon = $script:TrayIconObject
    }
    catch {
        $script:TrayIconObject = [System.Drawing.SystemIcons]::Application
        $Tray.Icon = $script:TrayIconObject
    }
} else {
    $script:TrayIconObject = [System.Drawing.SystemIcons]::Application
    $Tray.Icon = $script:TrayIconObject
}
$Tray.Text = '노노 상태판'
$Tray.Visible = $true

$TrayMenu = New-Object System.Windows.Forms.ContextMenuStrip
$MenuToggle = $TrayMenu.Items.Add('상태판 열기 / 숨기기')
$MenuOpen = $TrayMenu.Items.Add('노노 내부 브라우저 열기')
$MenuTop = $TrayMenu.Items.Add('항상 위 켜기 / 끄기')
$MenuCfg = $TrayMenu.Items.Add('디자인 설정')
$MenuRead = $TrayMenu.Items.Add('최신 답변 다시 읽기')
$MenuHistory = $TrayMenu.Items.Add('브리핑 모아보기')
$MenuTickerOnly = $TrayMenu.Items.Add('전광판만 표시 / 숨기기')
$MenuOffice = $TrayMenu.Items.Add('어제 테스트판 로그인')
[void]$TrayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$MenuDiag = $TrayMenu.Items.Add('진단 상태')
$MenuPool = $TrayMenu.Items.Add('전광판 후보 미리보기')
$MenuUpdate = New-Object System.Windows.Forms.ToolStripMenuItem
$MenuUpdate.Text='업데이트'
$MenuUpdateCheck=$MenuUpdate.DropDownItems.Add('업데이트 확인')
$MenuUpdateAuto=$MenuUpdate.DropDownItems.Add('자동 확인 사용')
$MenuUpdateAuto.CheckOnClick=$true
$MenuUpdateAuto.Checked=[bool]$script:S.AutoUpdateCheck
$MenuUpdateServer=$MenuUpdate.DropDownItems.Add('업데이트 서버 설정')
[void]$TrayMenu.Items.Add($MenuUpdate)
[void]$TrayMenu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
$MenuExit = $TrayMenu.Items.Add('종료')
$Tray.ContextMenuStrip = $TrayMenu


function Save-Settings {
    try {
        [ordered]@{
            TopMost=$Form.TopMost
            X=$Form.Left
            Y=$Form.Top
            Width=$Form.ClientSize.Width
            Height=$Form.ClientSize.Height
            NonoUrl=$script:S.NonoUrl
            Opacity=[int][Math]::Round($Form.Opacity*100)
            Theme=$script:S.Theme
            AccentColor=[string]$script:S.AccentColor
            FontName=$script:S.FontName
            FontSize=$script:S.FontSize
            DetailPopupEnabled=[bool]$script:S.DetailPopupEnabled
            DetailAutoCloseSeconds=[int]$script:S.DetailAutoCloseSeconds
            DetailCloseEffect=[string]$script:S.DetailCloseEffect
            DetailFontName=[string]$script:S.DetailFontName
            DetailFontSize=[double]$script:S.DetailFontSize
            DetailPopupWidth=[int]$script:S.DetailPopupWidth
            DetailPopupHeight=[int]$script:S.DetailPopupHeight
            DetailCompactEnabled=[bool]$script:S.DetailCompactEnabled
            NotificationSoundEnabled=[bool]$script:S.NotificationSoundEnabled
            NotificationSoundType=[string]$script:S.NotificationSoundType
            SymbolCompatibilityEnabled=[bool]$script:S.SymbolCompatibilityEnabled
            KeywordFilterEnabled=[bool]$script:S.KeywordFilterEnabled
            AlertKeywords=[string]$script:S.AlertKeywords
            HistoryEnabled=[bool]$script:S.HistoryEnabled
            TickerEnabled=[bool]$script:S.TickerEnabled
            TickerPosition=[string]$script:S.TickerPosition
            TickerEffect=[string]$script:S.TickerEffect
            TickerIntervalSeconds=[int]$script:S.TickerIntervalSeconds
            TickerSourceMode=[string]$script:S.TickerSourceMode
            TickerBriefingCount=[int]$script:S.TickerBriefingCount
            TickerFontSize=[double]$script:S.TickerFontSize
            TickerBold=[bool]$script:S.TickerBold
            TickerSpeed=[string]$script:S.TickerSpeed
            TickerRepeatCount=[int]$script:S.TickerRepeatCount
            TickerHoldSeconds=[int]$script:S.TickerHoldSeconds
            TickerOrderMode=[string]$script:S.TickerOrderMode
            TickerPauseOnHover=[bool]$script:S.TickerPauseOnHover
            HistoryRecoveryCount=[int]$script:S.HistoryRecoveryCount
            HistoryAutoDeleteEnabled=[bool]$script:S.HistoryAutoDeleteEnabled
            HistoryAutoDeleteValue=[int]$script:S.HistoryAutoDeleteValue
            HistoryAutoDeleteUnit=[string]$script:S.HistoryAutoDeleteUnit
            TrayTickerEnabled=[bool]$script:S.TrayTickerEnabled
            TrayTickerMode=[string]$script:S.TrayTickerMode
            TrayTickerDocked=[bool]$script:S.TrayTickerDocked
            TrayTickerWidth=[int]$script:S.TrayTickerWidth
            TrayTickerHeight=[int]$script:S.TrayTickerHeight
            TrayTickerOpacity=[int]$script:S.TrayTickerOpacity
            TrayTickerTopMost=[bool]$script:S.TrayTickerTopMost
            TrayTickerX=[int]$script:S.TrayTickerX
            TrayTickerY=[int]$script:S.TrayTickerY
            TrayTickerTaskbarAlign=[string]$script:S.TrayTickerTaskbarAlign
            HistoryBoardWidth=[int]$script:S.HistoryBoardWidth
            HistoryBoardHeight=[int]$script:S.HistoryBoardHeight
            HistoryBoardX=[int]$script:S.HistoryBoardX
            HistoryBoardY=[int]$script:S.HistoryBoardY
            HistoryBoardSplitPercent=[int]$script:S.HistoryBoardSplitPercent
            HistoryBoardSplitDistance=[int]$script:S.HistoryBoardSplitDistance
            HistoryBoardMaximized=[bool]$script:S.HistoryBoardMaximized
            HistoryBoardColumnWeights=[string]$script:S.HistoryBoardColumnWeights
            HistoryBoardColumnOrder=[string]$script:S.HistoryBoardColumnOrder
            TrayTickerRightMargin=[int]$script:S.TrayTickerRightMargin
            UpdateManifestUrl=[string]$script:S.UpdateManifestUrl
            AutoUpdateCheck=[bool]$script:S.AutoUpdateCheck
            UpdateCheckHours=[int]$script:S.UpdateCheckHours
        } | ConvertTo-Json | Set-Content -Path $SettingsPath -Encoding UTF8
    } catch { Log ("settings save failed: " + $_.Exception.Message) }
}


function Schedule-SettingsSave([int]$DelayMs=700){
    try{
        if($null -ne $script:SettingsSaveTimer){
            $script:SettingsSaveTimer.Stop()
            $script:SettingsSaveTimer.Dispose()
            $script:SettingsSaveTimer=$null
        }
        $timer=New-Object System.Windows.Forms.Timer
        $timer.Interval=[Math]::Max(150,$DelayMs)
        $script:SettingsSaveTimer=$timer
        $timer.Add_Tick({
            try{
                $script:SettingsSaveTimer.Stop()
                $script:SettingsSaveTimer.Dispose()
                $script:SettingsSaveTimer=$null
                Save-Settings
            }catch{}
        })
        $timer.Start()
    }catch{}
}

function Format-NonoDiagTime([datetime]$Value){
    if($Value -eq [datetime]::MinValue){ return '-' }
    return $Value.ToString('yyyy-MM-dd HH:mm:ss')
}

function Get-TickerPoolManageRows {
    $rows=New-Object System.Collections.Generic.List[object]
    try{
        # Active pool is calculated by exactly the same functions as playback.
        $activeRecords=@(Get-TickerBriefingRecords $false)
        $selected=@(Select-TickerBriefingWindow $activeRecords)

        $rankByPath=@{}
        for($i=0;$i -lt $selected.Count;$i++){
            $rankByPath[[string]$selected[$i].Path]=($i+1)
        }

        # Keep whole-excluded briefings visible as context so the user can see
        # "제외" and re-include them, but they do not consume a recent-N rank.
        $allRecords=@(Get-TickerBriefingRecords $true)
        if([string]$script:S.TickerSourceMode -eq 'Today'){
            $today=(Get-Date).Date
            $context=@($allRecords | Where-Object {$_.CapturedAt.Date -eq $today})
        }else{
            $n=[Math]::Max(1,[Math]::Min(20,[int]$script:S.TickerBriefingCount))
            if($selected.Count -ge $n -and $selected.Count -gt 0){
                $cutoff=[datetime]$selected[$selected.Count-1].CapturedAt
                $context=@($allRecords | Where-Object {$_.CapturedAt -ge $cutoff})
            }else{
                $context=@($allRecords)
            }
        }

        # Active recent-N briefings stay on top; whole-excluded briefings are
        # kept for easy re-inclusion but grouped at the bottom.
        $activeContext=@($context | Where-Object {-not [bool]$_.WholeExcluded} | Sort-Object @{Expression={if($rankByPath.ContainsKey([string]$_.Path)){[int]$rankByPath[[string]$_.Path]}else{9999}};Ascending=$true}, @{Expression={[datetime]$_.CapturedAt};Descending=$true})
        $excludedContext=@($context | Where-Object {[bool]$_.WholeExcluded} | Sort-Object CapturedAt -Descending)
        $context=@($activeContext + $excludedContext)

        foreach($rec in $context){
            $path=[string]$rec.Path
            $inPool=$rankByPath.ContainsKey($path)
            $rankText=if($inPool){('#'+[int]$rankByPath[$path])}elseif([bool]$rec.WholeExcluded){'제외'}else{'대기'}
            $parts=@($rec.Lines)
            for($i=0;$i -lt $parts.Count -and $i -lt 7;$i++){
                $partNo=$i+1
                $rows.Add([pscustomobject]@{
                    Enabled=($inPool -and -not [bool]$rec.WholeExcluded -and -not(@($rec.ExcludedParts) -contains $partNo))
                    WindowRank=$rankText
                    InPool=[bool]$inPool
                    WholeExcluded=[bool]$rec.WholeExcluded
                    Path=$path
                    CapturedAt=[datetime]$rec.CapturedAt
                    PartIndex=$partNo
                    Text=[string]$parts[$i]
                })
            }
        }
    }catch{Log ('ticker pool management rows failed: '+$_.Exception.Message)}
    return @($rows.ToArray())
}


function Show-TickerPoolPreview($Owner=$null) {
    try{
        $rows=@(Get-TickerPoolManageRows)
        $f=New-Object System.Windows.Forms.Form
        $f.Text='노노 전광판 후보 관리'
        $f.Font=Safe-Font 'Malgun Gothic' 9
        $f.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterParent
        $f.ClientSize=New-Object System.Drawing.Size(980,560)
        $f.MinimumSize=New-Object System.Drawing.Size(760,430)

        $root=New-Object System.Windows.Forms.TableLayoutPanel
        $root.Dock=[System.Windows.Forms.DockStyle]::Fill;$root.RowCount=3;$root.ColumnCount=1;$root.Padding=New-Object System.Windows.Forms.Padding(8)
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,34)))
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
        $f.Controls.Add($root)

        $mode=if([string]$script:S.TickerSourceMode -eq 'Today'){'오늘 브리핑'}else{"최근 $([int]$script:S.TickerBriefingCount)회"}
        $activePaths=@($rows | Where-Object {$_.InPool} | Select-Object -ExpandProperty Path -Unique)
        $excludedPaths=@($rows | Where-Object {$_.WholeExcluded} | Select-Object -ExpandProperty Path -Unique)
        $playParts=@($rows | Where-Object {$_.Enabled}).Count
        $info=New-Object System.Windows.Forms.Label
        $info.Text=("$mode · 실제 브리핑 "+$activePaths.Count+"개 · 재생 파트 "+$playParts+"개 · 제외 브리핑 "+$excludedPaths.Count+"개")
        $info.Dock=[System.Windows.Forms.DockStyle]::Fill;$info.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
        $root.Controls.Add($info,0,0)

        $grid=New-Object System.Windows.Forms.DataGridView
        $grid.Dock=[System.Windows.Forms.DockStyle]::Fill;$grid.AllowUserToAddRows=$false;$grid.AllowUserToDeleteRows=$false;$grid.RowHeadersVisible=$false
        $grid.SelectionMode=[System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect;$grid.MultiSelect=$false;$grid.AutoSizeColumnsMode=[System.Windows.Forms.DataGridViewAutoSizeColumnsMode]::Fill
        $check=New-Object System.Windows.Forms.DataGridViewCheckBoxColumn;$check.Name='enabled';$check.HeaderText='재생';$check.FillWeight=11;[void]$grid.Columns.Add($check)
        [void]$grid.Columns.Add('rank','순번');$grid.Columns['rank'].FillWeight=14
        [void]$grid.Columns.Add('time','시간');$grid.Columns['time'].FillWeight=22
        [void]$grid.Columns.Add('part','파트');$grid.Columns['part'].FillWeight=12
        [void]$grid.Columns.Add('text','내용');$grid.Columns['text'].FillWeight=120
        foreach($r in $rows){
            $n=$grid.Rows.Add([bool]$r.Enabled,[string]$r.WindowRank,([datetime]$r.CapturedAt).ToString('MM-dd HH:mm'),('P'+[int]$r.PartIndex),[string]$r.Text)
            $grid.Rows[$n].Tag=$r
            if([bool]$r.WholeExcluded){$grid.Rows[$n].DefaultCellStyle.ForeColor=[System.Drawing.Color]::DimGray}
        }
        $root.Controls.Add($grid,0,1)

        $bar=New-Object System.Windows.Forms.FlowLayoutPanel
        $bar.Dock=[System.Windows.Forms.DockStyle]::Fill;$bar.FlowDirection=[System.Windows.Forms.FlowDirection]::RightToLeft;$bar.WrapContents=$false
        $apply=New-Object System.Windows.Forms.Button;$apply.Text='적용';$apply.Width=90;$apply.Height=30
        $cancel=New-Object System.Windows.Forms.Button;$cancel.Text='취소';$cancel.Width=90;$cancel.Height=30
        $allOn=New-Object System.Windows.Forms.Button;$allOn.Text='모두 선택';$allOn.Width=90;$allOn.Height=30
        $allOff=New-Object System.Windows.Forms.Button;$allOff.Text='모두 제외';$allOff.Width=90;$allOff.Height=30
        $briefToggle=New-Object System.Windows.Forms.Button;$briefToggle.Text='선택 브리핑 반전';$briefToggle.Width=120;$briefToggle.Height=30
        foreach($b in @($apply,$cancel,$allOn,$allOff,$briefToggle)){[void]$bar.Controls.Add($b)}
        $root.Controls.Add($bar,0,2)
        $allOn.Add_Click({foreach($row in $grid.Rows){$row.Cells['enabled'].Value=$true}})
        $allOff.Add_Click({foreach($row in $grid.Rows){$row.Cells['enabled'].Value=$false}})
        $briefToggle.Add_Click({
            if($grid.SelectedRows.Count -eq 0){return}
            $sel=$grid.SelectedRows[0].Tag
            foreach($row in $grid.Rows){
                if([string]$row.Tag.Path -eq [string]$sel.Path){
                    $row.Cells['enabled'].Value=(-not [bool]$row.Cells['enabled'].Value)
                }
            }
        })
        $cancel.Add_Click({$f.DialogResult=[System.Windows.Forms.DialogResult]::Cancel;$f.Close()})
        $apply.Add_Click({
            try{
                try{$grid.EndEdit()}catch{}
                $byPath=@{}
                foreach($row in $grid.Rows){
                    $r=$row.Tag;$path=[string]$r.Path
                    if(-not $byPath.ContainsKey($path)){$byPath[$path]=New-Object System.Collections.Generic.List[object]}
                    $byPath[$path].Add([pscustomobject]@{Part=[int]$r.PartIndex;Enabled=[bool]$row.Cells['enabled'].Value})
                }
                foreach($path in $byPath.Keys){
                    $vals=@($byPath[$path].ToArray())
                    $enabled=@($vals | Where-Object {$_.Enabled})
                    if($enabled.Count -eq 0){
                        Set-HistoryTickerWholeExcluded $path $true
                        Set-HistoryTickerExcludedParts $path @()
                    }else{
                        Set-HistoryTickerWholeExcluded $path $false
                        $ex=@($vals | Where-Object {-not $_.Enabled} | ForEach-Object {[int]$_.Part})
                        Set-HistoryTickerExcludedParts $path $ex
                    }
                }
                Refresh-TickersAfterHistoryPreference
                $f.DialogResult=[System.Windows.Forms.DialogResult]::OK;$f.Close()
            }catch{[System.Windows.Forms.MessageBox]::Show('후보 적용 실패: '+$_.Exception.Message,'노노 전광판')|Out-Null}
        })
        if($null -ne $Owner -and -not $Owner.IsDisposed){[void]$f.ShowDialog($Owner)}
        else{[void]$f.ShowDialog($Form)}
    }catch{Log ('ticker preview failed: '+$_.Exception.ToString())}
}


function Show-NonoDiagnostics {
    try{
        $f=New-Object System.Windows.Forms.Form
        $f.Text='노노 진단 상태'
        $f.Font=Safe-Font 'Malgun Gothic' 9
        $f.StartPosition=[System.Windows.Forms.FormStartPosition]::CenterParent
        $f.ClientSize=New-Object System.Drawing.Size(760,640)
        $box=New-Object System.Windows.Forms.TextBox
        $box.Multiline=$true;$box.ReadOnly=$true;$box.ScrollBars=[System.Windows.Forms.ScrollBars]::Vertical;$box.Dock=[System.Windows.Forms.DockStyle]::Fill
        $refresh=New-Object System.Windows.Forms.Button;$refresh.Text='새로고침';$refresh.Dock=[System.Windows.Forms.DockStyle]::Bottom;$refresh.Height=36
        $fill={
            $historyCount=0;try{$historyCount=@(Get-ChildItem $HistoryDir -Filter '*.json' -File -ErrorAction SilentlyContinue).Count}catch{}
            $tickerCount=0;try{$tickerCount=@(Get-BriefingTickerItems).Count}catch{}
            $miniVisible=$false;try{$miniVisible=(Test-TickerMiniShown)}catch{}
            $miniState='';try{$miniState=[NonoNative]::DescribeFormState($script:TickerMiniForm)}catch{$miniState='state-error: '+$_.Exception.Message}
            $miniPlayback='browser=missing'
            try{
                if($null -ne $script:TickerMiniBrowser -and -not $script:TickerMiniBrowser.IsDisposed){
                    $miniPlayback=('browser=ready document='+($null -ne $script:TickerMiniBrowser.Document)+' items='+@($script:TickerItems).Count+' index='+$script:TickerIndex)
                }
            }catch{$miniPlayback='browser=error '+$_.Exception.Message}
            $recentMini=''
            try{
                $recentMini=@(Get-Content $LogPath -Tail 120 -Encoding UTF8 -ErrorAction SilentlyContinue |
                    Where-Object {$_ -match 'mini ticker'} |
                    Select-Object -Last 12) -join "`r`n"
            }catch{}
            if([string]::IsNullOrWhiteSpace($recentMini)){$recentMini='(기록 없음)'}
            $box.Text=@"
노노 위젯 v$($script:AppVersion) 진단

연결
- WebView2 준비: $($script:WebView2Ready)
- WebView2 연결: $($script:WebView2Connected)
- Observer 설치: $($script:WebViewObserverInstalled)
- 마지막 답변 감지: $(Format-NonoDiagTime $script:WebViewLastObserverAt)`r`n- Observer heartbeat: $(Format-NonoDiagTime $script:WebViewObserverHeartbeatAt)
- Watchdog 실패 횟수: $($script:WebViewWatchdogFailures)

수집/알림
- 마지막 새 답변 수신: $(Format-NonoDiagTime $script:LastAcceptedAt)
- 마지막 히스토리 저장: $(Format-NonoDiagTime $script:LastBriefingSavedAt)
- 마지막 알림: $(Format-NonoDiagTime $script:LastNotificationAt)
- 마지막 알림 결과: $($script:LastNotificationResult)
- 메인 상태판 표시: $($Form.Visible)
- 플로팅 표시: $miniVisible
- 플로팅 상태: $($script:TickerMiniState)
- 도킹 모드: $(if($script:TickerMiniState -eq 'Docked'){'작업표시줄 인접 top-level'}else{'일반 top-level'})
- 마지막 Show 이유: $($script:TickerMiniLastShowReason)
- 마지막 Hide 사유: $($script:TickerMiniLastHideReason)
- 마지막 Move: $($script:TickerMiniLastMove)
- 마지막 Resize: $($script:TickerMiniLastResize)
- 마지막 Dock: $($script:TickerMiniLastDock)
- 마지막 Undock: $($script:TickerMiniLastUndock)
- 마지막 오류: $($script:TickerMiniLastError)
- 복구 횟수: $($script:TickerMiniRecoveryCount)
- 상태 변화 횟수: $($script:TickerMiniStateTransitions)
- Native 상태: $miniState
- 재생 엔진: $miniPlayback

최근 플로팅 이벤트
$recentMini

전광판/기록
- 저장 파일: $historyCount 개
- 현재 전광판 후보: $tickerCount 파트
- 최근 범위: $([int]$script:S.TickerBriefingCount)회
- 재생 순서: $([string]$script:S.TickerOrderMode)
- 속도: $([string]$script:S.TickerSpeed)

파일
- 설정: $SettingsPath
- 로그: $LogPath
"@
        }
        $refresh.Add_Click($fill)
        $f.Controls.Add($box);$f.Controls.Add($refresh)
        & $fill
        [void]$f.ShowDialog($Form)
    }catch{Log ('diagnostics failed: '+$_.Exception.ToString())}
}

function Convert-NonoVersion([string]$Value){
    $v=([string]$Value).Trim()
    $v=$v -replace '^[vV]',''
    $v=$v -replace '[^0-9\.].*$',''
    try{return [version]$v}catch{return [version]'0.0.0'}
}

function Get-NonoUpdateManifestUrl {
    $u=[string]$script:S.UpdateManifestUrl
    if(-not [string]::IsNullOrWhiteSpace($u)){return $u.Trim()}
    $file=Join-Path $AppDir 'update_manifest_url.txt'
    if(Test-Path $file){
        try{$u=(Get-Content $file -Raw -Encoding UTF8).Trim()}catch{}
    }
    return [string]$u
}

function Set-NonoUpdateServer {
    $current=Get-NonoUpdateManifestUrl
    $value=[Microsoft.VisualBasic.Interaction]::InputBox(
        '보조 latest.json 주소입니다. 평소에는 GitHub 최신 Release를 직접 확인하며, API 실패 시에만 이 주소를 사용합니다.',
        '노노 업데이트 서버',
        $current
    )
    if([string]::IsNullOrWhiteSpace($value)){return}
    $script:S.UpdateManifestUrl=$value.Trim()
    Save-Settings
    [System.Windows.Forms.MessageBox]::Show('보조 업데이트 서버 주소를 저장했습니다.','노노 업데이트')|Out-Null
}

function Get-NonoLatestReleaseInfo {
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
    $api='https://api.github.com/repos/ngh0703-gif/Nono-Widget-Updates/releases/latest'
    $apiUrl=$api+'?nono_cache_bust='+([guid]::NewGuid().ToString('N'))
    $headers=@{
        'Accept'='application/vnd.github+json'
        'User-Agent'=('NonoWidget/'+$script:AppVersion)
        'Cache-Control'='no-cache'
        'Pragma'='no-cache'
    }
    $release=Invoke-RestMethod -Uri $apiUrl -TimeoutSec 20 -Headers $headers
    $latest=([string]$release.tag_name).Trim() -replace '^[vV]',''
    $assets=@($release.assets)
    $asset=$assets | Where-Object { [string]$_.name -match '^Nono_Widget_v.*_FULL\.zip$' } | Select-Object -First 1
    if([string]::IsNullOrWhiteSpace($latest) -or $null -eq $asset){
        throw 'GitHub 최신 Release에 FULL ZIP이 없습니다.'
    }

    $sha=''
    $digest=[string]$asset.digest
    if($digest -match '(?i)^sha256:([0-9a-f]{64})$'){
        $sha=$matches[1]
    }

    return [pscustomobject]@{
        version=$latest
        packageUrl=[string]$asset.browser_download_url
        sha256=$sha
        notes=[string]$release.body
        source='github-release-api'
    }
}

function Get-NonoFallbackManifestInfo {
    $url=Get-NonoUpdateManifestUrl
    if([string]::IsNullOrWhiteSpace($url)){
        throw '보조 업데이트 manifest 주소가 없습니다.'
    }
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
    $sep=if($url.Contains('?')){'&'}else{'?'}
    $manifestUrl=$url+$sep+'nono_cache_bust='+([guid]::NewGuid().ToString('N'))
    $manifest=Invoke-RestMethod -Uri $manifestUrl -TimeoutSec 20 -Headers @{
        'Cache-Control'='no-cache'
        'Pragma'='no-cache'
        'User-Agent'=('NonoWidget/'+$script:AppVersion)
    }
    $latest=[string]$manifest.version
    $packageUrl=[string]$manifest.packageUrl
    if([string]::IsNullOrWhiteSpace($latest) -or [string]::IsNullOrWhiteSpace($packageUrl)){
        throw '보조 manifest에 version/packageUrl이 없습니다.'
    }
    return [pscustomobject]@{
        version=$latest
        packageUrl=$packageUrl
        sha256=[string]$manifest.sha256
        notes=[string]$manifest.notes
        source='fallback-manifest'
    }
}

function Resolve-NonoLatestUpdateInfo {
    try{
        return Get-NonoLatestReleaseInfo
    }catch{
        Log ('github latest release lookup failed; fallback manifest: '+$_.Exception.Message)
        return Get-NonoFallbackManifestInfo
    }
}

function Invoke-NonoUpdateCheck([bool]$Silent=$false){
    try{
        $info=Resolve-NonoLatestUpdateInfo
        $latest=[string]$info.version
        $packageUrl=[string]$info.packageUrl
        $sha=[string]$info.sha256
        $notes=[string]$info.notes

        if((Convert-NonoVersion $latest) -le (Convert-NonoVersion $script:AppVersion)){
            if(-not $Silent){
                [System.Windows.Forms.MessageBox]::Show(
                    "현재 v$($script:AppVersion)이 최신 버전입니다.",
                    '노노 업데이트'
                )|Out-Null
            }
            return
        }

        $body="새 버전 v$latest 을(를) 설치할까요?`r`n`r`n$notes`r`n`r`n설정/브리핑은 그대로 유지됩니다."
        $ans=[System.Windows.Forms.MessageBox]::Show(
            $body,
            '노노 업데이트',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
        if($ans -ne [System.Windows.Forms.DialogResult]::Yes){return}

        # A release may be published while the confirmation dialog is open.
        # Re-resolve immediately before download and silently advance to it.
        $fresh=Resolve-NonoLatestUpdateInfo
        if((Convert-NonoVersion ([string]$fresh.version)) -gt (Convert-NonoVersion $latest)){
            $latest=[string]$fresh.version
            $packageUrl=[string]$fresh.packageUrl
            $sha=[string]$fresh.sha256
            $notes=[string]$fresh.notes
            Log ('update confirmation refreshed to newer release v'+$latest)
        }
        $updates=Join-Path $AppDir 'updates'
        New-Item -ItemType Directory -Path $updates -Force | Out-Null
        $zip=Join-Path $updates ("NonoUpdate_$latest.zip")
        Invoke-WebRequest -Uri $packageUrl -OutFile $zip -UseBasicParsing -TimeoutSec 120

        if(-not [string]::IsNullOrWhiteSpace($sha)){
            $actual=(Get-FileHash $zip -Algorithm SHA256).Hash
            if(-not [string]::Equals($actual,$sha,[System.StringComparison]::OrdinalIgnoreCase)){
                throw "SHA-256 불일치`r`n예상: $sha`r`n실제: $actual"
            }
        }

        $updater=Join-Path $AppDir 'NonoUpdater.ps1'
        if(-not(Test-Path $updater)){
            throw 'NonoUpdater.ps1이 설치되어 있지 않습니다.'
        }
        $args=@(
            '-NoProfile','-ExecutionPolicy','Bypass',
            '-File',$updater,
            '-Package',$zip,
            '-InstallDir',$AppDir,
            '-TargetVersion',$latest,
            '-ParentPid',[string]$PID
        )
        $pw=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        Start-Process -FilePath $pw -ArgumentList $args -WindowStyle Hidden | Out-Null

        # v1.4.20: graceful update shutdown.  Do not call Environment.Exit(0)
        # from inside the WinForms/WebView2 event handler: that can tear down
        # PowerShell while native/COM callbacks are still unwinding and surface
        # a Windows "PowerShell stopped working" crash dialog.
        $script:ReallyExit=$true
        $script:ExitInProgress=$true
        try { if($null -ne $script:MainTimer){ $script:MainTimer.Stop() } } catch {}
        try { if($null -ne $script:TickerMiniOcclusionTimer){ $script:TickerMiniOcclusionTimer.Stop() } } catch {}
        try { if($null -ne $script:TickerMiniZRepairTimer){ $script:TickerMiniZRepairTimer.Stop() } } catch {}
        try { if($null -ne $script:SettingsSaveTimer){ $script:SettingsSaveTimer.Stop() } } catch {}
        try { if($null -ne $script:TickerTimer){ $script:TickerTimer.Stop() } } catch {}
        try { Stop-HistoryRecovery 'update' } catch {}
        try { Stop-MiniTickerAnimation } catch {}
        try { if($null -ne $script:TickerMiniStartupTimer){ $script:TickerMiniStartupTimer.Stop() } } catch {}
        try { if($null -ne $script:TickerMiniShellRefreshTimer){ $script:TickerMiniShellRefreshTimer.Stop() } } catch {}
        try { if($null -ne $script:MainTickerRenderTimer){ $script:MainTickerRenderTimer.Stop() } } catch {}
        try { Close-DetailImmediate } catch {}
        try { Stop-WebViewBaselineRetry } catch {}
        try { Stop-WebViewObserverInstallTimer } catch {}
        try { Shutdown-InternalWebView } catch {}
        try { Save-Settings } catch {}
        try { if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){ $script:TickerMiniForm.Hide(); $script:TickerMiniForm.Dispose() } } catch {}
        try { if($null -ne $Tray){ $Tray.Visible=$false } } catch {}
        try { if($null -ne $Form -and -not $Form.IsDisposed){ $Form.Close() } } catch {}
        try { [System.Windows.Forms.Application]::ExitThread() } catch {}
        Log 'update handoff complete; waiting for normal PowerShell shutdown'
    }catch{
        Log ('update check/apply failed: '+$_.Exception.ToString())
        if(-not $Silent){
            [System.Windows.Forms.MessageBox]::Show(
                '업데이트 실패: '+$_.Exception.Message,
                '노노 업데이트'
            )|Out-Null
        }
    }
}

function Apply-Theme {
    $t = Current-Theme

    $Form.BackColor = C $t.Border
    $Root.BackColor = C $t.Border
    $Header.BackColor = C $t.Head
    $Footer.BackColor = C $t.Foot
    if($null -ne $TickerHost){ $TickerHost.BackColor=C $t.Head }

    $Title.BackColor = C $t.Head
    $Sync.BackColor = C $t.Head
    $Title.ForeColor = C $t.Text
    $Hint.ForeColor = C $t.Muted
    $Sync.ForeColor = C $t.Muted

    if($script:Unread){ $Dot.BackColor=[System.Drawing.Color]::FromArgb(255,92,92) }
    else { $Dot.BackColor=C (Get-AccentHex) }

    foreach($b in @($TopBtn,$CfgBtn,$CloseBtn,$Open,$HistoryBtn,$Hide)){
        $b.UseVisualStyleBackColor=$false
        $b.BackColor=C $t.Button
        $b.ForeColor=C $t.Text
        $b.FlatAppearance.BorderColor=C $t.Border
        $b.FlatAppearance.BorderSize=1
    }
    $DotImage.BackColor=C $t.Head
    if($null -ne $MainResizeZones){
        foreach($zone in $MainResizeZones){ $zone.BackColor=C $t.Border }
    }

    $fs = [single][Math]::Max(8,[Math]::Min(24,[double]$script:S.FontSize))
    $fn = [string]$script:S.FontName

    $Title.Font = Safe-Font $fn ([single][Math]::Max(9,$fs)) ([System.Drawing.FontStyle]::Bold)
    $Sync.Font = Safe-Font $fn ([single][Math]::Max(8,($fs-1)))
    $Hint.Font = Safe-Font $fn ([single][Math]::Max(8,($fs-1)))

    foreach($b in @($TopBtn,$CfgBtn,$CloseBtn,$Open,$HistoryBtn,$Hide)){
        $b.Font = Safe-Font $fn ([single][Math]::Max(8,($fs-1)))
    }

    # Re-render the main answer with the current theme/font.
    try {
        Set-MainSummaryHtml $Body $script:MainRawText $fn $fs $t.Back $t.Text $script:MainSummaryLines
    } catch {}
    try { Render-BriefingTicker } catch {}
}


function Get-ResponsiveConnectionText([string]$SizeClass) {
    if($script:WebView2Connected){
        switch($SizeClass){
            'tiny'   { return '연결' }
            'small'  { return '연결됨' }
            'medium' { return 'WebView2 연결됨' }
            default  { return 'WebView2 연결됨' }
        }
    }

    if($script:WebView2AuthRequired){
        switch($SizeClass){
            'tiny'   { return '로그인' }
            'small'  { return '로그인 필요' }
            'medium' { return 'WebView2 로그인' }
            default  { return 'WebView2 로그인 필요' }
        }
    }

    if($script:WebView2Ready){
        switch($SizeClass){
            'tiny'   { return '연결 중' }
            'small'  { return '연결 중' }
            'medium' { return 'WebView2 연결 중' }
            default  { return 'WebView2 연결 중' }
        }
    }

    switch($SizeClass){
        'tiny'   { return '대기' }
        'small'  { return '연결 대기' }
        'medium' { return '연결 대기' }
        default  { return '연결 대기' }
    }
}

function Apply-ResponsiveLayout {
    $w=[int]$Form.ClientSize.Width;$h=[int]$Form.ClientSize.Height
    if($h -lt 260){$HeaderRow.Height=42;$FooterRow.Height=46;$Footer.Padding=New-Object System.Windows.Forms.Padding(7,7,6,7)}else{$HeaderRow.Height=48;$FooterRow.Height=56;$Footer.Padding=New-Object System.Windows.Forms.Padding(10,9,8,9)}

    $hh=[int]$HeaderRow.Height;$iconOuter=34;$iconX=6;$iconY=[Math]::Max(4,[int](($hh-$iconOuter)/2));$Dot.SetBounds($iconX,$iconY,$iconOuter,$iconOuter)
    $btnH=[Math]::Max(28,[Math]::Min(32,$hh-10));$btnY=[Math]::Max(4,[int](($hh-$btnH)/2));$gap=4;$right=$w-7;$closeW=34;$cfgW=36

    if($w -lt 360){$syncW=52;$topW=48;$Title.Text='노노';$Sync.Text=Get-ResponsiveConnectionText 'tiny';$TopBtn.Text=if($Form.TopMost){'TOP'}else{'FREE'};$ColOpen.Width=62;$ColHistory.Width=62;$ColHide.Width=56;$Open.Text='노노';$HistoryBtn.Text='모아';$Hide.Text='숨김';$Hint.Visible=$false}
    elseif($w -lt 470){$syncW=76;$topW=58;$Title.Text='노노';$Sync.Text=Get-ResponsiveConnectionText 'small';$TopBtn.Text=if($Form.TopMost){'TOP'}else{'FREE'};$ColOpen.Width=78;$ColHistory.Width=78;$ColHide.Width=70;$Open.Text='노노';$HistoryBtn.Text='모아보기';$Hide.Text='트레이';$Hint.Visible=$false}
    elseif($w -lt 620){$syncW=100;$topW=72;$Title.Text='노노 개인 상태판';$Sync.Text=Get-ResponsiveConnectionText 'medium';$TopBtn.Text=if($Form.TopMost){'항상 위'}else{'일반'};$ColOpen.Width=92;$ColHistory.Width=92;$ColHide.Width=82;$Open.Text='노노 열기';$HistoryBtn.Text='모아보기';$Hide.Text='트레이로';$Hint.Visible=$false}
    else{$syncW=116;$topW=88;$Title.Text='노노 개인 상태판';$Sync.Text=Get-ResponsiveConnectionText 'wide';$TopBtn.Text=if($Form.TopMost){'항상 위 ON'}else{'항상 위 OFF'};$ColOpen.Width=92;$ColHistory.Width=92;$ColHide.Width=82;$Open.Text='노노 열기';$HistoryBtn.Text='모아보기';$Hide.Text='트레이로';$Hint.Visible=$true}

    $CloseBtn.SetBounds(($right-$closeW),$btnY,$closeW,$btnH);$right=$right-$closeW-$gap
    $CfgBtn.SetBounds(($right-$cfgW),$btnY,$cfgW,$btnH);$right=$right-$cfgW-$gap
    $TopBtn.SetBounds(($right-$topW),$btnY,$topW,$btnH);$right=$right-$topW-$gap
    $Sync.SetBounds(($right-$syncW),0,$syncW,$hh);$right=$right-$syncW-$gap
    $titleX=$iconX+$iconOuter+7;$titleW=[Math]::Max(28,$right-$titleX);$Title.SetBounds($titleX,0,$titleW,$hh)
    foreach($ctl in @($Dot,$Title,$Sync,$TopBtn,$CfgBtn,$CloseBtn)){$ctl.Visible=$true}
    Update-BriefingTickerLayout
}

function Set-Unread([bool]$v) {
    $script:Unread=$v
    $t=Current-Theme

    if($v){
        $Dot.BackColor=[System.Drawing.Color]::FromArgb(255,92,92)
        $Tray.Text='노노 상태판 - 새 답변 있음'
    } else {
        $Dot.BackColor=C (Get-AccentHex)
        $Tray.Text='노노 상태판'
    }
}



function Escape-Xml([string]$Text) {
    if($null -eq $Text){ return '' }
    return [System.Security.SecurityElement]::Escape($Text)
}

function Split-ToastPreview([string]$Raw) {
    $lines = @()
    if(-not [string]::IsNullOrWhiteSpace($Raw)){
        $lines = @(
            $Raw -split "`r?`n" |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -ne '' -and $_ -ne '[상태판]' }
        )
    }

    $clean = New-Object System.Collections.Generic.List[string]
    foreach($line in $lines){
        $s = Clean-NonoLine $line
        if($s.Length -gt 80){ $s = $s.Substring(0,77) + '...' }
        $clean.Add($s)
        if($clean.Count -ge 6){ break }
    }

    if($clean.Count -eq 0){
        return [pscustomobject]@{ Part1='새 노노 메시지가 도착했습니다.'; Part2='' }
    }

    # Windows toast content normally gives us roughly 4 descriptive lines.
    # Feed up to 6 logical lines; Windows will display as much as fits.
    $p1 = New-Object System.Collections.Generic.List[string]
    $p2 = New-Object System.Collections.Generic.List[string]
    for($i=0;$i -lt $clean.Count;$i++){
        if($i -lt 3){ $p1.Add($clean[$i]) } else { $p2.Add($clean[$i]) }
    }

    $a = ($p1 -join "`n")
    $b = ($p2 -join "`n")
    if($a.Length -gt 230){ $a = $a.Substring(0,227) + '...' }
    if($b.Length -gt 230){ $b = $b.Substring(0,227) + '...' }

    return [pscustomobject]@{ Part1=$a; Part2=$b }
}


function Build-DetailedPreview([string]$Raw) {
    if([string]::IsNullOrWhiteSpace($Raw)){ return @('새 노노 메시지가 도착했습니다.') }

    $lines = @(
        $Raw -split "`r?`n" |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -ne '' -and $_ -ne '[상태판]' }
    )

    $result = New-Object System.Collections.Generic.List[string]
    foreach($line in $lines){
        $s = Clean-NonoLine $line
        if($s.Length -gt 92){ $s = $s.Substring(0,89) + '...' }
        $result.Add($s)
        if($result.Count -ge 8){ break }
    }
    if($result.Count -eq 0){ $result.Add('새 노노 메시지가 도착했습니다.') }
    return $result.ToArray()
}



function Normalize-DisplaySymbols([string]$Text) {
    if([string]::IsNullOrEmpty($Text)){ return $Text }

    # Default: keep the exact original emoji/symbols from Nono/ChatGPT.
    if(-not [bool]$script:S.SymbolCompatibilityEnabled){
        return [string]$Text
    }

    # Optional fallback only for PCs where the RichTextBox shows tofu boxes.
    $s=[string]$Text
    $s=$s.Replace([string][char]0xFE0F,'')
    $s=$s.Replace([string][char]0xFE0E,'')
    $s=$s.Replace([string][char]0x200D,'')
    $pairs=@(
        @('🎮','◆'), @('📈','▲'), @('📉','▼'), @('⚽','●'), @('⚾','●'),
        @('🐶','♥'), @('🐾','♥'), @('🔔','♪'), @('📌','▶'), @('📍','▶'),
        @('✅','✓'), @('❌','×'), @('🔥','★'), @('⭐','★')
    )
    foreach($p in $pairs){ $s=$s.Replace($p[0],$p[1]) }
    return $s
}

function Get-DetailDisplayText([string]$Raw) {
    if([string]::IsNullOrWhiteSpace($Raw)){
        return '새 노노 메시지가 도착했습니다.'
    }

    $full=[string]$Raw
    $full=$full -replace '(?m)^\[상태판\]\s*\r?\n?',''
    return (Normalize-DisplaySymbols $full.Trim())
}

function Play-NotificationSound {
    try {
        if(-not [bool]$script:S.NotificationSoundEnabled){ return }

        try {
            if($null -ne $script:ActiveSoundPlayer){
                $script:ActiveSoundPlayer.Stop()
                $script:ActiveSoundPlayer.Dispose()
                $script:ActiveSoundPlayer = $null
            }
        } catch {}

        $key = [string]$script:S.NotificationSoundType
        $soundDir = Join-Path $PSScriptRoot 'sounds'
        $wav = Join-Path $soundDir ($key + '.wav')

        if(Test-Path $wav){
            $script:ActiveSoundPlayer = New-Object System.Media.SoundPlayer($wav)
            $script:ActiveSoundPlayer.Load()
            $script:ActiveSoundPlayer.Play()
            return
        }

        # Compatibility with old saved settings / missing WAV fallback.
        switch($key){
            'Exclamation' { [System.Media.SystemSounds]::Exclamation.Play(); break }
            'Beep'        { [System.Media.SystemSounds]::Beep.Play(); break }
            'Hand'        { [System.Media.SystemSounds]::Hand.Play(); break }
            default       { [System.Media.SystemSounds]::Asterisk.Play(); break }
        }
    } catch {
        Log ("notification sound failed: " + $_.Exception.Message)
        try { [System.Media.SystemSounds]::Asterisk.Play() } catch {}
    }
}

function Apply-EmojiFallback([System.Windows.Forms.RichTextBox]$Box,[string]$BaseName,[single]$Size) {
    try {
        $Box.SelectAll()
        $Box.SelectionFont = Safe-Font $BaseName $Size

        $text=[string]$Box.Text
        if([string]::IsNullOrEmpty($text)){ $Box.Select(0,0); return }

        $enum=[System.Globalization.StringInfo]::GetTextElementEnumerator($text)
        while($enum.MoveNext()){
            $elem=[string]$enum.GetTextElement()
            $idx=[int]$enum.ElementIndex
            if([string]::IsNullOrEmpty($elem)){ continue }

            try { $cp=[char]::ConvertToUtf32($elem,0) } catch { $cp=0 }
            $isEmoji=(
                ($cp -ge 0x1F000 -and $cp -le 0x1FAFF) -or
                ($cp -ge 0x2600 -and $cp -le 0x27BF)
            )

            if($isEmoji){
                # Keep the original character and only switch its font.
                $Box.Select($idx,$elem.Length)
                $Box.SelectionFont=Safe-Font 'Segoe UI Emoji' $Size
            }
        }
        $Box.Select(0,0)
    } catch {
        Log ('emoji fallback failed: ' + $_.Exception.Message)
    }
}

function Stop-DetailTimers {
    try {
        if($null -ne $script:ActiveDetailTimer){
            $script:ActiveDetailTimer.Stop()
            $script:ActiveDetailTimer.Dispose()
            $script:ActiveDetailTimer = $null
        }
    } catch {}
    try {
        if($null -ne $script:ActiveDetailFadeTimer){
            $script:ActiveDetailFadeTimer.Stop()
            $script:ActiveDetailFadeTimer.Dispose()
            $script:ActiveDetailFadeTimer = $null
        }
    } catch {}
}

function Close-DetailImmediate {
    Stop-DetailTimers
    try {
        if($null -ne $script:ActiveDetailPopup -and -not $script:ActiveDetailPopup.IsDisposed){
            $script:ActiveDetailPopup.Close()
        }
    } catch {}
}

function Start-DetailFade([System.Windows.Forms.Form]$Popup) {
    try {
        if($null -eq $Popup -or $Popup.IsDisposed){ return }

        try {
            if($null -ne $script:ActiveDetailFadeTimer){
                $script:ActiveDetailFadeTimer.Stop()
                $script:ActiveDetailFadeTimer.Dispose()
            }
        } catch {}

        $script:ActiveDetailFadeTimer = New-Object System.Windows.Forms.Timer
        $script:ActiveDetailFadeTimer.Interval = 35
        $script:ActiveDetailFadeTimer.Add_Tick({
            try {
                $p = $script:ActiveDetailPopup
                $t = $script:ActiveDetailFadeTimer

                if($null -eq $t){ return }

                if($null -eq $p -or $p.IsDisposed){
                    $t.Stop()
                    $t.Dispose()
                    $script:ActiveDetailFadeTimer = $null
                    return
                }

                $nextOpacity = [double]$p.Opacity - 0.08
                if($nextOpacity -le 0.08){
                    $t.Stop()
                    $t.Dispose()
                    $script:ActiveDetailFadeTimer = $null
                    try { $p.Close() } catch {}
                } else {
                    $p.Opacity = $nextOpacity
                }
            } catch {
                try {
                    if($null -ne $script:ActiveDetailFadeTimer){
                        $script:ActiveDetailFadeTimer.Stop()
                        $script:ActiveDetailFadeTimer.Dispose()
                    }
                } catch {}
                $script:ActiveDetailFadeTimer = $null
                try {
                    if($null -ne $script:ActiveDetailPopup -and -not $script:ActiveDetailPopup.IsDisposed){
                        $script:ActiveDetailPopup.Close()
                    }
                } catch {}
            }
        })
        $script:ActiveDetailFadeTimer.Start()
    } catch {
        Log ("fade failed: " + $_.Exception.Message)
        try { $Popup.Close() } catch {}
    }
}

function Show-DetailedPopup([string]$Title,[string]$Raw) {
    try {
        Close-DetailImmediate
        $script:ActiveDetailPopup = $null

        $displayText = Get-DetailDisplayText $Raw

        # FIXED/SAVED size. Text length never changes popup dimensions.
        $popupWidth = [int][Math]::Max(360,[Math]::Min(1200,[int]$script:S.DetailPopupWidth))
        $popupHeight = [int][Math]::Max(220,[Math]::Min(900,[int]$script:S.DetailPopupHeight))

        $popup = New-Object System.Windows.Forms.Form
        $script:ActiveDetailPopup = $popup
        $popup.Text = ''
        $popup.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
        $popup.ShowInTaskbar = $false
        $popup.TopMost = $true
        $popup.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
        $popup.MinimumSize = New-Object System.Drawing.Size(360,220)
        $popup.MaximumSize = New-Object System.Drawing.Size(1200,900)
        $popup.BackColor = [System.Drawing.Color]::White
        $popup.ForeColor = [System.Drawing.Color]::FromArgb(30,32,38)
        $popup.ClientSize = New-Object System.Drawing.Size($popupWidth,$popupHeight)
        $popup.Opacity = 1.0

        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $bottomReserve = 18
        $px = [Math]::Max($wa.Left,($wa.Right - $popup.Width - 18))
        $py = [Math]::Max($wa.Top,($wa.Bottom - $popup.Height - $bottomReserve))
        $popup.Location = New-Object System.Drawing.Point($px,$py)

        # One uniform white surface.
        $root = New-Object System.Windows.Forms.TableLayoutPanel
        $root.Dock = [System.Windows.Forms.DockStyle]::Fill
        $root.RowCount = 3
        $root.ColumnCount = 1
        $root.Margin = 0
        $root.Padding = New-Object System.Windows.Forms.Padding(12)
        $root.BackColor = [System.Drawing.Color]::White
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,68)))
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
        [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
        $popup.Controls.Add($root)

        $header = New-Object System.Windows.Forms.TableLayoutPanel
        $header.Dock = [System.Windows.Forms.DockStyle]::Fill
        $header.RowCount = 1
        $header.ColumnCount = 4
        $header.Margin = 0
        $header.BackColor = [System.Drawing.Color]::White
        [void]$header.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,64)))
        [void]$header.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
        [void]$header.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,64)))
        [void]$header.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,40)))
        $root.Controls.Add($header,0,0)

        $icon = New-Object System.Windows.Forms.PictureBox
        $icon.Dock = [System.Windows.Forms.DockStyle]::Fill
        $icon.Margin = New-Object System.Windows.Forms.Padding(2,4,8,4)
        $icon.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
        $pngPath = Join-Path $PSScriptRoot 'nono.png'
        if(Test-Path $pngPath){
            try { $icon.Image = [System.Drawing.Image]::FromFile($pngPath) } catch {}
        }
        $header.Controls.Add($icon,0,0)

        $titlePanel = New-Object System.Windows.Forms.TableLayoutPanel
        $titlePanel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $titlePanel.RowCount = 2
        $titlePanel.ColumnCount = 1
        $titlePanel.BackColor = [System.Drawing.Color]::White
        [void]$titlePanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,26)))
        [void]$titlePanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
        $header.Controls.Add($titlePanel,1,0)

        $detailFontName = [string]$script:S.DetailFontName
        if([string]::IsNullOrWhiteSpace($detailFontName)){ $detailFontName='Malgun Gothic' }
        $detailFontSize = [single][Math]::Max(8,[Math]::Min(24,[double]$script:S.DetailFontSize))

        $app = New-Object System.Windows.Forms.Label
        $app.Text = '노노 상태판'
        $app.Font = Safe-Font $detailFontName ([single][Math]::Max(8,($detailFontSize-1)))
        $app.ForeColor = [System.Drawing.Color]::FromArgb(90,95,106)
        $app.Dock = [System.Windows.Forms.DockStyle]::Fill
        $app.TextAlign = [System.Drawing.ContentAlignment]::BottomLeft
        $titlePanel.Controls.Add($app,0,0)

        $titleLabel = New-Object System.Windows.Forms.Label
        $titleLabel.Text = $Title
        $titleLabel.Font = Safe-Font $detailFontName ([single][Math]::Min(28,($detailFontSize+2))) ([System.Drawing.FontStyle]::Bold)
        $titleLabel.ForeColor = [System.Drawing.Color]::FromArgb(20,23,29)
        $titleLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $titleLabel.TextAlign = [System.Drawing.ContentAlignment]::TopLeft
        $titleLabel.AutoEllipsis = $true
        $titlePanel.Controls.Add($titleLabel,0,1)

        $countLabel = New-Object System.Windows.Forms.Label
        $autoSeconds = [int][Math]::Max(0,[Math]::Min(120,[int]$script:S.DetailAutoCloseSeconds))
        $countLabel.Text = if($autoSeconds -gt 0){ "$autoSeconds초 후" } else { '고정' }
        $countLabel.Font = Safe-Font $detailFontName ([single][Math]::Max(8,($detailFontSize-2)))
        $countLabel.ForeColor = [System.Drawing.Color]::FromArgb(115,120,130)
        $countLabel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $countLabel.TextAlign = [System.Drawing.ContentAlignment]::MiddleRight
        $header.Controls.Add($countLabel,2,0)

        $close = New-Object System.Windows.Forms.Button
        $close.Text = '×'
        $close.Font = Safe-Font 'Segoe UI' 12
        $close.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $close.FlatAppearance.BorderSize = 0
        $close.BackColor = [System.Drawing.Color]::White
        $close.ForeColor = [System.Drawing.Color]::FromArgb(95,100,110)
        $close.Dock = [System.Windows.Forms.DockStyle]::Fill
        $close.Margin = New-Object System.Windows.Forms.Padding(1,6,1,20)
        $header.Controls.Add($close,3,0)

        $body = New-Object System.Windows.Forms.WebBrowser
        $body.Dock = [System.Windows.Forms.DockStyle]::Fill
        $body.Margin = New-Object System.Windows.Forms.Padding(6,3,6,3)
        $body.ScriptErrorsSuppressed = $true
        $body.IsWebBrowserContextMenuEnabled = $true
        $body.WebBrowserShortcutsEnabled = $true
        $body.AllowWebBrowserDrop = $false
        $body.Visible = $true
        $root.Controls.Add($body,0,1)

        # Alert popup mirrors the main status panel:
        # optional five-line summary at top + full detailed answer below, scrollable.
        $popupSummary=@()
        if([string]$Raw -eq [string]$script:MainRawText -and $script:MainSummaryLines.Count -gt 0){
            $popupSummary=@($script:MainSummaryLines)
        } else {
            $popupSummary=@(Get-MainSummaryLines $Raw)
        }

        if([string]::IsNullOrWhiteSpace($displayText)){$displayText=[string]$Raw}
        $bodyHtml=Build-MainSummaryHtml `
            $displayText `
            $detailFontName `
            $detailFontSize `
            '#FFFFFF' `
            '#262A32' `
            $popupSummary `
            ([bool]$script:S.DetailCompactEnabled)
        $body.DocumentText=$bodyHtml

        # Some IE/WebBrowser hosts occasionally swallow the first DocumentText
        # assignment when a borderless TopMost popup is shown. Keep the body
        # visible and retry only while it is genuinely blank.
        $bodyBindState=[pscustomobject]@{Html=$bodyHtml;Attempts=0}
        $bodyBindTimer=New-Object System.Windows.Forms.Timer
        $bodyBindTimer.Interval=160
        $bodyBindTick={
            try{
                if($popup.IsDisposed -or $body.IsDisposed){$bodyBindTimer.Stop();return}
                $hasText=$false
                try{$hasText=($null -ne $body.Document -and $null -ne $body.Document.Body -and -not [string]::IsNullOrWhiteSpace([string]$body.Document.Body.InnerText))}catch{}
                if($hasText){$bodyBindTimer.Stop();return}
                $bodyBindState.Attempts=[int]$bodyBindState.Attempts+1
                if([int]$bodyBindState.Attempts -le 4){$body.DocumentText=[string]$bodyBindState.Html}else{$bodyBindTimer.Stop()}
            }catch{try{$bodyBindTimer.Stop()}catch{}}
        }.GetNewClosure()
        $bodyBindTimer.Add_Tick($bodyBindTick)
        $bodyBindTimer.Start()

        $footer = New-Object System.Windows.Forms.TableLayoutPanel
        $footer.Dock = [System.Windows.Forms.DockStyle]::Fill
        $footer.RowCount = 1
        $footer.ColumnCount = 2
        $footer.Margin = 0
        $footer.BackColor = [System.Drawing.Color]::White
        [void]$footer.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
        [void]$footer.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,120)))
        $root.Controls.Add($footer,0,2)

        $hint = New-Object System.Windows.Forms.Label
        $effectText = if([string]$script:S.DetailCloseEffect -eq 'Fade'){'페이드'}else{'즉시'}
        $modeText = if([bool]$script:S.DetailCompactEnabled){'5줄 요약 + 전체 내용'}else{'전체 내용'}
        $hint.Text = if($autoSeconds -gt 0){"$modeText · $autoSeconds초 후 $effectText 종료"}else{"$modeText · 자동 종료 안 함"}
        $hint.Font = Safe-Font $detailFontName ([single][Math]::Max(8,($detailFontSize-2)))
        $hint.ForeColor = [System.Drawing.Color]::FromArgb(125,130,140)
        $hint.Dock = [System.Windows.Forms.DockStyle]::Fill
        $hint.TextAlign = [System.Drawing.ContentAlignment]::MiddleLeft
        $footer.Controls.Add($hint,0,0)

        $more = New-Object System.Windows.Forms.Button
        $more.Text = '자세히 보기'
        $more.Font = Safe-Font $detailFontName ([single][Math]::Max(8,($detailFontSize-1))) ([System.Drawing.FontStyle]::Bold)
        $more.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $more.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(215,218,224)
        $more.BackColor = [System.Drawing.Color]::White
        $more.ForeColor = [System.Drawing.Color]::FromArgb(70,75,85)
        $more.Dock = [System.Windows.Forms.DockStyle]::Fill
        $more.Margin = New-Object System.Windows.Forms.Padding(4,2,0,2)
        $footer.Controls.Add($more,1,0)

        # Reliable 10px resize hit-zones. Handler finds its owning Form instead of
        # capturing a local $popup variable that can disappear after this function returns.
        $rt = 10
        $detailResizeHandler = {
            param($sender,$e)
            if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){
                try {
                    $owner = $sender.FindForm()
                    if($null -ne $owner){ [NonoNative]::BeginResize($owner,[int]$sender.Tag) }
                } catch { Log ("detail resize begin failed: " + $_.Exception.Message) }
            }
        }

        function New-DetailResizeZone([int]$Hit,[System.Windows.Forms.Cursor]$Cursor){
            $z = New-Object System.Windows.Forms.Panel
            $z.Tag = $Hit
            $z.Cursor = $Cursor
            $z.BackColor = [System.Drawing.Color]::White
            $z.Add_MouseDown($detailResizeHandler)
            $popup.Controls.Add($z)
            $z.BringToFront()
            return $z
        }

        $DL=New-DetailResizeZone 10 ([System.Windows.Forms.Cursors]::SizeWE)
        $DR=New-DetailResizeZone 11 ([System.Windows.Forms.Cursors]::SizeWE)
        $DT=New-DetailResizeZone 12 ([System.Windows.Forms.Cursors]::SizeNS)
        $DTL=New-DetailResizeZone 13 ([System.Windows.Forms.Cursors]::SizeNWSE)
        $DTR=New-DetailResizeZone 14 ([System.Windows.Forms.Cursors]::SizeNESW)
        $DB=New-DetailResizeZone 15 ([System.Windows.Forms.Cursors]::SizeNS)
        $DBL=New-DetailResizeZone 16 ([System.Windows.Forms.Cursors]::SizeNESW)
        $DBR=New-DetailResizeZone 17 ([System.Windows.Forms.Cursors]::SizeNWSE)
        $detailZones=@($DL,$DR,$DT,$DTL,$DTR,$DB,$DBL,$DBR)

        if($null -eq $popup.Tag){ $popup.Tag = [pscustomobject]@{} }
        $popup.Tag | Add-Member -NotePropertyName ResizeThickness -NotePropertyValue ([int]$rt) -Force
        $popup.Tag | Add-Member -NotePropertyName BodyBindTimer -NotePropertyValue $bodyBindTimer -Force
        $popup.Tag | Add-Member -NotePropertyName ResizeZones -NotePropertyValue ([pscustomobject]@{
            Left=$DL; Right=$DR; Top=$DT; Bottom=$DB
            TopLeft=$DTL; TopRight=$DTR; BottomLeft=$DBL; BottomRight=$DBR
            All=$detailZones
        }) -Force

        # Safe header dragging.
        $detailMoveHandler = {
            param($sender,$e)
            if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){
                try {
                    $owner = $sender.FindForm()
                    if($null -ne $owner){ [NonoNative]::BeginMove($owner) }
                } catch {}
            }
        }
        foreach($ctl in @($header,$icon,$app,$titleLabel)){
            $ctl.Add_MouseDown($detailMoveHandler)
        }

        $close.Add_Click({ Close-DetailImmediate })

        $more.Add_Click({
            Close-DetailImmediate
            if(-not $Form.Visible){ $Form.Show() }
            $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
            $Form.Activate()
            Set-Unread $false
        })

        $body.Add_Navigating({
            param($sender,$e)
            try {
                if($null -eq $e.Url){ return }
                $u=[string]$e.Url.AbsoluteUri
                if($u -eq 'about:blank' -or $u -like 'about:blank*'){ return }
                if($u -match '^https?://'){
                    $e.Cancel=$true
                    try { Start-Process $u } catch {}
                }
            } catch {
                Log ("detail browser navigation handler failed: " + $_.Exception.Message)
            }
        })

        # Absolute-deadline timer. No captured countdown variable.
        if($autoSeconds -gt 0){
            $deadline = (Get-Date).AddSeconds($autoSeconds)
            $popup.Tag | Add-Member -NotePropertyName AutoCloseDeadline -NotePropertyValue $deadline -Force
            $popup.Tag | Add-Member -NotePropertyName CountLabel -NotePropertyValue $countLabel -Force
            $popup.Tag | Add-Member -NotePropertyName CloseEffect -NotePropertyValue ([string]$script:S.DetailCloseEffect) -Force
            $popup.Tag | Add-Member -NotePropertyName HintLabel -NotePropertyValue $hint -Force
            $popup.Tag | Add-Member -NotePropertyName ModeText -NotePropertyValue $modeText -Force
            $popup.Tag | Add-Member -NotePropertyName EffectText -NotePropertyValue $effectText -Force

            $script:ActiveDetailTimer = New-Object System.Windows.Forms.Timer
            $script:ActiveDetailTimer.Interval = 250
            $script:ActiveDetailTimer.Add_Tick({
                try {
                    $p = $script:ActiveDetailPopup
                    $t = $script:ActiveDetailTimer
                    if($null -eq $t){ return }

                    if($null -eq $p -or $p.IsDisposed){
                        $t.Stop(); $t.Dispose(); $script:ActiveDetailTimer=$null
                        return
                    }

                    $st=$p.Tag
                    if($null -eq $st -or $null -eq $st.AutoCloseDeadline){
                        $t.Stop(); $t.Dispose(); $script:ActiveDetailTimer=$null
                        try { $p.Close() } catch {}
                        return
                    }

                    $msLeft=([datetime]$st.AutoCloseDeadline-(Get-Date)).TotalMilliseconds
                    $secLeft=[int][Math]::Ceiling([Math]::Max(0,$msLeft)/1000.0)
                    try {
                        if($null -ne $st.CountLabel -and -not $st.CountLabel.IsDisposed){
                            $st.CountLabel.Text="$secLeft초 후"
                        }
                        if($null -ne $st.HintLabel -and -not $st.HintLabel.IsDisposed){
                            if($secLeft -gt 0){
                                $st.HintLabel.Text=([string]$st.ModeText + ' · ' + $secLeft + '초 후 ' + [string]$st.EffectText + ' 종료')
                            } else {
                                $st.HintLabel.Text=([string]$st.ModeText + ' · 종료 중…')
                            }
                        }
                    } catch {}

                    if($msLeft -le 0){
                        $t.Stop(); $t.Dispose(); $script:ActiveDetailTimer=$null
                        if([string]$st.CloseEffect -eq 'Fade'){ Start-DetailFade $p }
                        else { try { $p.Close() } catch {} }
                    }
                } catch {
                    Log ("detail auto-close tick failed: " + $_.Exception.Message)
                    try {
                        if($null -ne $script:ActiveDetailTimer){
                            $script:ActiveDetailTimer.Stop()
                            $script:ActiveDetailTimer.Dispose()
                        }
                    } catch {}
                    $script:ActiveDetailTimer=$null
                    try {
                        if($null -ne $script:ActiveDetailPopup -and -not $script:ActiveDetailPopup.IsDisposed){
                            $script:ActiveDetailPopup.Close()
                        }
                    } catch {}
                }
            })
        }

        $popup.Add_SizeChanged({
            param($sender,$e)
            try {
                $p=[System.Windows.Forms.Form]$sender
                $st=$p.Tag
                if($null -eq $st -or $null -eq $st.ResizeZones){ return }
                $t=[int]$st.ResizeThickness
                $z=$st.ResizeZones
                $cw=[int]$p.ClientSize.Width
                $ch=[int]$p.ClientSize.Height
                if($cw -gt ($t*2) -and $ch -gt ($t*2)){
                    $z.TopLeft.SetBounds(0,0,$t,$t)
                    $z.TopRight.SetBounds(($cw-$t),0,$t,$t)
                    $z.BottomLeft.SetBounds(0,($ch-$t),$t,$t)
                    $z.BottomRight.SetBounds(($cw-$t),($ch-$t),$t,$t)
                    $z.Top.SetBounds($t,0,($cw-($t*2)),$t)
                    $z.Bottom.SetBounds($t,($ch-$t),($cw-($t*2)),$t)
                    $z.Left.SetBounds(0,$t,$t,($ch-($t*2)))
                    $z.Right.SetBounds(($cw-$t),$t,$t,($ch-($t*2)))
                    foreach($zone in $z.All){ $zone.BringToFront() }
                }
            } catch { Log ("detail resize layout failed: " + $_.Exception.Message) }
        })

        $popup.Add_FormClosed({
            param($sender,$e)
            try {
                $p=[System.Windows.Forms.Form]$sender
                if($p.ClientSize.Width -ge 360 -and $p.ClientSize.Height -ge 220){
                    $script:S.DetailPopupWidth=[int]$p.ClientSize.Width
                    $script:S.DetailPopupHeight=[int]$p.ClientSize.Height

                    # 샘플 알림에서 바꾼 크기를 설정창 숫자칸에도 즉시 반영.
                    try {
                        if($null -ne $script:PreviewWidthControl -and -not $script:PreviewWidthControl.IsDisposed){
                            $v=[Math]::Max([int]$script:PreviewWidthControl.Minimum,[Math]::Min([int]$script:PreviewWidthControl.Maximum,[int]$p.ClientSize.Width))
                            $script:PreviewWidthControl.Value=[decimal]$v
                        }
                        if($null -ne $script:PreviewHeightControl -and -not $script:PreviewHeightControl.IsDisposed){
                            $v=[Math]::Max([int]$script:PreviewHeightControl.Minimum,[Math]::Min([int]$script:PreviewHeightControl.Maximum,[int]$p.ClientSize.Height))
                            $script:PreviewHeightControl.Value=[decimal]$v
                        }
                    } catch {}

                    Save-Settings
                }
            } catch {
                Log ('detail size save failed: ' + $_.Exception.Message)
            }

            try{if($null -ne $sender.Tag -and $null -ne $sender.Tag.BodyBindTimer){$sender.Tag.BodyBindTimer.Stop();$sender.Tag.BodyBindTimer.Dispose()}}catch{}
            Stop-DetailTimers
            if($script:ActiveDetailPopup -eq $sender){ $script:ActiveDetailPopup=$null }
            try {
                if($null -ne $icon.Image){ $icon.Image.Dispose(); $icon.Image=$null }
            } catch {}
        })

        $popup.Add_Shown({
            param($sender,$e)
            try {
                $p=[System.Windows.Forms.Form]$sender
                $st=$p.Tag
                if($null -ne $st -and $null -ne $st.ResizeZones){
                    $t=[int]$st.ResizeThickness
                    $z=$st.ResizeZones
                    $cw=[int]$p.ClientSize.Width
                    $ch=[int]$p.ClientSize.Height
                    if($cw -gt ($t*2) -and $ch -gt ($t*2)){
                        $z.TopLeft.SetBounds(0,0,$t,$t)
                        $z.TopRight.SetBounds(($cw-$t),0,$t,$t)
                        $z.BottomLeft.SetBounds(0,($ch-$t),$t,$t)
                        $z.BottomRight.SetBounds(($cw-$t),($ch-$t),$t,$t)
                        $z.Top.SetBounds($t,0,($cw-($t*2)),$t)
                        $z.Bottom.SetBounds($t,($ch-$t),($cw-($t*2)),$t)
                        $z.Left.SetBounds(0,$t,$t,($ch-($t*2)))
                        $z.Right.SetBounds(($cw-$t),$t,$t,($ch-($t*2)))
                        foreach($zone in $z.All){ $zone.BringToFront() }
                    }
                }
                if($null -ne $script:ActiveDetailTimer){ $script:ActiveDetailTimer.Start() }
            } catch {
                Log ("detail shown init failed: " + $_.Exception.Message)
                try { if($null -ne $script:ActiveDetailTimer){$script:ActiveDetailTimer.Start()} } catch {}
            }
        })

        $popup.Show()
        Log 'detail popup shown: fixed remembered size + reliable resize'
        return $true
    }
    catch {
        Log ("detailed popup failed: " + $_.Exception.ToString())
        return $false
    }
}

function Show-CustomFallbackToast([string]$Title,[string]$Body) {
    try {
        $popup = New-Object System.Windows.Forms.Form
        $popup.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
        $popup.ShowInTaskbar = $false
        $popup.TopMost = $true
        $popup.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
        $popup.BackColor = [System.Drawing.Color]::White
        $popup.ForeColor = [System.Drawing.Color]::FromArgb(40,40,40)
        $popup.ClientSize = New-Object System.Drawing.Size(420,150)

        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $popup.Location = New-Object System.Drawing.Point(
            ($wa.Right - $popup.Width - 18),
            ($wa.Bottom - $popup.Height - 18)
        )

        $panel = New-Object System.Windows.Forms.Panel
        $panel.Dock = [System.Windows.Forms.DockStyle]::Fill
        $popup.Controls.Add($panel)

        $icon = New-Object System.Windows.Forms.PictureBox
        $icon.Size = New-Object System.Drawing.Size(46,46)
        $icon.Location = New-Object System.Drawing.Point(18,22)
        $icon.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
        $pngPath = Join-Path $PSScriptRoot 'nono.png'
        if(Test-Path $pngPath){
            try { $icon.Image = [System.Drawing.Image]::FromFile($pngPath) } catch {}
        }
        $panel.Controls.Add($icon)

        $app = New-Object System.Windows.Forms.Label
        $app.Text = '노노 상태판'
        $app.Font = Safe-Font 'Malgun Gothic' 9 ([System.Drawing.FontStyle]::Bold)
        $app.AutoSize = $true
        $app.Location = New-Object System.Drawing.Point(78,16)
        $panel.Controls.Add($app)

        $titleLabel = New-Object System.Windows.Forms.Label
        $titleLabel.Text = $Title
        $titleLabel.Font = Safe-Font 'Malgun Gothic' 10 ([System.Drawing.FontStyle]::Bold)
        $titleLabel.AutoSize = $true
        $titleLabel.Location = New-Object System.Drawing.Point(78,40)
        $panel.Controls.Add($titleLabel)

        $bodyLabel = New-Object System.Windows.Forms.Label
        $bodyLabel.Text = $Body
        $bodyLabel.Font = Safe-Font 'Malgun Gothic' 9
        $bodyLabel.Location = New-Object System.Drawing.Point(78,66)
        $bodyLabel.Size = New-Object System.Drawing.Size(322,66)
        $bodyLabel.AutoEllipsis = $true
        $panel.Controls.Add($bodyLabel)

        $clickOpen = {
            try { $popup.Close() } catch {}
            if(-not $Form.Visible){ $Form.Show() }
            $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
            $Form.Activate()
            Set-Unread $false
        }
        $panel.Add_Click($clickOpen)
        $app.Add_Click($clickOpen)
        $titleLabel.Add_Click($clickOpen)
        $bodyLabel.Add_Click($clickOpen)
        $icon.Add_Click($clickOpen)

        $timer = New-Object System.Windows.Forms.Timer
        $timer.Interval = 8000
        $timer.Add_Tick({
            $timer.Stop()
            try { $popup.Close() } catch {}
            $timer.Dispose()
        })
        $popup.Add_Shown({ $timer.Start() })
        $popup.Show()
    } catch {
        Log ("custom fallback toast failed: " + $_.Exception.Message)
    }
}

function Build-NotificationPreview([string]$Raw) {
    if([string]::IsNullOrWhiteSpace($Raw)){ return '새 노노 메시지가 도착했습니다.' }

    $lines = @($Raw -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })

    $picked = New-Object System.Collections.Generic.List[string]
    foreach($line in $lines){
        $s = $line
        if($s -eq '[상태판]'){ continue }
        if($s.Length -gt 70){ $s = $s.Substring(0,67) + '...' }
        $picked.Add($s)
        if($picked.Count -ge [int]$script:BriefingSummaryPartLimit){ break }
    }

    if($picked.Count -eq 0){ return '새 노노 메시지가 도착했습니다.' }

    $text = ($picked -join "`r`n")
    if($text.Length -gt 220){ $text = $text.Substring(0,217) + '...' }
    return $text
}


function Test-AlertKeywordMatch([string]$Raw) {
    # Filter OFF = preserve old behavior: every new Nono answer can alert.
    if(-not [bool]$script:S.KeywordFilterEnabled){ return $true }

    if([string]::IsNullOrWhiteSpace($Raw)){ return $false }

    $source = [string]$script:S.AlertKeywords
    if([string]::IsNullOrWhiteSpace($source)){ return $false }

    $keywords = @(
        $source -split '[,;\r\n|]' |
        ForEach-Object { $_.Trim() } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    if($keywords.Count -eq 0){ return $false }

    # Treat a configured briefing keyword as a semantic briefing filter, not
    # only a literal substring. This keeps alerts working after the visible
    # [정기브리핑] tag was removed from Nono's message format.
    $briefingFilter=$false
    foreach($keyword in $keywords){
        if([regex]::IsMatch([string]$keyword,'정기\s*브리핑|^브리핑$',[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)){
            $briefingFilter=$true
            break
        }
    }
    if($briefingFilter -and (Test-NonoBriefingContent $Raw)){ return $true }

    foreach($keyword in $keywords){
        if($Raw.IndexOf(
            [string]$keyword,
            [System.StringComparison]::OrdinalIgnoreCase
        ) -ge 0){
            return $true
        }
    }

    return $false
}

function Show-NewAnswerNotification([string]$Raw) {
    if(-not (Test-AlertKeywordMatch $Raw)){
        Log 'notification suppressed by keyword filter'
        return
    }

    $isBriefing = $false
    if(-not [string]::IsNullOrWhiteSpace($Raw)){
        if((Test-NonoBriefingContent $Raw) -or $Raw -match '브리핑|90분|단신'){ $isBriefing = $true }
    }

    $title = if($isBriefing){ '새 브리핑' } else { '새 알림' }

    $attempted = 0
    $succeeded = 0

    # One sound and one visual alert path only.
    if([bool]$script:S.DetailPopupEnabled){
        Play-NotificationSound
        $attempted=1
        if(Show-DetailedPopup $title $Raw){$succeeded=1}
        if($succeeded -eq 0){
            $parts=Split-ToastPreview $Raw
            $fallbackBody=$parts.Part1
            if(-not [string]::IsNullOrWhiteSpace($parts.Part2)){$fallbackBody += [Environment]::NewLine + $parts.Part2}
            Show-CustomFallbackToast $title $fallbackBody
            $script:LastNotificationResult='대체 알림 사용'
        }else{$script:LastNotificationResult='정상 1/1'}
    }else{$script:LastNotificationResult='시각 알림 비활성'}
    $script:LastNotificationAt=Get-Date
}

function Update-Connection {
    try {
        $state=if($script:WebView2Connected){'connected'}elseif($script:WebView2AuthRequired){'auth'}elseif($script:WebView2Ready){'ready'}else{'waiting'}
        if([string]$script:LastConnectionUiState -eq $state){return}
        $script:LastConnectionUiState=$state
        $theme=Current-Theme
        switch($state){
            'connected'{$Sync.ForeColor=C $theme.Success}
            'auth'{$Sync.ForeColor=[System.Drawing.Color]::DarkOrange}
            default{$Sync.ForeColor=C $theme.Muted}
        }
        Apply-ResponsiveLayout
    } catch {
        $Sync.Text='연결 확인 중'
    }
}

function Ensure-Tray {
    try {
        $Tray.Visible = $true
    } catch {}
}


function Stop-MiniTickerAnimation {
    # The mini window has no independent timer or drawing state. Replacing its
    # browser document is sufficient to stop/restart the shared HTML engine.
    return
}

function Start-MiniTickerAnimation {
    Stop-MiniTickerAnimation
    if($script:TickerMiniState -eq 'Hidden' -or $script:TickerMiniState -eq 'Error'){return}
    try{
        try{if($null -ne $script:TickerMiniStartupTimer){$script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null}}catch{}
        Refresh-BriefingTickerData $true
        if($null -eq $script:TickerMiniBrowser -or $script:TickerMiniBrowser.IsDisposed){return}
        $current=$null;$next=$null
        if(@($script:TickerItems).Count -gt 0){
            if($script:TickerIndex -lt 0 -or $script:TickerIndex -ge $script:TickerItems.Count){$script:TickerIndex=0}
            $current=Set-CurrentTickerIndex $script:TickerIndex
            $nextIndex=Get-NextTickerIndex $script:TickerIndex
            $next=$script:TickerItems[$nextIndex]
        }
        # This is the same document generator used by the main ticker.
        $miniHtml=Get-TickerHtml $current $next $true
        $script:TickerMiniBrowser.DocumentText=$miniHtml

        # A WinForms WebBrowser created while the main form is being hidden can
        # occasionally accept DocumentText before its child HWND is ready. The
        # former native ticker did not have this lifecycle. Retry only while the
        # rendered body is still empty; never run a permanent polling loop.
        $script:TickerMiniBindAttempts=0
        $bindTimer=New-Object System.Windows.Forms.Timer
        $bindTimer.Interval=450
        $script:TickerMiniStartupTimer=$bindTimer
        $bindTick={
            try{
                $hasText=$false
                try{$hasText=($null -ne $script:TickerMiniBrowser.Document -and $null -ne $script:TickerMiniBrowser.Document.Body -and -not [string]::IsNullOrWhiteSpace([string]$script:TickerMiniBrowser.Document.Body.InnerText))}catch{}
                if($hasText -or $script:TickerMiniState -eq 'Hidden' -or $script:TickerMiniState -eq 'Error'){
                    $script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null
                    return
                }
                $script:TickerMiniBindAttempts++
                if($script:TickerMiniBindAttempts -le 3){
                    $script:TickerMiniBrowser.DocumentText=$miniHtml
                    Log ('mini ticker HTML bind retry '+$script:TickerMiniBindAttempts)
                }else{
                    $script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null
                    Log 'mini ticker HTML bind failed after 3 retries'
                }
            }catch{try{$script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null}catch{}}
        }.GetNewClosure()
        $bindTimer.Add_Tick($bindTick)
        $bindTimer.Start()
        Log ('mini ticker HTML engine started items='+@($script:TickerItems).Count+' speed='+[string]$script:S.TickerSpeed+' effect='+[string]$script:S.TickerEffect)
    }catch{
        Log ('mini ticker HTML engine failed: '+$_.Exception.ToString())
    }
}

function Apply-MiniTickerVisuals {
    try{
        $theme=Current-Theme
        if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){
            $script:TickerMiniForm.BackColor=C $theme.Head
            $script:TickerMiniForm.Opacity=[Math]::Max(0.25,[Math]::Min(1.0,([double]$script:S.TrayTickerOpacity/100.0)))
        }
        if($null -ne $script:TickerMiniStage -and -not $script:TickerMiniStage.IsDisposed){
            $script:TickerMiniStage.BackColor=C $theme.Head
        }
        if($null -ne $script:TickerMiniDrag -and -not $script:TickerMiniDrag.IsDisposed){
            $script:TickerMiniDrag.BackColor=C $theme.Head
            $script:TickerMiniDrag.Invalidate()
        }
    }catch{Log ('mini ticker visual apply failed: '+$_.Exception.Message)}
}


function Set-TickerMiniState([string]$State,[string]$Reason='') {
    $valid=@('Hidden','Floating','Docked','Moving','Resizing','Error')
    if($valid -notcontains $State){throw ('invalid ticker mini state: '+$State)}
    $before=[string]$script:TickerMiniState
    if($before -ne $State){
        $script:TickerMiniState=$State
        $script:TickerMiniStateTransitions++
        Log ('mini ticker state '+$before+' -> '+$State+' reason='+$Reason)
    }
}

function Test-TickerMiniShown {
    if($script:TickerMiniState -eq 'Hidden' -or $script:TickerMiniState -eq 'Error'){return $false}
    try{return ($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed -and $script:TickerMiniForm.Visible)}
    catch{return $false}
}

function Test-NonoTickerNearTaskbar([System.Drawing.Rectangle]$Task,[System.Drawing.Rectangle]$Rect,[int]$Margin=28) {
    if($Task.Width -le 0 -or $Task.Height -le 0 -or $Rect.Width -le 0 -or $Rect.Height -le 0){return $false}
    $expanded=[System.Drawing.Rectangle]::Inflate($Task,$Margin,$Margin)
    if($expanded.IntersectsWith($Rect)){return $true}
    try{if($expanded.Contains([System.Windows.Forms.Cursor]::Position)){return $true}}catch{}
    return $false
}

function Get-NonoDockedBounds([System.Drawing.Rectangle]$Task,[System.Drawing.Rectangle]$Current) {
    $screen=[System.Windows.Forms.Screen]::PrimaryScreen
    try{
        if($Task.Width -gt 0 -and $Task.Height -gt 0){
            $screen=[System.Windows.Forms.Screen]::FromPoint([System.Drawing.Point]::new(
                ($Task.Left+[int]($Task.Width/2)),($Task.Top+[int]($Task.Height/2))))
        }
    }catch{}
    $bounds=$screen.Bounds
    $wa=$screen.WorkingArea
    $w=[Math]::Max(220,[Math]::Min([Math]::Min(1600,$bounds.Width),$Current.Width))
    $h=[Math]::Max(26,[Math]::Min([Math]::Min(120,$bounds.Height),$Current.Height))
    $horizontal=($Task.Width -ge $Task.Height)

    if($Task.Width -le 0 -or $Task.Height -le 0){
        $x=[Math]::Max($wa.Left,[Math]::Min($wa.Right-$w,$Current.Left))
        return [System.Drawing.Rectangle]::new([int]$x,[int]($wa.Bottom-$h),[int]$w,[int]$h)
    }

    if($horizontal){
        $x=[Math]::Max($bounds.Left,[Math]::Min($bounds.Right-$w,$Current.Left))
        if($Task.Top -le $bounds.Top+4){$y=$Task.Bottom}else{$y=$Task.Top-$h}
    }else{
        $y=[Math]::Max($bounds.Top,[Math]::Min($bounds.Bottom-$h,$Current.Top))
        if($Task.Left -le $bounds.Left+4){$x=$Task.Right}else{$x=$Task.Left-$w}
    }
    return [System.Drawing.Rectangle]::new([int]$x,[int]$y,[int]$w,[int]$h)
}

function Save-TickerMiniGeometry {
    try{
        if($null -eq $script:TickerMiniForm -or $script:TickerMiniForm.IsDisposed){return}
        $rr=[NonoNative]::GetFormScreenRect($script:TickerMiniForm)
        if($rr.Width -le 0 -or $rr.Height -le 0){return}
        $script:S.TrayTickerX=$rr.Left
        $script:S.TrayTickerY=$rr.Top
        $script:S.TrayTickerWidth=$rr.Width
        $script:S.TrayTickerHeight=$rr.Height
        $script:S.TrayTickerDocked=($script:TickerMiniState -eq 'Docked')
    }catch{}
}

function Update-TickerAutoDockState([bool]$FromPointer=$false,[bool]$Persist=$true) {
    try{
        if($null -eq $script:TickerMiniForm -or $script:TickerMiniForm.IsDisposed){return}
        $f=$script:TickerMiniForm
        $rr=[NonoNative]::GetFormScreenRect($f)
        if($rr.Width -le 0 -or $rr.Height -le 0){return}
        $task=[NonoNative]::GetTaskbarRect()
        $wasDocked=($script:TickerMiniStateBeforeGeometry -eq 'Docked' -or $script:TickerMiniState -eq 'Docked')
        $dock=Test-NonoTickerNearTaskbar $task $rr 28

        if($dock){
            $snap=Get-NonoDockedBounds $task $rr
            $script:TickerMiniGeometryInternal=$true
            try{$f.SetBounds($snap.Left,$snap.Top,$snap.Width,$snap.Height)}finally{$script:TickerMiniGeometryInternal=$false}
            Set-TickerMiniState 'Docked' 'geometry-near-taskbar'
            $script:TickerMiniLastDock=(Get-Date).ToString('o')
        }else{
            Set-TickerMiniState 'Floating' 'geometry-away-from-taskbar'
            if($wasDocked){$script:TickerMiniLastUndock=(Get-Date).ToString('o')}
        }

        Save-TickerMiniGeometry
        if($Persist){Save-Settings}
    }catch{
        $script:TickerMiniLastError=('dock decision: '+$_.Exception.Message)
        Set-TickerMiniState 'Error' 'dock-decision-failed'
        Log ('ticker top-level dock decision failed: '+$_.Exception.ToString())
    }
}

function Invoke-TickerMiniMove {
    if(-not (Test-TickerMiniShown)){return}
    try{
        $script:TickerMiniStateBeforeGeometry=if($script:TickerMiniState -eq 'Docked'){'Docked'}else{'Floating'}
        Set-TickerMiniState 'Moving' 'user-drag'
        [NonoNative]::BeginMove($script:TickerMiniForm)
        if($script:TickerMiniState -eq 'Moving'){Update-TickerAutoDockState $true $true}
        $script:TickerMiniLastMove=(Get-Date).ToString('o')
    }catch{
        $script:TickerMiniLastError=('move: '+$_.Exception.Message)
        Set-TickerMiniState 'Error' 'move-failed'
        Log ('mini ticker move failed: '+$_.Exception.ToString())
    }
}

function Invoke-TickerMiniResize {
    if(-not (Test-TickerMiniShown)){return}
    try{
        $script:TickerMiniStateBeforeGeometry=if($script:TickerMiniState -eq 'Docked'){'Docked'}else{'Floating'}
        Set-TickerMiniState 'Resizing' 'user-resize'
        [NonoNative]::BeginResize($script:TickerMiniForm,17)
        if($script:TickerMiniState -eq 'Resizing'){Update-TickerAutoDockState $true $true}
        $script:TickerMiniLastResize=(Get-Date).ToString('o')
    }catch{
        $script:TickerMiniLastError=('resize: '+$_.Exception.Message)
        Set-TickerMiniState 'Error' 'resize-failed'
        Log ('mini ticker resize failed: '+$_.Exception.ToString())
    }
}

function Reset-TickerMiniDefaultSize {
    try{
        if($null -eq $script:TickerMiniForm -or $script:TickerMiniForm.IsDisposed){return}
        $f=$script:TickerMiniForm
        $rr=[NonoNative]::GetFormScreenRect($f)
        $x=if($rr.Width -gt 0){$rr.Left}else{[int]$script:S.TrayTickerX}
        $y=if($rr.Height -gt 0){$rr.Top}else{[int]$script:S.TrayTickerY}
        $script:TickerMiniGeometryInternal=$true
        try{$f.SetBounds($x,$y,620,38)}finally{$script:TickerMiniGeometryInternal=$false}
        if($script:TickerMiniState -eq 'Docked'){
            $task=[NonoNative]::GetTaskbarRect()
            $snap=Get-NonoDockedBounds $task ([NonoNative]::GetFormScreenRect($f))
            $script:TickerMiniGeometryInternal=$true
            try{$f.SetBounds($snap.Left,$snap.Top,$snap.Width,$snap.Height)}finally{$script:TickerMiniGeometryInternal=$false}
        }
        Save-TickerMiniGeometry
        Save-Settings
        Log 'mini ticker reset to default 620x38'
    }catch{
        $script:TickerMiniLastError=('reset: '+$_.Exception.Message)
        Log ('mini ticker reset failed: '+$_.Exception.Message)
    }
}

function Ensure-TickerMiniWindow {
    if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed){return}
    if($null -ne $script:TickerMiniForm){$script:TickerMiniRecoveryCount++}

    $f=New-Object NonoTickerForm
    $f.Text=''
    $f.FormBorderStyle=[System.Windows.Forms.FormBorderStyle]::None
    $f.ShowInTaskbar=$false
    $f.StartPosition=[System.Windows.Forms.FormStartPosition]::Manual
    $f.MinimumSize=New-Object System.Drawing.Size(220,26)
    $f.MaximumSize=New-Object System.Drawing.Size(1600,120)
    $f.TopMost=[bool]$script:S.TrayTickerTopMost
    $f.Opacity=[Math]::Max(0.25,[Math]::Min(1.0,([double]$script:S.TrayTickerOpacity/100.0)))
    $f.Cursor=[System.Windows.Forms.Cursors]::Default

    $root=New-Object System.Windows.Forms.TableLayoutPanel
    $root.Dock=[System.Windows.Forms.DockStyle]::Fill
    $root.Margin=0
    $root.Padding=0
    $root.ColumnCount=2
    $root.RowCount=1
    [void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
    [void]$root.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,18)))
    [void]$root.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
    $f.Controls.Add($root)

    $drag=New-Object System.Windows.Forms.Panel
    $drag.Dock=[System.Windows.Forms.DockStyle]::Fill
    $drag.Cursor=[System.Windows.Forms.Cursors]::SizeAll
    $root.Controls.Add($drag,0,0)

    $stage=New-Object System.Windows.Forms.Panel
    $stage.Dock=[System.Windows.Forms.DockStyle]::Fill
    $stage.Margin=0
    $stage.Padding=0
    $stage.AutoScroll=$false
    $stage.Cursor=[System.Windows.Forms.Cursors]::Hand
    $root.Controls.Add($stage,1,0)

    $miniBrowser=New-Object System.Windows.Forms.WebBrowser
    Initialize-TickerWebBrowser $miniBrowser
    $stage.Controls.Add($miniBrowser)

    $resize=New-Object System.Windows.Forms.Panel
    $resize.Size=New-Object System.Drawing.Size(14,14)
    $resize.Anchor=([System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Bottom)
    $resize.Cursor=[System.Windows.Forms.Cursors]::SizeNWSE
    $resize.BackColor=[System.Drawing.Color]::Transparent
    $f.Controls.Add($resize)
    $resize.BringToFront()

    $resize.Add_MouseDown({
        param($sender,$e)
        if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){Invoke-TickerMiniResize}
    })
    $resize.Add_Paint({
        param($sender,$e)
        try{
            $pen=New-Object System.Drawing.Pen((C (Get-AccentHex)),1)
            try{
                $e.Graphics.DrawLine($pen,5,13,13,5)
                $e.Graphics.DrawLine($pen,9,13,13,9)
            }finally{$pen.Dispose()}
        }catch{}
    })

    $drag.Add_MouseDown({
        param($sender,$e)
        if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){Invoke-TickerMiniMove}
    })
    $drag.Add_DoubleClick({Reset-TickerMiniDefaultSize})
    $drag.Add_Paint({
        param($sender,$e)
        try{
            $t=Current-Theme
            $e.Graphics.Clear((C $t.Head))
            $pen=New-Object System.Drawing.Pen((C (Get-AccentHex)),1)
            try{for($y=7;$y -lt $sender.Height-5;$y+=5){$e.Graphics.DrawEllipse($pen,7,$y,2,2)}}
            finally{$pen.Dispose()}
        }catch{}
    })

    $f.Add_LocationChanged({
        if($script:TickerMiniGeometryInternal -or $script:TickerMiniState -eq 'Moving'){return}
        try{
            if($script:TickerMiniState -eq 'Floating' -or $script:TickerMiniState -eq 'Docked'){Save-TickerMiniGeometry}
        }catch{}
    })

    $f.Add_FormClosing({
        param($sender,$e)
        try{
            if($script:TickerMiniState -ne 'Hidden' -and -not $script:ReallyExit){
                $e.Cancel=$true
                Log 'mini ticker unexpected close blocked'
            }
        }catch{}
    })

    $f.Add_VisibleChanged({
        param($sender,$e)
        try{
            $native=[NonoNative]::IsFormNativeVisible($sender)
            Log ('mini ticker VisibleChanged state='+$script:TickerMiniState+' wf='+$sender.Visible+' native='+$native)
            if(-not $sender.Visible -and $script:TickerMiniState -ne 'Hidden' -and -not $script:ReallyExit){
                $script:TickerMiniLastError='unexpected Visible=false'
                Set-TickerMiniState 'Error' 'unexpected-hide'
            }
        }catch{}
    })

    $f.Add_SizeChanged({
        try{
            if($null -ne $script:TickerMiniResize){
                $script:TickerMiniResize.Left=[Math]::Max(0,$script:TickerMiniForm.ClientSize.Width-$script:TickerMiniResize.Width)
                $script:TickerMiniResize.Top=[Math]::Max(0,$script:TickerMiniForm.ClientSize.Height-$script:TickerMiniResize.Height)
            }
            if($null -ne $script:TickerMiniStage){
                $script:TickerMiniStage.PerformLayout()
                if($null -ne $script:TickerMiniBrowser -and -not $script:TickerMiniBrowser.IsDisposed){
                    $cw=[Math]::Max(1,$script:TickerMiniStage.ClientSize.Width)
                    $ch=[Math]::Max(1,$script:TickerMiniStage.ClientSize.Height)
                    $script:TickerMiniBrowser.SetBounds(0,0,$cw,$ch)
                    $script:TickerMiniBrowser.PerformLayout()
                }
            }
        }catch{}
    })

    $f.Add_ResizeEnd({
        try{if($script:TickerMiniState -eq 'Resizing'){Update-TickerAutoDockState $true $true}}
        catch{Log ('mini ticker resize completion failed: '+$_.Exception.Message)}
    })

    $script:TickerMiniForm=$f
    $script:TickerMiniStage=$stage
    $script:TickerMiniDrag=$drag
    $script:TickerMiniResize=$resize
    $script:TickerMiniBrowser=$miniBrowser
    Apply-MiniTickerVisuals
}

function Position-TickerMiniWindow {
    Ensure-TickerMiniWindow
    $f=$script:TickerMiniForm
    $w=[Math]::Max(220,[Math]::Min(1600,[int]$script:S.TrayTickerWidth))
    $h=[Math]::Max(26,[Math]::Min(120,[int]$script:S.TrayTickerHeight))
    $x=[int]$script:S.TrayTickerX
    $y=[int]$script:S.TrayTickerY

    $screen=[System.Windows.Forms.Screen]::PrimaryScreen
    try{if($x -ge 0 -and $y -ge 0){$screen=[System.Windows.Forms.Screen]::FromPoint([System.Drawing.Point]::new($x,$y))}}catch{}
    $bounds=$screen.Bounds
    $wa=$screen.WorkingArea
    if($x -lt $bounds.Left -or $x -gt $bounds.Right-80){$x=$wa.Right-$w-20}
    if($y -lt $bounds.Top -or $y -gt $bounds.Bottom-20){$y=$wa.Bottom-$h-8}

    $intended=[System.Drawing.Rectangle]::new([int]$x,[int]$y,[int]$w,[int]$h)
    $task=[NonoNative]::GetTaskbarRect()
    $dock=Test-NonoTickerNearTaskbar $task $intended 28
    if($dock){
        $intended=Get-NonoDockedBounds $task $intended
        Set-TickerMiniState 'Docked' 'restore-geometry-near-taskbar'
        $script:TickerMiniLastDock=(Get-Date).ToString('o')
    }else{
        Set-TickerMiniState 'Floating' 'restore-floating-geometry'
    }

    $script:TickerMiniGeometryInternal=$true
    try{$f.SetBounds($intended.Left,$intended.Top,$intended.Width,$intended.Height)}finally{$script:TickerMiniGeometryInternal=$false}
    $f.TopMost=[bool]$script:S.TrayTickerTopMost
    $f.Opacity=[Math]::Max(0.25,[Math]::Min(1.0,([double]$script:S.TrayTickerOpacity/100.0)))
    Save-TickerMiniGeometry
}

function Show-TickerMiniWindow([string]$Reason='tray-main-hidden') {
    if(-not [bool]$script:S.TrayTickerEnabled){return}
    try{
        Ensure-TickerMiniWindow
        Position-TickerMiniWindow
        $script:TickerMiniLastShowReason=[string]$Reason
        if(-not $script:TickerMiniForm.Visible){$script:TickerMiniForm.Show()}
        $script:TickerMiniForm.PerformLayout()
        Apply-MiniTickerVisuals
        if($script:TickerMiniForm.TopMost){[NonoNative]::KeepTopMostNoActivate($script:TickerMiniForm)}
        Start-MiniTickerAnimation
        Log ('mini ticker shown state='+$script:TickerMiniState+' reason='+$Reason)
    }catch{
        $script:TickerMiniLastError=('show: '+$_.Exception.Message)
        Set-TickerMiniState 'Error' 'show-failed'
        Log ('mini ticker show failed without stopping app: '+$_.Exception.ToString())
    }
}

function Hide-TickerMiniWindow([string]$Reason='unspecified') {
    $script:TickerMiniLastHideReason=[string]$Reason
    try{[void](Capture-TickerPlaybackState $script:TickerMiniBrowser)}catch{}
    try{Save-TickerMiniGeometry}catch{}
    Set-TickerMiniState 'Hidden' $Reason
    try{if($null -ne $script:TickerMiniStartupTimer){$script:TickerMiniStartupTimer.Stop();$script:TickerMiniStartupTimer.Dispose();$script:TickerMiniStartupTimer=$null}}catch{}
    Stop-MiniTickerAnimation
    try{
        if($null -ne $script:TickerMiniForm -and -not $script:TickerMiniForm.IsDisposed -and $script:TickerMiniForm.Visible){
            $script:TickerMiniForm.Hide()
        }
    }catch{
        $script:TickerMiniLastError=('hide: '+$_.Exception.Message)
        Log ('mini ticker hide failed without stopping app: '+$_.Exception.ToString())
    }
    Log ('mini ticker hidden reason='+$Reason)
}

function Hide-ToTray {
    Ensure-Tray
    try{[void](Capture-TickerPlaybackState $TickerBrowser)}catch{}
    $Form.Hide()
    # Tray button hides only the main board.  The floating/docked ticker is the
    # compact replacement view: if enabled and not already visible, create/show
    # it now.  If it is already visible, leave it untouched so the current HTML
    # animation position is not restarted.  Notifications remain active in this compact tray state; only the full main board suppresses them.
    try{
        if([bool]$script:S.TrayTickerEnabled){
            $miniVisible=$false
            try{
                $miniVisible=(Test-TickerMiniShown)
            }catch{}
            if(-not $miniVisible){ Show-TickerMiniWindow }
        }
    }catch{ Log ('tray ticker show failed: '+$_.Exception.Message) }

    # Show the "still running" hint only the first time per process.
    if(-not $script:TrayHintShown){
        $script:TrayHintShown = $true
        try {
            $Tray.BalloonTipTitle = '노노 상태판'
            $Tray.BalloonTipText = '메인 상태판은 트레이로 숨겼습니다. 전광판이 켜져 있으면 그대로 유지되며, 메인 상태판이 숨겨진 트레이 상태에서는 전광판 표시 여부와 관계없이 새 브리핑 알림이 표시됩니다.'
            $Tray.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
            $Tray.ShowBalloonTip(2200)
        } catch {}
    }
}

function Toggle-Window {
    if($Form.Visible){
        Hide-ToTray
    }
    else {
        Ensure-Tray
        Hide-TickerMiniWindow 'toggle-open-main'
        $Form.Show()
        $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
        $Form.Activate()
        Set-Unread $false
        Schedule-MainTickerRender 90
    }
}

function Toggle-Top {
    $Form.TopMost=-not $Form.TopMost
    Apply-ResponsiveLayout
    Save-Settings
}

function Begin-Move {
    try { [NonoNative]::BeginMove($Form) }
    catch { Log ("main move failed: " + $_.Exception.Message) }
}

function Get-NonoCenteredPoint([System.Drawing.Rectangle]$Area,[int]$Width,[int]$Height) {
    # Keep all geometry operands strongly typed. Older settings code allowed a
    # PowerShell Object[] to reach the + operator and raised op_Addition.
    $left=[int]$Area.Left
    $top=[int]$Area.Top
    $aw=[int]$Area.Width
    $ah=[int]$Area.Height
    $dx=[int][Math]::Floor(([double]($aw-$Width))/2.0)
    $dy=[int][Math]::Floor(([double]($ah-$Height))/2.0)
    return [System.Drawing.Point]::new(($left+$dx),($top+$dy))
}

function Invoke-ShowSettingsSafe {
    try {
        Show-Settings
    } catch {
        $line=''
        try { $line=[string]$_.InvocationInfo.ScriptLineNumber } catch {}
        Log ('settings open failed line=' + $line + ' :: ' + $_.Exception.ToString())
        try {
            [void][System.Windows.Forms.MessageBox]::Show(
                '설정창을 열지 못했습니다. 오류는 로그에 기록되었습니다.',
                '노노 위젯 설정',
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            )
        } catch {}
    }
}

function Show-Settings {
    $dlg=New-Object System.Windows.Forms.Form
    $dlg.Text='노노 위젯 설정'
    $dlg.Font=Safe-Font 'Malgun Gothic' 9
    $dlg.FormBorderStyle=[System.Windows.Forms.FormBorderStyle]::Sizable
    $dlg.StartPosition=[System.Windows.Forms.FormStartPosition]::Manual
    $settingsScreen=[System.Windows.Forms.Screen]::FromControl($Form)
    if($null -eq $settingsScreen){$settingsScreen=[System.Windows.Forms.Screen]::PrimaryScreen}
    $settingsWA=[System.Drawing.Rectangle]$settingsScreen.WorkingArea
    $settingsW=[int][Math]::Max(700,[Math]::Min(900,[int]$settingsWA.Width-24))
    $settingsH=[int][Math]::Max(540,[Math]::Min(820,[int]$settingsWA.Height-24))
    $dlg.Size=[System.Drawing.Size]::new($settingsW,$settingsH)
    $dlg.MinimumSize=[System.Drawing.Size]::new(
        [int][Math]::Min(760,$settingsW),
        [int][Math]::Min(620,$settingsH)
    )
    $dlg.Location=Get-NonoCenteredPoint $settingsWA $settingsW $settingsH
    $dlg.AutoScroll=$false
    $dlg.MaximizeBox=$false
    $dlg.MinimizeBox=$false
    $dlg.ShowInTaskbar=$false

    # Snapshot alert settings so Cancel can restore values used by Preview.
    $oldDetailFontName=[string]$script:S.DetailFontName
    $oldDetailFontSize=[double]$script:S.DetailFontSize
    $oldDetailPopupWidth=[int]$script:S.DetailPopupWidth
    $oldDetailPopupHeight=[int]$script:S.DetailPopupHeight
    $oldDetailAutoCloseSeconds=[int]$script:S.DetailAutoCloseSeconds
    $oldDetailCloseEffect=[string]$script:S.DetailCloseEffect
    $oldDetailCompactEnabled=[bool]$script:S.DetailCompactEnabled
    $oldSymbolCompatibilityEnabled=[bool]$script:S.SymbolCompatibilityEnabled
    $oldNotificationSoundEnabled=[bool]$script:S.NotificationSoundEnabled
    $oldNotificationSoundType=[string]$script:S.NotificationSoundType
    $oldDetailPopupEnabled=[bool]$script:S.DetailPopupEnabled
    $oldKeywordFilterEnabled=[bool]$script:S.KeywordFilterEnabled
    $oldAlertKeywords=[string]$script:S.AlertKeywords
    $oldAccentColor=[string]$script:S.AccentColor
    $oldTickerEnabled=[bool]$script:S.TickerEnabled
    $oldTickerPosition=[string]$script:S.TickerPosition
    $oldTickerEffect=[string]$script:S.TickerEffect
    $oldTickerIntervalSeconds=[int]$script:S.TickerIntervalSeconds
    $oldTickerSourceMode=[string]$script:S.TickerSourceMode
    $oldTickerBriefingCount=[int]$script:S.TickerBriefingCount
    $oldTickerFontSize=[double]$script:S.TickerFontSize
    $oldTickerBold=[bool]$script:S.TickerBold
    $oldTickerSpeed=[string]$script:S.TickerSpeed
    $oldTickerRepeatCount=[int]$script:S.TickerRepeatCount
    $oldTickerHoldSeconds=[int]$script:S.TickerHoldSeconds
    $oldTickerOrderMode=[string]$script:S.TickerOrderMode
    $oldTickerPauseOnHover=[bool]$script:S.TickerPauseOnHover
    $oldHistoryRecoveryCount=[int]$script:S.HistoryRecoveryCount
    $oldTrayTickerEnabled=[bool]$script:S.TrayTickerEnabled
    $oldTrayTickerMode=[string]$script:S.TrayTickerMode
    $oldTrayTickerDocked=[bool]$script:S.TrayTickerDocked
    $oldTrayTickerWidth=[int]$script:S.TrayTickerWidth
    $oldTrayTickerHeight=[int]$script:S.TrayTickerHeight
    $oldTrayTickerOpacity=[int]$script:S.TrayTickerOpacity
    $oldTrayTickerTopMost=[bool]$script:S.TrayTickerTopMost
    $oldTrayTickerTaskbarAlign=[string]$script:S.TrayTickerTaskbarAlign
    $oldTrayTickerRightMargin=[int]$script:S.TrayTickerRightMargin

    $settingsRoot=New-Object System.Windows.Forms.Panel
    $settingsRoot.Dock=[System.Windows.Forms.DockStyle]::Fill
    $settingsRoot.Margin=0
    $settingsRoot.Padding=0
    $dlg.Controls.Add($settingsRoot)

    $settingsFooter=New-Object System.Windows.Forms.Panel
    $settingsFooter.Dock=[System.Windows.Forms.DockStyle]::Bottom
    $settingsFooter.Height=76
    $settingsFooter.Margin=0
    $settingsFooter.Padding=0

    $settingsScroll=New-Object System.Windows.Forms.Panel
    $settingsScroll.Dock=[System.Windows.Forms.DockStyle]::Fill
    $settingsScroll.AutoScroll=$true
    $settingsScroll.Padding=New-Object System.Windows.Forms.Padding(0,0,0,16)

    $settingsRoot.Controls.Add($settingsScroll)
    $settingsRoot.Controls.Add($settingsFooter)
    $settingsFooter.BringToFront()

    $table=New-Object System.Windows.Forms.TableLayoutPanel
    $table.Dock=[System.Windows.Forms.DockStyle]::Top
    $table.AutoSize=$true
    $table.AutoSizeMode=[System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $table.Padding=New-Object System.Windows.Forms.Padding(18,18,18,54)
    $settingsScroll.AutoScrollMargin=New-Object System.Drawing.Size(0,40)
    $table.ColumnCount=2
    $table.RowCount=16
    [void]$table.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,165)))
    [void]$table.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
    foreach($rh in @(42,58,42,42,42,42,42,44,44,76,64,90,100,92,200,160)){
        [void]$table.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,$rh)))
    }
    $settingsScroll.Controls.Add($table)

    function Add-Label([string]$text,[int]$row){
        $l=New-Object System.Windows.Forms.Label
        $l.Text=$text
        $l.Dock=[System.Windows.Forms.DockStyle]::Fill
        $l.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
        $table.Controls.Add($l,0,$row)
    }

    $fontPairs=@(
        [pscustomobject]@{D='맑은 고딕';N='Malgun Gothic'},
        [pscustomobject]@{D='맑은 고딕 Semilight';N='Malgun Gothic Semilight'},
        [pscustomobject]@{D='돋움';N='Dotum'},
        [pscustomobject]@{D='굴림';N='Gulim'},
        [pscustomobject]@{D='바탕';N='Batang'},
        [pscustomobject]@{D='궁서';N='Gungsuh'},
        [pscustomobject]@{D='나눔고딕';N='NanumGothic'},
        [pscustomobject]@{D='나눔명조';N='NanumMyeongjo'},
        [pscustomobject]@{D='Noto Sans KR';N='Noto Sans KR'},
        [pscustomobject]@{D='Noto Serif KR';N='Noto Serif KR'}
    )

    Add-Label '테마 / 강조색' 0
    $ThemeAccentPanel=New-Object System.Windows.Forms.TableLayoutPanel
    $ThemeAccentPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $ThemeAccentPanel.ColumnCount=3
    $ThemeAccentPanel.RowCount=1
    $ThemeAccentPanel.Margin=0
    [void]$ThemeAccentPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,58)))
    [void]$ThemeAccentPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,66)))
    [void]$ThemeAccentPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,42)))

    $ThemeBox=New-Object System.Windows.Forms.ComboBox
    $ThemeBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $ThemeBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $themePairs=@(
        [pscustomobject]@{K='Dark';D='다크'},
        [pscustomobject]@{K='Light';D='라이트'},
        [pscustomobject]@{K='Navy';D='네이비'},
        [pscustomobject]@{K='Forest';D='포레스트'},
        [pscustomobject]@{K='Wine';D='와인'},
        [pscustomobject]@{K='PastelSky';D='파스텔 스카이'},
        [pscustomobject]@{K='PastelMint';D='파스텔 민트'},
        [pscustomobject]@{K='PastelLavender';D='파스텔 라벤더'}
    )
    $tsel=0
    for($i=0;$i -lt $themePairs.Count;$i++){
        [void]$ThemeBox.Items.Add($themePairs[$i].D)
        if($themePairs[$i].K -eq [string]$script:S.Theme){$tsel=$i}
    }
    $ThemeBox.SelectedIndex=$tsel
    $ThemeAccentPanel.Controls.Add($ThemeBox,0,0)

    $AccentLabel=New-Object System.Windows.Forms.Label
    $AccentLabel.Text='강조색'
    $AccentLabel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $AccentLabel.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
    $ThemeAccentPanel.Controls.Add($AccentLabel,1,0)

    $AccentBox=New-Object System.Windows.Forms.ComboBox
    $AccentBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $AccentBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $accentPairs=@(
        [pscustomobject]@{K='Theme';D='테마 기본'},
        [pscustomobject]@{K='Lavender';D='라벤더'},
        [pscustomobject]@{K='Sky';D='스카이'},
        [pscustomobject]@{K='Mint';D='민트'},
        [pscustomobject]@{K='Coral';D='코랄'},
        [pscustomobject]@{K='Pink';D='핑크'}
    )
    $asel=0
    for($i=0;$i -lt $accentPairs.Count;$i++){
        [void]$AccentBox.Items.Add($accentPairs[$i].D)
        if($accentPairs[$i].K -eq [string]$script:S.AccentColor){$asel=$i}
    }
    $AccentBox.SelectedIndex=$asel
    $ThemeAccentPanel.Controls.Add($AccentBox,2,0)
    $table.Controls.Add($ThemeAccentPanel,1,0)

    Add-Label '메인 투명도' 1
    $OpacityPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $OpacityPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $OpacityPanel.WrapContents=$false
    $Opacity=New-Object System.Windows.Forms.TrackBar
    $Opacity.Minimum=35
    $Opacity.Maximum=100
    $Opacity.Value=[Math]::Max(35,[Math]::Min(100,[int]$script:S.Opacity))
    $Opacity.Width=220
    $Opacity.TickFrequency=5
    $OpacityValue=New-Object System.Windows.Forms.Label
    $OpacityValue.Text=("$($Opacity.Value)%")
    $OpacityValue.AutoSize=$true
    $OpacityValue.Padding=New-Object System.Windows.Forms.Padding(4,8,0,0)
    $OpacityPanel.Controls.Add($Opacity)
    $OpacityPanel.Controls.Add($OpacityValue)
    $table.Controls.Add($OpacityPanel,1,1)

    Add-Label '메인 폰트' 2
    $FontBox=New-Object System.Windows.Forms.ComboBox
    $FontBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $FontBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $fsel=0
    for($i=0;$i -lt $fontPairs.Count;$i++){
        [void]$FontBox.Items.Add($fontPairs[$i].D)
        if($fontPairs[$i].N -eq [string]$script:S.FontName){$fsel=$i}
    }
    $FontBox.SelectedIndex=$fsel
    $table.Controls.Add($FontBox,1,2)

    Add-Label '메인 글자 크기' 3
    $FontSize=New-Object System.Windows.Forms.NumericUpDown
    $FontSize.Minimum=8; $FontSize.Maximum=24; $FontSize.DecimalPlaces=1; $FontSize.Increment=[decimal]0.5
    $FontSize.Value=[decimal][Math]::Max(8,[Math]::Min(24,[double]$script:S.FontSize))
    $table.Controls.Add($FontSize,1,3)

    Add-Label '메인 창' 4
    $TopCheck=New-Object System.Windows.Forms.CheckBox
    $TopCheck.Text='항상 위'
    $TopCheck.Checked=$Form.TopMost
    $TopCheck.AutoSize=$true
    $TopCheck.Dock=[System.Windows.Forms.DockStyle]::Fill
    $table.Controls.Add($TopCheck,1,4)

    Add-Label '알림창 폰트' 5
    $DetailFontBox=New-Object System.Windows.Forms.ComboBox
    $DetailFontBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $DetailFontBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $dfsel=0
    for($i=0;$i -lt $fontPairs.Count;$i++){
        [void]$DetailFontBox.Items.Add($fontPairs[$i].D)
        if($fontPairs[$i].N -eq [string]$script:S.DetailFontName){$dfsel=$i}
    }
    $DetailFontBox.SelectedIndex=$dfsel
    $table.Controls.Add($DetailFontBox,1,5)

    Add-Label '알림창 글자 크기' 6
    $DetailFontSize=New-Object System.Windows.Forms.NumericUpDown
    $DetailFontSize.Minimum=8; $DetailFontSize.Maximum=24; $DetailFontSize.DecimalPlaces=1; $DetailFontSize.Increment=[decimal]0.5
    $DetailFontSize.Value=[decimal][Math]::Max(8,[Math]::Min(24,[double]$script:S.DetailFontSize))
    $table.Controls.Add($DetailFontSize,1,6)

    Add-Label '알림창 크기' 7
    $SizePanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $SizePanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $SizePanel.WrapContents=$false
    $PopupWidth=New-Object System.Windows.Forms.NumericUpDown
    $PopupWidth.Minimum=360; $PopupWidth.Maximum=1200; $PopupWidth.Value=[decimal][Math]::Max(360,[Math]::Min(1200,[int]$script:S.DetailPopupWidth))
    $PopupWidth.Width=85
    $xLabel=New-Object System.Windows.Forms.Label
    $xLabel.Text=' × '; $xLabel.AutoSize=$true; $xLabel.Padding=New-Object System.Windows.Forms.Padding(4,5,4,0)
    $PopupHeight=New-Object System.Windows.Forms.NumericUpDown
    $PopupHeight.Minimum=220; $PopupHeight.Maximum=900; $PopupHeight.Value=[decimal][Math]::Max(220,[Math]::Min(900,[int]$script:S.DetailPopupHeight))
    $PopupHeight.Width=85
    $sizeHint=New-Object System.Windows.Forms.Label
    $sizeHint.Text='px · 실제 알림창에서 조절한 크기도 기억'; $sizeHint.AutoSize=$true; $sizeHint.Padding=New-Object System.Windows.Forms.Padding(8,5,0,0)
    $SizePanel.Controls.Add($PopupWidth); $SizePanel.Controls.Add($xLabel); $SizePanel.Controls.Add($PopupHeight); $SizePanel.Controls.Add($sizeHint)
    $table.Controls.Add($SizePanel,1,7)

    Add-Label '자동 종료' 8
    $AutoPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $AutoPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $AutoPanel.WrapContents=$false
    $AutoSeconds=New-Object System.Windows.Forms.NumericUpDown
    $AutoSeconds.Minimum=0; $AutoSeconds.Maximum=120
    $AutoSeconds.Value=[decimal][Math]::Max(0,[Math]::Min(120,[int]$script:S.DetailAutoCloseSeconds))
    $AutoSeconds.Width=75
    $secLabel=New-Object System.Windows.Forms.Label
    $secLabel.Text='초 (0 = 안 닫힘)'; $secLabel.AutoSize=$true; $secLabel.Padding=New-Object System.Windows.Forms.Padding(5,5,16,0)
    $EffectBox=New-Object System.Windows.Forms.ComboBox
    $EffectBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $EffectBox.Width=140
    [void]$EffectBox.Items.Add('스르르 사라짐')
    [void]$EffectBox.Items.Add('바로 닫기')
    $EffectBox.SelectedIndex=if([string]$script:S.DetailCloseEffect -eq 'Instant'){1}else{0}
    $AutoPanel.Controls.Add($AutoSeconds); $AutoPanel.Controls.Add($secLabel); $AutoPanel.Controls.Add($EffectBox)
    $table.Controls.Add($AutoPanel,1,8)

    Add-Label '알림 내용' 9
    $ContentPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $ContentPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $ContentPanel.FlowDirection=[System.Windows.Forms.FlowDirection]::TopDown
    $ContentPanel.WrapContents=$false
    $ContentPanel.AutoScroll=$false
    $ContentPanel.Padding=New-Object System.Windows.Forms.Padding(0,4,0,0)

    $CompactCheck=New-Object System.Windows.Forms.CheckBox
    $CompactCheck.Text='알림창 상단 5줄 요약 표시 — 아래에는 전체 답변을 스크롤로 표시'
    $CompactCheck.Checked=[bool]$script:S.DetailCompactEnabled
    $CompactCheck.AutoSize=$true
    $CompactCheck.Margin=New-Object System.Windows.Forms.Padding(0,0,0,7)

    # User-facing setting is phrased positively: original emoji is the default.
    $OriginalEmojiCheck=New-Object System.Windows.Forms.CheckBox
    $OriginalEmojiCheck.Text='원본 이모지 그대로 표시 (🎮 📈 ⚽ 🐶)'
    $OriginalEmojiCheck.Checked=(-not [bool]$script:S.SymbolCompatibilityEnabled)
    $OriginalEmojiCheck.AutoSize=$true
    $OriginalEmojiCheck.Margin=New-Object System.Windows.Forms.Padding(0,0,0,0)

    $ContentPanel.Controls.Add($CompactCheck)
    $ContentPanel.Controls.Add($OriginalEmojiCheck)
    $table.Controls.Add($ContentPanel,1,9)

    Add-Label '알림음' 10
    $SoundPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $SoundPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $SoundPanel.WrapContents=$false
    $SoundCheck=New-Object System.Windows.Forms.CheckBox
    $SoundCheck.Text='알림음 재생'; $SoundCheck.Checked=[bool]$script:S.NotificationSoundEnabled; $SoundCheck.AutoSize=$true
    $SoundBox=New-Object System.Windows.Forms.ComboBox
    $SoundBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    $SoundBox.Width=205

    # Actual bundled WAV files: each choice is a genuinely different sound.
    $soundPairs=@(
        [pscustomobject]@{K='ClassicDingDong';D='딩동 클래식'},
        [pscustomobject]@{K='SparkleChime';D='반짝 차임'},
        [pscustomobject]@{K='TokTok';D='톡톡 메신저'},
        [pscustomobject]@{K='BubblePop';D='버블 팝'},
        [pscustomobject]@{K='RetroLogin';D='레트로 로그인'},
        [pscustomobject]@{K='GlassDrop';D='유리방울'},
        [pscustomobject]@{K='FreshArrival';D='산뜻한 도착'},
        [pscustomobject]@{K='SoftBell';D='포근한 벨'},
        [pscustomobject]@{K='QuickAlert';D='빠른 알림'},
        [pscustomobject]@{K='CalmTwoTone';D='잔잔한 두음'}
    )

    $soundSel=0
    for($i=0;$i -lt $soundPairs.Count;$i++){
        [void]$SoundBox.Items.Add($soundPairs[$i].D)
        if($soundPairs[$i].K -eq [string]$script:S.NotificationSoundType){
            $soundSel=$i
        }
    }
    $SoundBox.SelectedIndex=$soundSel
    $SoundTest=New-Object System.Windows.Forms.Button
    $SoundTest.Text='소리 테스트'; $SoundTest.Width=95; $SoundTest.Height=28
    $SoundPanel.Controls.Add($SoundCheck); $SoundPanel.Controls.Add($SoundBox); $SoundPanel.Controls.Add($SoundTest)
    $table.Controls.Add($SoundPanel,1,10)

    Add-Label '알림 표시' 11
    $NotifyPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $NotifyPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $NotifyPanel.FlowDirection=[System.Windows.Forms.FlowDirection]::TopDown
    $NotifyPanel.WrapContents=$false
    $DetailCheck=New-Object System.Windows.Forms.CheckBox
    $DetailCheck.Text='긴 상세 알림창 표시'; $DetailCheck.Checked=[bool]$script:S.DetailPopupEnabled; $DetailCheck.AutoSize=$true
    $NotifyModeHint=New-Object System.Windows.Forms.Label
    $NotifyModeHint.Text='※ 실제 새 답변 알림은 메인 상태판이 트레이로 숨겨진 동안 표시됩니다. 플로팅/도킹 전광판은 알림을 막지 않습니다.'
    $NotifyModeHint.AutoSize=$true
    $NotifyModeHint.ForeColor=[System.Drawing.Color]::DimGray
    $NotifyPanel.Controls.Add($DetailCheck); $NotifyPanel.Controls.Add($NotifyModeHint)
    $table.Controls.Add($NotifyPanel,1,11)

    Add-Label '알림 조건' 12
    $KeywordPanel=New-Object System.Windows.Forms.TableLayoutPanel
    $KeywordPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $KeywordPanel.RowCount=3
    $KeywordPanel.ColumnCount=1
    $KeywordPanel.Margin=0
    [void]$KeywordPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,26)))
    [void]$KeywordPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,30)))
    [void]$KeywordPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))

    $KeywordCheck=New-Object System.Windows.Forms.CheckBox
    $KeywordCheck.Text='특정 키워드가 있는 답변만 알림'
    $KeywordCheck.Checked=[bool]$script:S.KeywordFilterEnabled
    $KeywordCheck.AutoSize=$true
    $KeywordCheck.Dock=[System.Windows.Forms.DockStyle]::Fill

    $KeywordBox=New-Object System.Windows.Forms.TextBox
    $KeywordBox.Text=[string]$script:S.AlertKeywords
    $KeywordBox.Dock=[System.Windows.Forms.DockStyle]::Fill

    $KeywordHint=New-Object System.Windows.Forms.Label
    $KeywordHint.Text='쉼표로 여러 개 입력 · 하나라도 포함되면 알림  (예: 브리핑, TSLL, 원스휴먼)'
    $KeywordHint.ForeColor=[System.Drawing.Color]::DimGray
    $KeywordHint.AutoSize=$true
    $KeywordHint.Dock=[System.Windows.Forms.DockStyle]::Fill
    $KeywordHint.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft

    $KeywordPanel.Controls.Add($KeywordCheck,0,0)
    $KeywordPanel.Controls.Add($KeywordBox,0,1)
    $KeywordPanel.Controls.Add($KeywordHint,0,2)
    $table.Controls.Add($KeywordPanel,1,12)

    Add-Label '누락 브리핑 복구' 13
    $RecoveryWrap=New-Object System.Windows.Forms.TableLayoutPanel
    $RecoveryWrap.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RecoveryWrap.ColumnCount=1
    $RecoveryWrap.RowCount=2
    $RecoveryWrap.Margin=0
    [void]$RecoveryWrap.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
    [void]$RecoveryWrap.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Percent,100)))
    $RecoveryPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $RecoveryPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RecoveryPanel.WrapContents=$false
    $RecoveryLabel=New-Object System.Windows.Forms.Label
    $RecoveryLabel.Text='수동 복구 · 최근'
    $RecoveryLabel.AutoSize=$true
    $RecoveryLabel.Padding=New-Object System.Windows.Forms.Padding(0,10,3,0)
    $RecoveryPanel.Controls.Add($RecoveryLabel)
    $RecoveryCount=New-Object System.Windows.Forms.NumericUpDown
    $RecoveryCount.Minimum=1
    $RecoveryCount.Maximum=50
    $RecoveryCount.Value=[decimal][Math]::Max(1,[Math]::Min(50,[int]$script:S.HistoryRecoveryCount))
    $RecoveryCount.Width=58
    $RecoveryPanel.Controls.Add($RecoveryCount)
    $RecoverySuffix=New-Object System.Windows.Forms.Label
    $RecoverySuffix.Text='회'
    $RecoverySuffix.AutoSize=$true
    $RecoverySuffix.Padding=New-Object System.Windows.Forms.Padding(2,10,8,0)
    $RecoveryPanel.Controls.Add($RecoverySuffix)
    $RecoveryNow=New-Object System.Windows.Forms.Button
    $RecoveryNow.Text='지금 복구 실행'
    $RecoveryNow.AutoSize=$true
    $RecoveryPanel.Controls.Add($RecoveryNow)

    $RecoveryStatus=New-Object System.Windows.Forms.Label
    $RecoveryStatus.Text=[string]$script:HistoryRecoveryStatusText
    $RecoveryStatus.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RecoveryStatus.ForeColor=[System.Drawing.Color]::DimGray
    $RecoveryStatus.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft

    $RecoveryWrap.Controls.Add($RecoveryPanel,0,0)
    $RecoveryWrap.Controls.Add($RecoveryStatus,0,1)
    $table.Controls.Add($RecoveryWrap,1,13)
    $script:HistoryRecoveryStatusLabel=$RecoveryStatus

    $RecoveryNow.Add_Click({
        try{
            $script:S.HistoryRecoveryCount=[int]$RecoveryCount.Value
            $script:HistoryRecoveryTarget=[Math]::Max(1,[Math]::Min(50,[int]$script:S.HistoryRecoveryCount))
            Stop-HistoryRecovery 'manual-restart'
            $script:HistoryRecoveryStarted=$false
            if($script:WebView2Connected){
                Start-HistoryRecovery
            }else{
                Set-HistoryRecoveryStatus 'WebView2 연결 후 실행 가능'
            }
        }catch{
            Set-HistoryRecoveryStatus ('복구 실행 오류: '+$_.Exception.Message)
        }
    })

    Add-Label '브리핑 전광판' 14
    $TickerSettings=New-Object System.Windows.Forms.TableLayoutPanel
    $TickerSettings.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.ColumnCount=4
    $TickerSettings.RowCount=4
    $TickerSettings.Margin=0
    [void]$TickerSettings.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,25)))
    [void]$TickerSettings.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,25)))
    [void]$TickerSettings.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,25)))
    [void]$TickerSettings.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,25)))

    $TickerCheck=New-Object System.Windows.Forms.CheckBox
    $TickerCheck.Text='메인 전광판 사용'
    $TickerCheck.Checked=[bool]$script:S.TickerEnabled
    $TickerCheck.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerCheck,0,0)

    $TickerPositionBox=New-Object System.Windows.Forms.ComboBox
    $TickerPositionBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerPositionBox.Items.Add('상단')
    [void]$TickerPositionBox.Items.Add('하단')
    $TickerPositionBox.SelectedIndex=if([string]$script:S.TickerPosition -eq 'Bottom'){1}else{0}
    $TickerPositionBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerPositionBox,1,0)

    $TickerEffectBox=New-Object System.Windows.Forms.ComboBox
    $TickerEffectBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerEffectBox.Items.Add('우→좌 뉴스')
    [void]$TickerEffectBox.Items.Add('위→아래 롤링')
    [void]$TickerEffectBox.Items.Add('페이드 전환')
    $TickerEffectBox.SelectedIndex=switch([string]$script:S.TickerEffect){'SlideDown'{1};'Fade'{2};default{0}}
    $TickerEffectBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerEffectBox,2,0)

    $TickerSourceBox=New-Object System.Windows.Forms.ComboBox
    $TickerSourceBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerSourceBox.Items.Add('최근 N회')
    [void]$TickerSourceBox.Items.Add('오늘 브리핑')
    $TickerSourceBox.SelectedIndex=if([string]$script:S.TickerSourceMode -eq 'Today'){1}else{0}
    $TickerSourceBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerSourceBox,3,0)

    $TickerCountPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $TickerCountPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerCountPanel.WrapContents=$false
    $TickerCountLabel=New-Object System.Windows.Forms.Label
    $TickerCountLabel.Text='최근'
    $TickerCountLabel.AutoSize=$true
    $TickerCountLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,2,0)
    $TickerCount=New-Object System.Windows.Forms.NumericUpDown
    $TickerCount.Minimum=1
    $TickerCount.Maximum=20
    $TickerCount.Value=[decimal][Math]::Max(1,[Math]::Min(20,[int]$script:S.TickerBriefingCount))
    $TickerCount.Width=52
    $TickerCountSuffix=New-Object System.Windows.Forms.Label
    $TickerCountSuffix.Text='회'
    $TickerCountSuffix.AutoSize=$true
    $TickerCountSuffix.Padding=New-Object System.Windows.Forms.Padding(2,7,0,0)
    $TickerCountPanel.Controls.Add($TickerCountLabel)
    $TickerCountPanel.Controls.Add($TickerCount)
    $TickerCountPanel.Controls.Add($TickerCountSuffix)
    $TickerSettings.Controls.Add($TickerCountPanel,0,1)

    $TickerFontPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $TickerFontPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerFontPanel.WrapContents=$false
    $TickerFontLabel=New-Object System.Windows.Forms.Label
    $TickerFontLabel.Text='글자'
    $TickerFontLabel.AutoSize=$true
    $TickerFontLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,3,0)
    $TickerFontSize=New-Object System.Windows.Forms.NumericUpDown
    $TickerFontSize.Minimum=8
    $TickerFontSize.Maximum=20
    $TickerFontSize.DecimalPlaces=1
    $TickerFontSize.Increment=[decimal]0.5
    $TickerFontSize.Value=[decimal][Math]::Max(8,[Math]::Min(20,[double]$script:S.TickerFontSize))
    $TickerFontSize.Width=58
    $TickerBoldCheck=New-Object System.Windows.Forms.CheckBox
    $TickerBoldCheck.Text='굵게'
    $TickerBoldCheck.Checked=[bool]$script:S.TickerBold
    $TickerBoldCheck.AutoSize=$true
    $TickerBoldCheck.Padding=New-Object System.Windows.Forms.Padding(7,4,0,0)
    $TickerFontPanel.Controls.Add($TickerFontLabel)
    $TickerFontPanel.Controls.Add($TickerFontSize)
    $TickerFontPanel.Controls.Add($TickerBoldCheck)
    $TickerSettings.Controls.Add($TickerFontPanel,1,1)

    $TickerSpeedBox=New-Object System.Windows.Forms.ComboBox
    $TickerSpeedBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerSpeedBox.Items.Add('속도: 느림')
    [void]$TickerSpeedBox.Items.Add('속도: 보통')
    [void]$TickerSpeedBox.Items.Add('속도: 빠름')
    $TickerSpeedBox.SelectedIndex=switch([string]$script:S.TickerSpeed){'Slow'{0};'Fast'{2};default{1}}
    $TickerSpeedBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.Controls.Add($TickerSpeedBox,2,1)

    $RepeatPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $RepeatPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $RepeatPanel.WrapContents=$false
    $RepeatLabel=New-Object System.Windows.Forms.Label
    $RepeatLabel.Text='뉴스 반복'
    $RepeatLabel.AutoSize=$true
    $RepeatLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,3,0)
    $TickerRepeat=New-Object System.Windows.Forms.NumericUpDown
    $TickerRepeat.Minimum=1
    $TickerRepeat.Maximum=5
    $TickerRepeat.Value=[decimal][Math]::Max(1,[Math]::Min(5,[int]$script:S.TickerRepeatCount))
    $TickerRepeat.Width=48
    $RepeatPanel.Controls.Add($RepeatLabel)
    $RepeatPanel.Controls.Add($TickerRepeat)
    $TickerSettings.Controls.Add($RepeatPanel,3,1)

    $HoldPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $HoldPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $HoldPanel.WrapContents=$false
    $HoldLabel=New-Object System.Windows.Forms.Label
    $HoldLabel.Text='롤링/페이드 유지'
    $HoldLabel.AutoSize=$true
    $HoldLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,3,0)
    $TickerHold=New-Object System.Windows.Forms.NumericUpDown
    $TickerHold.Minimum=1
    $TickerHold.Maximum=15
    $TickerHold.Value=[decimal][Math]::Max(1,[Math]::Min(15,[int]$script:S.TickerHoldSeconds))
    $TickerHold.Width=48
    $HoldSuffix=New-Object System.Windows.Forms.Label
    $HoldSuffix.Text='초'
    $HoldSuffix.AutoSize=$true
    $HoldSuffix.Padding=New-Object System.Windows.Forms.Padding(2,7,0,0)
    $HoldPanel.Controls.Add($HoldLabel)
    $HoldPanel.Controls.Add($TickerHold)
    $HoldPanel.Controls.Add($HoldSuffix)
    $TickerSettings.SetColumnSpan($HoldPanel,2)
    $TickerSettings.Controls.Add($HoldPanel,0,2)

    $TickerOrderBox=New-Object System.Windows.Forms.ComboBox
    $TickerOrderBox.DropDownStyle=[System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$TickerOrderBox.Items.Add('순환: 순서대로')
    [void]$TickerOrderBox.Items.Add('순환: 랜덤')
    $TickerOrderBox.SelectedIndex=if([string]$script:S.TickerOrderMode -eq 'Random'){1}else{0}
    $TickerOrderBox.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerSettings.SetColumnSpan($TickerOrderBox,2)
    $TickerSettings.Controls.Add($TickerOrderBox,2,2)

    $TickerHelp=New-Object System.Windows.Forms.Label
    $TickerHelp.Text='최근 N회는 최신 N개 브리핑의 모든 표시 파트를 롤링 풀로 사용합니다. 새 브리핑이 들어오면 가장 오래된 브리핑은 자동 제외 · 랜덤은 직전 파트 중복 없이 무작위.'
    $TickerHelp.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TickerHelp.AutoSize=$false
    $TickerHelp.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
    $TickerHelp.ForeColor=[System.Drawing.Color]::DimGray
    $TickerSettings.SetColumnSpan($TickerHelp,4)
    $TickerSettings.Controls.Add($TickerHelp,0,3)
    $table.Controls.Add($TickerSettings,1,14)

    $TickerCount.Enabled=($TickerSourceBox.SelectedIndex -eq 0)
    $TickerSourceBox.Add_SelectedIndexChanged({$TickerCount.Enabled=($TickerSourceBox.SelectedIndex -eq 0)})

    Add-Label '플로팅 전광판' 15
    $TrayTickerPanel=New-Object System.Windows.Forms.TableLayoutPanel
    $TrayTickerPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayTickerPanel.ColumnCount=5
    $TrayTickerPanel.RowCount=2
    $TrayTickerPanel.Margin=0
    [void]$TrayTickerPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,42)))
    [void]$TrayTickerPanel.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::Absolute,112)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,130)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,145)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,145)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,145)))
    [void]$TrayTickerPanel.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))

    $TrayTickerCheck=New-Object System.Windows.Forms.CheckBox
    $TrayTickerCheck.Text='플로팅 전광판 사용'
    $TrayTickerCheck.Checked=[bool]$script:S.TrayTickerEnabled
    $TrayTickerCheck.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayTickerPanel.Controls.Add($TrayTickerCheck,0,0)

    $TrayModeInfo=New-Object System.Windows.Forms.Label
    $TrayModeInfo.Text='자동 도킹'
    $TrayModeInfo.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayModeInfo.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
    $TrayModeInfo.ForeColor=[System.Drawing.Color]::DimGray
    $TrayTickerPanel.Controls.Add($TrayModeInfo,1,0)

    $TrayDockInfo=New-Object System.Windows.Forms.Label
    $TrayDockInfo.Text='놓은 위치 유지'
    $TrayDockInfo.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayDockInfo.TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter
    $TrayDockInfo.ForeColor=[System.Drawing.Color]::DimGray
    $TrayTickerPanel.Controls.Add($TrayDockInfo,2,0)

    $TraySizePanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $TraySizePanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TraySizePanel.WrapContents=$false
    $TrayW=New-Object System.Windows.Forms.NumericUpDown
    $TrayW.Minimum=220;$TrayW.Maximum=1600;$TrayW.Value=[decimal][Math]::Max(220,[Math]::Min(1600,[int]$script:S.TrayTickerWidth));$TrayW.Width=62
    $TrayX=New-Object System.Windows.Forms.Label;$TrayX.Text='×';$TrayX.AutoSize=$true;$TrayX.Padding=New-Object System.Windows.Forms.Padding(2,7,2,0)
    $TrayH=New-Object System.Windows.Forms.NumericUpDown
    $TrayH.Minimum=26;$TrayH.Maximum=120;$TrayH.Value=[decimal][Math]::Max(26,[Math]::Min(120,[int]$script:S.TrayTickerHeight));$TrayH.Width=56
    $TraySizePanel.Controls.Add($TrayW);$TraySizePanel.Controls.Add($TrayX);$TraySizePanel.Controls.Add($TrayH)
    $TrayTickerPanel.Controls.Add($TraySizePanel,3,0)

    $TrayOpacityPanel=New-Object System.Windows.Forms.FlowLayoutPanel
    $TrayOpacityPanel.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayOpacityPanel.WrapContents=$false
    $TrayOpacityLabel=New-Object System.Windows.Forms.Label;$TrayOpacityLabel.Text='투명';$TrayOpacityLabel.AutoSize=$true;$TrayOpacityLabel.Padding=New-Object System.Windows.Forms.Padding(0,7,3,0)
    $TrayOpacity=New-Object System.Windows.Forms.NumericUpDown
    $TrayOpacity.Minimum=25;$TrayOpacity.Maximum=100;$TrayOpacity.Value=[decimal][Math]::Max(25,[Math]::Min(100,[int]$script:S.TrayTickerOpacity));$TrayOpacity.Width=55
    $TrayOpacityPanel.Controls.Add($TrayOpacityLabel);$TrayOpacityPanel.Controls.Add($TrayOpacity)
    $TrayTickerPanel.Controls.Add($TrayOpacityPanel,4,0)

    $TrayTopCheck=New-Object System.Windows.Forms.CheckBox
    $TrayTopCheck.Text='항상 위'
    $TrayTopCheck.Checked=[bool]$script:S.TrayTickerTopMost
    $TrayTopCheck.AutoSize=$true
    $TrayTopCheck.Padding=New-Object System.Windows.Forms.Padding(0,7,12,0)
    $TrayTickerPanel.Controls.Add($TrayTopCheck,0,1)

    $PauseHoverCheck=New-Object System.Windows.Forms.CheckBox
    $PauseHoverCheck.Text='마우스 올리면 일시정지'
    $PauseHoverCheck.Checked=[bool]$script:S.TickerPauseOnHover
    $PauseHoverCheck.AutoSize=$true
    $PauseHoverCheck.Padding=New-Object System.Windows.Forms.Padding(0,7,12,0)
    $TrayTickerPanel.Controls.Add($PauseHoverCheck,1,1)

    $TrayHelp=New-Object System.Windows.Forms.Label
    $TrayHelp.Text='점=이동 · 더블클릭=기본크기 · 작업표시줄에 놓으면 바로 위에 고정 · 밖으로 빼면 해제 · 우하단=크기조절'
    $TrayHelp.Dock=[System.Windows.Forms.DockStyle]::Fill
    $TrayHelp.AutoSize=$false
    $TrayHelp.Padding=New-Object System.Windows.Forms.Padding(0,4,0,0)
    $TrayHelp.TextAlign=[System.Drawing.ContentAlignment]::MiddleLeft
    $TrayHelp.ForeColor=[System.Drawing.Color]::DimGray
    $TrayTickerPanel.SetColumnSpan($TrayHelp,3)
    $TrayTickerPanel.Controls.Add($TrayHelp,2,1)
    $table.Controls.Add($TrayTickerPanel,1,15)


    $Buttons=New-Object System.Windows.Forms.TableLayoutPanel
    $Buttons.Dock=[System.Windows.Forms.DockStyle]::Fill
    $Buttons.Margin=0
    $Buttons.Padding=New-Object System.Windows.Forms.Padding(10,8,18,8)
    $Buttons.ColumnCount=3
    [void]$Buttons.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Percent,100)))
    [void]$Buttons.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,95)))
    [void]$Buttons.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute,95)))
    $LeftActions=New-Object System.Windows.Forms.FlowLayoutPanel
    $LeftActions.Dock=[System.Windows.Forms.DockStyle]::Fill
    $LeftActions.WrapContents=$false
    $LeftActions.Margin=0
    $Preview=New-Object System.Windows.Forms.Button
    $Preview.Text='샘플 알림 보기'; $Preview.Width=125; $Preview.Height=34
    $UpdateCheck=New-Object System.Windows.Forms.Button
    $UpdateCheck.Text='업데이트 확인'; $UpdateCheck.Width=115; $UpdateCheck.Height=34
    $LeftActions.Controls.Add($Preview); $LeftActions.Controls.Add($UpdateCheck)
    $Cancel=New-Object System.Windows.Forms.Button
    $Cancel.Text='취소'; $Cancel.Width=88; $Cancel.Height=34; $Cancel.Anchor=[System.Windows.Forms.AnchorStyles]::None
    $Apply=New-Object System.Windows.Forms.Button
    $Apply.Text='적용'; $Apply.Width=88; $Apply.Height=34; $Apply.Anchor=[System.Windows.Forms.AnchorStyles]::None
    $Buttons.Controls.Add($LeftActions,0,0); $Buttons.Controls.Add($Cancel,1,0); $Buttons.Controls.Add($Apply,2,0)
    $settingsFooter.Controls.Add($Buttons)
    $TrayW.Enabled=[bool]$TrayTickerCheck.Checked
    $TrayH.Enabled=[bool]$TrayTickerCheck.Checked
    $TrayOpacity.Enabled=[bool]$TrayTickerCheck.Checked
    $TrayTopCheck.Enabled=[bool]$TrayTickerCheck.Checked
    $PauseHoverCheck.Enabled=[bool]$TrayTickerCheck.Checked
    $TrayTickerCheck.Add_CheckedChanged({
        $v=[bool]$TrayTickerCheck.Checked
        $TrayW.Enabled=$v;$TrayH.Enabled=$v;$TrayOpacity.Enabled=$v;$TrayTopCheck.Enabled=$v;$PauseHoverCheck.Enabled=$v
    })

    $KeywordBox.Enabled=[bool]$KeywordCheck.Checked
    $KeywordCheck.Add_CheckedChanged({
        $KeywordBox.Enabled=[bool]$KeywordCheck.Checked
    })

    $oldOpacity=$Form.Opacity
    $Opacity.Add_ValueChanged({
        $OpacityValue.Text=("$($Opacity.Value)%")
        $Form.Opacity=[double]$Opacity.Value/100.0
    })

    $SoundTest.Add_Click({
        $script:S.NotificationSoundEnabled=[bool]$SoundCheck.Checked
        $script:S.NotificationSoundType=$soundPairs[$SoundBox.SelectedIndex].K
        Play-NotificationSound
    })

    $UpdateCheck.Add_Click({ Invoke-NonoUpdateCheck $false })

    $Preview.Add_Click({
        # Apply CURRENT controls only to the live preview; no Nono message needed.
        $script:S.DetailFontName=$fontPairs[$DetailFontBox.SelectedIndex].N
        $script:S.DetailFontSize=[double]$DetailFontSize.Value
        $script:S.DetailPopupWidth=[int]$PopupWidth.Value
        $script:S.DetailPopupHeight=[int]$PopupHeight.Value
        $script:S.DetailAutoCloseSeconds=[int]$AutoSeconds.Value
        $script:S.DetailCloseEffect=if($EffectBox.SelectedIndex -eq 1){'Instant'}else{'Fade'}
        $script:S.DetailCompactEnabled=[bool]$CompactCheck.Checked
        $script:S.SymbolCompatibilityEnabled=(-not [bool]$OriginalEmojiCheck.Checked)
        $script:S.NotificationSoundEnabled=[bool]$SoundCheck.Checked
        $script:S.NotificationSoundType=$soundPairs[$SoundBox.SelectedIndex].K

        if($script:S.NotificationSoundEnabled){ Play-NotificationSound }

        $sample=@"
🎮 원스휴먼 오늘 점검 보상: 스타크롬 1,000개
📈 테슬라 주총 관련 새 소식과 장중 움직임 체크
⚽ 아스날 경기 전 부상자·선발 변화 업데이트
🐶 뚜뚜 일정: 내일 오후 미용 예약 확인
📰 오늘의 커뮤니티·핫이슈 한 줄 추가 확인

자세히 보기 · 샘플 알림
이 버튼은 노노에게 메시지를 보내지 않고 현재 알림창의 크기, 폰트, 글자크기,
자동 종료 방식과 '내용 간략화 ON/OFF'를 바로 확인하기 위한 테스트입니다.
간략화를 끄면 이런 긴 문장도 잘리지 않고 전체 내용이 스크롤로 표시됩니다.
"@
        $script:PreviewWidthControl=$PopupWidth
        $script:PreviewHeightControl=$PopupHeight
        Show-DetailedPopup '샘플 알림' $sample | Out-Null
    })

    $Cancel.Add_Click({
        $Form.Opacity=$oldOpacity
        $script:S.DetailFontName=$oldDetailFontName
        $script:S.DetailFontSize=$oldDetailFontSize
        $script:S.DetailPopupWidth=$oldDetailPopupWidth
        $script:S.DetailPopupHeight=$oldDetailPopupHeight
        $script:S.DetailAutoCloseSeconds=$oldDetailAutoCloseSeconds
        $script:S.DetailCloseEffect=$oldDetailCloseEffect
        $script:S.DetailCompactEnabled=$oldDetailCompactEnabled
        $script:S.SymbolCompatibilityEnabled=$oldSymbolCompatibilityEnabled
        $script:S.NotificationSoundEnabled=$oldNotificationSoundEnabled
        $script:S.NotificationSoundType=$oldNotificationSoundType
        $script:S.DetailPopupEnabled=$oldDetailPopupEnabled
        $script:S.KeywordFilterEnabled=$oldKeywordFilterEnabled
        $script:S.AlertKeywords=$oldAlertKeywords
        $script:S.AccentColor=$oldAccentColor
        $script:S.TickerEnabled=$oldTickerEnabled
        $script:S.TickerPosition=$oldTickerPosition
        $script:S.TickerEffect=$oldTickerEffect
        $script:S.TickerIntervalSeconds=$oldTickerIntervalSeconds
        $script:S.TickerSourceMode=$oldTickerSourceMode
        $script:S.TickerBriefingCount=$oldTickerBriefingCount
        $script:S.TickerFontSize=$oldTickerFontSize
        $script:S.TickerBold=$oldTickerBold
        $script:S.TickerSpeed=$oldTickerSpeed
        $script:S.TickerRepeatCount=$oldTickerRepeatCount
        $script:S.TickerHoldSeconds=$oldTickerHoldSeconds
        $script:S.TickerOrderMode=$oldTickerOrderMode
        $script:S.TickerPauseOnHover=$oldTickerPauseOnHover
        $script:S.HistoryRecoveryCount=$oldHistoryRecoveryCount
        $script:S.TrayTickerEnabled=$oldTrayTickerEnabled
        $script:S.TrayTickerMode=$oldTrayTickerMode
        $script:S.TrayTickerDocked=$oldTrayTickerDocked
        $script:S.TrayTickerWidth=$oldTrayTickerWidth
        $script:S.TrayTickerHeight=$oldTrayTickerHeight
        $script:S.TrayTickerOpacity=$oldTrayTickerOpacity
        $script:S.TrayTickerTopMost=$oldTrayTickerTopMost
        $script:S.TrayTickerTaskbarAlign=$oldTrayTickerTaskbarAlign
        $script:S.TrayTickerRightMargin=$oldTrayTickerRightMargin
        Restart-BriefingTickerTimer
        Close-DetailImmediate
        $script:PreviewWidthControl=$null
        $script:PreviewHeightControl=$null
        $dlg.Close()
    })

    $Apply.Add_Click({
        $script:S.Theme=$themePairs[$ThemeBox.SelectedIndex].K
        $script:S.AccentColor=$accentPairs[$AccentBox.SelectedIndex].K
        $script:S.TickerEnabled=[bool]$TickerCheck.Checked
        $script:S.TickerPosition=if($TickerPositionBox.SelectedIndex -eq 1){'Bottom'}else{'Top'}
        $script:S.TickerEffect=switch($TickerEffectBox.SelectedIndex){1{'SlideDown'};2{'Fade'};default{'ScrollLeft'}}
        $script:S.TickerSourceMode=if($TickerSourceBox.SelectedIndex -eq 1){'Today'}else{'Recent'}
        $script:S.TickerBriefingCount=[int]$TickerCount.Value
        $script:S.TickerFontSize=[double]$TickerFontSize.Value
        $script:S.TickerBold=[bool]$TickerBoldCheck.Checked
        $script:S.TickerSpeed=switch($TickerSpeedBox.SelectedIndex){0{'Slow'};2{'Fast'};default{'Normal'}}
        $script:S.TickerRepeatCount=[int]$TickerRepeat.Value
        $script:S.TickerHoldSeconds=[int]$TickerHold.Value
        $script:S.TickerOrderMode=if($TickerOrderBox.SelectedIndex -eq 1){'Random'}else{'Sequential'}
        $script:S.TickerPauseOnHover=[bool]$PauseHoverCheck.Checked
        $script:S.HistoryRecoveryCount=[int]$RecoveryCount.Value
        $script:S.TrayTickerEnabled=[bool]$TrayTickerCheck.Checked
        $script:S.TrayTickerMode='AutoDock'
        $script:S.TrayTickerWidth=[int]$TrayW.Value
        $script:S.TrayTickerHeight=[int]$TrayH.Value
        $script:S.TrayTickerOpacity=[int]$TrayOpacity.Value
        $script:S.TrayTickerTopMost=[bool]$TrayTopCheck.Checked
        $script:S.Opacity=[int]$Opacity.Value
        $script:S.FontName=$fontPairs[$FontBox.SelectedIndex].N
        $script:S.FontSize=[double]$FontSize.Value
        $script:S.DetailFontName=$fontPairs[$DetailFontBox.SelectedIndex].N
        $script:S.DetailFontSize=[double]$DetailFontSize.Value
        $script:S.DetailPopupWidth=[int]$PopupWidth.Value
        $script:S.DetailPopupHeight=[int]$PopupHeight.Value
        $script:S.DetailAutoCloseSeconds=[int]$AutoSeconds.Value
        $script:S.DetailCloseEffect=if($EffectBox.SelectedIndex -eq 1){'Instant'}else{'Fade'}
        $script:S.DetailCompactEnabled=[bool]$CompactCheck.Checked
        $script:S.SymbolCompatibilityEnabled=(-not [bool]$OriginalEmojiCheck.Checked)
        $script:S.NotificationSoundEnabled=[bool]$SoundCheck.Checked
        $script:S.NotificationSoundType=$soundPairs[$SoundBox.SelectedIndex].K
        $script:S.DetailPopupEnabled=[bool]$DetailCheck.Checked
        $script:S.KeywordFilterEnabled=[bool]$KeywordCheck.Checked
        $script:S.AlertKeywords=[string]$KeywordBox.Text

        $Form.TopMost=$TopCheck.Checked
        Apply-Theme
        Apply-ResponsiveLayout
        Restart-BriefingTickerTimer
        if(Test-TickerMiniShown){
            if([bool]$script:S.TrayTickerEnabled){ Show-TickerMiniWindow }
            else { Hide-TickerMiniWindow 'settings-disabled' }
        }
        Layout-MainResizeZones
        Save-Settings
        Close-DetailImmediate
        $script:PreviewWidthControl=$null
        $script:PreviewHeightControl=$null
        $dlg.Close()
    })

    $dlg.Add_Shown({
        try{
            $scr=[System.Windows.Forms.Screen]::FromControl($dlg)
            if($null -eq $scr){$scr=[System.Windows.Forms.Screen]::PrimaryScreen}
            $wa=[System.Drawing.Rectangle]$scr.WorkingArea
            $edge=16
            $bottomEdge=40
            $maxW=[int][Math]::Max(640,([int]$wa.Width-($edge*2)))
            $maxH=[int][Math]::Max(480,([int]$wa.Height-$edge-$bottomEdge))
            $w=[int][Math]::Min([int]$dlg.Width,$maxW)
            $h=[int][Math]::Min([int]$dlg.Height,$maxH)
            $p=Get-NonoCenteredPoint $wa $w $h
            $x=[int][Math]::Max(([int]$wa.Left+$edge),[int]$p.X)
            $y=[int][Math]::Max(([int]$wa.Top+$edge),[int]$p.Y)
            if(($x+$w) -gt ([int]$wa.Right-$edge)){$x=[int]$wa.Right-$edge-$w}
            if(($y+$h) -gt ([int]$wa.Bottom-$bottomEdge)){$y=[int]$wa.Bottom-$bottomEdge-$h}
            $dlg.MaximumSize=[System.Drawing.Size]::new($maxW,$maxH)
            $dlg.SetBounds($x,$y,$w,$h)
            $settingsFooter.BringToFront()
        }catch{}
    })
    $dlg.Add_FormClosed({ $script:HistoryRecoveryStatusLabel=$null })
    [void]$dlg.ShowDialog($Form)
}

# Drag from ordinary WinForms controls only.
# WebBrowser is an ActiveX control and does not support Add_MouseDown safely.
foreach($ctl in @($Form,$Root,$Header,$Title,$Dot,$DotImage,$Sync,$Footer,$Hint)){
    try {
        $ctl.Add_MouseDown({
            param($sender,$e)
            if($e.Button -eq [System.Windows.Forms.MouseButtons]::Left){ Begin-Move }
        })
    } catch {
        Log ("drag hook skipped: " + $_.Exception.Message)
    }
}

$TopBtn.Add_Click({ Toggle-Top })
$CfgBtn.Add_Click({ Invoke-ShowSettingsSafe })
$CloseBtn.Add_Click({ Exit-NonoWidget })
$Open.Add_Click({ Open-NonoConnection })
$HistoryBtn.Add_Click({ Show-HistoryBoard })
$Hide.Add_Click({ Hide-ToTray })
$Dot.Add_Click({ Set-Unread $false })
$DotImage.Add_Click({ Set-Unread $false })
$Body.Add_Navigating({
    param($sender,$e)
    try {
        if($null -eq $e.Url){ return }

        $u = [string]$e.Url.AbsoluteUri

        # Allow the internally generated about:blank document to load.
        if($u -eq 'about:blank' -or $u -like 'about:blank*'){ return }

        if($u -match '^https?://'){
            $e.Cancel = $true
            try { Start-Process $u } catch {}
        }
    } catch {
        Log ("main browser navigation handler failed: " + $_.Exception.Message)
    }
})

$Form.Add_SizeChanged({
    Apply-ResponsiveLayout
    Layout-MainResizeZones
    Schedule-SettingsSave 700
})
$Form.Add_Move({ Schedule-SettingsSave 700 })

$Form.Add_FormClosing({
    param($s,$e)
    if(-not $script:ReallyExit){
        $e.Cancel=$true
        Exit-NonoWidget
    }
})

$Tray.Add_DoubleClick({ Toggle-Window })
$Tray.Add_BalloonTipClicked({
    Ensure-Tray
    Hide-TickerMiniWindow 'tray-balloon-click'
    if(-not $Form.Visible){ $Form.Show() }
    $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
    $Form.Activate()
    Set-Unread $false
})
$MenuToggle.Add_Click({ Toggle-Window })
$MenuOpen.Add_Click({ Open-NonoConnection })
$MenuTop.Add_Click({ Toggle-Top })
$MenuCfg.Add_Click({ Invoke-ShowSettingsSafe })
$MenuRead.Add_Click({ [void](Read-WebViewLatest $false) })
$MenuHistory.Add_Click({ Show-HistoryBoard })
$MenuTickerOnly.Add_Click({ if(Test-TickerMiniShown){Hide-TickerMiniWindow 'tray-menu-toggle-off'}else{$Form.Hide();Show-TickerMiniWindow 'tray-menu-toggle-on'} })
$MenuDiag.Add_Click({ Show-NonoDiagnostics })
$MenuUpdateCheck.Add_Click({Invoke-NonoUpdateCheck $false})
$MenuUpdateAuto.Add_Click({$script:S.AutoUpdateCheck=[bool]$MenuUpdateAuto.Checked;Save-Settings})
$MenuUpdateServer.Add_Click({Set-NonoUpdateServer})
$MenuPool.Add_Click({ Show-TickerPoolPreview })
$MenuOffice.Add_Click({ Start-WebView2LoginHelper })
$MenuExit.Add_Click({ Exit-NonoWidget })

# WebView2 is the only collection path.
try { Save-Settings } catch {}
Initialize-WebView2Bridge $false
Update-Connection

$Timer=New-Object System.Windows.Forms.Timer
$script:MainTimer=$Timer
$Timer.Interval=3000
$Timer.Add_Tick({
    Apply-CleanLoginProfileIfReady
    Check-LoginHelperFailure
    Update-Connection

    # MutationObserver is the fast path. The cheap heartbeat proves the observer
    # is alive; full DOM extraction runs only after the heartbeat becomes stale.
    try{
        $now=Get-Date
        $heartbeatAge=if($script:WebViewObserverHeartbeatAt -eq [datetime]::MinValue){999999}else{($now-$script:WebViewObserverHeartbeatAt).TotalSeconds}
        $watchdogAge=if($script:LastWebViewWatchdogAt -eq [datetime]::MinValue){999999}else{($now-$script:LastWebViewWatchdogAt).TotalSeconds}
        $needsWatchdog=(-not $script:WebViewObserverInstalled -or $heartbeatAge -gt 100)
        if($needsWatchdog -and $watchdogAge -ge 45 -and $script:WebView2Ready -and $script:WebView2BaselineReady -and -not $script:WebViewReadBusy){
            $script:LastWebViewWatchdogAt=$now
            $target=$false
            try{$target=Is-NonoTargetUrl ([string]$script:WebView.Source.AbsoluteUri)}catch{}
            if($target){
                $script:WebViewReadBusy=$true
                try{
                    if(Read-WebViewLatest $true 6000){
                        $script:WebViewWatchdogFailures=0
                        $script:WebViewObserverInstalled=$false
                        Install-WebViewObserver
                    }else{
                        $script:WebViewWatchdogFailures++
                    }
                }catch{
                    $script:WebViewWatchdogFailures++
                    Log ('adaptive WebView2 watchdog failed: '+$_.Exception.Message)
                }finally{$script:WebViewReadBusy=$false}
            }
        }
    }catch{}

    if(Test-Path $ShowFlagPath){
        try { Remove-Item $ShowFlagPath -Force -ErrorAction SilentlyContinue } catch {}
        Hide-TickerMiniWindow 'second-instance-show-flag'
        if(-not $Form.Visible){ $Form.Show() }
        $Form.WindowState=[System.Windows.Forms.FormWindowState]::Normal
        $Form.Activate()
        Set-Unread $false
        Schedule-MainTickerRender 90
    }
})
$Timer.Start()

$UpdateTimer=New-Object System.Windows.Forms.Timer
$UpdateTimer.Interval=3600000
$UpdateTimer.Add_Tick({
    try{
        if(-not [bool]$script:S.AutoUpdateCheck){return}
        $stamp=Join-Path $AppDir 'last_update_check.txt'
        $last=[datetime]::MinValue
        try{if(Test-Path $stamp){$last=[datetime]::Parse((Get-Content $stamp -Raw -Encoding UTF8).Trim())}}catch{}
        $hours=[Math]::Max(1,[Math]::Min(168,[int]$script:S.UpdateCheckHours))
        if(((Get-Date)-$last).TotalHours -lt $hours){return}
        Set-Content $stamp (Get-Date).ToString('o') -Encoding UTF8
        Invoke-NonoUpdateCheck $true
    }catch{}
})
$UpdateTimer.Start()

Apply-Theme
Update-Connection
Apply-ResponsiveLayout
Restart-BriefingTickerTimer
Layout-MainResizeZones
Trace 'READY'

$Form.Add_Shown({
    Ensure-Tray
    Set-Unread $false
    $script:StartupComplete = $true
    try{
        if(-[regex]::IsMatch([string]$script:MainRawText,'\[\s*정기\s*브리핑\s*\]',[System.Text.RegularExpressions.RegexOptions]::IgnoreCase)){
            Sync-MainPanelToLatestActiveBriefing
        }
    }catch{}

    # Startup Render-BriefingTicker above runs before Application.Run and can
    # hit an uncreated WebBrowser HWND. Always bind again after Shown.
    Schedule-MainTickerRender 80
})

# IMPORTANT:
# Use the normal WinForms application message loop, not ShowDialog().
# Hiding a modal ShowDialog form can terminate the modal loop, causing the
# script to continue to `$Tray.Visible = $false` and exit. Application.Run()
# keeps the process and NotifyIcon alive while the main form is hidden.
[System.Windows.Forms.Application]::EnableVisualStyles()
[System.Windows.Forms.Application]::Run($Form)
# Reached only after the user explicitly chooses Tray -> Exit
# (ReallyExit=true and Form.Close()).
$Tray.Visible=$false
try { if($null -ne $script:BrowserForm -and -not $script:BrowserForm.IsDisposed){ $script:BrowserForm.Dispose() } } catch {}
try { $Tray.Dispose() } catch {}
try {
    if($null -ne $script:TrayIconObject -and
       $script:TrayIconObject -is [System.IDisposable] -and
       $script:TrayIconObject -ne [System.Drawing.SystemIcons]::Application) {
        $script:TrayIconObject.Dispose()
    }
} catch {}
