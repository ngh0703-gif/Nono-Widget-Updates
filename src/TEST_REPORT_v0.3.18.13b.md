# Nono Widget v0.3.18.13b Installer Test Hotfix

- Functional code is unchanged from v0.3.18.13a.
- Fixed the Windows pre-install self-test contract for the Tray button.
- The previous PowerShell test incorrectly required `Show-TickerMiniWindow` to be absent, which contradicted the intended v0.3.18.13a behavior.
- The Windows test now requires: main board hidden, existing floating ticker preserved, and a hidden floating ticker shown when `TrayTickerEnabled=true`.
- Python contract and Windows contract are now aligned.
