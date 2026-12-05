$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$root=Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$source=Join-Path $root 'NonoWidget.ps1'
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($source,[ref]$tokens,[ref]$errors)
if($errors.Count -gt 0){ throw ('PowerShell syntax error: '+$errors[0].Message) }

$needed=@(
  'Remove-NonoBriefingMarker','Split-CompactSummaryByUnicodeSymbol','Split-NonoSummaryParts','Normalize-SummaryLines',
  'Test-NonoLeadingPartMarker','Test-NonoBriefingContent','Test-HistoryRecordRegularBriefing','Get-HistoryTickerExcludedParts','Get-HistoryTickerSummaryLines','Get-BriefingTickerItems',
  'Get-TickerSpeedValues','Get-NextTickerIndex','Set-CurrentTickerIndex','Fill-HistoryBoardGrid',
  'Get-NonoHash','Get-NonoEventKey','Test-AndRememberNonoEvent','Test-HistoryMatch','Save-HistoryEntry',
  'Test-AlertKeywordMatch','Set-HistoryTickerExcludedParts','Set-HistoryTickerWholeExcluded','Set-HistoryMainExcluded','Get-LatestActiveBriefingRecord'
)
$functions=$ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst]},$true)
foreach($name in $needed){
  $fn=$functions | Where-Object Name -eq $name | Select-Object -First 1
  if($null -eq $fn){throw "Missing function: $name"}
  Invoke-Expression $fn.Extent.Text
}
function Log([string]$Text){}

# This calls the production splitter extracted from NonoWidget.ps1.  Keep the
# explicit marker list identical to the WebView2 JavaScript marker contract.
foreach($marker in @('▶','▸','●','■','◆')){
  $actual=@(Split-NonoSummaryParts ("🎮 A1 🛒 A2 🔥 A3 " + $marker + " A4"))
  if($actual.Count -ne 4){throw "Explicit marker $marker expected 4 parts, got $($actual.Count)"}
  if([string]$actual[3] -ne ($marker+' A4')){throw "Explicit marker $marker produced wrong final part: $($actual[3])"}
}

# Regular briefing extraction supports up to 7 parts. Markerless structural
# the first four, so production ticker extraction must recover parts 5~7 from raw.
$rows7=@(
  '🎮 [정기브리핑] S1','🛒 S2','🔥 S3','▶ S4','📈 S5','⚽ S6','🐶 S7'
)
$split7=@(Split-NonoSummaryParts ($rows7 -join "`n"))
if($split7.Count -ne 7){throw "Shared Split-NonoSummaryParts expected 7 rows, got $($split7.Count)"}
if([string]$split7[6] -ne '🐶 S7'){throw "Shared splitter final row mismatch: $($split7[6])"}

$rec7=[pscustomobject]@{
  kind='regular-briefing'
  summary=@($rows7[0],$rows7[1],$rows7[2],$rows7[3])
  raw=(($rows7 -join "`n")+"`n`n자세히 보기`n본문")
  title=$rows7[0]
}
$actual7=@(Get-HistoryTickerSummaryLines $rec7)
if($actual7.Count -ne 7){throw "Expected 7 ticker parts from raw fallback, got $($actual7.Count)"}
if([string]$actual7[6] -ne '🐶 S7'){throw "7-part fallback final part mismatch: $($actual7[6])"}

$script:S=[pscustomobject]@{TickerSpeed='Slow'}
$sv=Get-TickerSpeedValues
if([double]$sv.PxPerSec -ne 12.0){throw "Slow speed expected 12 px/s, got $($sv.PxPerSec)"}
$script:S.TickerSpeed='Normal';$sv=Get-TickerSpeedValues
if([double]$sv.PxPerSec -ne 20.0){throw "Normal speed expected 20 px/s, got $($sv.PxPerSec)"}
$script:S.TickerSpeed='Fast';$sv=Get-TickerSpeedValues
if([double]$sv.PxPerSec -ne 28.0){throw "Fast speed expected 28 px/s, got $($sv.PxPerSec)"}

# Main and mini must load the exact same HTML generator. A second native
# timer/bitmap renderer is forbidden because it caused the 20x speed split.
$sourceText=[IO.File]::ReadAllText($source)
if($sourceText -notmatch '\$TickerBrowser\.DocumentText\s*=\s*Get-TickerHtml'){throw 'Main ticker does not use shared HTML engine'}
if($sourceText -notmatch '\$miniHtml\s*=\s*Get-TickerHtml\s+\$current\s+\$next\s+\$true'){throw 'Mini ticker does not use shared HTML engine'}
if($sourceText -notmatch '\$script:TickerMiniBrowser\.DocumentText\s*=\s*\$miniHtml'){throw 'Mini ticker does not bind shared HTML document'}
foreach($legacy in @('function Get-MiniTickerPixelSpeed','function Draw-MiniTickerPart','New-Object NonoTickerPanel')){
  if($sourceText.Contains($legacy)){throw "Legacy native ticker engine remains: $legacy"}
}

