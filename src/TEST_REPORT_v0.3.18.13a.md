# Nono Widget v0.3.18.13a Tray Floating Hotfix

## Fixed
- `트레이로` now hides only the main board and automatically shows the floating ticker when `TrayTickerEnabled=true`.
- If the floating ticker is already visible, it is left untouched so the current HTML animation position is not restarted.
- Existing notification semantics remain: notifications are suppressed while either the main board or floating ticker is visible; they are allowed only when both are hidden.

## Validation
- Python contract tests: 31/31 passed.
- Shared production HTML speed test: 12/20/28 px/s all main=mini, 0.00% delta.
- No change to ticker speed engine, rolling pool, docking, history UI, or dedupe logic.
