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
  'Test-NonoLeadingPartMarker','Test-NonoBriefingContent','Test-HistoryRecordRegularBriefing','Get-HistoryTickerExcludedParts','Get-HistoryTickerSummaryLines',
  'Convert-NonoHistoryDate','Convert-NonoMessageTimestamp','Get-HistoryRecordCapturedAt','Test-HistoryPinnedRecord','Set-HistoryPinned','Repair-HistoryTimestamps','Invoke-HistoryRetentionCleanup',
  'Set-HistoryRecoveryStatus','Get-HistoryRecoveryTargetCount','Get-HistoryRecoveryCandidateKey','Process-HistoryRecoveryBatch','Stop-HistoryRecovery','Invoke-HistoryRecoveryCallback','Update-HistoryEntrySourceTimestamp','Test-NonoSystemShutdownClose',
  'Get-HistoryRecoveryUiObjectType','Test-HistoryRecoveryUiContext','Update-HistoryRecoveryProgressUi','Complete-HistoryRecoveryUi','Reset-HistoryRecoveryUiResult',
  'Get-TickerBriefingRecords','Select-TickerBriefingWindow','Get-BriefingTickerItems','Get-TickerPoolManageRows',
  'Get-TickerSpeedValues','Get-NextTickerIndex','Set-CurrentTickerIndex','Fill-HistoryBoardGrid',
  'Get-NonoHash','Get-NonoEventKey','Test-AndRememberNonoEvent','Test-HistoryMatch','Save-HistoryEntry','Accept-NonoRaw',
  'Test-AlertKeywordMatch','Set-HistoryTickerExcludedParts','Set-HistoryTickerWholeExcluded','Set-HistoryMainExcluded','Get-LatestActiveBriefingRecord'
)
$functions=$ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst]},$true)
foreach($name in $needed){
  $fn=$functions | Where-Object Name -eq $name | Select-Object -First 1
  if($null -eq $fn){throw "Missing function: $name"}
  Invoke-Expression $fn.Extent.Text
}
function Log([string]$Text){if($null -ne $script:WindowsTestLog){[void]$script:WindowsTestLog.Add([string]$Text)}}
function Is-ChatGptUrl([string]$Url){ return ($Url -match '^https://chatgpt\.com/') }
function Test-IsMainAnswerExcluded([string]$Raw,[string]$EventId=''){return $false}
function Current-Theme { return [pscustomobject]@{Back='#FFFFFF';Text='#000000'} }
function Set-MainSummaryHtml {}
function Save-Settings {}
function Set-Unread([bool]$Value) {}
function Refresh-TickersAfterLiveBriefing {}
function Invoke-RecoveryUiCallbackWithLocalShadow([scriptblock]$Callback,[object[]]$Arguments){
  $historyRecoveryUiContext=$null
  & $Callback @Arguments
}

# Exercise the production HistoryBoard callback helpers against actual WinForms
# types. This catches accidental dynamic-scope values in place of controls.
$script:WindowsTestLog=New-Object 'System.Collections.Generic.List[string]'
$script:HistoryRecoveryLoadRowsCalls=0
$uiTestDialog=New-Object System.Windows.Forms.Form
$uiTestButton=New-Object System.Windows.Forms.Button
$uiTestCount=New-Object System.Windows.Forms.Label
$uiTestTimer=New-Object System.Windows.Forms.Timer
$uiTestLoadRows={ $script:HistoryRecoveryLoadRowsCalls++ }
$uiTestContext=[pscustomobject]@{
  Dialog=$uiTestDialog
  RecoverButton=$uiTestButton
  CountLabel=$uiTestCount
  LoadRows=$uiTestLoadRows
  ResultTimer=$uiTestTimer
}
try{
  $script:HistoryRecoveryUiContext=$uiTestContext
  if($null -eq $script:HistoryRecoveryUiContext){throw 'Script-scoped UI context assignment did not persist'}
  $script:HistoryRecoveryProgressCallback={
    param($progressSeen,$progressTarget,$progressAssistantCount,$progressScrolls,$progressNewCount,$progressStage,$progressDomCount=0,$progressCandidateCount=0)
    Log ('recovery fixture progress script context='+ (Get-HistoryRecoveryUiObjectType $script:HistoryRecoveryUiContext))
    if($null -eq $script:HistoryRecoveryUiContext){return}
    [void](Update-HistoryRecoveryProgressUi $script:HistoryRecoveryUiContext $progressSeen $progressTarget $progressNewCount $progressStage $progressDomCount $progressCandidateCount)
  }
  $script:HistoryRecoveryCompletionCallback={
    param($completionReason,$completionSeen,$completionTarget,$completionNewCount)
    Log ('recovery fixture completion script context='+ (Get-HistoryRecoveryUiObjectType $script:HistoryRecoveryUiContext))
    if($null -eq $script:HistoryRecoveryUiContext){return}
    [void](Complete-HistoryRecoveryUi $script:HistoryRecoveryUiContext $completionReason $completionSeen $completionTarget $completionNewCount)
  }
  if(-not (Test-HistoryRecoveryUiContext 'test' $uiTestContext)){throw 'Valid WinForms UI context was rejected'}
  Invoke-RecoveryUiCallbackWithLocalShadow $script:HistoryRecoveryProgressCallback @(2,6,22,0,1,'이전 기록 탐색',22,22)
  if($uiTestButton.Text -ne '복구 취소' -or $uiTestCount.Text -ne 'DOM 22 · 후보 22 · 확인 2/6 · 신규 1 · 이전 기록 탐색'){throw ('Recovery progress text mismatch button='+$uiTestButton.Text+' count='+$uiTestCount.Text+' context='+ (Get-HistoryRecoveryUiObjectType $script:HistoryRecoveryUiContext)+' log='+($script:WindowsTestLog -join ' | '))}
  Invoke-RecoveryUiCallbackWithLocalShadow $script:HistoryRecoveryCompletionCallback @('target-reached',6,6,1)
  if($uiTestButton.Text -ne '완료 · 추가 1개' -or $uiTestCount.Text -ne '복구 완료 · 확인 6/6 · 신규 1'){throw 'Recovery completion state was not applied'}
  if(-not $uiTestButton.Enabled -or -not $uiTestTimer.Enabled -or $script:HistoryRecoveryLoadRowsCalls -ne 1){throw 'Completion did not enable the button, start the result timer, and refresh rows'}
  Invoke-RecoveryUiCallbackWithLocalShadow $script:HistoryRecoveryCompletionCallback @('user-cancel',3,6,1)
  if($uiTestButton.Text -ne '취소 · 신규 1개' -or $uiTestCount.Text -ne '복구 취소 · 확인 3/6 · 신규 1'){throw 'Recovery cancel state was not applied'}
  if(-not (Reset-HistoryRecoveryUiResult $uiTestContext)){throw 'Recovery result timer reset UI update failed'}
  if($uiTestButton.Text -ne '누락 복구' -or $script:HistoryRecoveryLoadRowsCalls -ne 3){throw 'Recovery result timer did not restore the button and refresh rows'}
  $validTypeLog=($script:WindowsTestLog -join "`n")
  if($validTypeLog -notmatch 'RecoverButtonType=System\.Windows\.Forms\.Button' -or $validTypeLog -notmatch 'CountLabelType=System\.Windows\.Forms\.Label'){throw 'Recovery callbacks did not log the actual WinForms control types'}
  if($validTypeLog -match 'ContextType=<null>|rejected invalid UI context'){throw 'Script-scoped recovery callback context resolved to null or was rejected'}
  $invalidContext=[pscustomobject]@{Dialog=$uiTestDialog;RecoverButton=$uiTestCount;CountLabel=$uiTestButton;LoadRows='not-a-scriptblock';ResultTimer=$uiTestTimer}
  if(Test-HistoryRecoveryUiContext 'test-invalid' $invalidContext){throw 'Invalid HistoryBoard UI context was accepted'}
  $invalidTypeLog=($script:WindowsTestLog -join "`n")
  if($invalidTypeLog -notmatch 'RecoverButtonType=System\.Windows\.Forms\.Label' -or $invalidTypeLog -notmatch 'rejected invalid UI context'){throw 'Invalid recovery UI control types were not diagnosed'}
  Write-Host 'PASS: explicit HistoryBoard UI context updates progress/completion/cancel, refreshes rows, and logs control types'
} finally {
  try{$uiTestTimer.Stop();$uiTestTimer.Dispose()}catch{}
  try{$uiTestDialog.Dispose()}catch{}
  $script:HistoryRecoveryUiContext=$null
  $script:HistoryRecoveryProgressCallback=$null
  $script:HistoryRecoveryCompletionCallback=$null
  $script:HistoryRecoveryLoadRowsCalls=0
  $script:WindowsTestLog=$null
}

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

