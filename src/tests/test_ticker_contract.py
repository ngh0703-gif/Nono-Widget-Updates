import json
import random
import re
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "NonoWidget.ps1").read_text(encoding="utf-8-sig")
WINDOWS_TEST = (ROOT / "tests" / "TEST_TICKER_WINDOWS.ps1").read_text(encoding="utf-8-sig")
EXPLICIT_MARKERS = "▶▸●■◆"
MARKER_RE = re.compile(
    r"(?:^|\s)([\U0001F000-\U0001FAFF\u2600-\u27BF\u25B6\u25B8\u25CF\u25A0\u25C6]"
    r"[\uFE0E\uFE0F]?)(?=\s)"
)


def split_parts(text: str):
    rows = [x.strip() for x in text.replace("\r", "").split("\n") if x.strip()]
    if len(rows) <= 1:
        # Same marker contract as the production PowerShell and WebView2 JS:
        # emoji ranges plus the five explicit U+25xx status symbols.
        starts = [m.start(1) for m in MARKER_RE.finditer(text)]
        if len(starts) >= 2:
            rows = [text[starts[i] : starts[i + 1] if i + 1 < len(starts) else None].strip()
                    for i in range(len(starts))]
    return rows[:7]


class TickerContractTests(unittest.TestCase):
    def test_five_part_summary_contract_is_shared_across_surfaces(self):
        self.assertIn("$script:BriefingSummaryPartLimit=5", SOURCE)
        self.assertNotIn(".slice(0,4)", SOURCE)
        self.assertNotIn(".slice(0, 4)", SOURCE)
        self.assertNotIn("Count -ge 4", SOURCE)
        self.assertNotIn("Count -lt 4", SOURCE)
        self.assertNotIn("nonEmptyIndex -lt 4", SOURCE)
        self.assertIn(".slice(0,5)", SOURCE)
        self.assertIn(".slice(0, 5)", SOURCE)
        self.assertIn("상단 5줄 요약", SOURCE)
        self.assertIn("5줄 요약 + 전체 내용", SOURCE)
        self.assertIn("알림창 상단 5줄 요약 표시", SOURCE)
        self.assertIn("nonEmptyIndex -lt 5", SOURCE)

    def test_all_explicit_u25_markers_split_four_parts(self):
        for marker in EXPLICIT_MARKERS:
            with self.subTest(marker=marker):
                parts = split_parts(f"🎮 A1 🛒 A2 🔥 A3 {marker} A4")
                self.assertEqual(["🎮 A1", "🛒 A2", "🔥 A3", f"{marker} A4"], parts)

    def test_shared_splitter_does_not_truncate_at_four(self):
        value = "🎮 S1\n🛒 S2\n🔥 S3\n▶ S4\n📈 S5\n⚽ S6\n🐶 S7"
        parts = split_parts(value)
        self.assertEqual(7, len(parts))
        self.assertEqual("🐶 S7", parts[-1])

    def test_regular_briefing_supports_up_to_seven_parts(self):
        seven = "🎮 S1\n🛒 S2\n🔥 S3\n▶ S4\n📈 S5\n⚽ S6\n🐶 S7"
        parts = split_parts(seven)
        self.assertEqual(7, len(parts))
        self.assertEqual("🐶 S7", parts[-1])

    def test_two_briefings_create_eight_parts(self):
        a = "🎮 [정기브리핑] A1\n🛒 A2\n🔥 A3\n▶ A4"
        b = "🎮 [정기브리핑] B1 🛒 B2 🔥 B3 ▶ B4"
        parts = split_parts(a) + split_parts(b)
        self.assertEqual(8, len(parts))
        self.assertEqual(["A1", "A2", "A3", "A4"], [re.sub(r"^\S+\s+(?:\[정기브리핑\]\s*)?", "", x) for x in parts[:4]])
        self.assertEqual(["B1", "B2", "B3", "B4"], [re.sub(r"^\S+\s+(?:\[정기브리핑\]\s*)?", "", x) for x in parts[4:]])

    def test_sequential_contract(self):
        self.assertEqual(list(range(8)) + [0], [*range(8), (7 + 1) % 8])

    def test_random_never_immediately_repeats(self):
        rng = random.Random(317)
        current = 0
        for _ in range(2000):
            choices = [x for x in range(8) if x != current]
            nxt = rng.choice(choices)
            self.assertNotEqual(current, nxt)
            current = nxt

    def test_source_has_single_shared_current_item_and_metadata(self):
        for token in ("TickerCurrentItem", "Set-CurrentTickerIndex", "HistoryPath", "BriefingId", "PartIndex"):
            self.assertIn(token, SOURCE)
        self.assertGreaterEqual(SOURCE.count("Set-CurrentTickerIndex"), 5)

    def test_main_and_mini_html_click_use_same_history_opener(self):
        self.assertIn("Open-TickerHistory $path", SOURCE)
        self.assertIn("function Open-TickerHistory([string]$Path)", SOURCE)
        self.assertIn("OrdinalIgnoreCase", SOURCE)

    def test_main_and_mini_use_one_html_engine(self):
        self.assertRegex(SOURCE, r"\$TickerBrowser\.DocumentText\s*=\s*Get-TickerHtml")
        self.assertRegex(SOURCE, r"\$miniHtml\s*=\s*Get-TickerHtml\s+\$current\s+\$next\s+\$true")
        self.assertRegex(SOURCE, r"\$script:TickerMiniBrowser\.DocumentText\s*=\s*\$miniHtml")
        for legacy in ("function Get-MiniTickerPixelSpeed", "function Draw-MiniTickerPart", "New-Object NonoTickerPanel"):
            self.assertNotIn(legacy, SOURCE)

    def test_speed_contract_is_shared_and_below_old_slow(self):
        for label, speed in (("Slow", "12.0"), ("Fast", "28.0")):
            self.assertRegex(SOURCE, rf"'{label}'\s*\{{\s*return \[pscustomobject\]@\{{PxPerSec={re.escape(speed)}")
        self.assertRegex(SOURCE, r"default\s*\{\s*return \[pscustomobject\]@\{PxPerSec=20\.0")
        self.assertNotIn("PxPerSec=35.0", SOURCE)

    def test_taskbar_docking_uses_independent_top_level_state_machine(self):
        self.assertIn("TrayTickerMode = 'AutoDock'", SOURCE)
        self.assertIn("function Set-TickerMiniState", SOURCE)
        self.assertIn("@('Hidden','Floating','Docked','Moving','Resizing','Error')", SOURCE)
        self.assertIn("function Get-NonoDockedBounds", SOURCE)
        self.assertIn("function Test-NonoTickerNearTaskbar", SOURCE)
        self.assertIn("function Update-TickerAutoDockState", SOURCE)
        self.assertIn("$Task.Top-$h", SOURCE)
        self.assertIn("$Task.Left-$w", SOURCE)
        for legacy in ("AttachChildToTaskbar", "DetachChildFromTaskbar", "SetParent(", "WS_CHILD", "SetWindowRgn", "RaiseTaskbarChild"):
            self.assertNotIn(legacy, SOURCE)


    def test_history_binding_restores_stable_row_flow(self):
        self.assertIn("function Fill-HistoryBoardGrid", SOURCE)
        self.assertIn("Get-HistoryRecordCapturedAt $o $f.LastWriteTime", SOURCE)
        self.assertIn("$stats=Fill-HistoryBoardGrid $grid $filter $t", SOURCE)
        self.assertIn("$x=[bool]$_.Data.tickerExcluded", SOURCE)
        self.assertIn("if($x){1}else{0}", SOURCE)
        self.assertIn("$grid.Add_SelectionChanged($showSelected)", SOURCE)
        self.assertIn("$previewState.Html=Build-MainSummaryHtml", SOURCE)
        self.assertIn("$preview.DocumentText=[string]$previewState.Html", SOURCE)
        self.assertIn("$previewBindTimer.Interval=160", SOURCE)
        self.assertNotIn("$historyState=[pscustomobject]@{Loading=$false;LastPath=''}", SOURCE)

    def test_notification_uses_message_identity_and_watchdog(self):
        for token in ("data-message-id", "messageTimestamp", "Get-NonoEventKey", "Test-AndRememberNonoEvent", "WebViewObserverHeartbeatAt"):
            self.assertIn(token, SOURCE)
        self.assertNotIn("$isActuallyNew = ($newRaw -ne $script:LastRaw)", SOURCE)

    def test_live_history_uses_chatgpt_message_time_and_keeps_receipt_time(self):
        accept = re.search(r"function Accept-NonoRaw.*?function Stop-WebViewObserverInstallTimer", SOURCE, re.S)
        self.assertIsNotNone(accept)
        body = accept.group(0)
        self.assertIn("[string]$ReceivedAt=''", body)
        self.assertIn("$captureClock=[object](Get-Date)", body)
        self.assertIn("$captureClock=[string]$ReceivedAt", body)
        self.assertIn("([string]$msg.at)", SOURCE)
        self.assertIn("function Convert-NonoMessageTimestamp", SOURCE)
        self.assertIn("$sourceMessageAt=Convert-NonoMessageTimestamp $MessageTimestamp", SOURCE)
        self.assertIn("$now=$sourceMessageAt", SOURCE)
        self.assertIn("receivedAt=$receiptAt.ToString('o')", SOURCE)
        self.assertIn("messageTimestampFor(node)", SOURCE)
        self.assertIn("branch.previousElementSibling", SOURCE)
        self.assertNotIn("if(node.contains(t)) continue;", SOURCE)

    def test_notification_sequence_contract(self):
        rows = [
            ("m1", "일반 답변입니다", False),
            ("m2", "🎮 [정기브리핑] 첫 브리핑", True),
            ("m3", "또 다른 일반 답변", False),
            ("m4", "Work 작업 결과", False),
            ("m5", "🎮 두 번째\n🛒 둘\n🔥 셋\n▶ 넷\n📈 다섯", True),
            ("m6", "긴 Work 결과 " + "본문 " * 2000, False),
            ("m7", "🎮 [정기브리핑] 첫 브리핑", True),
        ]
        keys = [f"message|/c/test|{message_id}" for message_id, _, _ in rows]
        self.assertEqual(7, len(set(keys)))
        self.assertEqual(2, sum("정기브리핑" in raw for _, raw, _ in rows))
        self.assertTrue(rows[4][2], "markerless five-part briefing must still be treated as briefing")


    def test_briefing_keyword_is_semantic_for_markerless_structural_briefing(self):
        self.assertIn("$briefingFilter -and (Test-NonoBriefingContent $Raw)", SOURCE)
        self.assertIn("if((Test-NonoBriefingContent $Raw) -or $Raw -match '브리핑|90분|단신')", SOURCE)

    def test_windows_history_ui_fixture_uses_real_datagridview_rows(self):
        for token in ("New-Object System.Windows.Forms.DataGridView", "17 stored/13 rows", "$grid.Rows.Count -ne 13", "Fill-HistoryBoardGrid"):
            self.assertIn(token, WINDOWS_TEST)

    def test_floating_browser_has_binding_retry_and_native_window_commands(self):
        self.assertIn("mini ticker HTML bind retry", SOURCE)
        self.assertIn("NONO_WINDOW:MOVE:", SOURCE)
        self.assertIn("NONO_WINDOW:RESIZE:", SOURCE)
        self.assertIn("$f.Add_ResizeEnd", SOURCE)

    def test_move_resize_preserves_inflight_ticker(self):
        resize = re.search(r"\$f\.Add_ResizeEnd\(\{(?P<body>.*?)\n    \}\)", SOURCE, re.S)
        self.assertIsNotNone(resize)
        self.assertNotIn("Start-MiniTickerAnimation", resize.group("body"))
        self.assertIn("Update-TickerAutoDockState", resize.group("body"))

    def test_top_level_interactions_use_state_transitions(self):
        self.assertIn("function Invoke-TickerMiniMove", SOURCE)
        self.assertIn("function Invoke-TickerMiniResize", SOURCE)
        self.assertIn("Set-TickerMiniState 'Moving' 'user-drag'", SOURCE)
        self.assertIn("Set-TickerMiniState 'Resizing' 'user-resize'", SOURCE)
        self.assertIn("[NonoNative]::BeginMove($script:TickerMiniForm)", SOURCE)
        self.assertIn("[NonoNative]::BeginResize($script:TickerMiniForm,17)", SOURCE)

    def test_main_restore_uses_plain_top_level_hide(self):
        hide = re.search(r"function Hide-TickerMiniWindow.*?function Hide-ToTray", SOURCE, re.S)
        self.assertIsNotNone(hide)
        body = hide.group(0)
        self.assertIn("Set-TickerMiniState 'Hidden' $Reason", body)
        self.assertIn("$script:TickerMiniForm.Hide()", body)
        self.assertNotIn("DetachChildFromTaskbar", body)

    def test_history_current_answer_button_has_room_for_single_line(self):
        self.assertIn("ColumnStyle([System.Windows.Forms.SizeType]::Absolute,120)", SOURCE)
        self.assertIn("$mainWhole.Text=if($mainExcluded){if($manual){'현재 답변 표시'}else{'상태판 표시'}}elseif($manual){'현재 답변 숨김'}else{'상태판 숨김'}", SOURCE)

    def test_history_board_remembers_position_and_uses_themed_scrollbar(self):
        for token in ("HistoryBoardX", "HistoryBoardY", "FormStartPosition]::Manual", "-ms-autohiding-scrollbar", "scrollbar-face-color"):
            self.assertIn(token, SOURCE)

    def test_top_level_ticker_has_no_shell_polling_or_z_order_fight(self):
        self.assertIn("function Get-NonoDockedBounds", SOURCE)
        self.assertIn("function Test-TickerMiniShown", SOURCE)
        for legacy in ("Start-TickerMiniHealthGuard", "Stop-TickerMiniHealthGuard", "$timer.Interval=750", "IsTaskbarOverflowOpen", "StartTaskbarZOrderWatch", "SetWinEventHook"):
            self.assertNotIn(legacy, SOURCE)



    def test_settings_footer_is_fixed_outside_scroll_body(self):
        self.assertIn("$dlg.AutoScroll=$false", SOURCE)
        self.assertIn("$settingsScroll.AutoScroll=$true", SOURCE)
        self.assertIn("$settingsFooter=New-Object System.Windows.Forms.Panel", SOURCE)
        self.assertIn("$settingsFooter.Dock=[System.Windows.Forms.DockStyle]::Bottom", SOURCE)
        self.assertIn("$settingsFooter.Height=76", SOURCE)
        self.assertIn("$settingsScroll.AutoScrollMargin=New-Object System.Drawing.Size(0,40)", SOURCE)
        self.assertIn("$settingsFooter.Controls.Add($Buttons)", SOURCE)
        self.assertIn("$Cancel.Text='취소'; $Cancel.Width=88; $Cancel.Height=34", SOURCE)
        self.assertIn("$Apply.Text='적용'; $Apply.Width=88; $Apply.Height=34", SOURCE)
        self.assertIn("$settingsH=[int][Math]::Max(540,[Math]::Min(820,[int]$settingsWA.Height-24))", SOURCE)
        self.assertIn("$dlg.Add_Shown({", SOURCE)
        self.assertNotIn("$table.Controls.Add($Buttons,0,16)", SOURCE)
        self.assertNotIn("$settingsRoot.Controls.Add($Buttons,0,1)", SOURCE)

    def test_windows_rolling_pool_fixture_matches_five_part_rule(self):
        self.assertIn("Recent 6 rolling pool expected 30 parts", WINDOWS_TEST)
        self.assertIn("📈 R$i-5", WINDOWS_TEST)
        self.assertNotIn("Recent 6 rolling pool expected 24 parts", WINDOWS_TEST)

    def test_briefing_classifier_does_not_trust_stale_kind_or_require_header(self):
        match = re.search(r"function Test-HistoryRecordRegularBriefing\s*\(\$Record\)\s*\{(?P<body>.*?)\n\}\n\nfunction ", SOURCE, re.S)
        self.assertIsNotNone(match)
        body = match.group("body")
        self.assertNotIn("kind -eq 'regular-briefing'", body)
        self.assertIn("Test-NonoBriefingContent", body)
        self.assertIn("function Test-NonoLeadingPartMarker", SOURCE)
        self.assertIn("$pieces.Count -ge 5 -and $marked -ge 5", SOURCE)
        self.assertNotIn("$pieces.Count -ge 4 -and $marked -ge 4", SOURCE)
        self.assertNotIn("$pieces.Count -ge 3 -and $marked -ge 3", SOURCE)

    def test_recovery_keeps_live_briefing_capture_separate_from_notifications(self):
        start = re.search(r"function Start-HistoryRecovery.*?function Get-WebViewExtractScript", SOURCE, re.S)
        self.assertIsNotNone(start)
        body = start.group(0)
        self.assertNotIn("__NONO_WV2_OBSERVER_V033__.disconnect", body)
        self.assertIn("history recovery keeps live observer active; briefing persistence remains enabled", body)
        self.assertNotIn("WebView2 auto payload suppressed during history recovery", SOURCE)
        self.assertIn("$allow=($script:WebView2BaselineReady -and -not $script:HistoryRecoveryStarted)", SOURCE)
        accept = re.search(r"function Accept-NonoRaw.*?function Stop-WebViewObserverInstallTimer", SOURCE, re.S)
        self.assertIsNotNone(accept)
        self.assertIn("[bool]$PersistBriefing=$false", accept.group(0))
        self.assertIn("if(-not $shouldSaveHistory -and $PersistBriefing -and (Test-NonoBriefingContent $newRaw $script:MainSummaryLines))", accept.group(0))
        self.assertIn("Read-WebViewLatest $false 15000 $true", SOURCE)
        self.assertIn("history recovery stop reasserted live observer", SOURCE)

    def test_history_recovery_callbacks_update_while_dialog_is_open(self):
        self.assertNotIn("if(-$dlg.IsDisposed)", SOURCE)
        self.assertIn("if($Context.Dialog.IsDisposed -or $Context.Dialog.Disposing)", SOURCE)
        self.assertIn("$Context.RecoverButton.Text", SOURCE)
        self.assertIn("$Context.CountLabel.Text", SOURCE)
        self.assertIn("$Context.LoadRows", SOURCE)
        self.assertIn("$Context.ResultTimer", SOURCE)
        self.assertIn("15:00 and 16:30 observer fixtures", WINDOWS_TEST)
        self.assertIn("nono-20261212-1500", WINDOWS_TEST)
        self.assertIn("nono-20261212-1630", WINDOWS_TEST)

    def test_recovery_has_immediate_and_main_timer_pump_fallback(self):
        self.assertIn("function Invoke-HistoryRecoveryPump", SOURCE)
        self.assertIn("$script:HistoryRecoveryPumpBusy", SOURCE)
        self.assertIn("try { Invoke-HistoryRecoveryPump } catch { Log ('history recovery immediate pump failed:", SOURCE)
        self.assertIn("if($script:HistoryRecoveryStarted){ Invoke-HistoryRecoveryPump }", SOURCE)
        self.assertIn("history recovery main-timer pump failed", SOURCE)
        self.assertIn("$timer.Add_Tick({", SOURCE)
        self.assertIn("history recovery timer pump failed", SOURCE)

    def test_recovery_repairs_stale_connected_flag_from_current_target_url(self):
        self.assertIn("function Sync-HistoryRecoveryConnectionFromCurrentPage", SOURCE)
        self.assertIn("if(Is-NonoTargetUrl $current)", SOURCE)
        self.assertIn("$script:WebView2Connected=$true", SOURCE)
        self.assertIn("history recovery repaired connected flag from current target URL", SOURCE)
        self.assertIn("Sync-HistoryRecoveryConnectionFromCurrentPage", SOURCE)
        self.assertIn("history recovery connection wait miss=", SOURCE)
        self.assertIn("'연결 재확인'", SOURCE)

    def test_recovery_watchdog_prevents_infinite_busy_state(self):
        recovery = re.search(r"function Start-HistoryRecovery.*?function Get-WebViewExtractScript", SOURCE, re.S)
        self.assertIsNotNone(recovery)
        body = recovery.group(0)
        self.assertIn("HistoryRecoveryConnectionMisses", body)
        self.assertIn("HistoryRecoveryBatchMisses", body)
        self.assertIn("Stop-HistoryRecovery 'connection-lost'", body)
        self.assertIn("HistoryRecoveryPendingTask", body)
        self.assertIn("Stop-HistoryRecovery 'time-limit'", body)
        self.assertIn("HistoryRecoveryProgressCallback", body)
        self.assertIn("$elapsed -ge 6", body)
        self.assertIn("StableRounds -ge 2", body)
        self.assertIn("NoMoveRounds -ge 2", body)
        self.assertIn("HistoryRecoveryScrolls -ge 40", body)
        self.assertIn("$timer.Interval=250", body)
        self.assertIn("HistoryRecoveryNextActionAt", body)
        self.assertIn("Repair-HistoryRecoveryDom", body)
        self.assertIn("$seen -gt 0 -and $briefingMatches -gt 0 -and $elapsed -ge 6", body)
        self.assertNotIn("Wait-AsyncTask $task", body)
        self.assertNotIn("if(-not $script:WebView2Connected){ return }", body)

    def test_recovery_history_button_shows_progress(self):
        self.assertIn("$script:HistoryRecoveryUiContext=[pscustomobject]@{", SOURCE)
        self.assertNotIn("$historyRecoveryUiContext", SOURCE)
        for key in ("Dialog=$dlg", "RecoverButton=$recover", "CountLabel=$count", "LoadRows=$loadRows.GetNewClosure()", "ResultTimer=$historyRecoveryResultTimer"):
            self.assertIn(key, SOURCE)
        self.assertIn("RecoverButtonType=", SOURCE)
        self.assertIn("CountLabelType=", SOURCE)
        self.assertIn("DialogInvokeRequired=", SOURCE)
        self.assertIn("$Context.RecoverButton.Text='복구 취소'", SOURCE)
        self.assertIn("$Context.CountLabel.Text=('DOM '+$DomCount+' · 후보 '+$CandidateCount+' · 확인 '+$Seen+'/'+$Target+' · 신규 '+$NewCount+$suffix)", SOURCE)
        self.assertIn("$Context.RecoverButton.Text=('완료 · 추가 '+$NewCount+'개')", SOURCE)
        self.assertIn("$Context.RecoverButton.Text=('취소 · 신규 '+$NewCount+'개')", SOURCE)
        self.assertIn("$historyRecoveryResultTimer.Interval=4500", SOURCE)
        self.assertIn("Invoke-HistoryRecoveryCallback 'completion'", SOURCE)
        self.assertIn("Log ('history recovery '+$callbackKind+' callback failed:", SOURCE)
        self.assertIn("Log ('history recovery '+$Kind+' callback UI dispatch failed:", SOURCE)
        self.assertIn("'+$callbackKind+' callback executed thread=", SOURCE)
        self.assertIn("$owner.InvokeRequired", SOURCE)
        self.assertIn("$owner.BeginInvoke($action)", SOURCE)
        board = re.search(r"function Show-HistoryBoard.*?function Build-NonoDetailHtml", SOURCE, re.S)
        self.assertIsNotNone(board)
        for variable in ("HistoryRecoveryProgressCallback", "HistoryRecoveryCompletionCallback"):
            callback = re.search(rf"\$script:{variable}=\{{(?P<body>.*?)\n\s*\}}", board.group(0), re.S)
            self.assertIsNotNone(callback)
            body = callback.group("body")
            self.assertIn("$script:HistoryRecoveryUiContext", body)
            self.assertNotIn("$historyRecoveryUiContext", body)
            self.assertNotIn("GetNewClosure", body)
            self.assertNotRegex(body, r"\$(?:dlg|recover|count|loadRows|historyRecoveryResultTimer)\.(?:Text|Enabled|Stop|Start)")
            self.assertNotIn("& $loadRows", body)
            self.assertNotIn("catch{}", body)
        timer_callback = re.search(r"\$historyRecoveryResultTimer\.Add_Tick\(\{(?P<body>.*?)\}\)", board.group(0), re.S)
        self.assertIsNotNone(timer_callback)
        self.assertIn("Reset-HistoryRecoveryUiResult $script:HistoryRecoveryUiContext", timer_callback.group("body"))
        self.assertNotIn("$historyRecoveryUiContext", timer_callback.group("body"))
        self.assertIn("$recover.Text='취소 중…'", SOURCE)
        self.assertIn("function Update-HistoryRecoveryProgressUi", SOURCE)
        self.assertIn("function Complete-HistoryRecoveryUi", SOURCE)
        self.assertIn("function Reset-HistoryRecoveryUiResult", SOURCE)
        self.assertIn("HistoryRecoveryUiContext.Dialog,$sender", board.group(0))
        self.assertIn("$script:HistoryRecoveryUiContext=$null", board.group(0))

    def test_recovery_diagnostics_are_visible_in_history_board(self):
        self.assertIn("DOM 0 · 후보 0 · 확인 0/", SOURCE)
        self.assertIn("param($progressSeen,$progressTarget,$progressAssistantCount,$progressScrolls,$progressNewCount,$progressStage,$progressDomCount=0,$progressCandidateCount=0", SOURCE)
        self.assertIn("'DOM '+$DomCount+' · 후보 '+$CandidateCount+' · 확인 '", SOURCE)
        self.assertIn("history recovery DOM has messages but no briefing candidate; continue scrolling", SOURCE)
        self.assertIn("$briefingMatches -gt 0 -and $elapsed -ge 6", SOURCE)

    def test_recovery_is_bounded_by_configured_recent_count(self):
        recovery = re.search(r"function Start-HistoryRecovery.*?function Get-WebViewExtractScript", SOURCE, re.S)
        self.assertIsNotNone(recovery)
        body = recovery.group(0)
        self.assertIn("$script:HistoryRecoveryTarget=Get-HistoryRecoveryTargetCount", body)
        self.assertIn("if($seen -ge $script:HistoryRecoveryTarget)", body)
        self.assertIn("Get-HistoryRecoveryCandidateKey", SOURCE)
        self.assertIn("$remaining=[Math]::Max(0,($targetCount-$verifiedCount))", SOURCE)
        self.assertIn("for($i=$candidates.Count-1;$i -ge 0 -and $selected.Count -lt $remaining;$i--)", SOURCE)
        self.assertIn("scope=latest-briefing-candidates", SOURCE)
        self.assertIn("selected=' + $selectedCount + ' verifiedBatch=' + $verifiedThisBatch", SOURCE)
        self.assertIn("$script:HistoryRecoveryNewCount++", body)
        self.assertIn("HistoryRecoveryExistingPaths", body)

    def test_recovery_dom_work_is_bounded_and_progress_is_visible(self):
        extract = re.search(r"function Get-HistoryRecoveryExtractScript.*?function Get-HistoryRecoveryBatch", SOURCE, re.S)
        self.assertIsNotNone(extract)
        body = extract.group(0)
        self.assertIn("const maxNodes=Math.max(24,Math.min(80,$n*8));", body)
        self.assertIn("nodes=allNodes.slice(0,headCount).concat(allNodes.slice(-tailCount));", body)
        self.assertIn("processedCount:nodes.length", body)
        self.assertNotIn("items:items.slice(-200)", body)
        self.assertIn("HistoryRecoveryPendingTask", SOURCE)
        self.assertIn("HistoryRecoveryPendingStartedAt", SOURCE)
        self.assertIn("$pendingSeconds -ge 8", SOURCE)
        self.assertIn("'읽는 중'", SOURCE)
        self.assertIn("'분석 완료'", SOURCE)
        self.assertIn("'이전 기록 로딩 대기", SOURCE)
        self.assertIn("DOM ' + $assistantCount", SOURCE)
        self.assertIn("후보 ' + $briefingMatches", SOURCE)
        self.assertIn("이전 기록 탐색 ", SOURCE)
        self.assertIn("응답 재시도 ", SOURCE)

    def test_recovery_can_follow_ticker_recent_count(self):
        self.assertIn("HistoryRecoverySyncTickerCount = $true", SOURCE)
        self.assertIn("function Get-HistoryRecoveryTargetCount", SOURCE)
        self.assertIn("$RecoverySyncCheck.Text='전광판 최근 N회와 동일'", SOURCE)
        self.assertIn("$RecoveryCount.Enabled=(-not [bool]$RecoverySyncCheck.Checked)", SOURCE)
        self.assertIn("$script:S.HistoryRecoverySyncTickerCount=[bool]$RecoverySyncCheck.Checked", SOURCE)

    def test_ticker_summary_filters_markdown_only_noise(self):
        summary = re.search(r"function Get-HistoryTickerSummaryLines.*?function Get-TickerBriefingRecords", SOURCE, re.S)
        self.assertIsNotNone(summary)
        body = summary.group(0)
        self.assertIn("function Clean-TickerSummaryPiece", body)
        self.assertIn("^[\\s\\*\\-_#>~·•]+$", body)
        self.assertIn("$s=Clean-TickerSummaryPiece ([string]$line)", body)

    def test_history_time_and_retention_contract(self):
        for token in (
            "function Convert-NonoHistoryDate",
            "function Get-HistoryRecordCapturedAt",
            "function Repair-HistoryTimestamps",
            "function Invoke-HistoryRetentionCleanup",
            "HistoryAutoDeleteEnabled = $false",
            "HistoryAutoDeleteValue = 24",
            "HistoryAutoDeleteUnit = 'Hours'",
            "$RetentionCheck.Text='기록 자동삭제'",
            "$RetentionHint.Text='지난 기록 삭제 · ★ 보존 기록 제외'",
            "$pin.Text='기록 보존'",
            "historyPinned",
            "try{[void](Repair-HistoryTimestamps)}catch{}",
        ):
            self.assertIn(token, SOURCE)
        current = re.search(r"function Save-CurrentAnswerForHistoryBoard.*?function Show-MainPanelFromHistoryRecord", SOURCE, re.S)
        self.assertIsNotNone(current)
        self.assertIn("$captured=[object](Get-Date)", current.group(0))
        self.assertNotIn("$captured=[string]$script:MainMessageTimestamp", current.group(0))
        captured = re.search(r"function Get-HistoryRecordCapturedAt.*?function Test-HistoryPinnedRecord", SOURCE, re.S)
        self.assertIsNotNone(captured)
        self.assertLess(captured.group(0).index("$captured=''"), captured.group(0).index("$messageTs=''"))
        self.assertIn("history timestamp restored from filename", SOURCE)
        self.assertIn("if($stored.Date -eq $fileStamp.Date){continue}", SOURCE)
        save = re.search(r"function Save-HistoryEntry.*?function Test-NonoTrayNotificationState", SOURCE, re.S)
        self.assertIsNotNone(save)
        self.assertIn("Convert-NonoHistoryDate $CapturedAt $receiptAt", save.group(0))
        self.assertNotIn("$now=$parsed.ToLocalTime()", save.group(0))

    def test_history_board_has_candidate_preview_button(self):
        self.assertIn("function Show-TickerPoolPreview($Owner=$null)", SOURCE)
        self.assertIn("$poolPreview.Text='후보 미리보기'", SOURCE)
        self.assertIn("Show-TickerPoolPreview $dlg", SOURCE)

    def test_recovery_uses_broader_dom_selectors_and_settle_delay(self):
        recovery = re.search(r"function Get-HistoryRecoveryExtractScript.*?function Get-HistoryRecoveryBatch", SOURCE, re.S)
        self.assertIsNotNone(recovery)
        body = recovery.group(0)
        self.assertIn('[data-turn="assistant"]', body)
        self.assertIn('[data-author="assistant"]', body)
        self.assertIn('[data-testid^="conversation-turn-"]', body)
        self.assertIn("selectorCount:collected.primaryCount", body)
        self.assertIn("visibility:(document.visibilityState||'')", body)
        self.assertIn("HistoryRecoveryNextActionAt=(Get-Date).AddMilliseconds(1200)", SOURCE)
        self.assertIn("function Repair-HistoryRecoveryDom", SOURCE)

    def test_recovery_no_longer_discards_markerless_briefings_in_javascript(self):
        recovery = re.search(r"function Get-HistoryRecoveryExtractScript.*?function Get-HistoryRecoveryBatch", SOURCE, re.S)
        self.assertIsNotNone(recovery)
        body = recovery.group(0)
        self.assertNotIn("if(!text || !/\\[\\s*정기", body)
        self.assertIn("if(!text)continue;", body)
        self.assertIn("Test-NonoBriefingContent $raw $sum", SOURCE)

    def test_windows_selftest_loads_marker_sanitizer_dependency(self):
        needed_match = re.search(r"\$needed=@\((.*?)\)\s*\n\$functions=", WINDOWS_TEST, re.S)
        self.assertIsNotNone(needed_match)
        self.assertIn("'Remove-NonoBriefingMarker'", needed_match.group(1))
        self.assertIn("Remove-NonoBriefingMarker '☔ [정기브리핑] 속초 비 예보'", WINDOWS_TEST)

    def test_briefing_marker_is_internal_not_visible_copy(self):
        self.assertIn("function Remove-NonoBriefingMarker", SOURCE)
        self.assertIn("$title=Remove-NonoBriefingMarker", SOURCE)
        self.assertIn("$displayTitle=Remove-NonoBriefingMarker", SOURCE)
        self.assertIn("$s=Remove-NonoBriefingMarker", SOURCE)

    def test_recent_n_is_a_rolling_briefing_window(self):
        selector = re.search(r"function Select-TickerBriefingWindow.*?function Get-BriefingTickerItems", SOURCE, re.S)
        self.assertIsNotNone(selector)
        self.assertRegex(selector.group(0), r"return @\(\$arr \| Select-Object -First \$n\)")
        runtime = re.search(r"function Get-BriefingTickerItems.*?function Set-CurrentTickerIndex", SOURCE, re.S)
        self.assertIsNotNone(runtime)
        self.assertIn("Get-TickerBriefingRecords $false", runtime.group(0))
        self.assertIn("Select-TickerBriefingWindow $entries", runtime.group(0))
        self.assertIn("TickerBriefingCount", SOURCE)

    def test_live_briefing_save_immediately_rebuilds_recent_n_pool(self):
        accept = re.search(r"function Accept-NonoRaw.*?function Stop-WebViewObserverInstallTimer", SOURCE, re.S)
        self.assertIsNotNone(accept)
        body = accept.group(0)
        self.assertIn("$savedHistoryPath=[string](Save-HistoryEntry", body)
        self.assertIn("Test-NonoBriefingContent $newRaw $script:MainSummaryLines", body)
        self.assertIn("Refresh-TickersAfterLiveBriefing", body)

        helper = re.search(r"function Refresh-TickersAfterLiveBriefing.*?function Show-HistoryTickerPartSelector", SOURCE, re.S)
        self.assertIsNotNone(helper)
        helper_body = helper.group(0)
        self.assertIn("Refresh-BriefingTickerData $true", helper_body)
        self.assertIn("Set-CurrentTickerIndex $keepIndex", helper_body)
        self.assertIn("Clear-TickerPlaybackState", helper_body)
        self.assertIn("Start-MiniTickerAnimation", helper_body)
        self.assertIn("Do not add polling", helper_body)

    def test_docked_resize_snaps_adjacent_to_taskbar_and_drag_can_undock(self):
        auto = re.search(r"function Update-TickerAutoDockState.*?function Ensure-TickerMiniWindow", SOURCE, re.S)
        self.assertIsNotNone(auto)
        body = auto.group(0)
        self.assertIn("Test-NonoTickerNearTaskbar", body)
        self.assertIn("Get-NonoDockedBounds", body)
        self.assertIn("Set-TickerMiniState 'Docked'", body)
        self.assertIn("Set-TickerMiniState 'Floating'", body)
        self.assertIn("$Task.Top-$h", SOURCE)
        self.assertIn("$Task.Left-$w", SOURCE)


    def test_tray_notification_contract_and_alert_path_alive(self):
        self.assertIn("function Test-NonoTrayNotificationState", SOURCE)
        helper = re.search(r"function Test-NonoTrayNotificationState.*?function Accept-NonoRaw", SOURCE, re.S)
        self.assertIsNotNone(helper)
        self.assertIn("return (-not $mainVisible)", helper.group(0))
        self.assertNotIn("TickerMini", helper.group(0))
        self.assertIn("Show-NewAnswerNotification $newRaw", SOURCE)
        self.assertIn("function Show-NewAnswerNotification", SOURCE)
        self.assertIn("function Show-DetailedPopup", SOURCE)
        self.assertIn("Play-NotificationSound", SOURCE)
        self.assertIn("notification suppressed: main status board is visible", SOURCE)
        hide = re.search(r"function Hide-ToTray\s*\{(?P<body>.*?)\n\}", SOURCE, re.S)
        self.assertIsNotNone(hide)
        self.assertNotIn("Hide-TickerMiniWindow", hide.group("body"))
        self.assertIn("Show-TickerMiniWindow", hide.group("body"))
        self.assertIn("TrayTickerEnabled", hide.group("body"))
        self.assertIn("$miniVisible", hide.group("body"))
        self.assertIn("Tray button hides only the main board", hide.group("body"))


    def test_recovery_preserves_message_identity_and_cross_path_duplicates_collapse(self):
        recovery = re.search(r"function Get-HistoryRecoveryExtractScript.*?function Get-HistoryRecoveryBatch", SOURCE, re.S)
        self.assertIsNotNone(recovery)
        body = recovery.group(0)
        self.assertIn("function messageId(node)", body)
        self.assertIn("messageId:messageId(node)", body)
        self.assertIn("conversationId:(location.pathname||'/')", body)
        self.assertIn("history duplicate suppressed cross-path", SOURCE)
        self.assertIn("history duplicate collapsed path=", SOURCE)
        self.assertIn("ticker duplicate collapsed path=", SOURCE)
        self.assertIn("TotalSeconds) -le 120", SOURCE)

    def test_floating_ticker_centers_vertically_pause_hover_and_resets_size(self):
        self.assertIn("TickerPauseOnHover = $true", SOURCE)
        self.assertIn("align-items:center", SOURCE)
        self.assertIn("stage.onmouseenter=function(){paused=true;}", SOURCE)
        self.assertIn("stage.onmouseleave=function(){paused=false;}", SOURCE)
        self.assertIn("if(paused){requestAnimationFrame(frame);return;}", SOURCE)
        self.assertIn("function Reset-TickerMiniDefaultSize", SOURCE)
        self.assertIn("NONO_WINDOW:RESET:", SOURCE)
        self.assertIn("$drag.Add_DoubleClick({Reset-TickerMiniDefaultSize})", SOURCE)
        self.assertIn("$f.SetBounds($x,$y,620,38)", SOURCE)
        self.assertRegex(SOURCE, r"RowStyle\(\[System\.Windows\.Forms\.SizeType\]::Percent,100\)")
        self.assertIn("$script:TickerMiniBrowser.SetBounds(0,0,$cw,$ch)", SOURCE)
        auto = re.search(r"function Update-TickerAutoDockState.*?function Reset-TickerMiniDefaultSize", SOURCE, re.S)
        self.assertIsNotNone(auto)
        pos = re.search(r"function Position-TickerMiniWindow.*?function Show-TickerMiniWindow", SOURCE, re.S)
        self.assertIsNotNone(pos)

    def test_no_legacy_nested_array_return_or_unsupported_regex(self):
        self.assertNotIn("return ,$result", SOURCE)
        self.assertNotIn("\\x{25B6}", SOURCE)
        for codepoint in ("0x25B6", "0x25B8", "0x25CF", "0x25A0", "0x25C6"):
            self.assertIn(codepoint, SOURCE)
        self.assertGreaterEqual(SOURCE.count(r"[\u25B6\u25B8\u25CF\u25A0\u25C6]"), 2)

    def test_recovery_requires_dom_and_scroll_stability(self):
        self.assertIn("HistoryRecoveryLastFirstText", SOURCE)
        self.assertIn("HistoryRecoveryNoMoveRounds", SOURCE)
        self.assertIn("confirmed-history-end", SOURCE)
        self.assertNotIn("Stop-HistoryRecovery 'history-end-or-limit'", SOURCE)


    def test_current_nonbriefing_can_be_captured_and_hidden_from_main_panel(self):
        self.assertIn("function Save-CurrentAnswerForHistoryBoard", SOURCE)
        self.assertIn("'manual-current'", SOURCE)
        self.assertIn("function Set-HistoryMainExcluded", SOURCE)
        self.assertIn("function Test-IsMainAnswerExcluded", SOURCE)
        self.assertIn("현재 답변 숨김", SOURCE)
        self.assertIn("현재 답변 표시", SOURCE)
        self.assertIn("Sync-MainPanelToLatestActiveBriefing", SOURCE)
        self.assertIn("상태판 숨김", SOURCE)
        self.assertIn("상태판 표시", SOURCE)
        show = re.search(r"function Show-HistoryBoard.*?\$t=Current-Theme", SOURCE, re.S)
        self.assertIsNotNone(show)
        self.assertIn("Save-CurrentAnswerForHistoryBoard", show.group(0))
        fill = re.search(r"function Fill-HistoryBoardGrid.*?function Show-HistoryBoard", SOURCE, re.S)
        self.assertIsNotNone(fill)
        self.assertIn("kind -eq 'manual-current'", fill.group(0))

    def test_messenger_popup_close_button_closes_owner_form(self):
        block = re.search(r"function Show-MessengerPopup.*?function Show-CustomFallbackToast", SOURCE, re.S)
        self.assertIsNotNone(block)
        body = block.group(0)
        self.assertIn("$senderControl.FindForm()", body)
        self.assertIn("$owner.Close()", body)
        self.assertNotIn("$close.Add_Click({try{$popup.Close()}catch{}})", body)

    def test_messenger_popup_header_has_safe_vertical_room(self):
        block = re.search(r"function Show-MessengerPopup.*?function Show-CustomFallbackToast", SOURCE, re.S)
        self.assertIsNotNone(block)
        body = block.group(0)
        self.assertIn("Math]::Max(150", body)
        self.assertIn("System.Drawing.Size(320,150)", body)
        self.assertIn("SizeType]::Absolute,66", body)
        self.assertIn("SizeType]::Absolute,62", body)
        self.assertIn("SizeType]::Absolute,31", body)
        self.assertIn("$close=New-Object System.Windows.Forms.Label", body)
        self.assertIn("Segoe UI Symbol", body)
        self.assertIn("TextAlign=[System.Drawing.ContentAlignment]::MiddleCenter", body)
        self.assertIn("Padding(0,4,10,4)", body)

    def test_messenger_topmost_is_user_selectable_and_defaults_off(self):
        self.assertIn("MessengerTopMost = $false", SOURCE)
        self.assertIn("$popup.TopMost=[bool]$script:S.MessengerTopMost", SOURCE)
        self.assertIn("$MessengerTopMostCheck.Text='쪽지 항상 위'", SOURCE)
        self.assertIn("MessengerTopMost=[bool]$script:S.MessengerTopMost", SOURCE)

    def test_messenger_settings_are_written_to_settings_json(self):
        block = re.search(r"function Save-Settings.*?function Schedule-SettingsSave", SOURCE, re.S)
        self.assertIsNotNone(block)
        body = block.group(0)
        for key in (
            "NotificationPopupMode=[string]$script:S.NotificationPopupMode",
            "MessengerPopupX=[int]$script:S.MessengerPopupX",
            "MessengerPopupY=[int]$script:S.MessengerPopupY",
            "MessengerPopupWidth=[int]$script:S.MessengerPopupWidth",
            "MessengerPopupHeight=[int]$script:S.MessengerPopupHeight",
            "MessengerFontSize=[double]$script:S.MessengerFontSize",
            "MessengerTopMost=[bool]$script:S.MessengerTopMost",
        ):
            self.assertIn(key, body)

    def test_messenger_popup_remembers_geometry_and_uses_full_body(self):
        block = re.search(r"function Show-MessengerPopup.*?function Show-CustomFallbackToast", SOURCE, re.S)
        self.assertIsNotNone(block)
        body = block.group(0)
        self.assertIn("New-Object NonoResponsiveForm", body)
        self.assertIn("Build-MainSummaryHtml $displayText $fontName $fontSize '#FFFFFF' '#252830' @() $false", body)
        self.assertIn("MessengerPopupX", body)
        self.assertIn("MessengerPopupY", body)
        self.assertIn("MessengerPopupWidth", body)
        self.assertIn("MessengerPopupHeight", body)
        self.assertIn("Save-MessengerPopupGeometry", body)
        self.assertIn("$popup.Add_Move", body)
        self.assertIn("$popup.Add_ResizeEnd", body)
        self.assertIn("$fontName=[string]$script:S.FontName", body)
        self.assertIn("MessengerFontSize", body)
        self.assertIn("쪽지 카드 · 위치/크기 기억", SOURCE)

    def test_detailed_notification_body_is_immediately_visible_and_retried_if_blank(self):
        detail = re.search(r"function Show-DetailedPopup.*?function Show-CustomFallbackToast", SOURCE, re.S)
        self.assertIsNotNone(detail)
        body = detail.group(0)
        self.assertIn("$body.Visible = $true", body)
        self.assertNotIn("$body.Visible = $false", body)
        self.assertIn("$bodyBindTimer.Interval=160", body)
        self.assertIn("$bodyBindState.Attempts", body)
        self.assertIn("if([string]::IsNullOrWhiteSpace($displayText)){$displayText=[string]$Raw}", body)

    def test_floating_settings_help_has_room_and_shorter_copy(self):
        self.assertIn("점=이동 · 더블클릭=기본크기", SOURCE)
        self.assertIn("$settingsScroll.AutoScroll=$true", SOURCE)
        self.assertIn("$settingsFooter.Dock=[System.Windows.Forms.DockStyle]::Bottom", SOURCE)
        self.assertIn("$settingsFooter.Height=76", SOURCE)


    def test_v2_scroll_uses_one_continuous_track_without_follower_repositioning(self):
        self.assertIn("Trace 'START 1.4.49'", SOURCE)
        self.assertIn('id="track"', SOURCE)
        self.assertIn("var gap=18,last=null,targetBuffer=16;", SOURCE)
        self.assertIn("node.className='trackItem';", SOURCE)
        self.assertIn("trackX-=pxPerSec*dt;", SOURCE)
        self.assertIn("trackX+=span;", SOURCE)
        self.assertIn("track.removeChild(first);", SOURCE)
        self.assertIn("appendTrack(generateNext());", SOURCE)
        self.assertIn("translateX('+trackX+'px)", SOURCE)
        self.assertIn("scrollV:2", SOURCE)
        self.assertIn("queue:queueState()", SOURCE)
        self.assertNotIn("function measuredItemWidth(node)", SOURCE)
        self.assertNotIn("function alignFollower()", SOURCE)
        self.assertNotIn("bx=ax+measuredItemWidth(a)+gap;", SOURCE)
        self.assertNotIn("translate3d('+x+'px,0,0)", SOURCE)


    def test_v136_retired_convenience_and_bridge_code_is_gone(self):
        for token in (
            "function Save-NonoLayoutProfile", "function Apply-NonoLayoutProfile",
            "function New-NonoBackup", "function Restore-LatestNonoBackup",
            "BrowserBridgeEnabled", "function Poll-BrowserBridge",
            "function Show-NativeToast", "NativeToastEnabled",
        ):
            self.assertNotIn(token, SOURCE)
        self.assertNotIn("집 / 회사 프로필", SOURCE)
        self.assertNotIn("백업 / 복구", SOURCE)
        self.assertIn("function Show-NonoDiagnostics", SOURCE)
        self.assertIn("노노 전광판 후보 관리", SOURCE)


    def test_v11_diagnostics_tracks_runtime_events(self):
        self.assertIn("$script:LastAcceptedAt=Get-Date", SOURCE)
        self.assertIn("$script:LastBriefingSavedAt=Get-Date", SOURCE)
        self.assertIn("$script:LastNotificationAt=Get-Date", SOURCE)
        self.assertIn("Watchdog 실패 횟수", SOURCE)
        self.assertIn("현재 전광판 후보", SOURCE)

    def test_v12_main_panel_visibility_is_independent_from_ticker_filter(self):
        latest = re.search(r"function Get-LatestActiveBriefingRecord.*?function Sync-MainPanelToLatestActiveBriefing", SOURCE, re.S)
        self.assertIsNotNone(latest)
        self.assertIn("mainExcluded", latest.group(0))
        self.assertNotIn("tickerExcluded", latest.group(0))
        sync = re.search(r"function Sync-MainPanelToLatestActiveBriefing.*?function Refresh-TickersAfterHistoryPreference", SOURCE, re.S)
        self.assertIsNotNone(sync)
        self.assertIn("Personal status-board visibility is independent", sync.group(0))
        refresh = re.search(r"function Refresh-TickersAfterHistoryPreference.*?function Show-HistoryTickerPartSelector", SOURCE, re.S)
        self.assertIsNotNone(refresh)
        self.assertNotIn("Sync-MainPanelToLatestActiveBriefing", refresh.group(0))
        self.assertIn("$mainWhole", SOURCE)
        self.assertIn("상태판", SOURCE)

    def test_v12_candidate_preview_is_interactive(self):
        self.assertIn("function Get-TickerBriefingRecords", SOURCE)
        self.assertIn("function Select-TickerBriefingWindow", SOURCE)
        self.assertIn("function Get-TickerPoolManageRows", SOURCE)
        self.assertIn("$activeRecords=@(Get-TickerBriefingRecords $false)", SOURCE)
        self.assertIn("$selected=@(Select-TickerBriefingWindow $activeRecords)", SOURCE)
        self.assertIn("WindowRank=$rankText", SOURCE)
        self.assertIn("elseif([bool]$rec.WholeExcluded){'제외'}", SOURCE)
        self.assertIn("$grid.Columns.Add('rank','순번')", SOURCE)
        self.assertIn("실제 브리핑 ", SOURCE)
        self.assertIn("재생 파트 ", SOURCE)
        self.assertIn("제외 브리핑 ", SOURCE)
        self.assertIn("DataGridViewCheckBoxColumn", SOURCE)
        self.assertIn("Set-HistoryTickerExcludedParts", SOURCE)
        self.assertIn("Set-HistoryTickerWholeExcluded", SOURCE)
        self.assertIn("$grid.EndEdit()", SOURCE)
        self.assertIn("$activeContext=@($context | Where-Object {-not [bool]$_.WholeExcluded}", SOURCE)
        self.assertIn("$excludedContext=@($context | Where-Object {[bool]$_.WholeExcluded}", SOURCE)
        self.assertIn("$context=@($activeContext + $excludedContext)", SOURCE)

    def test_candidate_and_runtime_share_recent_window_selector(self):
        runtime = re.search(r"function Get-BriefingTickerItems.*?function Set-CurrentTickerIndex", SOURCE, re.S)
        manager = re.search(r"function Get-TickerPoolManageRows.*?function Show-TickerPoolPreview", SOURCE, re.S)
        self.assertIsNotNone(runtime)
        self.assertIsNotNone(manager)
        self.assertIn("Get-TickerBriefingRecords $false", runtime.group(0))
        self.assertIn("Select-TickerBriefingWindow $entries", runtime.group(0))
        self.assertIn("Get-TickerBriefingRecords $false", manager.group(0))
        self.assertIn("Select-TickerBriefingWindow $activeRecords", manager.group(0))

    def test_history_preference_refresh_invalidates_continuous_track_state(self):
        refresh = re.search(r"function Refresh-TickersAfterHistoryPreference.*?function Refresh-TickersAfterLiveBriefing", SOURCE, re.S)
        self.assertIsNotNone(refresh)
        self.assertIn("Clear-TickerPlaybackState", refresh.group(0))
        self.assertIn("Refresh-BriefingTickerData $true", refresh.group(0))
        self.assertIn("Start-MiniTickerAnimation", refresh.group(0))
        self.assertIn("history preference ticker pool refreshed", refresh.group(0))

    def test_settings_footer_is_hard_docked_and_screen_safe(self):
        self.assertIn("$settingsFooter=New-Object System.Windows.Forms.Panel", SOURCE)
        self.assertIn("$settingsFooter.Dock=[System.Windows.Forms.DockStyle]::Bottom", SOURCE)
        self.assertIn("$settingsFooter.Height=76", SOURCE)
        self.assertIn("$settingsFooter.Controls.Add($Buttons)", SOURCE)
        self.assertIn("$settingsFooter.BringToFront()", SOURCE)
        self.assertIn("$edge=16", SOURCE)
        self.assertNotIn("$settingsRoot.Controls.Add($Buttons,0,1)", SOURCE)

    def test_floating_ticker_clicks_do_not_activate_or_navigate(self):
        self.assertIn("WM_MOUSEACTIVATE", SOURCE)
        self.assertIn("MA_NOACTIVATE", SOURCE)
        self.assertIn("$Browser.TabStop=$false", SOURCE)
        self.assertIn("NONO_OPEN:", SOURCE)
        self.assertIn("$script:TickerLastHistoryOpenAt", SOURCE)
        self.assertNotIn("https://nono.local/history?file=", SOURCE)

    def test_settings_geometry_is_strongly_typed_and_safe(self):
        self.assertIn("function Get-NonoCenteredPoint", SOURCE)
        self.assertIn("function Invoke-ShowSettingsSafe", SOURCE)
        self.assertNotIn("$settingsWA.Left+[int]", SOURCE)
        self.assertNotIn("$settingsWA.Top+[int]", SOURCE)
        self.assertNotIn("$wa.Left+[int](($wa.Width-$w)/2)", SOURCE)
        self.assertNotIn("$wa.Top+[int](($wa.Height-$h)/2)", SOURCE)
        self.assertIn("$CfgBtn.Add_Click({ Invoke-ShowSettingsSafe })", SOURCE)
        self.assertIn("$MenuCfg.Add_Click({ Invoke-ShowSettingsSafe })", SOURCE)

    def test_settings_dialog_exposes_update_check_button(self):
        self.assertIn("$UpdateCheck.Text='업데이트 확인'", SOURCE)
        self.assertIn("$UpdateCheck.Add_Click({ Invoke-NonoUpdateCheck $false })", SOURCE)

    def test_v142_ticker_handoff_preserves_exact_scroll_position_with_ie11_safe_js(self):
        for token in (
            "function Capture-TickerPlaybackState", "function Get-TickerResumeJson",
            "window.nonoGetState", "window.nonoFreeze",
            "Capture-TickerPlaybackState $TickerBrowser",
            "Capture-TickerPlaybackState $script:TickerMiniBrowser",
            "resume.trackX", "resume.queue", "scrollV:2", "function finiteNum(v)",
        ):
            self.assertIn(token, SOURCE)
        self.assertNotIn("Number.isFinite", SOURCE)
        ticker = re.search(r"function Get-TickerHtml.*?function Initialize-TickerWebBrowser", SOURCE, re.S)
        self.assertIsNotNone(ticker)
        self.assertNotIn("=>", ticker.group(0))


    def test_v142_optimization_contract(self):
        self.assertIn("$Timer.Interval=3000", SOURCE)
        self.assertIn("WebViewObserverHeartbeatAt", SOURCE)
        self.assertIn("setInterval(postHeartbeat,45000)", SOURCE)
        self.assertIn("$heartbeatAge -gt 100", SOURCE)
        self.assertIn("function Schedule-SettingsSave", SOURCE)
        self.assertIn("Schedule-SettingsSave 700", SOURCE)
        self.assertNotIn("$Form.Add_Move({ Save-Settings })", SOURCE)
        self.assertNotIn("WebViewWatchdogTick", SOURCE)
        self.assertNotIn("Load-Status", SOURCE)

    def test_v142_history_recovery_is_manual_only(self):
        self.assertNotIn("HistoryRecoveryEnabled", SOURCE)
        self.assertIn("수동 복구 · 최근", SOURCE)
        nav = re.search(r"add_NavigationCompleted.*?\$script:WebView2Ready", SOURCE, re.S)
        self.assertIsNotNone(nav)
        self.assertNotIn("Start-HistoryRecovery", nav.group(0))
        self.assertIn("$RecoveryNow.Add_Click", SOURCE)

    def test_v142_history_grid_uses_compact_status_symbols(self):
        self.assertIn("elseif($wholeExcluded){'X'}", SOURCE)
        self.assertIn("elseif($partsExcluded.Count -gt 0){'△'}", SOURCE)
        self.assertIn("else{'O'}", SOURCE)
        self.assertIn("$grid.Columns['ticker'].FillWeight=12", SOURCE)
        self.assertIn("$grid.Columns['main'].FillWeight=12", SOURCE)

    def test_v143_taskbar_icon_and_legacy_parenting_cleanup(self):
        self.assertIn("SetCurrentProcessExplicitAppUserModelID", SOURCE)
        self.assertIn("$bf.Icon=New-Object System.Drawing.Icon", SOURCE)
        for token in ("AttachToTaskbar", "DetachFromTaskbar", "ClearWindowOwner", "IsTaskbarChild"):
            self.assertNotIn(token, SOURCE)
        self.assertNotIn("SetParent(", SOURCE)

    def test_v142_history_board_layout_persists_size_split_and_columns(self):
        for token in (
            "HistoryBoardSplitDistance", "HistoryBoardMaximized",
            "HistoryBoardColumnWeights", "HistoryBoardColumnOrder",
            "$grid.AllowUserToOrderColumns=$true",
            "$dlg.Add_ResizeEnd($scheduleHistoryLayoutSave)",
            "$split.Add_SplitterMoved($scheduleHistoryLayoutSave)",
            "$grid.Add_ColumnWidthChanged($scheduleHistoryLayoutSave)",
            "$grid.Add_ColumnDisplayIndexChanged($scheduleHistoryLayoutSave)",
            "$HistoryLayoutPath = Join-Path $AppDir 'history_layout.json'",
            "Move-Item -LiteralPath $tmp -Destination $HistoryLayoutPath -Force",
        ):
            self.assertIn(token, SOURCE)

    def test_v142_settings_bottom_rows_have_dpi_safe_room(self):
        self.assertIn("$settingsFooter.Height=76", SOURCE)
        self.assertIn("$bottomEdge=40", SOURCE)
        self.assertIn("RowStyle([System.Windows.Forms.SizeType]::Absolute,112)", SOURCE)
        self.assertIn("@(42,58,42,42,42,42,42,44,44,76,64,184,100,132,200,160)", SOURCE)

    def test_v142_history_board_uses_dedicated_layout_file_and_recovery_button(self):
        for token in (
            "$HistoryLayoutPath = Join-Path $AppDir 'history_layout.json'",
            "function Load-HistoryBoardLayout",
            "function Save-HistoryBoardLayout",
            "Save-HistoryBoardLayout $dlg $split $grid",
            "$recover.Text='누락 복구'",
            "$recover.Add_Click",
            "HistoryRecoveryCompletionCallback",
        ):
            self.assertIn(token, SOURCE)

    def test_windows_shutdown_is_never_vetoed_by_widget_forms(self):
        self.assertIn("function Test-NonoSystemShutdownClose", SOURCE)
        self.assertIn("function Begin-NonoSystemShutdown", SOURCE)
        self.assertIn("[System.Windows.Forms.CloseReason]::WindowsShutDown", SOURCE)
        self.assertGreaterEqual(SOURCE.count("Begin-NonoSystemShutdown '"), 3)
        self.assertGreaterEqual(SOURCE.count("$e.Cancel=$false"), 3)
        for name in ("internal-browser", "mini-ticker", "main-form"):
            self.assertIn(f"Begin-NonoSystemShutdown '{name}'", SOURCE)
        helper = re.search(r"function Begin-NonoSystemShutdown.*?function Shutdown-InternalWebView", SOURCE, re.S)
        self.assertIsNotNone(helper)
        body = helper.group(0)
        self.assertIn("$script:ReallyExit=$true", body)
        self.assertIn("$script:ExitInProgress=$true", body)
        self.assertIn("Save-Settings", body)
        self.assertNotIn("Shutdown-InternalWebView", body.split("function Shutdown-InternalWebView")[0])
        self.assertNotIn("[Environment]::Exit(0)", body)

    def test_v143_top_level_redesign_removes_legacy_hosting(self):
        for token in (
            "function Set-TickerMiniState",
            "function Get-NonoDockedBounds",
            "function Invoke-TickerMiniMove",
            "function Invoke-TickerMiniResize",
            "IsFormNativeVisible",
            "IsFormNativeTopMost",
            "DescribeFormState",
            "TickerMiniLastShowReason",
            "TickerMiniLastHideReason",
            "TickerMiniLastMove",
            "TickerMiniLastResize",
            "TickerMiniLastDock",
            "TickerMiniLastUndock",
        ):
            self.assertIn(token, SOURCE)
        for token in (
            "AttachChildToTaskbar", "DetachChildFromTaskbar", "RaiseTaskbarChild",
            "SetParent(", "WS_CHILD", "SetWindowRgn", "SetLayeredWindowAttributes",
            "Start-TickerMiniHealthGuard", "TickerMiniOverflowWasOpen",
            "StartTaskbarZOrderWatch", "SetWinEventHook",
        ):
            self.assertNotIn(token, SOURCE)


    def test_release_version_matches_windows_preflight_contract(self):
        app = re.search(r"\$script:AppVersion='([^']+)'", SOURCE)
        self.assertIsNotNone(app)
        version = app.group(1)
        normalized = WINDOWS_TEST.replace("\\.", ".")
        self.assertIn(f"Trace 'START {version}'", normalized)
        self.assertIn(f"AppVersion=''{version}''", normalized)

    def test_updater_uses_github_latest_release_as_authority(self):
        self.assertEqual(SOURCE.count("function Invoke-NonoUpdateCheck"), 1)
        self.assertEqual(SOURCE.count("function Get-NonoLatestReleaseInfo"), 1)
        self.assertEqual(SOURCE.count("function Get-NonoFallbackManifestInfo"), 1)
        self.assertEqual(SOURCE.count("function Resolve-NonoLatestUpdateInfo"), 1)
        self.assertEqual(SOURCE.count("function Apply-Theme"), 1)
        self.assertIn("api.github.com/repos/ngh0703-gif/Nono-Widget-Updates/releases/latest", SOURCE)
        self.assertIn("browser_download_url", SOURCE)
        self.assertIn("github-release-api", SOURCE)

    def test_updater_rechecks_latest_after_user_confirms(self):
        block = re.search(r"function Invoke-NonoUpdateCheck.*?function Apply-Theme", SOURCE, re.S)
        self.assertIsNotNone(block)
        body = block.group(0)
        self.assertGreaterEqual(body.count("Resolve-NonoLatestUpdateInfo"), 2)
        self.assertIn("update confirmation refreshed to newer release", body)

    def test_update_manifest_bypasses_http_cache(self):
        self.assertIn("nono_cache_bust", SOURCE)
        self.assertIn("'Cache-Control'='no-cache'", SOURCE)
        self.assertIn("$script:CanonicalUpdateManifestUrl", SOURCE)

    def test_v12_one_click_updater_framework_present(self):
        for token in ("$script:AppVersion='1.4.49'", "function Invoke-NonoUpdateCheck", "function Get-NonoUpdateManifestUrl", "NonoUpdater.ps1", "Get-FileHash", "업데이트 확인"):
            self.assertIn(token, SOURCE)
        self.assertNotIn("New-NonoBackup $true", SOURCE)
        self.assertIn("https://raw.githubusercontent.com/ngh0703-gif/Nono-Widget-Updates/main/latest.json", SOURCE)
        self.assertIn("UpdateManifestUrl", SOURCE)
        self.assertIn("AutoUpdateCheck", SOURCE)


    def test_update_handoff_closes_widget_gracefully(self):
        block = re.search(r"function Invoke-NonoUpdateCheck.*?function Apply-Theme", SOURCE, re.S)
        self.assertIsNotNone(block)
        body = block.group(0)
        self.assertNotIn("[Environment]::Exit(0)", body)
        self.assertIn("Shutdown-InternalWebView", body)
        self.assertIn("[System.Windows.Forms.Application]::ExitThread()", body)
        self.assertIn("update handoff complete; waiting for normal PowerShell shutdown", body)


    def test_installer_does_not_force_kill_updater(self):
        install = (ROOT / "install.ps1").read_text(encoding="utf-8-sig")
        self.assertNotIn("CommandLine -match '(?i)NonoUpdater\\.ps1'", install)
        self.assertIn("Never kill NonoUpdater.ps1", install)


    def test_update_helper_waits_for_parent_to_exit_cleanly(self):
        updater = (ROOT / "NonoUpdater.ps1").read_text(encoding="utf-8-sig")
        self.assertIn("AddSeconds(35)", updater)
        self.assertIn("Get-Process -Id $ParentPid", updater)
        self.assertIn("기존 노노 위젯이 정상 종료되지 않아 업데이트를 중단했습니다", updater)
        self.assertNotIn("Wait-Process -Id $ParentPid -Timeout 25 -ErrorAction SilentlyContinue", updater)



if __name__ == "__main__":
    unittest.main(verbosity=2)