# v1.4.8 docks with a Win11 composition-safe popup-parented layered host.
# v1.4.10 uses a true WS_CHILD taskbar host and keeps it above the XAML child surface.
if($sourceText -notmatch "TrayTickerMode\s*=\s*'AutoDock'"){throw 'AutoDock mode missing'}
if($sourceText -notmatch 'function Update-TickerAutoDockState'){throw 'AutoDock state handler missing'}
if($sourceText -match 'AttachToTaskbar|DetachFromTaskbar|ClearWindowOwner|IsTaskbarChild'){throw 'Legacy strict-child taskbar hosting code remains'}
if($sourceText -notmatch 'SetParent\('){throw 'Taskbar child hosting missing'}
if($sourceText -notmatch 'TrayTickerDocked'){throw 'Docked state persistence missing'}
if($sourceText -notmatch '\$script:BriefingSummaryPartLimit=5'){throw 'Five-part briefing summary limit missing'}
if($sourceText -match 'Count -ge 4' -or $sourceText -match 'Count -lt 4' -or $sourceText -match 'nonEmptyIndex -lt 4'){throw 'Legacy four-part summary limit remains'}
if($sourceText -notmatch '상단 5줄 요약'){throw 'Five-line summary UI text missing'}
if($sourceText -notmatch 'function Get-NonoCenteredPoint'){throw 'Strongly typed settings centering helper missing'}
if($sourceText -notmatch 'function Invoke-ShowSettingsSafe'){throw 'Safe settings launcher missing'}
if($sourceText -notmatch '\$settingsFooter\.Dock=\[System\.Windows\.Forms\.DockStyle\]::Bottom'){throw 'Fixed settings footer missing'}
if($sourceText -notmatch 'WM_MOUSEACTIVATE' -or $sourceText -notmatch 'MA_NOACTIVATE'){throw 'Floating ticker no-activate guard missing'}
if($sourceText -notmatch '\$Browser\.TabStop=\$false'){throw 'Ticker browser focus guard missing'}
if($sourceText -notmatch 'NONO_OPEN:'){throw 'Ticker no-navigation open path missing'}
if($sourceText -match '\$settingsWA\.Left\+\[int\]' -or $sourceText -match '\$settingsWA\.Top\+\[int\]'){throw 'Unsafe settings Object[] addition path remains'}
if($sourceText -notmatch '\$dock=\$task\.Contains\(\$cur\)'){throw 'Release-point-only dock/undock contract missing'}
if($sourceText -notmatch 'function Test-NonoTickerRectOnTaskbar'){throw 'Startup dock-state geometry recovery missing'}
if($sourceText -notmatch 'Get-NonoPseudoDockBounds'){throw 'Visual taskbar pseudo-dock helper missing'}
if($sourceText -notmatch '\(\$Task\.Height-\$h\)/2\.0' -or $sourceText -notmatch '\(\$Task\.Width-\$w\)/2\.0'){throw 'In-taskbar pseudo-dock centering formula missing'}
if($sourceText -notmatch 'function Start-TickerMiniHealthGuard' -or $sourceText -notmatch 'function Stop-TickerMiniHealthGuard'){throw 'Ticker health guard missing'}
if($sourceText -notmatch '\$timer\.Interval=750'){throw 'Ticker health guard interval missing'}
if($sourceText -notmatch 'IsTaskbarOverflowOpen\(\)' -or $sourceText -notmatch 'IsFormNativeVisible' -or $sourceText -notmatch 'IsFormNativeTopMost'){throw 'Ticker health guard native probes missing'}
if($sourceText -notmatch 'DescribeFormState'){throw 'Native ticker state diagnostics missing'}
if($sourceText -notmatch 'TickerMiniLastHideReason'){throw 'Definitive ticker hide reason diagnostics missing'}
if($sourceText -notmatch 'AttachChildToTaskbar'){throw 'True child taskbar host missing'}
if($sourceText -notmatch 'DetachChildFromTaskbar'){throw 'Taskbar child detach path missing'}
if($sourceText -notmatch 'SetParent\('){throw 'Taskbar host must call SetParent'}
if($sourceText -notmatch 'WS_EX_LAYERED'){throw 'Layered taskbar surface missing'}
if($sourceText -notmatch 'SetLayeredWindowAttributes'){throw 'Layered alpha initialization missing'}
if($sourceText -notmatch 'SetWindowRgn'){throw 'Taskbar child input/clip region missing'}
if($sourceText -notmatch 'WS_CLIPSIBLINGS' -or $sourceText -notmatch 'WS_CLIPCHILDREN'){throw 'Taskbar child clip styles missing'}
if($sourceText -notmatch 'RaiseTaskbarChild'){throw 'Taskbar child Z-order maintenance missing'}
if($sourceText -notmatch 'style &= ~WS_POPUP' -or $sourceText -notmatch 'style \|= WS_CHILD'){throw 'WS_CHILD taskbar semantics missing'}
if($sourceText -notmatch 'ScreenToClient'){throw 'Taskbar client coordinate conversion missing'}
if($sourceText -notmatch 'taskbar-child-host-rebound'){throw 'Explorer taskbar child rebind recovery missing'}
if($sourceText -match '\[NonoNative\]::ForceTopMostAboveTaskbar\(\$f\)'){throw 'Docked mode must not fight Explorer with TopMost Z-order pulses'}
if($sourceText -notmatch 'taskbar child layered attach ok'){throw 'Taskbar child attach logging missing'}
if($sourceText -notmatch 'function Test-NonoTickerRectOnTaskbar'){throw 'Taskbar geometry dock-state recovery helper missing'}
if($sourceText -notmatch 'dock-state migrated from saved rect'){throw 'Saved-rect dock-state migration missing'}
if($sourceText -notmatch 'dock-state recovered from current rect'){throw 'Current-rect dock-state recovery missing'}
if($sourceText -notmatch 'GetParent\(hwnd\) != tray'){throw 'SetParent verification missing'}
if($sourceText -match 'StartTaskbarZOrderWatch|StopTaskbarZOrderWatch|SetWinEventHook|UnhookWinEvent'){throw 'Explorer taskbar event hook still present'}
if($sourceText -match '\$f\.TopMost=\[bool\]\$script:S\.TrayTickerTopMost\s+\}else\{'){throw 'Collapsed ticker TopMost branch remains'}
if($sourceText -match 'catch \{\}[ \t]+try'){throw 'Collapsed try/catch lines remain'}
if($sourceText -notmatch 'Remove-NonoBriefingMarker'){throw 'Visible briefing marker sanitizer missing'}
if($sourceText -notmatch 'function messageId\(node\)'){throw 'Recovery message-id extractor missing'}
if($sourceText -notmatch 'history duplicate suppressed cross-path'){throw 'Cross-path persistence dedupe missing'}
if($sourceText -notmatch 'history duplicate collapsed path='){throw 'History-board legacy dedupe missing'}
if($sourceText -notmatch 'ticker duplicate collapsed path='){throw 'Ticker legacy dedupe missing'}
if($sourceText -notmatch 'HistoryBoardX' -or $sourceText -notmatch 'HistoryBoardY'){throw 'History window position persistence missing'}
if($sourceText -notmatch '\$previewState\.Html=Build-MainSummaryHtml'){throw 'History first-open preview bind repair missing'}
if($sourceText -notmatch '-ms-autohiding-scrollbar'){throw 'Themed history scrollbar contract missing'}
if($sourceText -notmatch 'TickerPauseOnHover'){throw 'Ticker hover-pause setting missing'}
if($sourceText -notmatch 'NONO_WINDOW:RESET:'){throw 'Ticker double-click reset command missing'}
if($sourceText -notmatch 'function Reset-TickerMiniDefaultSize'){throw 'Ticker default-size reset helper missing'}
if($sourceText -notmatch 'function Test-NonoTrayNotificationState'){throw 'Tray alert-state helper missing'}
if($sourceText -notmatch 'notification suppressed: main status board is visible'){throw 'Main-board alert suppression diagnostic missing'}
if($sourceText -notmatch "Trace 'START 1\.4\.12'"){throw 'v1.2 runtime trace marker missing'}
if($sourceText -notmatch 'function measuredItemWidth\(node\)'){throw 'v1.0 placement width measurement missing'}
if($sourceText -notmatch 'bx=ax\+measuredItemWidth\(a\)\+gap;'){throw 'v1.0 absolute follower placement missing'}
if($sourceText -match 'function repairVisualOverlap\(\)'){throw 'Legacy per-frame visual overlap repair remains'}
if($sourceText -match 'collisionFrame'){throw 'Legacy overlap frame counter remains'}
if($sourceText -match 'bx\+=deficit'){throw 'Legacy cumulative follower nudge remains'}
if($sourceText -notmatch '노노 전광판 후보 관리'){throw 'Interactive ticker-candidate manager missing'}
if($sourceText -notmatch 'DataGridViewCheckBoxColumn'){throw 'Ticker-candidate checkbox UI missing'}
if($sourceText -notmatch '상태판 숨김'){throw 'Main status-board hide action missing'}
if($sourceText -notmatch 'function Invoke-NonoUpdateCheck'){throw 'One-click updater framework missing'}
if($sourceText -notmatch '\$script:AppVersion=''1\.4\.12'''){throw 'v1.2 app version marker missing'}
if($sourceText -notmatch 'function Start-TickerMiniInteractiveTopLevel'){throw 'Taskbar child interactive detach helper missing'}
if($sourceText -notmatch "Start-TickerMiniInteractiveTopLevel 'resize'" -or $sourceText -notmatch "Start-TickerMiniInteractiveTopLevel 'move'"){throw 'Move/resize must detach the WS_CHILD host first'}
if($sourceText -notmatch 'SWP_HIDEWINDOW'){throw 'Hidden detach must not native-reshow the ticker'}
if($sourceText -match 'failed:clear-parent'){throw 'v1.4.11 invalid NULL-parent failure test remains'}
if($sourceText -notmatch 'set-parent-to-desktop'){throw 'Desktop-parent detach verification missing'}
if($sourceText -notmatch 'previous=0x'){throw 'Detailed detach parent diagnostics missing'}
$hideMiniFn=[regex]::Match($sourceText,'function Hide-TickerMiniWindow.*?function Hide-ToTray',[Text.RegularExpressions.RegexOptions]::Singleline)
if(-not $hideMiniFn.Success -or $hideMiniFn.Value.IndexOf('DetachChildFromTaskbar') -gt $hideMiniFn.Value.IndexOf('$script:TickerMiniForm.Hide()')){throw 'Main restore must detach before WinForms Hide'}
$hideFn=[regex]::Match($sourceText,'function Hide-ToTray\s*\{(?<b>[\s\S]*?)\r?\n\}')
if(-not $hideFn.Success){throw 'Hide-ToTray function missing'}
if($hideFn.Groups['b'].Value -match 'Hide-TickerMiniWindow'){throw 'Tray button must preserve an already-visible floating ticker'}
if($hideFn.Groups['b'].Value -notmatch 'TrayTickerEnabled'){throw 'Tray button must honor the floating-ticker enabled setting'}
if($hideFn.Groups['b'].Value -notmatch 'Show-TickerMiniWindow'){throw 'Tray button must show the floating ticker when it is enabled but hidden'}
if($hideFn.Groups['b'].Value -notmatch 'Tray button hides only the main board'){throw 'Tray-button preservation contract marker missing'}
if($sourceText -notmatch 'RowStyle\(\[System\.Windows\.Forms\.SizeType\]::Percent,100\)'){throw 'Floating ticker 100% row layout missing'}
if($sourceText -notmatch 'settingsWA\.Height-24'){throw 'Settings window work-area height clamp missing'}
if($sourceText -notmatch '\$settingsFooter\.Controls\.Add\(\$Buttons\)'){throw 'Fixed settings footer host missing'}
if($sourceText -notmatch 'function Capture-TickerPlaybackState' -or $sourceText -notmatch 'window\.nonoGetState'){throw 'Exact-position ticker handoff missing'}
if($sourceText -notmatch 'function finiteNum\(v\)'){throw 'IE11-safe ticker numeric helper missing'}
if($sourceText -match 'Number\.isFinite'){throw 'IE-incompatible Number.isFinite remains in ticker engine'}
if($sourceText -notmatch 'resume\.ax' -or $sourceText -notmatch 'Capture-TickerPlaybackState \$TickerBrowser' -or $sourceText -notmatch 'Capture-TickerPlaybackState \$script:TickerMiniBrowser'){throw 'Bidirectional ticker position handoff missing'}
if($sourceText -notmatch 'NONO_TICKER:'){throw 'Shared ticker index sync missing'}
if($sourceText -notmatch '\$Timer\.Interval=3000'){throw 'Optimized main timer interval missing'}
if($sourceText -notmatch 'WebViewObserverHeartbeatAt'){throw 'Adaptive observer heartbeat missing'}
if($sourceText -notmatch 'function Schedule-SettingsSave'){throw 'Debounced settings save missing'}
if($sourceText -match 'BrowserBridgeEnabled|NativeToastEnabled|HistoryRecoveryEnabled'){throw 'Retired settings remain'}
if($sourceText -match 'function New-NonoBackup|function Save-NonoLayoutProfile|function Show-NativeToast'){throw 'Retired feature code remains'}
if(-not $sourceText.Contains("elseif(`$wholeExcluded){'X'}") -or -not $sourceText.Contains("'△'")){throw 'Compact O/X history status missing'}
if($sourceText -notmatch 'SetCurrentProcessExplicitAppUserModelID'){throw 'Nono taskbar AppID missing'}
if($sourceText -notmatch '\$settingsScroll\.AutoScrollMargin=New-Object System\.Drawing\.Size\(0,40\)'){throw 'Settings scroll bottom breathing room missing'}
if($sourceText -notmatch '\$settingsFooter\.Height=76'){throw 'Settings footer height 76 missing'}
if($sourceText -notmatch '\$bottomEdge=40'){throw 'Settings work-area bottom safety margin missing'}
if($sourceText -notmatch 'RowStyle\(\[System\.Windows\.Forms\.SizeType\]::Absolute,112\)'){throw 'Floating settings help row is still too short'}
if($sourceText -notmatch 'HistoryBoardSplitDistance' -or $sourceText -notmatch 'HistoryBoardColumnWeights' -or $sourceText -notmatch 'HistoryBoardColumnOrder'){throw 'History layout persistence settings missing'}
if($sourceText -notmatch '\$grid\.AllowUserToOrderColumns=\$true'){throw 'History column order customization missing'}
if($sourceText -notmatch '\$dlg\.Add_ResizeEnd\(\$scheduleHistoryLayoutSave\)'){throw 'History size persistence event missing'}
if($sourceText -notmatch '\$grid\.Add_ColumnWidthChanged\(\$scheduleHistoryLayoutSave\)'){throw 'History column width persistence event missing'}
if($sourceText -notmatch '\$HistoryLayoutPath = Join-Path \$AppDir ''history_layout\.json'''){throw 'Dedicated history layout file missing'}
if($sourceText -notmatch 'function Save-HistoryBoardLayout'){throw 'Dedicated history layout saver missing'}
if($sourceText -notmatch '\$recover\.Text=''누락 복구'''){throw 'History-board recovery button missing'}
if($sourceText -notmatch 'HistoryRecoveryCompletionCallback'){throw 'History recovery completion refresh hook missing'}
if($sourceText -match 'TaskbarOverflowOpen\s*=|ScheduleTaskbarReassert|OnTaskbarWinEvent|Xaml_WindowedPopupClass'){throw 'Obsolete overflow popup fight code remains'}
if($sourceText -notmatch '\$script:TickerMiniBrowser\.SetBounds\(0,0,\$cw,\$ch\)'){throw 'Floating ticker explicit viewport resize missing'}
$autoDockFn=[regex]::Match($sourceText,'function Update-TickerAutoDockState\s*\{(?<b>[\s\S]*?)\r?\n\}')
if($autoDockFn.Success -and $autoDockFn.Groups['b'].Value -notmatch 'AttachChildToTaskbar'){throw 'AutoDock must use true taskbar child hosting'}
$posFn=[regex]::Match($sourceText,'function Position-TickerMiniWindow\s*\{(?<b>[\s\S]*?)\r?\n\}')
if($posFn.Success -and $posFn.Groups['b'].Value -notmatch 'AttachChildToTaskbar'){throw 'Docked positioning must use true taskbar child hosting'}
if($sourceText -notmatch 'RaiseTaskbarChild'){throw 'Taskbar child Z-order maintenance missing'}


