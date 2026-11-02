"""Cross-platform Tavily AI web research tool for VibeSetup."""

import argparse
import json
import os
import platform
import subprocess
import sys
import urllib.request
import urllib.error
from pathlib import Path


def get_tavily_api_key() -> str:
    """Retrieve Tavily API key securely across Windows and macOS."""
    key = os.getenv("TAVILY_API_KEY")
    if key:
        return key.strip()

    # Try secrets.env file
    env_file = Path.home() / ".config/vibesetup/secrets.env"
    if env_file.is_file():
        try:
            for line in env_file.read_text(encoding="utf-8").splitlines():
                line = line.strip()
                if line.startswith("TAVILY_API_KEY="):
                    val = line.split("=", 1)[1].strip().strip('"').strip("'")
                    if val:
                        return val
        except Exception:
            pass

    # Platform-specific credential store
    current_os = platform.system()
    if current_os == "Windows":
        # Windows Credential Manager via PowerShell snippet
        ps_cmd = """
        $c = Add-Type -MemberDefinition '
        [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredReadW", CharSet = CharSet.Unicode)]
        public static extern bool CredRead(string target, int type, int reservedFlag, out IntPtr credentialPtr);
        [DllImport("Advapi32.dll", SetLastError = true, EntryPoint = "CredFree")]
        public static extern void CredFree(IntPtr cred);
        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct CREDENTIAL {
            public uint Flags; public uint Type; public string TargetName; public string Comment;
            public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
            public uint CredentialBlobSize; public IntPtr CredentialBlob;
            public uint Persist; public uint AttributeCount; public IntPtr Attributes;
            public string TargetAlias; public string UserName;
        }
        public static string Read(string target) {
            IntPtr ptr;
            if (CredRead(target, 1, 0, out ptr)) {
                try {
                    CREDENTIAL cred = (CREDENTIAL)Marshal.PtrToStructure(ptr, typeof(CREDENTIAL));
                    if (cred.CredentialBlobSize > 0 && cred.CredentialBlob != IntPtr.Zero) {
                        return Marshal.PtrToStringUni(cred.CredentialBlob, (int)cred.CredentialBlobSize / 2);
                    }
                } finally { CredFree(ptr); }
            }
            return null;
        }
        ' -Name "CredUtil" -Namespace "VibeSetup" -PassThru
        [VibeSetup.CredUtil]::Read("TAVILY_API_KEY")
        """
        try:
            res = subprocess.check_output(
                ["powershell.exe", "-NoProfile", "-Command", ps_cmd],
                text=True,
                stderr=subprocess.DEVNULL,
            ).strip()
            if res:
                return res
        except Exception:
            pass

    elif current_os == "Darwin":
        # macOS Keychain
        try:
            res = subprocess.check_output(
                ["security", "find-generic-password", "-s", "TAVILY_API_KEY", "-w"],
                text=True,
                stderr=subprocess.DEVNULL,
            ).strip()
            if res:
                return res
        except Exception:
            pass

    return ""


def search(query: str, max_results: int = 3, api_key: str = None) -> dict:
    """Execute a Tavily search query."""
    key = api_key or get_tavily_api_key()
    if not key:
        raise ValueError(
            "TAVILY_API_KEY not found in environment, Windows Credential Manager, or macOS Keychain."
        )

    payload = json.dumps({
        "api_key": key,
        "query": query,
        "search_depth": "advanced",
        "include_answer": True,
        "max_results": max_results,
    }).encode("utf-8")

    req = urllib.request.Request(
        "https://api.tavily.com/search",
        data=payload,
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.loads(resp.read().decode("utf-8"))


def main(argv=None):
    parser = argparse.ArgumentParser(description="Sovereign AI Mesh - Tavily AI Web Research")
    parser.add_argument("query", nargs="+", help="Search query string")
    parser.add_argument("--max-results", "-n", type=int, default=3, help="Max search results (default: 3)")
    parser.add_argument("--json", action="store_true", help="Output raw JSON response")
    args = parser.parse_args(argv)

    query_str = " ".join(args.query).strip()
    if not query_str:
        print("Usage: vibe-search <query>", file=sys.stderr)
        return 1

    try:
        print(f"\033[36mSearching: '{query_str}'...\033[0m")
        data = search(query_str, max_results=args.max_results)

        if args.json:
            print(json.dumps(data, indent=2))
            return 0

        answer = data.get("answer")
        if answer:
            print(f"\n\033[1;32m=== AI Synthesis ===\033[0m\n{answer}\n")

        results = data.get("results", [])
        if results:
            print("\033[1;34m=== Cited Sources ===\033[0m")
            for i, r in enumerate(results, 1):
                title = r.get("title", "Untitled")
                url = r.get("url", "")
                content = r.get("content", "")[:180].replace("\n", " ")
                print(f"[{i}] \033[1m{title}\033[0m\n    {url}\n    \033[90m{content}...\033[0m\n")
        return 0

    except Exception as e:
        print(f"\033[31mError: {e}\033[0m", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
