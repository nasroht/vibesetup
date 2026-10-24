<#
.SYNOPSIS
    Secure Secret Manager for VibeSetup Windows Node (matches macOS Keychain).
.DESCRIPTION
    Stores, retrieves, and deletes API keys using Windows Credential Manager (DPAPI-encrypted)
    or Microsoft.PowerShell.SecretManagement, avoiding plaintext environment variables in registry.
.EXAMPLE
    .\manage-secrets.ps1 -Set GEMINI_API_KEY
    (Prompts securely without echoing to console or command history)
.EXAMPLE
    .\manage-secrets.ps1 -Get GEMINI_API_KEY
.EXAMPLE
    .\manage-secrets.ps1 -Delete GEMINI_API_KEY
#>

[CmdletBinding(DefaultParameterSetName = "Interactive")]
param(
    [Parameter(ParameterSetName = "Set", Mandatory = $true)]
    [string]$Set,

    [Parameter(ParameterSetName = "Set")]
    [string]$Secret,

    [Parameter(ParameterSetName = "Get", Mandatory = $true)]
    [string]$Get,

    [Parameter(ParameterSetName = "Get")]
    [switch]$ShowPlain,

    [Parameter(ParameterSetName = "Delete", Mandatory = $true)]
    [string]$Delete,

    [Parameter(ParameterSetName = "List")]
    [switch]$List
)