# Markerless structural briefings now require at least five marked parts.
$fiveBrief="🎮 첫 파트`n🛒 둘째 파트`n🔥 셋째 파트`n▶ 넷째 파트`n📈 다섯째 파트`n`n자세히 보기`n본문"
if(-not(Test-NonoBriefingContent $fiveBrief @('🎮 첫 파트','🛒 둘째 파트','🔥 셋째 파트','▶ 넷째 파트','📈 다섯째 파트'))){throw 'Markerless 5-part scheduled briefing not recognized'}
if(Test-NonoBriefingContent "🎮 A`n🛒 B`n🔥 C`n▶ D" @('🎮 A','🛒 B','🔥 C','▶ D')){throw 'Markerless 4-part chat incorrectly recognized as briefing'}
if(Test-NonoBriefingContent "🎮 A`n🛒 B`n🔥 C`n`n자세히 보기`n본문" @('🎮 A','🛒 B','🔥 C')){throw 'Legacy 3-part exception must stay removed'}
if((Remove-NonoBriefingMarker '☔ [정기브리핑] 속초 비 예보') -ne '☔ 속초 비 예보'){throw 'Visible briefing marker sanitizer failed'}

$temp=Join-Path ([IO.Path]::GetTempPath()) ('NonoTickerTest_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp | Out-Null
try{
  $script:HistoryDir=$temp
  $script:S=[pscustomobject]@{TickerSourceMode='Recent';TickerBriefingCount=2;TickerOrderMode='Sequential'}
  $script:TickerItems=@();$script:TickerIndex=0;$script:TickerCurrentItem=$null;$script:TickerCurrentHistoryPath=''
  $rowsA=@('🎮 [정기브리핑] A1','🛒 A2','🔥 A3','▶ A4')
  $flatB='🎮 [정기브리핑] B1 🛒 B2 🔥 B3 ▶ B4'
  [ordered]@{capturedAt='2026-12-04T10:00:00+09:00';kind='regular-briefing';hash='A';summary=$rowsA;raw=($rowsA-join "`n")} | ConvertTo-Json | Set-Content (Join-Path $temp 'A.json') -Encoding UTF8
  [ordered]@{capturedAt='2026-12-04T09:00:00+09:00';kind='regular-briefing';hash='B';summary=$flatB;raw=$flatB} | ConvertTo-Json | Set-Content (Join-Path $temp 'B.json') -Encoding UTF8
  [ordered]@{capturedAt='2026-12-04T11:00:00+09:00';kind='regular-briefing';title='저장했어, 정기브리핑 규칙 반영';summary=@('저장했어. 정기브리핑은 최대 7개');raw='저장했어. 정기브리핑 규칙을 반영했어.'} | ConvertTo-Json | Set-Content (Join-Path $temp 'COMMENT.json') -Encoding UTF8

  $script:TickerItems=@(Get-BriefingTickerItems)
  if($script:TickerItems.Count -ne 8){throw "Expected 8 parts, got $($script:TickerItems.Count)"}
  if(@($script:TickerItems | Where-Object {$_.Text -like '저장했어*'}).Count -gt 0){throw 'Non-briefing commentary leaked into ticker'}

  # Per-part exclusion: remove A2 only.
  $aPath=Join-Path $temp 'A.json'
  $aRec=Get-Content $aPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $aRec | Add-Member -NotePropertyName tickerExcludedParts -NotePropertyValue @(2)
  $aRec | ConvertTo-Json -Depth 10 | Set-Content $aPath -Encoding UTF8
  $script:TickerItems=@(Get-BriefingTickerItems)
  if($script:TickerItems.Count -ne 7){throw "Part exclusion expected 7 total parts, got $($script:TickerItems.Count)"}
  if(@($script:TickerItems | Where-Object {$_.BriefingId -eq 'A' -and $_.PartIndex -eq 2}).Count -ne 0){throw 'Excluded A2 still present'}

  # Whole briefing exclusion: remove B entirely, leaving A1/A3/A4 = 3.
  $bPath=Join-Path $temp 'B.json'
  $bRec=Get-Content $bPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $bRec | Add-Member -NotePropertyName tickerExcluded -NotePropertyValue $true
  $bRec | ConvertTo-Json -Depth 10 | Set-Content $bPath -Encoding UTF8
  $script:TickerItems=@(Get-BriefingTickerItems)
  if($script:TickerItems.Count -ne 3){throw "Whole exclusion expected 3 remaining parts, got $($script:TickerItems.Count)"}

  # Restore fixtures for order tests.
  $aRec.tickerExcludedParts=@()
  $aRec | ConvertTo-Json -Depth 10 | Set-Content $aPath -Encoding UTF8
  $bRec.tickerExcluded=$false
  $bRec | ConvertTo-Json -Depth 10 | Set-Content $bPath -Encoding UTF8
  $script:TickerItems=@(Get-BriefingTickerItems)
  for($i=0;$i -lt 8;$i++){if((Get-NextTickerIndex $i) -ne (($i+1)%8)){throw 'Sequential order failed'}}
  $script:S.TickerOrderMode='Random';$current=0
  1..1000 | ForEach-Object {$next=Get-NextTickerIndex $current;if($next -eq $current){throw 'Random repeated immediately'};$current=$next}
  [void](Set-CurrentTickerIndex 3)
  if($script:TickerCurrentItem.PartIndex -ne 4 -or -not (Test-Path $script:TickerCurrentHistoryPath)){throw 'Shared current item metadata failed'}
  Write-Host 'PASS: syntax, shared HTML engine, calibrated speeds, 5~7 structural parts, strict briefing filter, whole/part exclusions, 8-part fixture, sequential, random no-repeat, shared metadata'
} finally {Remove-Item $temp -Recurse -Force -ErrorAction SilentlyContinue}

# Recent-N rolling window regression: seven valid briefings with N=6 must
# expose exactly the newest six and all of their five parts.
$rollTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoRollingTest_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $rollTemp | Out-Null
try{
  $script:HistoryDir=$rollTemp
  $script:S=[pscustomobject]@{TickerSourceMode='Recent';TickerBriefingCount=6;TickerOrderMode='Random'}
  1..7 | ForEach-Object {
    $i=$_;$raw="🎮 R$i-1`n🛒 R$i-2`n🔥 R$i-3`n▶ R$i-4`n📈 R$i-5"
    [ordered]@{capturedAt=(Get-Date).AddMinutes($i).ToString('o');kind='regular-briefing';hash=('R'+$i);summary=@($raw -split "`n");raw=$raw} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $rollTemp ("R{0}.json" -f $i)) -Encoding UTF8
  }
  $items=@(Get-BriefingTickerItems)
  if($items.Count -ne 30){throw "Recent 6 rolling pool expected 30 parts, got $($items.Count)"}
  if(@($items | Where-Object {$_.Text -like '🎮 R1-*' -or $_.Text -like '🛒 R1-*' -or $_.Text -like '🔥 R1-*' -or $_.Text -like '▶ R1-*' -or $_.Text -like '📈 R1-*'}).Count -ne 0){throw 'Oldest seventh briefing remained inside recent-6 pool'}
  if(@($items | Where-Object {[string]$_.Text -match '\[정기브리핑\]'}).Count -gt 0){throw 'Briefing marker leaked into ticker copy'}
  Write-Host 'PASS: recent-N rolling pool and marker-hidden presentation'
} finally {Remove-Item $rollTemp -Recurse -Force -ErrorAction SilentlyContinue}