$noiseRaw=@('🎮 N1','🛒 N2','**','🔥 N3','***','▶ N4','📈 N5','자세히 보기','본문') -join [Environment]::NewLine
$noiseRec=[pscustomobject]@{
  kind='regular-briefing'
  summary=@('🎮 N1','🛒 N2','**','🔥 N3')
  raw=$noiseRaw
  title='**'
}
$noiseLines=@(Get-HistoryTickerSummaryLines $noiseRec)
if($noiseLines -contains '**' -or $noiseLines -contains '***'){throw 'Markdown-only junk leaked into ticker summary'}
if(@($noiseLines | Where-Object {$_ -eq '🔥 N3'}).Count -ne 1){throw 'Valid ticker row disappeared while filtering markdown noise'}
Write-Host 'PASS: markdown-only ticker noise filtered from stored and raw fallback'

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

# v1.4.49 keeps the v1.4.48 independent top-level taskbar behavior intact.
# v1.4.46 replaces every Shell_TrayWnd child/owner path with one independent
# no-activate top-level window and one authoritative state machine.
if($sourceText -notmatch "TrayTickerMode\s*=\s*'AutoDock'"){throw 'AutoDock mode missing'}
if($sourceText -notmatch 'function Set-TickerMiniState'){throw 'Mini ticker state machine missing'}
if($sourceText -notmatch "@\('Hidden','Floating','Docked','Moving','Resizing','Error'\)"){throw 'Mini ticker states incomplete'}
if($sourceText -notmatch 'function Test-TickerMiniShown'){throw 'Mini ticker visibility helper missing'}
if($sourceText -notmatch 'function Get-NonoDockedBounds'){throw 'Taskbar-adjacent geometry helper missing'}
if($sourceText -notmatch 'function Test-NonoTickerNearTaskbar'){throw 'Taskbar snap detector missing'}
if($sourceText -notmatch 'function Update-TickerAutoDockState'){throw 'AutoDock state handler missing'}
if($sourceText -notmatch 'function Invoke-TickerMiniMove' -or $sourceText -notmatch 'function Invoke-TickerMiniResize'){throw 'Top-level move/resize handlers missing'}
if($sourceText -notmatch "Set-TickerMiniState 'Moving' 'user-drag'" -or $sourceText -notmatch "Set-TickerMiniState 'Resizing' 'user-resize'"){throw 'Move/resize state transitions missing'}
if($sourceText -notmatch '\$Task\.Top-\$h' -or $sourceText -notmatch '\$Task\.Left-\$w'){throw 'Docking must place the top-level window adjacent to taskbar'}
if($sourceText -notmatch 'DescribeFormState'){throw 'Native ticker state diagnostics missing'}
if($sourceText -notmatch 'TickerMiniLastShowReason' -or $sourceText -notmatch 'TickerMiniLastHideReason'){throw 'Show/hide diagnostics missing'}
if($sourceText -notmatch 'TickerMiniLastMove' -or $sourceText -notmatch 'TickerMiniLastResize'){throw 'Move/resize diagnostics missing'}
if($sourceText -notmatch 'TickerMiniLastDock' -or $sourceText -notmatch 'TickerMiniLastUndock'){throw 'Dock diagnostics missing'}
if($sourceText -match 'AttachChildToTaskbar|DetachChildFromTaskbar|RaiseTaskbarChild|SetParent\(|WS_CHILD|SetWindowRgn|SetLayeredWindowAttributes'){throw 'Legacy taskbar hosting remains'}
if($sourceText -match 'Start-TickerMiniHealthGuard|Stop-TickerMiniHealthGuard|TickerMiniOverflowWasOpen|IsTaskbarOverflowOpen|\$timer\.Interval=750'){throw 'Legacy polling health guard remains'}
if($sourceText -match 'StartTaskbarZOrderWatch|StopTaskbarZOrderWatch|SetWinEventHook|UnhookWinEvent'){throw 'Explorer taskbar hook remains'}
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
if($sourceText -notmatch 'function Refresh-TickersAfterLiveBriefing'){throw 'Live briefing ticker refresh helper missing'}
if($sourceText -notmatch '\$savedHistoryPath=\[string\]\(Save-HistoryEntry'){throw 'Live briefing save path is not captured for immediate ticker refresh'}
if($sourceText -notmatch 'Test-NonoBriefingContent \$newRaw \$script:MainSummaryLines'){throw 'Live ticker refresh is not restricted to real briefings'}
if($sourceText -notmatch 'live briefing ticker pool refreshed'){throw 'Live ticker refresh diagnostic missing'}
if($sourceText -notmatch "Trace 'START 1\.4\.49'"){throw 'v1.4.49 runtime trace marker missing'}
if($sourceText -notmatch 'id="track"'){throw 'Continuous ticker track host missing'}
if($sourceText -notmatch 'targetBuffer=16'){throw 'Continuous ticker buffer missing'}
if($sourceText -notmatch "node\.className='trackItem'"){throw 'Continuous ticker track item missing'}
if($sourceText -notmatch 'trackX-=pxPerSec\*dt;'){throw 'Continuous ticker motion missing'}
if($sourceText -notmatch 'trackX\+=span;'){throw 'Continuous ticker removal compensation missing'}
if($sourceText -notmatch 'track\.removeChild\(first\);'){throw 'Continuous ticker recycling missing'}
if($sourceText -notmatch 'scrollV:2'){throw 'Continuous ticker resume state missing'}
if($sourceText -match 'function measuredItemWidth\(node\)'){throw 'Legacy dual-item width measurement still present'}
if($sourceText -match 'function alignFollower\(\)'){throw 'Legacy follower positioning still present'}
if($sourceText -match 'translate3d'){throw 'Legacy per-item 3D transform still present'}
if($sourceText -notmatch '노노 전광판 후보 관리'){throw 'Interactive ticker-candidate manager missing'}
if($sourceText -notmatch 'function Get-TickerBriefingRecords'){throw 'Shared ticker briefing-record selector missing'}
if($sourceText -notmatch 'function Select-TickerBriefingWindow'){throw 'Shared ticker recent-window selector missing'}
if(-not $sourceText.Contains("$" + "grid.Columns.Add('rank','순번')")){throw 'Ticker candidate recent-rank column missing'}
if($sourceText -notmatch '실제 브리핑 ' -or $sourceText -notmatch '재생 파트 ' -or $sourceText -notmatch '제외 브리핑 '){throw 'Ticker candidate summary line missing'}
if($sourceText -notmatch '\$context=@\(\$activeContext \+ \$excludedContext\)'){throw 'Excluded candidate briefings are not grouped at the bottom'}
if(-not $sourceText.Contains("$" + "poolPreview.Text='후보 미리보기'")){throw 'History-board candidate preview button missing'}
if($sourceText -notmatch 'Show-TickerPoolPreview \$dlg'){throw 'History-board candidate preview button is not wired'}
if($sourceText -notmatch 'HistoryAutoDeleteEnabled = \$false'){throw 'History auto-delete must default OFF'}
if(-not $sourceText.Contains("$" + "RetentionCheck.Text='기록 자동삭제'")){throw 'History retention settings UI missing'}
if(-not $sourceText.Contains("$" + "pin.Text='기록 보존'")){throw 'History preserve button missing'}
if($sourceText -notmatch 'function Repair-HistoryTimestamps'){throw 'History timestamp repair function missing'}
if($sourceText -match "host\.querySelector\('time\[datetime\],time'\)"){throw 'Unsafe content time selector still used as message timestamp'}
if($sourceText -notmatch "\$captureClock=\[object\]\(Get-Date\)"){throw 'Live receipt-clock capture missing'}
if(-not $sourceText.Contains("([string]$" + "msg.at)")){throw 'WebView observer receipt timestamp is not passed into history save'}
if($sourceText -notmatch 'history timestamp restored from filename'){throw 'Known cross-day HistoryBoard repair missing'}
if($sourceText -notmatch 'Clear-TickerPlaybackState' -or $sourceText -notmatch 'history preference ticker pool refreshed'){throw 'Immediate ticker preference refresh contract missing'}
if($sourceText -notmatch 'DataGridViewCheckBoxColumn'){throw 'Ticker-candidate checkbox UI missing'}
if($sourceText -notmatch '상태판 숨김'){throw 'Main status-board hide action missing'}
if($sourceText -notmatch 'function Invoke-NonoUpdateCheck'){throw 'One-click updater framework missing'}
if($sourceText -notmatch 'function Show-MessengerPopup'){throw 'Messenger note popup missing'}
if($sourceText -notmatch 'MessengerPopupX' -or $sourceText -notmatch 'MessengerPopupY' -or $sourceText -notmatch 'MessengerPopupWidth' -or $sourceText -notmatch 'MessengerPopupHeight'){throw 'Messenger geometry persistence missing'}
if($sourceText -notmatch 'MessengerFontSize'){throw 'Messenger font-size setting missing'}
if($sourceText -notmatch 'MessengerTopMost = \$false' -or $sourceText -notmatch '\$popup\.TopMost=\[bool\]\$script:S\.MessengerTopMost' -or $sourceText -notmatch "MessengerTopMostCheck\.Text='쪽지 항상 위'"){throw 'Messenger user-selectable topmost contract missing'}
if($sourceText -notmatch '\$senderControl\.FindForm\(\)' -or $sourceText -notmatch '\$owner\.Close\(\)'){throw 'Messenger X close-owner contract missing'}
if($sourceText -notmatch 'System\.Drawing\.Size\(320,150\)' -or $sourceText -notmatch 'SizeType\]::Absolute,66' -or $sourceText -notmatch 'SizeType\]::Absolute,62'){throw 'Messenger header safe-room contract missing'}
if($sourceText -notmatch '\$close=New-Object System\.Windows\.Forms\.Label' -or $sourceText -notmatch 'ContentAlignment\]::MiddleCenter'){throw 'Messenger centered close-label contract missing'}
if($sourceText -notmatch 'MessengerPopupX=\[int\]\$script:S\.MessengerPopupX' -or $sourceText -notmatch 'MessengerPopupHeight=\[int\]\$script:S\.MessengerPopupHeight'){throw 'Messenger settings persistence contract missing'}
if($sourceText -notmatch '\$popup\.Add_Move' -or $sourceText -notmatch '\$popup\.Add_ResizeEnd'){throw 'Messenger live geometry persistence contract missing'}
if($sourceText -notmatch '\$script:AppVersion=''1\.4\.49'''){throw 'v1.4.49 app version marker missing'}
$hideMiniFn=[regex]::Match($sourceText,'function Hide-TickerMiniWindow.*?function Hide-ToTray',[Text.RegularExpressions.RegexOptions]::Singleline)
if(-not $hideMiniFn.Success -or $hideMiniFn.Value -notmatch "Set-TickerMiniState 'Hidden'" -or $hideMiniFn.Value -notmatch '\$script:TickerMiniForm\.Hide\(\)'){throw 'Main restore must use the plain top-level Hidden lifecycle'}
if($hideMiniFn.Value -match 'DetachChildFromTaskbar|SetParent'){throw 'Hide lifecycle still reparents the mini ticker'}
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
if($sourceText -notmatch 'resume\.trackX' -or $sourceText -notmatch 'resume\.queue' -or $sourceText -notmatch 'Capture-TickerPlaybackState \$TickerBrowser' -or $sourceText -notmatch 'Capture-TickerPlaybackState \$script:TickerMiniBrowser'){throw 'Bidirectional ticker position handoff missing'}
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
if($sourceText -notmatch 'HistoryRecoveryConnectionMisses'){throw 'Recovery connection watchdog missing'}
if($sourceText -notmatch "Stop-HistoryRecovery 'connection-lost'"){throw 'Recovery connection-lost exit missing'}
if($sourceText -notmatch 'HistoryRecoveryPendingTask'){throw 'Recovery async pending-task state missing'}
if($sourceText -notmatch 'function Sync-HistoryRecoveryConnectionFromCurrentPage' -or $sourceText -notmatch 'history recovery repaired connected flag from current target URL'){throw 'Recovery stale connection-flag repair missing'}
if($sourceText -notmatch 'function Invoke-HistoryRecoveryPump' -or $sourceText -notmatch 'history recovery immediate pump failed' -or $sourceText -notmatch 'history recovery main-timer pump failed'){throw 'Recovery pump fallback contract missing'}
if($sourceText -match '__NONO_WV2_OBSERVER_V033__\)\{window\.__NONO_WV2_OBSERVER_V033__\.disconnect' -or $sourceText -match 'WebView2 auto payload suppressed during history recovery'){throw 'Recovery must keep live briefing payloads eligible for persistence'}
if($sourceText -notmatch '\$allow=\(\$script:WebView2BaselineReady -and -not \$script:HistoryRecoveryStarted\)' -or $sourceText -notmatch '\[bool\]\$PersistBriefing=\$false' -or $sourceText -notmatch 'Test-NonoBriefingContent \$newRaw \$script:MainSummaryLines'){throw 'Briefing persistence must not depend on notification/recovery state'}
if($sourceText -notmatch 'Read-WebViewLatest \$false 15000 \$true'){throw 'Startup baseline read must persist an existing regular briefing'}
if(-not $sourceText.Contains('$script:HistoryRecoveryUiContext=[pscustomobject]@{') -or $sourceText -notmatch 'Update-HistoryRecoveryProgressUi \$script:HistoryRecoveryUiContext' -or $sourceText -notmatch 'Complete-HistoryRecoveryUi \$script:HistoryRecoveryUiContext'){throw 'History recovery callbacks must read the script-scoped UI context'}
if($sourceText.Contains('$historyRecoveryUiContext')){throw 'History recovery UI context must not rely on a local/closure variable'}
if($sourceText -notmatch 'function Repair-HistoryRecoveryDom' -or $sourceText -notmatch 'HistoryRecoveryNextActionAt' -or $sourceText -notmatch '이전 기록 로딩 대기'){throw 'Recovery DOM repair/settle contract missing'}
if(-not $sourceText.Contains('DOM 0 · 후보 0 · 확인 0/') -or -not $sourceText.Contains('$Context.CountLabel.Text=')){throw 'Recovery visible DOM/candidate diagnostics missing'}
if($sourceText -notmatch 'data-turn="assistant"' -or $sourceText -notmatch 'conversation-turn-'){throw 'Recovery broadened DOM selector contract missing'}
if($sourceText -notmatch "Stop-HistoryRecovery 'time-limit'"){throw 'Recovery hard time limit missing'}
if($sourceText -notmatch 'HistoryRecoveryProgressCallback'){throw 'Recovery progress callback missing'}
if(-not $sourceText.Contains('$Context.RecoverButton.Text') -or -not $sourceText.Contains('$Context.RecoverButton.Enabled')){throw 'Recovery progress/completion button states missing'}
if($sourceText -notmatch 'Reset-HistoryRecoveryUiResult \$script:HistoryRecoveryUiContext'){throw 'Recovery result timer UI context update missing'}
if($sourceText -notmatch 'HistoryRecoveryUiContext\.Dialog,\$sender' -or $sourceText -notmatch '\$script:HistoryRecoveryUiContext=\$null'){throw 'Recovery UI context is not cleared when the history board closes'}
if($sourceText -notmatch 'HistoryRecoveryCompletionCallback'){throw 'History recovery completion refresh hook missing'}
if($sourceText -notmatch 'HistoryRecoveryNewCount'){throw 'Recovery new-item counter missing'}
if($sourceText -notmatch 'HistoryRecoverySyncTickerCount'){throw 'Recovery/ticker count sync setting missing'}
if($sourceText -notmatch "Stop-HistoryRecovery 'user-cancel'"){throw 'Recovery user-cancel path missing'}
if($sourceText -notmatch 'function Test-NonoSystemShutdownClose'){throw 'System-shutdown close-reason helper missing'}
if($sourceText -notmatch 'function Begin-NonoSystemShutdown'){throw 'System-shutdown fast path missing'}
if(($sourceText.Split("Begin-NonoSystemShutdown '").Count-1) -lt 3){throw 'All widget top-level forms must accept Windows shutdown'}
if(($sourceText.Split('$e.Cancel=$false').Count-1) -lt 3){throw 'Windows shutdown path must explicitly leave FormClosing uncancelled'}
if($sourceText -notmatch '\$elapsed -ge 6' -or $sourceText -notmatch 'StableRounds -ge 2' -or $sourceText -notmatch 'NoMoveRounds -ge 2'){throw 'Fast recovery completion contract missing'}
if($sourceText -notmatch 'const maxNodes=Math\.max\(24,Math\.min\(80,\$n\*8\)\);'){throw 'Recovery DOM parsing is not bounded'}
if($sourceText -match 'items:items\.slice\(-200\)'){throw 'Legacy parse-all recovery payload still present'}
if($sourceText -notmatch 'processedCount:nodes\.length'){throw 'Recovery processed-node telemetry missing'}
if($sourceText -notmatch '\$pendingSeconds -ge 8'){throw 'Recovery async per-request timeout missing'}
if($sourceText -notmatch '이전 기록 탐색 ' -or $sourceText -notmatch '응답 재시도 '){throw 'Recovery stage feedback missing'}
if($sourceText -match 'TaskbarOverflowOpen\s*=|ScheduleTaskbarReassert|OnTaskbarWinEvent|Xaml_WindowedPopupClass'){throw 'Obsolete overflow popup fight code remains'}
if($sourceText -notmatch '\$script:TickerMiniBrowser\.SetBounds\(0,0,\$cw,\$ch\)'){throw 'Floating ticker explicit viewport resize missing'}
if($sourceText -notmatch 'Test-NonoTickerNearTaskbar \$task \$rr 28'){throw 'AutoDock must use geometry-only taskbar proximity'}
if($sourceText -notmatch 'Get-NonoDockedBounds \$task \$intended'){throw 'Startup must migrate saved geometry without trusting old host state'}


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
  1..6 | ForEach-Object {
    $i=$_;$raw="🎮 R$i-1`n🛒 R$i-2`n🔥 R$i-3`n▶ R$i-4`n📈 R$i-5"
    [ordered]@{capturedAt=(Get-Date).AddMinutes($i).ToString('o');kind='regular-briefing';hash=('R'+$i);summary=@($raw -split "`n");raw=$raw} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $rollTemp ("R{0}.json" -f $i)) -Encoding UTF8
  }
  $items=@(Get-BriefingTickerItems)
  if($items.Count -ne 30){throw "Initial recent 6 rolling pool expected 30 parts, got $($items.Count)"}
  if(@($items | Where-Object {$_.Text -like '🎮 R1-*'}).Count -ne 1){throw 'Oldest briefing should still be present before the seventh briefing arrives'}

  $i=7;$raw="🎮 R$i-1`n🛒 R$i-2`n🔥 R$i-3`n▶ R$i-4`n📈 R$i-5"
  [ordered]@{capturedAt=(Get-Date).AddMinutes($i).ToString('o');kind='regular-briefing';hash=('R'+$i);summary=@($raw -split "`n");raw=$raw} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $rollTemp 'R7.json') -Encoding UTF8

  $items=@(Get-BriefingTickerItems)
  if($items.Count -ne 30){throw "Recent 6 rolling pool expected 30 parts after R7, got $($items.Count)"}
  if(@($items | Where-Object {$_.Text -like '🎮 R1-*' -or $_.Text -like '🛒 R1-*' -or $_.Text -like '🔥 R1-*' -or $_.Text -like '▶ R1-*' -or $_.Text -like '📈 R1-*'}).Count -ne 0){throw 'Oldest seventh briefing remained inside recent-6 pool after live-style refresh'}
  if(@($items | Where-Object {$_.Text -like '*R7-*'}).Count -ne 5){throw 'Newest briefing did not enter recent-6 pool'}
  if(@($items | Where-Object {[string]$_.Text -match '\[정기브리핑\]'}).Count -gt 0){throw 'Briefing marker leaked into ticker copy'}
  Write-Host 'PASS: recent-N rolling pool shifts immediately and marker-hidden presentation'
} finally {Remove-Item $rollTemp -Recurse -Force -ErrorAction SilentlyContinue}

