On Error Resume Next
Set sh = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
base = sh.ExpandEnvironmentStrings("%LOCALAPPDATA%") & "\NonoWidget"
If Not fso.FolderExists(base) Then fso.CreateFolder(base)
flag = base & "\show.flag"
Set ts = fso.OpenTextFile(flag, 2, True)
ts.WriteLine Now
ts.Close
