Option Explicit
Dim sh, app, ps, cmd
Set sh = CreateObject("WScript.Shell")
app = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\NonoWidget\NonoWebView2LoginLauncher.ps1"
ps = sh.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\WindowsPowerShell\v1.0\powershell.exe"
cmd = Chr(34) & ps & Chr(34) & " -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & app & Chr(34)
sh.Run cmd, 0, False