# Candidate/runtime parity regression: whole-excluded briefings do not consume
# recent-N slots, while candidate management still shows them as "제외".
$poolTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoPoolParity_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $poolTemp | Out-Null
try{
  $script:HistoryDir=$poolTemp
  $script:S=[pscustomobject]@{TickerSourceMode='Recent';TickerBriefingCount=6;TickerOrderMode='Random'}
  1..7 | ForEach-Object {
    $i=$_;$raw="🎮 P$i-1`n🛒 P$i-2`n🔥 P$i-3`n▶ P$i-4`n📈 P$i-5"
    $rec=[ordered]@{capturedAt=(Get-Date).AddMinutes($i).ToString('o');kind='regular-briefing';hash=('P'+$i);summary=@($raw -split "`n");raw=$raw}
    if($i -eq 7){$rec.tickerExcluded=$true}
    $rec | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $poolTemp ("P{0}.json" -f $i)) -Encoding UTF8
  }

  $items=@(Get-BriefingTickerItems)
  if($items.Count -ne 30){throw "Excluded newest briefing should backfill six active briefings, got $($items.Count) parts"}
  if(@($items | Where-Object {$_.Text -like '*P7-*'}).Count -ne 0){throw 'Whole-excluded P7 leaked into runtime pool'}
  if(@($items | Where-Object {$_.Text -like '*P1-*'}).Count -ne 5){throw 'Oldest active P1 was not backfilled into recent-6 runtime pool'}

  $rows=@(Get-TickerPoolManageRows)
  $p7=@($rows | Where-Object {$_.Text -like '*P7-*'})
  if($p7.Count -ne 5 -or @($p7 | Where-Object {$_.WindowRank -ne '제외'}).Count -ne 0){throw 'Excluded P7 was not shown as excluded candidate context'}
  $p6=@($rows | Where-Object {$_.Text -like '*P6-*'})
  $p1=@($rows | Where-Object {$_.Text -like '*P1-*'})
  if($p6.Count -ne 5 -or @($p6 | Where-Object {$_.WindowRank -ne '#1'}).Count -ne 0){throw 'Newest active briefing rank is not #1'}
  if($p1.Count -ne 5 -or @($p1 | Where-Object {$_.WindowRank -ne '#6'}).Count -ne 0){throw 'Backfilled oldest active briefing rank is not #6'}
  if(@($rows | Where-Object {$_.Enabled}).Count -ne 30){throw 'Candidate enabled-part count does not match runtime pool'}
  if($rows.Count -lt 1 -or -not [bool]$rows[$rows.Count-1].WholeExcluded){throw 'Whole-excluded briefing is not grouped at the bottom of candidate rows'}
  if([string]$rows[0].WindowRank -ne '#1'){throw 'Candidate rows do not start with the newest active briefing'}
  Write-Host 'PASS: candidate/runtime recent-N parity, excluded context bottom-sort, rank display, active backfill'
} finally {Remove-Item $poolTemp -Recurse -Force -ErrorAction SilentlyContinue}

