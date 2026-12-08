<#
.SYNOPSIS
    Starts the primary LiteLLM Gateway on miniwin (RTX 5080 Windows node).
.DESCRIPTION
    Serves miniwin and Mac clients (100% local LM Studio inference); Mac model-serving is retired.
    Loads LITELLM_MASTER_KEY from the owner-only environment file.
#>

$ErrorActionPreference = "Stop"

# Ensure UTF-8 output encoding on Windows so banner/logs do not trigger charmap errors
$env:PYTHONUTF8 = "1"
$env:PYTHONIOENCODING = "utf-8"

# Ensure scoop shims and uv are on PATH in non-interactive/Task Scheduler contexts
$env:PATH = "$env:USERPROFILE\scoop\shims;$env:USERPROFILE\scoop\persist\uv\tools\shims;$env:PATH"

$ConfigPath = "$PSScriptRoot\litellm-config-miniwin.yaml"
if (-not (Test-Path $ConfigPath)) {
    $ConfigPath = "$HOME\.config\litellm\config.yaml"
}

# --- Secure Secret Retrieval (Windows Credential Manager / DPAPI) ---
function Get-VibeGatewaySecret {
    param([string]$TargetName)

    # 1. Check Microsoft.PowerShell.SecretManagement if installed
    if (Get-Command Get-Secret -ErrorAction SilentlyContinue) {
        try {
            $secret = Get-Secret -Name $TargetName -AsPlainText -ErrorAction SilentlyContinue
            if ($secret) { return $secret }
        } catch {}
    }

    # 2. Check Windows Credential Manager (Advapi32 CredReadW)
    $typeName = "VibeGatewayCredReader"
    $csharpCode = @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public class $typeName {
    [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredReadW", CharSet = CharSet.Unicode)]
    public static extern bool CredRead(string target, int type, int reservedFlag, out IntPtr credentialPtr);

    [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredWriteW", CharSet = CharSet.Unicode)]
    public static extern bool CredWrite([In] ref CREDENTIAL userCredential, [In] uint flags);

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
        cred.Persist = 2; // CRED_PERSIST_LOCAL_MACHINE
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
}
"@
    if (-not ([System.Management.Automation.PSTypeName]$typeName).Type) {
        Add-Type -TypeDefinition $csharpCode -ErrorAction SilentlyContinue
    }

    try {
        $val = [VibeGatewayCredReader]::ReadGenericCredential($TargetName)
        if ($val) { return $val }
    } catch {}

    # 3. Automatic migration: if legacy plaintext environment variable exists in User registry, migrate & clean up
    $legacyEnv = [System.Environment]::GetEnvironmentVariable($TargetName, "User")
    if ($legacyEnv) {
        Write-Host "Migrating '$TargetName' from plaintext User environment variable to Windows Credential Manager..." -ForegroundColor Yellow
        try {
            [VibeGatewayCredReader]::WriteGenericCredential($TargetName, $env:USERNAME, $legacyEnv)
            [System.Environment]::SetEnvironmentVariable($TargetName, $null, "User")
            Write-Host "Successfully migrated and removed plaintext '$TargetName' from registry." -ForegroundColor Green
            return $legacyEnv
        } catch {
            return $legacyEnv
        }
    }

    # 4. Check ephemeral process environment (passed by test or wrapper)
    $processValue = [Environment]::GetEnvironmentVariable($TargetName, "Process")
    if ($processValue) { return $processValue }

    return $null
}

# Load gateway and pinned-runtime settings from the owner-only environment file.
$gatewayEnvFile = Join-Path $HOME '.config/vibesetup/secrets.env'
if (Test-Path -LiteralPath $gatewayEnvFile) {
    foreach ($gatewayLine in [IO.File]::ReadAllLines($gatewayEnvFile)) {
        if ($gatewayLine -match '^\s*(?:export\s+)?(LITELLM_MASTER_KEY|VIBE_LITELLM_EXE)\s*=\s*(.+)$') {
            [Environment]::SetEnvironmentVariable($matches[1], $matches[2].Trim().Trim('"').Trim("'"), 'Process')
        }
    }
}
if (-not $env:LITELLM_MASTER_KEY -or $env:LITELLM_MASTER_KEY.Length -lt 32) {
    throw 'A strong LITELLM_MASTER_KEY is required in the owner secret store.'
}

# Resolve Tailscale IPv4 for miniwin (or bind 0.0.0.0 / Tailscale interface)
$TS_IP = $null
try {
    $tsOut = & "C:\Program Files\Tailscale\tailscale.exe" ip -4 2>$null
    if ($tsOut) {
        $TS_IP = $tsOut.Trim()
    }
} catch {}

if (-not $TS_IP) {
    $TS_IP = "100.96.121.73"
}

# Login can precede Tailscale assigning its address. Never widen the binding.
$tailscaleReady = $false
for ($bindAttempt = 0; $bindAttempt -lt 60; $bindAttempt++) {
    $assignedAddress = Get-NetIPAddress -AddressFamily IPv4 -IPAddress $TS_IP -ErrorAction SilentlyContinue |
        Where-Object AddressState -eq 'Preferred'
    if ($assignedAddress) {
        $tailscaleReady = $true
        break
    }
    if ($bindAttempt -eq 0) { Write-Host "Waiting for gateway Tailscale address ${TS_IP}..." }
    Start-Sleep -Seconds 2
}
if (-not $tailscaleReady) {
    throw "Gateway Tailscale address ${TS_IP} was not ready within 120 seconds."
}

Write-Host "Starting primary LiteLLM Gateway on ${TS_IP}:4000..." -ForegroundColor Cyan
if ($env:VIBE_LITELLM_EXE -and (Test-Path -LiteralPath $env:VIBE_LITELLM_EXE)) {
    & $env:VIBE_LITELLM_EXE --config $ConfigPath --host $TS_IP --port 4000
} elseif (Get-Command litellm -ErrorAction SilentlyContinue) {
    & litellm --config $ConfigPath --host $TS_IP --port 4000
} else {
    throw 'No approved installed LiteLLM runtime found; set VIBE_LITELLM_EXE.'
}
