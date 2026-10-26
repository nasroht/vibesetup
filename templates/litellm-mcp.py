#!/usr/bin/env python3
"""MCP Server bridging OpenCode/Antigravity to LiteLLM Gateway and Tavily Web Research."""

import json
import os
import subprocess
import sys
import urllib.error
import urllib.request

GATEWAY_URL = "http://mac-llm:4000/v1"
API_KEY = "litellm-local"

TOOLS = [
    {
        "name": "litellm_ask",
        "description": "Send a coding, architecture, or text prompt to the local Sovereign LiteLLM Gateway (http://mac-llm:4000/v1). Supports 'vibe-fast' (RTX 5080 14B -> Mac 30B), 'vibe-deep' (Mac Qwen3-Coder-30B-A3B-MLX), and 'cloud-gemini-flash'.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "prompt": {
                    "type": "string",
                    "description": "The prompt or task to send to the LiteLLM model."
                },
                "model": {
                    "type": "string",
                    "enum": ["vibe-fast", "vibe-deep", "cloud-gemini-flash", "cloud-gemini-argon"],
                    "default": "vibe-deep",
                    "description": "Which virtual model tier on LiteLLM to route to."
                },
                "system": {
                    "type": "string",
                    "description": "Optional system prompt."
                }
            },
            "required": ["prompt"]
        }
    },
    {
        "name": "litellm_embed",
        "description": "Generate local 768-dim semantic embeddings via 'vibe-embed' (text-embedding-nomic-embed-text-v1.5) on the LiteLLM Gateway.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "text": {
                    "type": "string",
                    "description": "The text or code snippet to embed."
                }
            },
            "required": ["text"]
        }
    },
    {
        "name": "tavily_search",
        "description": "Perform live web research using Tavily Search API. Returns synthesized answer, relevant snippets, and source URLs. Use this whenever you need current documentation, recent releases, libraries, or real-time web facts.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "query": {
                    "type": "string",
                    "description": "The search query (e.g. 'Swift 6 strict concurrency migration guide' or 'Go 1.24 release notes')."
                },
                "search_depth": {
                    "type": "string",
                    "enum": ["basic", "advanced"],
                    "default": "advanced",
                    "description": "Depth of search. 'advanced' performs in-depth research with AI synthesis."
                },
                "max_results": {
                    "type": "integer",
                    "default": 5,
                    "description": "Maximum number of search result items to return (1-10)."
                }
            },
            "required": ["query"]
        }
    }
]


def get_tavily_api_key() -> str:
    key = os.environ.get("TAVILY_API_KEY", "")
    if key:
        return key

    # 1. Check untracked XDG secrets file
    secrets_path = os.path.expanduser("~/.config/vibesetup/secrets.env")
    if os.path.exists(secrets_path):
        try:
            with open(secrets_path, "r", encoding="utf-8") as f:
                for line in f:
                    if line.startswith("export TAVILY_API_KEY="):
                        val = line.split("=", 1)[1].strip().strip('"').strip("'")
                        if val:
                            return val
        except Exception:
            pass

    # 2. Check macOS Keychain fallback
    try:
        res = subprocess.run(
            ["security", "find-generic-password", "-s", "TAVILY_API_KEY", "-w"],
            capture_output=True,
            text=True,
            timeout=2
        )
        if res.returncode == 0 and res.stdout.strip():
            return res.stdout.strip()
    except Exception:
        pass

    # 3. Check Windows Credential Manager fallback
    if sys.platform == "win32":
        try:
            import ctypes
            from ctypes import wintypes

            class CREDENTIAL(ctypes.Structure):
                _fields_ = [
                    ("Flags", wintypes.DWORD),
                    ("Type", wintypes.DWORD),
                    ("TargetName", wintypes.LPWSTR),
                    ("Comment", wintypes.LPWSTR),
                    ("LastWritten", wintypes.FILETIME),
                    ("CredentialBlobSize", wintypes.DWORD),
                    ("CredentialBlob", ctypes.POINTER(ctypes.c_char)),
                    ("Persist", wintypes.DWORD),
                    ("AttributeCount", wintypes.DWORD),
                    ("Attributes", ctypes.c_void_p),
                    ("TargetAlias", wintypes.LPWSTR),
                    ("UserName", wintypes.LPWSTR)
                ]

            advapi32 = ctypes.windll.advapi32
            CredReadW = advapi32.CredReadW
            CredReadW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, ctypes.POINTER(ctypes.POINTER(CREDENTIAL))]
            CredReadW.restype = wintypes.BOOL
            CredFree = advapi32.CredFree
            CredFree.argtypes = [ctypes.c_void_p]

            pcred = ctypes.POINTER(CREDENTIAL)()
            if CredReadW("TAVILY_API_KEY", 1, 0, ctypes.byref(pcred)):
                blob = ctypes.string_at(pcred.contents.CredentialBlob, pcred.contents.CredentialBlobSize)
                CredFree(pcred)
                val = blob.decode("utf-16le").strip()
                if val:
                    return val
        except Exception:
            pass

    return ""