# Windows shutdown must be detected distinctly from ordinary user closing.
$shutdownArgs=New-Object System.Windows.Forms.FormClosingEventArgs([System.Windows.Forms.CloseReason]::WindowsShutDown,$false)
$userCloseArgs=New-Object System.Windows.Forms.FormClosingEventArgs([System.Windows.Forms.CloseReason]::UserClosing,$false)
if(-not(Test-NonoSystemShutdownClose $shutdownArgs)){throw 'WindowsShutDown CloseReason was not detected'}
if(Test-NonoSystemShutdownClose $userCloseArgs){throw 'Ordinary UserClosing was misclassified as Windows shutdown'}
Write-Host 'PASS: Windows shutdown close reason bypasses ordinary close protection'

# Recovery target follows the ticker recent-N value when sync is enabled,
# and uses the manual recovery count when sync is disabled.
$script:S=[pscustomobject]@{HistoryRecoverySyncTickerCount=$true;TickerBriefingCount=6;HistoryRecoveryCount=10}
if((Get-HistoryRecoveryTargetCount) -ne 6){throw 'Recovery target did not follow ticker recent-N count'}
$script:S.HistoryRecoverySyncTickerCount=$false
if((Get-HistoryRecoveryTargetCount) -ne 10){throw 'Recovery target did not use manual count when sync was disabled'}
Write-Host 'PASS: recovery target can follow ticker recent-N or manual count'
if(-not $sourceText.Contains("'읽는 중'")){throw 'Recovery read-stage feedback missing'}
if(-not $sourceText.Contains("'분석 완료'")){throw 'Recovery analyze-stage feedback missing'}
if(-not $sourceText.Contains('응답 재시도 ')){throw 'Recovery retry-stage feedback missing'}
Write-Host 'PASS: recovery stage feedback and bounded DOM contract present'

