<#
.SYNOPSIS
    Sovereign AI Mesh - CLI Web Research Tool (Tavily AI Search)
.DESCRIPTION
    Performs fast, grounded web research with synthesized AI answers and cited sources.
    Reads TAVILY_API_KEY securely from Windows Credential Manager (DPAPI).
.EXAMPLE
    vibe-search "Swift 6 strict concurrency migration"
.EXAMPLE
    vibe-search Qwen 2.5 Coder 14B context window
#>

[CmdletBinding()]
param(
    [Parameter(Position = 0, Mandatory = $false, ValueFromRemainingArguments = $true)]
    [string[]]$QueryArgs
)

$Query = ($QueryArgs -join " ").Trim()

if (-not $Query) {
    Write-Host "Usage: vibe-search <query>" -ForegroundColor Cyan
    Write-Host "Example: vibe-search 'Fastest LLM inference engine RTX 5080 vs M2 Pro'" -ForegroundColor Gray
    exit 1
}

# Retrieve API key securely from Windows Credential Manager (DPAPI)
$ApiKey = $env:TAVILY_API_KEY

if (-not $ApiKey) {
    $typeName = "VibeSetupCredentialManager"
    if (-not ([System.Management.Automation.PSTypeName]$typeName).Type) {
        $csharpCode = @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public class VibeSetupCredentialManager {
    [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredReadW", CharSet = CharSet.Unicode)]
    public static extern bool CredRead(string target, int type, int reservedFlag, out IntPtr credentialPtr);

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
}
"@
        Add-Type -TypeDefinition $csharpCode -ErrorAction SilentlyContinue
    }
    try {
        $ApiKey = [VibeSetupCredentialManager]::ReadGenericCredential("TAVILY_API_KEY")
    } catch {}
}

if (-not $ApiKey) {
    Write-Error "TAVILY_API_KEY not found in Windows Credential Manager. Set it via: .\manage-secrets.ps1 -Set TAVILY_API_KEY"
    exit 1
}

Write-Host "Searching: '$Query'..." -ForegroundColor Cyan

$Payload = @{
    api_key        = $ApiKey
    query          = $Query
    search_depth   = "advanced"
    include_answer = $true
    max_results    = 3
} | ConvertTo-Json

try {
    $Response = Invoke-RestMethod -Uri "https://api.tavily.com/search" -Method Post -Body $Payload -ContentType "application/json" -TimeoutSec 30
} catch {
    Write-Error "Failed to query Tavily API: $_"
    exit 1
}

if ($Response.answer) {
    Write-Host "`n=== Tavily Research Summary ===" -ForegroundColor Cyan
    Write-Host $Response.answer -ForegroundColor Green
}

if ($Response.results -and $Response.results.Count -gt 0) {
    Write-Host "`n=== Sources & Snippets ===" -ForegroundColor Cyan
    foreach ($item in $Response.results) {
        Write-Host "- $($item.title)" -ForegroundColor Yellow
        Write-Host "  URL: $($item.url)" -ForegroundColor DarkGray
        if ($item.content) {
            $snippet = $item.content.Trim()
            if ($snippet.Length -gt 250) {
                $snippet = $snippet.Substring(0, 247) + "..."
            }
            Write-Host "  $snippet`n" -ForegroundColor Gray
        }
    }
}