def call_tavily_search(query: str, search_depth: str = "advanced", max_results: int = 5) -> str:
    api_key = get_tavily_api_key()
    if not api_key:
        return "Error: TAVILY_API_KEY not found in environment, ~/.config/vibesetup/secrets.env, or macOS Keychain."

    payload = json.dumps({
        "api_key": api_key,
        "query": query,
        "search_depth": search_depth,
        "include_answer": True,
        "max_results": min(max(int(max_results), 1), 10)
    }).encode("utf-8")

    req = urllib.request.Request(
        "https://api.tavily.com/search",
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST"
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read().decode("utf-8"))
        lines = []
        if data.get("answer"):
            lines.append(f"### Research Summary:\n{data['answer']}\n")
        lines.append("### Sources & Snippets:")
        for idx, item in enumerate(data.get("results", []), 1):
            title = item.get("title", "Untitled")
            url = item.get("url", "")
            content = item.get("content", "").strip()
            lines.append(f"{idx}. [{title}]({url})\n   {content}")
        return "\n\n".join(lines)


def call_litellm_chat(prompt: str, model: str = "vibe-deep", system: str = "") -> str:
    messages = []
    if system:
        messages.append({"role": "system", "content": system})
    messages.append({"role": "user", "content": prompt})

    payload = json.dumps({
        "model": model,
        "messages": messages,
        "temperature": 0.2
    }).encode("utf-8")

    req = urllib.request.Request(
        f"{GATEWAY_URL}/chat/completions",
        data=payload,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {API_KEY}"
        },
        method="POST"
    )
    with urllib.request.urlopen(req, timeout=120) as resp:
        data = json.loads(resp.read().decode("utf-8"))
        content = data["choices"][0]["message"]["content"]
        fp = data.get("system_fingerprint", model)
        return f"[Model: {model} | Backend: {fp}]\n\n{content}"


def call_litellm_embed(text: str) -> str:
    payload = json.dumps({
        "model": "vibe-embed",
        "input": text
    }).encode("utf-8")

    req = urllib.request.Request(
        f"{GATEWAY_URL}/embeddings",
        data=payload,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {API_KEY}"
        },
        method="POST"
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read().decode("utf-8"))
        vec = data["data"][0]["embedding"]
        return json.dumps({"dimensions": len(vec), "preview_first_8": vec[:8]})


def handle_request(msg: dict):
    method = msg.get("method")
    msg_id = msg.get("id")

    if method == "initialize":
        return {
            "jsonrpc": "2.0",
            "id": msg_id,
            "result": {
                "protocolVersion": "2024-11-05",
                "capabilities": {"tools": {}},
                "serverInfo": {"name": "litellm-gateway", "version": "1.1.0"}
            }
        }
    if method == "notifications/initialized":
        return None
    if method == "tools/list":
        return {
            "jsonrpc": "2.0",
            "id": msg_id,
            "result": {"tools": TOOLS}
        }
    if method == "tools/call":
        params = msg.get("params", {})
        name = params.get("name")
        args = params.get("arguments", {})
        try:
            if name == "litellm_ask":
                out = call_litellm_chat(
                    prompt=args.get("prompt", ""),
                    model=args.get("model", "vibe-deep"),
                    system=args.get("system", "")
                )
            elif name == "litellm_embed":
                out = call_litellm_embed(text=args.get("text", ""))
            elif name == "tavily_search":
                out = call_tavily_search(
                    query=args.get("query", ""),
                    search_depth=args.get("search_depth", "advanced"),
                    max_results=args.get("max_results", 5)
                )
            else:
                out = f"Unknown tool: {name}"
            return {
                "jsonrpc": "2.0",
                "id": msg_id,
                "result": {"content": [{"type": "text", "text": out}]}
            }
        except Exception as e:
            return {
                "jsonrpc": "2.0",
                "id": msg_id,
                "result": {"content": [{"type": "text", "text": f"Error: {e}"}], "isError": True}
            }
    if msg_id is not None:
        return {"jsonrpc": "2.0", "id": msg_id, "result": {}}
    return None


def main():
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
            resp = handle_request(msg)
            if resp is not None:
                sys.stdout.write(json.dumps(resp) + "\n")
                sys.stdout.flush()
        except Exception:
            pass


if __name__ == "__main__":
    main()