# A startup baseline and a recovery-time live payload suppress notifications,
# but each distinct scheduled briefing must still create one history JSON.
$captureTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoCaptureTest_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $captureTemp | Out-Null
try{
  $script:HistoryDir=$captureTemp
  $script:SeenMessageKeys=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
  $script:SeenMessageOrder=New-Object 'System.Collections.Generic.Queue[string]'
  $script:BriefingSummaryPartLimit=5
  $script:S=[pscustomobject]@{HistoryEnabled=$true;AlertKeywords='';NonoUrl='https://chatgpt.com/c/nono-test'}
  $cases=@(
    @{id='nono-20261212-1500';stamp='2026-12-12T06:00:00Z';received='2026-12-12T06:00:04Z';raw="⚽ 15시 스포츠 소식`n📈 15시 시장 동향`n🎮 15시 게임 소식`n📰 15시 국내 소식`n🐶 15시 생활 소식`n`n[정기브리핑]"},
    @{id='nono-20261212-1630';stamp='2026-12-12T07:30:00Z';received='2026-12-12T07:30:04Z';raw="🌧 월요일 강원 북부 동해안 눈 2~7cm 예보 | 기상청`n🎮 검은사막 칼페온 연회 치지직 1시간 드롭스 | 펄어비스`n🎞 어벤져스: 둠스데이 한국 특별 예고편 공개 | 마블 코리아`n💼 커피 심부름·팩스...2010년대 직장인 짤 모음 | 디시 실베`n🥖 올리브를 얼마나 넣었길래, 치아바타 한 장에 댓글 화글 | 와글넷·루리웹`n`n[정기브리핑]"}
  )
  foreach($case in $cases){
    $summary=@($case.raw -split "`n" | Where-Object {$_ -match '^\S'})
    Accept-NonoRaw $case.raw 'https://chatgpt.com/c/nono-test' $false 'WebView2-auto' $summary $false $case.id '/c/nono-test' $case.stamp $case.received $true
  }
  $saved=@(Get-ChildItem $captureTemp -Filter '*.json' -File)
  if($saved.Count -ne 2){throw "Baseline/recovery briefing capture expected two JSON files for 15:00 and 16:30, got $($saved.Count)"}
  $savedIds=@($saved | ForEach-Object {[string](Get-Content $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json).messageId})
  if($savedIds -notcontains 'nono-20261212-1500' -or $savedIds -notcontains 'nono-20261212-1630'){throw '15:00 and 16:30 fixture identities were not both persisted'}
  foreach($case in $cases){
    $row=$saved | Where-Object {[string](Get-Content $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json).messageId -eq $case.id} | Select-Object -First 1
    $record=Get-Content $row.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    $expectedMessageTime=Convert-NonoMessageTimestamp $case.stamp (Get-Date) ([datetime]::MinValue)
    $storedMessageTime=Convert-NonoHistoryDate ([string]$record.capturedAt) ([datetime]::MinValue)
    if($storedMessageTime.Ticks -ne $expectedMessageTime.Ticks){throw "$($case.id) history timestamp did not preserve ChatGPT message time"}
    if([string]::IsNullOrWhiteSpace([string]$record.receivedAt)){throw "$($case.id) receipt time was not retained separately"}
  }
  $first=$cases[0]
  $summary=@($first.raw -split "`n" | Where-Object {$_ -match '^\S'})
  Accept-NonoRaw $first.raw 'https://chatgpt.com/c/nono-test' $false 'WebView2-auto' $summary $false $first.id '/c/nono-test' $first.stamp $first.received $true
  if(@(Get-ChildItem $captureTemp -Filter '*.json' -File).Count -ne 2){throw 'Repeated briefing post created a duplicate history JSON'}
  Write-Host 'PASS: 15:00 and 16:30 observer fixtures persist during baseline/recovery without notification and dedupe by message ID'
} finally {Remove-Item $captureTemp -Recurse -Force -ErrorAction SilentlyContinue}

# Recovery verifies the newest N briefing candidates, compares those candidates
# against existing JSON, repairs an old receipt timestamp, and leaves older DOM
# candidates untouched when the requested recent-N scope is already complete.
$recoveryTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoRecoveryRecentN_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $recoveryTemp | Out-Null
try{
  $script:HistoryDir=$recoveryTemp
  $script:TickerDirty=$false
  $script:S=[pscustomobject]@{HistoryEnabled=$true;AlertKeywords='';NonoUrl='https://chatgpt.com/dots/recovery-test';HistoryRecoveryCount=6;HistoryRecoverySyncTickerCount=$false;TickerBriefingCount=6}
  $script:BriefingSummaryPartLimit=5
  $script:WindowsTestLog=New-Object 'System.Collections.Generic.List[string]'
  $makeRecoveryItem={param($i)
    $title=if($i -eq 21){'롯데, 로드리게스·비슬리 재계약...외국인 4자리 확정'}elseif($i -eq 22){'월요일 강원 북부 동해안 눈 2~7cm 예보'}else{'recovery '+$i}
    $raw="⚽ $title`n📈 recovery $i market`n🎮 recovery $i game`n📰 recovery $i news`n🐶 recovery $i home`n`n[정기브리핑]"
    $summary=@($raw -split "`n" | Where-Object {$_ -match '^\S'})
    $hour=8;$minute=([int]$i % 60).ToString('00')
    if($i -eq 17){$hour=11;$minute='00'}
    if($i -eq 18){$hour=12;$minute='00'}
    if($i -eq 19){$hour=13;$minute='00'}
    if($i -eq 20){$hour=14;$minute='00'}
    if($i -eq 21){$hour=15;$minute='00'}
    if($i -eq 22){$hour=16;$minute='30'}
    $messageId=if($i -eq 21){'nono-20261212-1500'}elseif($i -eq 22){'nono-20261212-1630'}else{'recovery-'+$i}
    return [pscustomobject]@{text=$raw;summary=$summary;timestamp=('2026-12-12T'+$hour.ToString('00')+':'+$minute+':00+09:00');messageId=$messageId;conversationId='/dots/recovery-test'}
  }.GetNewClosure()
  $items=@(1..22 | ForEach-Object {& $makeRecoveryItem $_})
  $legacyLatest=$items[21]
  $legacyReceipt='2026-12-12T09:01:32Z'
  $existingPaths=New-Object 'System.Collections.Generic.List[string]'
  foreach($index in @(16,17,18,19,21)){
    $existingItem=$items[$index]
    $captured=if($index -eq 21){$legacyReceipt}else{[string]$existingItem.timestamp}
    $sourceStamp=if($index -eq 21){''}else{[string]$existingItem.timestamp}
    $path=Save-HistoryEntry ([string]$existingItem.text) @($existingItem.summary) 'WebView2-auto' 'https://chatgpt.com/dots/recovery-test' $captured ([string]$existingItem.messageId) ([string]$existingItem.conversationId) $sourceStamp
    if([string]::IsNullOrWhiteSpace([string]$path)){throw "Existing recovery fixture $index could not create its history JSON"}
    $existingPaths.Add([string]$path)
  }
  $script:HistoryRecoverySeen=@{}
  $script:HistoryRecoveryExistingPaths=@{}
  foreach($path in $existingPaths){$pathKey=[IO.Path]::GetFullPath($path).ToLowerInvariant();$script:HistoryRecoveryExistingPaths[$pathKey]=$true}
  $script:HistoryRecoveryNewCount=0
  $script:HistoryRecoveryTarget=6
  $script:HistoryRecoveryStarted=$true
  $script:HistoryRecoveryScrolls=0
  $script:HistoryRecoveryStableRounds=0
  $script:HistoryRecoveryLastCount=-1
  $script:HistoryRecoveryLastAssistantCount=0
  $script:HistoryRecoveryLastFirstText=''
  $script:HistoryRecoveryLastScrollChanged=1
  $script:HistoryRecoveryLastScrollClicked=''
  $script:HistoryRecoveryStartedAt=(Get-Date).AddSeconds(-1)
  $script:HistoryRecoveryLastDomCount=0
  $script:HistoryRecoveryLastCandidateCount=0
  $script:HistoryRecoveryTimer=$null
  $script:HistoryRecoveryProgressCallback=$null
  $script:HistoryRecoveryCompletionCallback={param($reason,$seen,$target,$newCount)$script:RecoveryCompletionFixture=('{0}|{1}|{2}|{3}' -f $reason,$seen,$target,$newCount)}
  $script:HistoryRecoveryCallbackOwner=$null
  $script:WebView2Ready=$false
  $script:WebView=$null
  $script:RecoveryCompletionFixture=''

  $batch=[pscustomobject]@{
    items=$items
    assistantCount=22
    processedCount=22
    firstText='oldest assistant'
    selectorCount=22
    articleCount=0
    turnCount=0
    visibility='hidden'
    url='https://chatgpt.com/dots/recovery-test'
  }
  [void](Process-HistoryRecoveryBatch $batch)
  if($script:HistoryRecoverySeen.Count -ne 6){throw "Recent-N recovery verified $($script:HistoryRecoverySeen.Count) candidates instead of 6"}
  if($script:HistoryRecoveryStarted){throw 'Recent-N recovery did not stop after verifying the requested latest candidates'}
  if($script:HistoryRecoveryNewCount -ne 1){throw "Recent-N recovery expected one missing entry and five existing entries, got $($script:HistoryRecoveryNewCount) new"}
  if($script:RecoveryCompletionFixture -ne 'target-reached|6|6|1'){throw "Recovery completion callback did not report the verified scope: $script:RecoveryCompletionFixture"}
  $recovered=@(Get-ChildItem $recoveryTemp -Filter '*.json' -File)
  if($recovered.Count -ne 6){throw "Recent-N recovery should retain five existing latest rows and add one missing row, got $($recovered.Count) files"}
  $records=@($recovered | ForEach-Object {Get-Content $_.FullName -Raw -Encoding UTF8 | ConvertFrom-Json})
  $ids=@($records | ForEach-Object {[string]$_.messageId})
  foreach($expectedId in @('recovery-17','recovery-18','recovery-19','recovery-20','nono-20261212-1500','nono-20261212-1630')){
    if($ids -notcontains $expectedId){throw "Recovery missed a verified latest-N candidate: $expectedId"}
  }
  if($ids -contains 'recovery-1' -or $ids -contains 'recovery-16'){throw 'Recovery saved an older DOM candidate outside the latest six'}
  $repaired=$records | Where-Object {[string]$_.messageId -eq 'nono-20261212-1630'} | Select-Object -First 1
  $expectedLatest=Convert-NonoMessageTimestamp ([string]$legacyLatest.timestamp) (Get-Date) ([datetime]::MinValue)
  $actualLatest=Convert-NonoHistoryDate ([string]$repaired.capturedAt) ([datetime]::MinValue)
  if($actualLatest.Ticks -ne $expectedLatest.Ticks){throw 'Recovery did not replace the legacy receipt timestamp with the original ChatGPT timestamp'}
  $recoveryLog=($script:WindowsTestLog -join "`n")
  if($recoveryLog -notmatch 'candidates=22 selected=6 verifiedBatch=6'){throw 'Recovery diagnostics did not distinguish 22 DOM candidates from the six selected latest-N candidates'}
  if($recoveryLog -notmatch 'completion callback executed thread='){throw 'Recovery completion callback did not report UI dispatch execution'}
  Write-Host 'PASS: 22-candidate recovery verifies only latest six, restores 16:30 source time, recovers 15:00, and reports completion'

  $script:HistoryRecoverySeen=@{cancelledCandidate=$true}
  $script:HistoryRecoveryNewCount=0
  $script:HistoryRecoveryStarted=$true
  $script:HistoryRecoveryCompletionCallback={param($reason,$seen,$target,$newCount)$script:RecoveryCompletionFixture=('{0}|{1}|{2}|{3}' -f $reason,$seen,$target,$newCount)}
  Stop-HistoryRecovery 'user-cancel'
  if($script:RecoveryCompletionFixture -ne 'user-cancel|1|6|0'){throw "Recovery cancel callback did not update its result: $script:RecoveryCompletionFixture"}
  $recoveryLog=($script:WindowsTestLog -join "`n")
  if($recoveryLog -notmatch 'history recovery stopped reason=user-cancel' -or $recoveryLog -notmatch 'completion callback executed thread='){throw 'Recovery cancel callback execution was not logged'}
  Write-Host 'PASS: recovery cancel callback completes synchronously and records UI-thread execution'
} finally {
  $script:WindowsTestLog=$null
  Remove-Item $recoveryTemp -Recurse -Force -ErrorAction SilentlyContinue
}