$typeName = "VibeSetupCredentialManager"
$csharpCode = @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public class $typeName {
    [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredReadW", CharSet = CharSet.Unicode)]
    public static extern bool CredRead(string target, int type, int reservedFlag, out IntPtr credentialPtr);

    [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredWriteW", CharSet = CharSet.Unicode)]
    public static extern bool CredWrite([In] ref CREDENTIAL userCredential, [In] uint flags);

    [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredDeleteW", CharSet = CharSet.Unicode)]
    public static extern bool CredDelete(string target, int type, int flags);

    [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredFree")]
    public static extern void CredFree([In] IntPtr cred);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct CREDENTIAL {
        public uint Flags;
        public uint Type;
        public string TargetName;
        public string Comment;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
        public uint CredentialBlobSize;
        public IntPtr CredentialBlob;
        public uint Persist;
        public uint AttributeCount;
        public IntPtr Attributes;
        public string TargetAlias;
        public string UserName;
    }

    public static string ReadGenericCredential(string target) {
        IntPtr credPtr;
        if (CredRead(target, 1 /* CRED_TYPE_GENERIC */, 0, out credPtr)) {
            try {
                CREDENTIAL cred = (CREDENTIAL)Marshal.PtrToStructure(credPtr, typeof(CREDENTIAL));
                if (cred.CredentialBlobSize > 0 && cred.CredentialBlob != IntPtr.Zero) {
                    return Marshal.PtrToStringUni(cred.CredentialBlob, (int)cred.CredentialBlobSize / 2);
                }
            } finally {
                CredFree(credPtr);
            }
        }
        return null;
    }

    public static bool WriteGenericCredential(string target, string userName, string password) {
        CREDENTIAL cred = new CREDENTIAL();
        cred.Type = 1; // CRED_TYPE_GENERIC
        cred.TargetName = target;
        cred.UserName = userName;
        cred.Persist = 2; // CRED_PERSIST_LOCAL_MACHINE (persists for user across reboots)
        byte[] bPass = Encoding.Unicode.GetBytes(password);
        cred.CredentialBlobSize = (uint)bPass.Length;
        cred.CredentialBlob = Marshal.AllocHGlobal(bPass.Length);
        Marshal.Copy(bPass, 0, cred.CredentialBlob, bPass.Length);
        try {
            return CredWrite(ref cred, 0);
        } finally {
            Marshal.FreeHGlobal(cred.CredentialBlob);
        }
    }

    public static bool DeleteGenericCredential(string target) {
        return CredDelete(target, 1 /* CRED_TYPE_GENERIC */, 0);
    }
}
"@

if (-not ([System.Management.Automation.PSTypeName]$typeName).Type) {
    Add-Type -TypeDefinition $csharpCode
}

function Read-SecretString ([string]$target) {
    # 1. Try Microsoft.PowerShell.SecretManagement if installed
    if (Get-Command Get-Secret -ErrorAction SilentlyContinue) {
        try {
            $s = Get-Secret -Name $target -AsPlainText -ErrorAction SilentlyContinue
            if ($s) { return $s }
        } catch {}
    }

    # 2. Try Windows Credential Manager
    $val = [VibeSetupCredentialManager]::ReadGenericCredential($target)
    if ($val) { return $val }

    # 3. Check legacy plaintext User environment variable
    $legacy = [System.Environment]::GetEnvironmentVariable($target, "User")
    if ($legacy) { return $legacy }

    return $null
}

function Save-SecretString ([string]$target, [string]$value) {
    # Purge any legacy plaintext registry variable
    $legacy = [System.Environment]::GetEnvironmentVariable($target, "User")
    if ($legacy) {
        [System.Environment]::SetEnvironmentVariable($target, $null, "User")
        Write-Host "Purged legacy plaintext environment variable '$target' from User registry." -ForegroundColor Yellow
    }

    # If SecretManagement is installed and has a default vault, optionally set it there too
    if (Get-Command Set-Secret -ErrorAction SilentlyContinue) {
        try {
            Set-Secret -Name $target -Secret $value -ErrorAction SilentlyContinue
        } catch {}
    }

    # Primary store: Windows Credential Manager (DPAPI secured)
    $ok = [VibeSetupCredentialManager]::WriteGenericCredential($target, $env:USERNAME, $value)
    return $ok
}

function Remove-SecretString ([string]$target) {
    # Purge legacy environment variable
    [System.Environment]::SetEnvironmentVariable($target, $null, "User")

    if (Get-Command Remove-Secret -ErrorAction SilentlyContinue) {
        try { Remove-Secret -Name $target -ErrorAction SilentlyContinue } catch {}
    }

    return [VibeSetupCredentialManager]::DeleteGenericCredential($target)
}

function Mask-Secret ([string]$sec) {
    if (-not $sec) { return "" }
    if ($sec.Length -le 8) { return "********" }
    return ($sec.Substring(0, 4) + ("*" * ($sec.Length - 8)) + $sec.Substring($sec.Length - 4))
}

# --- Action Dispatch ---

if ($PSBoundParameters.ContainsKey("Set")) {
    $target = $Set.Trim()
    $val = $Secret
    if (-not $val) {
        $secInput = Read-Host -Prompt "Enter secret for '$target' (input is hidden)" -AsSecureString
        if (-not $secInput) {
            Write-Error "No secret provided. Aborting."
            exit 1
        }
        $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secInput)
        try {
            $val = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
        } finally {
            [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
        }
    }

    $saved = Save-SecretString -target $target -value $val
    if ($saved) {
        Write-Host "[OK] Secret '$target' successfully saved in Windows Credential Manager (DPAPI)." -ForegroundColor Green
    } else {
        Write-Error "Failed to save secret '$target' in Windows Credential Manager."
        exit 1
    }
}
elseif ($PSBoundParameters.ContainsKey("Get")) {
    $target = $Get.Trim()
    $sec = Read-SecretString -target $target
    if ($sec) {
        if ($ShowPlain) {
            Write-Host $sec
        } else {
            Write-Host "Target: $target" -ForegroundColor Cyan
            Write-Host "Status: Present in Windows Credential Manager" -ForegroundColor Green
            Write-Host "Length: $($sec.Length) characters"
            Write-Host "Value:  $(Mask-Secret $sec)" -ForegroundColor Gray
        }
    } else {
        Write-Warning "Secret '$target' was NOT found in Windows Credential Manager or SecretManagement."
        exit 1
    }
}
elseif ($PSBoundParameters.ContainsKey("Delete")) {
    $target = $Delete.Trim()
    $deleted = Remove-SecretString -target $target
    if ($deleted) {
        Write-Host "[OK] Secret '$target' deleted from Windows Credential Manager." -ForegroundColor Green
    } else {
        Write-Warning "Secret '$target' was not present or could not be deleted."
    }
}
elseif ($List) {
    Write-Host "Checking standard VibeSetup gateway secrets in Windows Credential Manager:" -ForegroundColor Cyan
    $knownKeys = @("GEMINI_API_KEY", "OPENAI_API_KEY", "ANTHROPIC_API_KEY")
    foreach ($k in $knownKeys) {
        $s = Read-SecretString -target $k
        if ($s) {
            Write-Host "  [+] $k : Present ($(Mask-Secret $s))" -ForegroundColor Green
        } else {
            Write-Host "  [-] $k : Not set" -ForegroundColor DarkGray
        }
    }
}
else {
    # Default interactive usage if run without arguments
    Write-Host "VibeSetup Windows Secret Manager (Windows Credential Manager / DPAPI)" -ForegroundColor Cyan
    Write-Host "Usage:"
    Write-Host "  .\manage-secrets.ps1 -Set GEMINI_API_KEY       (Interactive secure prompt)"
    Write-Host "  .\manage-secrets.ps1 -Get GEMINI_API_KEY       (Verify presence and masked preview)"
    Write-Host "  .\manage-secrets.ps1 -Delete GEMINI_API_KEY    (Remove secret)"
    Write-Host "  .\manage-secrets.ps1 -List                     (Inspect standard gateway keys)"
}
