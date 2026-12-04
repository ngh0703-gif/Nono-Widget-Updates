param(
    [Parameter(Mandatory=$true)][string]$InstallDir
)

$ErrorActionPreference='Stop'
$AppId = 'Nono.Widget'
$DisplayName = '노노 상태판'
$ShortcutPath = Join-Path ([Environment]::GetFolderPath('Programs')) '노노 상태판.lnk'
$Launcher = Join-Path $InstallDir 'launch_widget.vbs'
$IconPath = Join-Path $InstallDir 'nono.ico'
$OpenVbs = Join-Path $InstallDir 'open_widget.vbs'
$Wscript = Join-Path $env:SystemRoot 'System32\wscript.exe'

# 1) Create a Start Menu shortcut.
$ws = New-Object -ComObject WScript.Shell
$sc = $ws.CreateShortcut($ShortcutPath)
$sc.TargetPath = $Wscript
$sc.Arguments = '"' + $Launcher + '"'
$sc.WorkingDirectory = $InstallDir
$sc.IconLocation = $IconPath + ',0'
$sc.Description = '노노 상태판'
$sc.Save()

# 2) Assign System.AppUserModel.ID to the shortcut.
$code = @"
using System;
using System.Runtime.InteropServices;

public static class NonoShortcutAumid
{
    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    public struct PROPERTYKEY
    {
        public Guid fmtid;
        public uint pid;
        public PROPERTYKEY(Guid f, uint p) { fmtid = f; pid = p; }
    }

    [StructLayout(LayoutKind.Explicit)]
    public struct PROPVARIANT
    {
        [FieldOffset(0)] public ushort vt;
        [FieldOffset(8)] public IntPtr pointerValue;

        public static PROPVARIANT FromString(string value)
        {
            PROPVARIANT pv = new PROPVARIANT();
            pv.vt = 31; // VT_LPWSTR
            pv.pointerValue = Marshal.StringToCoTaskMemUni(value);
            return pv;
        }

        public void Clear()
        {
            if (pointerValue != IntPtr.Zero)
            {
                Marshal.FreeCoTaskMem(pointerValue);
                pointerValue = IntPtr.Zero;
            }
            vt = 0;
        }
    }

    [ComImport]
    [Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore
    {
        uint GetCount();
        PROPERTYKEY GetAt(uint iProp);
        void GetValue(ref PROPERTYKEY key, out PROPVARIANT pv);
        void SetValue(ref PROPERTYKEY key, ref PROPVARIANT pv);
        void Commit();
    }

    [Flags]
    enum GETPROPERTYSTOREFLAGS : uint
    {
        GPS_DEFAULT = 0,
        GPS_HANDLERPROPERTIESONLY = 0x1,
        GPS_READWRITE = 0x2
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = true)]
    static extern int SHGetPropertyStoreFromParsingName(
        string pszPath,
        IntPtr pbc,
        GETPROPERTYSTOREFLAGS flags,
        ref Guid riid,
        [MarshalAs(UnmanagedType.Interface)] out IPropertyStore ppv
    );

    public static void SetAppId(string shortcutPath, string appId)
    {
        Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
        IPropertyStore store;
        int hr = SHGetPropertyStoreFromParsingName(
            shortcutPath,
            IntPtr.Zero,
            GETPROPERTYSTOREFLAGS.GPS_READWRITE,
            ref iid,
            out store
        );
        if (hr != 0) Marshal.ThrowExceptionForHR(hr);

        PROPERTYKEY key = new PROPERTYKEY(
            new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"),
            5
        );

        PROPVARIANT pv = PROPVARIANT.FromString(appId);
        try
        {
            store.SetValue(ref key, ref pv);
            store.Commit();
        }
        finally
        {
            pv.Clear();
            if (store != null) Marshal.ReleaseComObject(store);
        }
    }
}
"@

Add-Type -TypeDefinition $code -Language CSharp
[NonoShortcutAumid]::SetAppId($ShortcutPath, $AppId)

# 3) Register a protocol so clicking the toast can reopen the existing widget.
$proto = 'HKCU:\Software\Classes\nono-widget'
New-Item $proto -Force | Out-Null
Set-ItemProperty $proto -Name '(default)' -Value 'URL:노노 상태판'
New-ItemProperty $proto -Name 'URL Protocol' -Value '' -PropertyType String -Force | Out-Null

$cmdKey = Join-Path $proto 'shell\open\command'
New-Item $cmdKey -Force | Out-Null
$cmd = '"' + $Wscript + '" "' + $OpenVbs + '" "%1"'
Set-ItemProperty $cmdKey -Name '(default)' -Value $cmd

# 4) Supplemental app identity metadata for Windows notification settings.
$appKey = 'HKCU:\Software\Classes\AppUserModelId\Nono.Widget'
New-Item $appKey -Force | Out-Null
Set-ItemProperty $appKey -Name 'DisplayName' -Value $DisplayName
Set-ItemProperty $appKey -Name 'IconUri' -Value $IconPath
New-ItemProperty $appKey -Name 'ShowInSettings' -Value 1 -PropertyType DWord -Force | Out-Null