# History timestamp regression: a local DateTime must not receive another
# timezone conversion, and a valid source message timestamp wins over receipt time.
$localInput=[datetime]::SpecifyKind([datetime]'2026-12-07 18:03:22',[System.DateTimeKind]::Local)
$localOut=Convert-NonoHistoryDate $localInput ([datetime]::MinValue)
if($localOut.Ticks -ne $localInput.Ticks){throw 'Local history timestamp shifted during conversion'}
$reference=[datetime]::SpecifyKind([datetime]'2026-12-12 18:00:00',[System.DateTimeKind]::Local)
$displayToday=Convert-NonoMessageTimestamp '오늘 오후 4:30' $reference ([datetime]::MinValue)
$displayExpected=[datetime]::SpecifyKind([datetime]'2026-12-12 16:30:00',[System.DateTimeKind]::Local)
if($displayToday.Ticks -ne $displayExpected.Ticks){throw "Visible Korean ChatGPT time was not parsed: $displayToday"}
$displayYesterday=Convert-NonoMessageTimestamp '어제 오전 12:05' $reference ([datetime]::MinValue)
$yesterdayExpected=[datetime]::SpecifyKind([datetime]'2026-12-11 00:05:00',[System.DateTimeKind]::Local)
if($displayYesterday.Ticks -ne $yesterdayExpected.Ticks){throw "Relative Korean ChatGPT time was not parsed: $displayYesterday"}
$displayExplicit=Convert-NonoMessageTimestamp '2026년 12월 12일 오후 3:00' $reference ([datetime]::MinValue)
$explicitExpected=[datetime]::SpecifyKind([datetime]'2026-12-12 15:00:00',[System.DateTimeKind]::Local)
if($displayExplicit.Ticks -ne $explicitExpected.Ticks){throw "Explicit Korean date and time was not parsed: $displayExplicit"}
$fallbackTime=Convert-NonoMessageTimestamp 'not a message timestamp' $reference ([datetime]::MinValue)
if($fallbackTime -ne [datetime]::MinValue){throw 'Invalid source timestamp did not use the supplied fallback'}
$bad=[pscustomobject]@{
  capturedAt='2026-12-08T03:03:22+09:00'
  messageTimestamp='2026-12-07T08:01:38Z'
}
$effective=Get-HistoryRecordCapturedAt $bad ([datetime]::MinValue)
$expected=Convert-NonoHistoryDate '2026-12-08T03:03:22+09:00' ([datetime]::MinValue)
if($effective.Ticks -ne $expected.Ticks){throw 'History record did not prefer the verified capturedAt value'}

$repairTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoRepair_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $repairTemp | Out-Null
try{
  $script:HistoryDir=$repairTemp
  $repairFile=Join-Path $repairTemp '20261208-030322_deadbeef.json'
  [ordered]@{
    capturedAt='2026-12-07T17:01:00+09:00'
    messageTimestamp='2026-12-07T08:01:00Z'
    source='HistoryBoard-Current'
    raw='repair me'
  } | ConvertTo-Json | Set-Content $repairFile -Encoding UTF8
  $fixed=Repair-HistoryTimestamps
  if($fixed -ne 1){throw "Expected one cross-day history repair, got $fixed"}
  $fixedObj=Get-Content $repairFile -Raw -Encoding UTF8 | ConvertFrom-Json
  $fixedTime=Convert-NonoHistoryDate ([string]$fixedObj.capturedAt) ([datetime]::MinValue)
  if($fixedTime.Date -ne [datetime]'2026-12-08'){throw 'HistoryBoard-Current cross-day repair did not restore filename date'}
  Write-Host 'PASS: capturedAt wins over content time and cross-day current-record repair restores filename date'
} finally {Remove-Item $repairTemp -Recurse -Force -ErrorAction SilentlyContinue}

$retainTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoRetention_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $retainTemp | Out-Null
try{
  $script:HistoryDir=$retainTemp
  $script:LastHistoryCleanupAt=[datetime]::MinValue
  $script:S=[pscustomobject]@{HistoryAutoDeleteEnabled=$true;HistoryAutoDeleteValue=2;HistoryAutoDeleteUnit='Hours'}
  $old=(Get-Date).AddHours(-4)
  $fresh=(Get-Date).AddMinutes(-30)
  [ordered]@{capturedAt=$old.ToString('o');raw='old';historyPinned=$false} | ConvertTo-Json | Set-Content (Join-Path $retainTemp 'old.json') -Encoding UTF8
  [ordered]@{capturedAt=$old.ToString('o');raw='pinned';historyPinned=$true} | ConvertTo-Json | Set-Content (Join-Path $retainTemp 'pinned.json') -Encoding UTF8
  [ordered]@{capturedAt=$fresh.ToString('o');raw='fresh';historyPinned=$false} | ConvertTo-Json | Set-Content (Join-Path $retainTemp 'fresh.json') -Encoding UTF8
  [void](Invoke-HistoryRetentionCleanup $true)
  if(Test-Path (Join-Path $retainTemp 'old.json')){throw 'Expired unpinned history was not deleted'}
  if(-not(Test-Path (Join-Path $retainTemp 'pinned.json'))){throw 'Pinned history was deleted by retention'}
  if(-not(Test-Path (Join-Path $retainTemp 'fresh.json'))){throw 'Fresh history was deleted by retention'}
  Set-HistoryPinned (Join-Path $retainTemp 'pinned.json') $false
  $pinObj=Get-Content (Join-Path $retainTemp 'pinned.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  if(Test-HistoryPinnedRecord $pinObj){throw 'History preserve toggle did not clear pinned state'}
  Write-Host 'PASS: Korean/ISO source timestamp parsing, local no-double-conversion, capturedAt priority, retention delete/preserve'
} finally {Remove-Item $retainTemp -Recurse -Force -ErrorAction SilentlyContinue}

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

  # Whole ticker exclusion must move the selected briefing to the very bottom
  # of the history-board list, while the remaining active briefings stay above it.
  Set-HistoryTickerWholeExcluded $selected $true
  [void](Fill-HistoryBoardGrid $grid '' $null)
  $lastRow=$grid.Rows[$grid.Rows.Count-1]
  if([string]$lastRow.Tag -ne [string]$selected){throw 'History UI whole-excluded briefing did not move to the bottom'}
  if([string]$lastRow.Cells['ticker'].Value -ne 'X'){throw 'History UI bottom row does not show whole-excluded ticker status'}
  Set-HistoryTickerWholeExcluded $selected $false
  [void](Fill-HistoryBoardGrid $grid '' $null)
  if([string]$grid.Rows[0].Tag -ne [string]$selected){throw 'History UI re-included briefing did not return to newest-first position'}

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
  Write-Host 'PASS: message identity/notification sequence, history whole-exclusion bottom-sort, and WinForms history grid 17/13 regression'
} finally {Remove-Item $uiTemp -Recurse -Force -ErrorAction SilentlyContinue}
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