# Notification identity regression: different message IDs survive identical
# text, while the same ID is deduplicated.
$script:SeenMessageKeys=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
$script:SeenMessageOrder=New-Object 'System.Collections.Generic.Queue[string]'
$k1=Get-NonoEventKey 'same body' 'message-1' '/c/test' ''
$k2=Get-NonoEventKey 'same body' 'message-2' '/c/test' ''
if($k1 -eq $k2){throw 'Distinct message IDs collapsed to one event key'}
if(-not(Test-AndRememberNonoEvent $k1)){throw 'First message identity rejected'}
if(Test-AndRememberNonoEvent $k1){throw 'Duplicate message identity accepted'}
if(-not(Test-AndRememberNonoEvent $k2)){throw 'Second distinct message identity rejected'}

# Seven-message notification/storage/ticker sequence.
$seqTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoNotifyTest_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $seqTemp | Out-Null
try{
  $script:HistoryDir=$seqTemp
  $script:S=[pscustomobject]@{HistoryEnabled=$true;AlertKeywords='정기브리핑';KeywordFilterEnabled=$true}
  $events=@(
    @{id='m1';raw='일반 답변입니다'},
    @{id='m2';raw="🎮 [정기브리핑] 첫 브리핑`n🛒 둘`n🔥 셋`n▶ 넷"},
    @{id='m3';raw='또 다른 일반 답변입니다'},
    @{id='m4';raw='Work 작업 결과가 완료되었습니다'},
    @{id='m5';raw="🎮 두 번째`n🛒 둘`n🔥 셋`n▶ 넷`n📈 다섯"},
    @{id='m6';raw=('긴 Work 결과 '+('본문 '*2000))},
    @{id='m7';raw="🎮 [정기브리핑] 첫 브리핑`n🛒 새 둘`n🔥 새 셋`n▶ 새 넷"}
  )
  $alertCount=0;$eventNo=0
  foreach($ev in $events){
    $eventNo++
    if(Test-AlertKeywordMatch $ev.raw){$alertCount++}
    Save-HistoryEntry $ev.raw @($ev.raw -split "`n") 'fixture' 'https://chatgpt.com/c/test' ('2026-12-04T17:00:{0:D2}+09:00' -f $eventNo) $ev.id '/c/test' ('2026-12-04T17:00:{0:D2}+09:00' -f $eventNo)
  }
  $dup=$events[1]
  Save-HistoryEntry $dup.raw @($dup.raw -split "`n") 'fixture' 'https://chatgpt.com/c/test' '2026-12-04T17:01:00+09:00' $dup.id '/c/test' '2026-12-04T17:00:02+09:00'
  $saved=@(Get-ChildItem $seqTemp -Filter '*.json')
  if($saved.Count -ne 3){throw "Seven-message sequence expected 3 stored briefings including markerless structural briefing, got $($saved.Count)"}
  if($alertCount -ne 3){throw "Seven-message sequence expected 3 alerts, got $alertCount"}
  foreach($f in $saved){
    $o=Get-Content $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    if(-not(Test-HistoryRecordRegularBriefing $o)){throw 'Saved regular briefing did not qualify for ticker'}
  }
} finally {Remove-Item $seqTemp -Recurse -Force -ErrorAction SilentlyContinue}

