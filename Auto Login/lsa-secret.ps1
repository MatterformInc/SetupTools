#Requires -Version 5.1
# Read or delete an LSA secret (where Windows/Autologon keep the encrypted auto-login password).
# Needs Administrator. Dot-source this file.

if (-not ('SetupTools.Lsa' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace SetupTools {
public static class Lsa {
    [StructLayout(LayoutKind.Sequential)] struct LSA_UNICODE_STRING { public ushort Length; public ushort MaximumLength; public IntPtr Buffer; }
    [StructLayout(LayoutKind.Sequential)] struct LSA_OBJECT_ATTRIBUTES { public int Length; public IntPtr RootDirectory; public IntPtr ObjectName; public int Attributes; public IntPtr SecurityDescriptor; public IntPtr SecurityQualityOfService; }
    [DllImport("advapi32.dll")] static extern uint LsaOpenPolicy(IntPtr system, ref LSA_OBJECT_ATTRIBUTES attr, int access, out IntPtr handle);
    [DllImport("advapi32.dll")] static extern uint LsaRetrievePrivateData(IntPtr handle, ref LSA_UNICODE_STRING key, out IntPtr data);
    [DllImport("advapi32.dll")] static extern uint LsaStorePrivateData(IntPtr handle, ref LSA_UNICODE_STRING key, IntPtr data);
    [DllImport("advapi32.dll")] static extern uint LsaFreeMemory(IntPtr p);
    [DllImport("advapi32.dll")] static extern uint LsaClose(IntPtr h);
    [DllImport("advapi32.dll")] static extern int LsaNtStatusToWinError(uint status);
    const uint STATUS_OBJECT_NAME_NOT_FOUND = 0xC0000034;
    const int POLICY_CREATE_SECRET = 0x20, POLICY_GET_PRIVATE_INFORMATION = 0x4;

    static IntPtr Open(int access) {
        var attr = new LSA_OBJECT_ATTRIBUTES(); attr.Length = Marshal.SizeOf(attr);
        IntPtr h; uint st = LsaOpenPolicy(IntPtr.Zero, ref attr, access, out h);
        if (st != 0) throw new System.ComponentModel.Win32Exception(LsaNtStatusToWinError(st));
        return h;
    }
    static LSA_UNICODE_STRING Str(string s, out IntPtr mem) {
        var u = new LSA_UNICODE_STRING(); mem = Marshal.StringToHGlobalUni(s);
        u.Buffer = mem; u.Length = (ushort)(s.Length * 2); u.MaximumLength = (ushort)(s.Length * 2 + 2);
        return u;
    }
    // Returns null when the secret does not exist.
    public static string Get(string name) {
        IntPtr h = Open(POLICY_GET_PRIVATE_INFORMATION), mem, data;
        var key = Str(name, out mem);
        try {
            uint st = LsaRetrievePrivateData(h, ref key, out data);
            if (st == STATUS_OBJECT_NAME_NOT_FOUND) return null;
            if (st != 0) throw new System.ComponentModel.Win32Exception(LsaNtStatusToWinError(st));
            var v = (LSA_UNICODE_STRING)Marshal.PtrToStructure(data, typeof(LSA_UNICODE_STRING));
            string s = v.Length == 0 ? "" : Marshal.PtrToStringUni(v.Buffer, v.Length / 2);
            LsaFreeMemory(data);
            return s;
        } finally { Marshal.FreeHGlobal(mem); LsaClose(h); }
    }
    // Creates or replaces the secret (stored encrypted by Windows).
    public static void Set(string name, string value) {
        IntPtr h = Open(POLICY_CREATE_SECRET), mem, valMem;
        var key = Str(name, out mem);
        var val = Str(value, out valMem);
        IntPtr p = Marshal.AllocHGlobal(Marshal.SizeOf(val));
        try {
            Marshal.StructureToPtr(val, p, false);
            uint st = LsaStorePrivateData(h, ref key, p);
            if (st != 0) throw new System.ComponentModel.Win32Exception(LsaNtStatusToWinError(st));
        } finally {
            // Wipe the plain-text copy before freeing it.
            Marshal.Copy(new byte[value.Length * 2], 0, valMem, value.Length * 2);
            Marshal.FreeHGlobal(p); Marshal.FreeHGlobal(valMem); Marshal.FreeHGlobal(mem); LsaClose(h);
        }
    }
    // Deletes the secret. Returns false if it did not exist.
    public static bool Clear(string name) {
        IntPtr h = Open(POLICY_CREATE_SECRET), mem;
        var key = Str(name, out mem);
        try {
            uint st = LsaStorePrivateData(h, ref key, IntPtr.Zero);
            if (st == STATUS_OBJECT_NAME_NOT_FOUND) return false;
            if (st != 0) throw new System.ComponentModel.Win32Exception(LsaNtStatusToWinError(st));
            return true;
        } finally { Marshal.FreeHGlobal(mem); LsaClose(h); }
    }
}
}
'@
}

function Get-LsaSecret([string]$Name)   { [SetupTools.Lsa]::Get($Name) }
function Set-LsaSecret([string]$Name, [string]$Value) { [SetupTools.Lsa]::Set($Name, $Value) }
function Clear-LsaSecret([string]$Name) { [SetupTools.Lsa]::Clear($Name) }