# v1.4.46 replaces every Shell_TrayWnd child/owner path with one independent
# no-activate top-level window and one authoritative state machine.
if($sourceText -notmatch "TrayTickerMode\s*=\s*'AutoDock'"){throw 'AutoDock mode missing'}
if($sourceText -notmatch 'function Set-TickerMiniState'){throw 'Mini ticker state machine missing'}
if($sourceText -notmatch "@\('Hidden','Floating','Docked','Moving','Resizing','Error'\)"){throw 'Mini ticker states incomplete'}
if($sourceText -notmatch 'function Test-TickerMiniShown'){throw 'Mini ticker visibility helper missing'}
if($sourceText -notmatch 'function Get-NonoDockedBounds'){throw 'Taskbar-adjacent geometry helper missing'}
if($sourceText -notmatch 'function Test-NonoTickerNearTaskbar'){throw 'Taskbar snap detector missing'}
if($sourceText -notmatch 'function Update-TickerAutoDockState'){throw 'AutoDock state handler missing'}
if($sourceText -notmatch 'function Invoke-TickerMiniMove' -or $sourceText -notmatch 'function Invoke-TickerMiniResize'){throw 'Top-level move/resize handlers missing'}
if($sourceText -notmatch "Set-TickerMiniState 'Moving' 'user-drag'" -or $sourceText -notmatch "Set-TickerMiniState 'Resizing' 'user-resize'"){throw 'Move/resize state transitions missing'}
if($sourceText -notmatch '\$Task\.Top-\$h' -or $sourceText -notmatch '\$Task\.Left-\$w'){throw 'Docking must place the top-level window adjacent to taskbar'}
if($sourceText -notmatch 'DescribeFormState'){throw 'Native ticker state diagnostics missing'}
if($sourceText -notmatch 'TickerMiniLastShowReason' -or $sourceText -notmatch 'TickerMiniLastHideReason'){throw 'Show/hide diagnostics missing'}
if($sourceText -notmatch 'TickerMiniLastMove' -or $sourceText -notmatch 'TickerMiniLastResize'){throw 'Move/resize diagnostics missing'}
if($sourceText -notmatch 'TickerMiniLastDock' -or $sourceText -notmatch 'TickerMiniLastUndock'){throw 'Dock diagnostics missing'}
if($sourceText -match 'AttachChildToTaskbar|DetachChildFromTaskbar|RaiseTaskbarChild|SetParent\(|WS_CHILD|SetWindowRgn|SetLayeredWindowAttributes'){throw 'Legacy taskbar hosting remains'}
if($sourceText -match 'Start-TickerMiniHealthGuard|Stop-TickerMiniHealthGuard|TickerMiniOverflowWasOpen|IsTaskbarOverflowOpen|\$timer\.Interval=750'){throw 'Legacy polling health guard remains'}
if($sourceText -match 'StartTaskbarZOrderWatch|StopTaskbarZOrderWatch|SetWinEventHook|UnhookWinEvent'){throw 'Explorer taskbar hook remains'}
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
if($sourceText -notmatch 'function Refresh-TickersAfterLiveBriefing'){throw 'Live briefing ticker refresh helper missing'}
if($sourceText -notmatch '\$savedHistoryPath=\[string\]\(Save-HistoryEntry'){throw 'Live briefing save path is not captured for immediate ticker refresh'}
if($sourceText -notmatch 'Test-NonoBriefingContent \$newRaw \$script:MainSummaryLines'){throw 'Live ticker refresh is not restricted to real briefings'}
if($sourceText -notmatch 'live briefing ticker pool refreshed'){throw 'Live ticker refresh diagnostic missing'}
if($sourceText -notmatch "Trace 'START 1\.4\.49'"){throw 'v1.4.49 runtime trace marker missing'}
if($sourceText -notmatch 'id="track"'){throw 'Continuous ticker track host missing'}
if($sourceText -notmatch 'targetBuffer=16'){throw 'Continuous ticker buffer missing'}
if($sourceText -notmatch "node\.className='trackItem'"){throw 'Continuous ticker track item missing'}
if($sourceText -notmatch 'trackX-=pxPerSec\*dt;'){throw 'Continuous ticker motion missing'}
if($sourceText -notmatch 'trackX\+=span;'){throw 'Continuous ticker removal compensation missing'}
if($sourceText -notmatch 'track\.removeChild\(first\);'){throw 'Continuous ticker recycling missing'}
if($sourceText -notmatch 'scrollV:2'){throw 'Continuous ticker resume state missing'}
if($sourceText -match 'function measuredItemWidth\(node\)'){throw 'Legacy dual-item width measurement still present'}
if($sourceText -match 'function alignFollower\(\)'){throw 'Legacy follower positioning still present'}
if($sourceText -match 'translate3d'){throw 'Legacy per-item 3D transform still present'}
if($sourceText -notmatch '노노 전광판 후보 관리'){throw 'Interactive ticker-candidate manager missing'}
if($sourceText -notmatch 'function Get-TickerBriefingRecords'){throw 'Shared ticker briefing-record selector missing'}
if($sourceText -notmatch 'function Select-TickerBriefingWindow'){throw 'Shared ticker recent-window selector missing'}
if(-not $sourceText.Contains("$" + "grid.Columns.Add('rank','순번')")){throw 'Ticker candidate recent-rank column missing'}
if($sourceText -notmatch '실제 브리핑 ' -or $sourceText -notmatch '재생 파트 ' -or $sourceText -notmatch '제외 브리핑 '){throw 'Ticker candidate summary line missing'}
if($sourceText -notmatch '\$context=@\(\$activeContext \+ \$excludedContext\)'){throw 'Excluded candidate briefings are not grouped at the bottom'}
if(-not $sourceText.Contains("$" + "poolPreview.Text='후보 미리보기'")){throw 'History-board candidate preview button missing'}
if($sourceText -notmatch 'Show-TickerPoolPreview \$dlg'){throw 'History-board candidate preview button is not wired'}
if($sourceText -notmatch 'Clear-TickerPlaybackState' -or $sourceText -notmatch 'history preference ticker pool refreshed'){throw 'Immediate ticker preference refresh contract missing'}
if($sourceText -notmatch 'DataGridViewCheckBoxColumn'){throw 'Ticker-candidate checkbox UI missing'}
if($sourceText -notmatch '상태판 숨김'){throw 'Main status-board hide action missing'}
if($sourceText -notmatch 'function Invoke-NonoUpdateCheck'){throw 'One-click updater framework missing'}
if($sourceText -notmatch '\$script:AppVersion=''1\.4\.49'''){throw 'v1.4.49 app version marker missing'}
$hideMiniFn=[regex]::Match($sourceText,'function Hide-TickerMiniWindow.*?function Hide-ToTray',[Text.RegularExpressions.RegexOptions]::Singleline)
if(-not $hideMiniFn.Success -or $hideMiniFn.Value -notmatch "Set-TickerMiniState 'Hidden'" -or $hideMiniFn.Value -notmatch '\$script:TickerMiniForm\.Hide\(\)'){throw 'Main restore must use the plain top-level Hidden lifecycle'}
if($hideMiniFn.Value -match 'DetachChildFromTaskbar|SetParent'){throw 'Hide lifecycle still reparents the mini ticker'}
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
if($sourceText -notmatch 'resume\.trackX' -or $sourceText -notmatch 'resume\.queue' -or $sourceText -notmatch 'Capture-TickerPlaybackState \$TickerBrowser' -or $sourceText -notmatch 'Capture-TickerPlaybackState \$script:TickerMiniBrowser'){throw 'Bidirectional ticker position handoff missing'}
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
if($sourceText -notmatch 'HistoryRecoveryConnectionMisses'){throw 'Recovery connection watchdog missing'}
if($sourceText -notmatch "Stop-HistoryRecovery 'connection-lost'"){throw 'Recovery connection-lost exit missing'}
if($sourceText -notmatch 'HistoryRecoveryPendingTask'){throw 'Recovery async pending-task state missing'}
if($sourceText -notmatch "Stop-HistoryRecovery 'time-limit'"){throw 'Recovery hard time limit missing'}
if($sourceText -notmatch 'HistoryRecoveryProgressCallback'){throw 'Recovery progress callback missing'}
if($sourceText -notmatch 'HistoryRecoveryCompletionCallback'){throw 'History recovery completion refresh hook missing'}
if($sourceText -match 'TaskbarOverflowOpen\s*=|ScheduleTaskbarReassert|OnTaskbarWinEvent|Xaml_WindowedPopupClass'){throw 'Obsolete overflow popup fight code remains'}
if($sourceText -notmatch '\$script:TickerMiniBrowser\.SetBounds\(0,0,\$cw,\$ch\)'){throw 'Floating ticker explicit viewport resize missing'}
if($sourceText -notmatch 'Test-NonoTickerNearTaskbar \$task \$rr 28'){throw 'AutoDock must use geometry-only taskbar proximity'}
if($sourceText -notmatch 'Get-NonoDockedBounds \$task \$intended'){throw 'Startup must migrate saved geometry without trusting old host state'}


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
  1..6 | ForEach-Object {
    $i=$_;$raw="🎮 R$i-1`n🛒 R$i-2`n🔥 R$i-3`n▶ R$i-4`n📈 R$i-5"
    [ordered]@{capturedAt=(Get-Date).AddMinutes($i).ToString('o');kind='regular-briefing';hash=('R'+$i);summary=@($raw -split "`n");raw=$raw} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $rollTemp ("R{0}.json" -f $i)) -Encoding UTF8
  }
  $items=@(Get-BriefingTickerItems)
  if($items.Count -ne 30){throw "Initial recent 6 rolling pool expected 30 parts, got $($items.Count)"}
  if(@($items | Where-Object {$_.Text -like '🎮 R1-*'}).Count -ne 1){throw 'Oldest briefing should still be present before the seventh briefing arrives'}

  $i=7;$raw="🎮 R$i-1`n🛒 R$i-2`n🔥 R$i-3`n▶ R$i-4`n📈 R$i-5"
  [ordered]@{capturedAt=(Get-Date).AddMinutes($i).ToString('o');kind='regular-briefing';hash=('R'+$i);summary=@($raw -split "`n");raw=$raw} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $rollTemp 'R7.json') -Encoding UTF8

  $items=@(Get-BriefingTickerItems)
  if($items.Count -ne 30){throw "Recent 6 rolling pool expected 30 parts after R7, got $($items.Count)"}
  if(@($items | Where-Object {$_.Text -like '🎮 R1-*' -or $_.Text -like '🛒 R1-*' -or $_.Text -like '🔥 R1-*' -or $_.Text -like '▶ R1-*' -or $_.Text -like '📈 R1-*'}).Count -ne 0){throw 'Oldest seventh briefing remained inside recent-6 pool after live-style refresh'}
  if(@($items | Where-Object {$_.Text -like '*R7-*'}).Count -ne 5){throw 'Newest briefing did not enter recent-6 pool'}
  if(@($items | Where-Object {[string]$_.Text -match '\[정기브리핑\]'}).Count -gt 0){throw 'Briefing marker leaked into ticker copy'}
  Write-Host 'PASS: recent-N rolling pool shifts immediately and marker-hidden presentation'
} finally {Remove-Item $rollTemp -Recurse -Force -ErrorAction SilentlyContinue}

# Candidate/runtime parity regression: whole-excluded briefings do not consume
# recent-N slots, while candidate management still shows them as "제외".
$poolTemp=Join-Path ([IO.Path]::GetTempPath()) ('NonoPoolParity_'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $poolTemp | Out-Null
try{
  $script:HistoryDir=$poolTemp
  $script:S=[pscustomobject]@{TickerSourceMode='Recent';TickerBriefingCount=6;TickerOrderMode='Random'}
  1..7 | ForEach-Object {
    $i=$_;$raw="🎮 P$i-1`n🛒 P$i-2`n🔥 P$i-3`n▶ P$i-4`n📈 P$i-5"
    $rec=[ordered]@{capturedAt=(Get-Date).AddMinutes($i).ToString('o');kind='regular-briefing';hash=('P'+$i);summary=@($raw -split "`n");raw=$raw}
    if($i -eq 7){$rec.tickerExcluded=$true}
    $rec | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $poolTemp ("P{0}.json" -f $i)) -Encoding UTF8
  }

  $items=@(Get-BriefingTickerItems)
  if($items.Count -ne 30){throw "Excluded newest briefing should backfill six active briefings, got $($items.Count) parts"}
  if(@($items | Where-Object {$_.Text -like '*P7-*'}).Count -ne 0){throw 'Whole-excluded P7 leaked into runtime pool'}
  if(@($items | Where-Object {$_.Text -like '*P1-*'}).Count -ne 5){throw 'Oldest active P1 was not backfilled into recent-6 runtime pool'}

  $rows=@(Get-TickerPoolManageRows)
  $p7=@($rows | Where-Object {$_.Text -like '*P7-*'})
  if($p7.Count -ne 5 -or @($p7 | Where-Object {$_.WindowRank -ne '제외'}).Count -ne 0){throw 'Excluded P7 was not shown as excluded candidate context'}
  $p6=@($rows | Where-Object {$_.Text -like '*P6-*'})
  $p1=@($rows | Where-Object {$_.Text -like '*P1-*'})
  if($p6.Count -ne 5 -or @($p6 | Where-Object {$_.WindowRank -ne '#1'}).Count -ne 0){throw 'Newest active briefing rank is not #1'}
  if($p1.Count -ne 5 -or @($p1 | Where-Object {$_.WindowRank -ne '#6'}).Count -ne 0){throw 'Backfilled oldest active briefing rank is not #6'}
  if(@($rows | Where-Object {$_.Enabled}).Count -ne 30){throw 'Candidate enabled-part count does not match runtime pool'}
  Write-Host 'PASS: candidate/runtime recent-N parity, excluded context, rank display, active backfill'
} finally {Remove-Item $poolTemp -Recurse -Force -ErrorAction SilentlyContinue}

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