# Real WinForms DataGridView regression: 17 stored files and 13 actual regular
# briefings must create 13 physical rows, not only update the counter label.
$uiTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoHistoryUiTest_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $uiTemp | Out-Null
try{
  $script:HistoryDir=$uiTemp
  1..13 | ForEach-Object {
    $i=$_;$raw="🎮 [정기브리핑] UI-$i`n🛒 A2`n🔥 A3`n▶ A4"
    [ordered]@{capturedAt=(Get-Date).AddMinutes(-$i).ToString('o');kind='regular-briefing';hash=('UI'+$i);title=("🎮 [정기브리핑] UI-$i");summary=@($raw -split "`n");raw=$raw} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $uiTemp ("B{0:D2}.json" -f $i)) -Encoding UTF8
  }
  1..4 | ForEach-Object {
    [ordered]@{capturedAt=(Get-Date).AddHours(-$_).ToString('o');kind='keyword-alert';hash=('G'+$_);title=('일반 '+$_);summary=@('일반 답변');raw='일반 답변'} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $uiTemp ("G{0:D2}.json" -f $_)) -Encoding UTF8
  }
  $grid=New-Object System.Windows.Forms.DataGridView
  $grid.AllowUserToAddRows=$false;$grid.SelectionMode=[System.Windows.Forms.DataGridViewSelectionMode]::FullRowSelect;$grid.MultiSelect=$false
  [void]$grid.Columns.Add('date','날짜');[void]$grid.Columns.Add('time','시간');[void]$grid.Columns.Add('title','제목');[void]$grid.Columns.Add('ticker','전광판');[void]$grid.Columns.Add('main','상태판')
  $stats=Fill-HistoryBoardGrid $grid '' $null
  if($stats.StoredCount -ne 17 -or $grid.Rows.Count -ne 13){throw "History UI expected 17 stored/13 rows, got $($stats.StoredCount)/$($grid.Rows.Count)"}
  $grid.Rows[0].Selected=$true;$grid.CurrentCell=$grid.Rows[0].Cells[0]
  $selected=[string]$grid.SelectedRows[0].Tag
  if(-not(Test-Path -LiteralPath $selected)){throw 'History UI first row is not selectable'}
  $selectedBody=[string](Get-Content -LiteralPath $selected -Raw -Encoding UTF8 | ConvertFrom-Json).raw
  if([string]::IsNullOrWhiteSpace($selectedBody)){throw 'History UI selected body is empty'}
  [void](Fill-HistoryBoardGrid $grid 'UI-7' $null)
  if($grid.Rows.Count -ne 1){throw "History UI search expected 1 row, got $($grid.Rows.Count)"}
  $partPath=[string]$grid.Rows[0].Tag
  Set-HistoryTickerExcludedParts $partPath @(2)
  [void](Fill-HistoryBoardGrid $grid 'UI-7' $null)
  if([string]$grid.Rows[0].Cells['ticker'].Value -ne '△'){throw 'History UI part selection state not refreshed'}
Set-HistoryMainExcluded $partPath $true
[void](Fill-HistoryBoardGrid $grid 'UI-7' $null)
if([string]$grid.Rows[0].Cells['main'].Value -ne 'X'){throw 'History UI main status-board hidden state not refreshed'}
$latest=Get-LatestActiveBriefingRecord
if($null -eq $latest -or [string]$latest.Path -eq [string]$partPath){throw 'Main status-board fallback did not skip hidden briefing'}
  Remove-Item -LiteralPath $partPath -Force
  $afterDelete=Fill-HistoryBoardGrid $grid '' $null
  if($afterDelete.StoredCount -ne 16 -or $grid.Rows.Count -ne 12){throw 'History UI selected deletion/refresh failed'}
  $grid.Dispose()
  Write-Host 'PASS: message identity/notification sequence and WinForms history grid 17/13 regression'
} finally {Remove-Item $uiTemp -Recurse -Force -ErrorAction SilentlyContinue}
