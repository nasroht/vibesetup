#!/usr/bin/env python3
"""MCP Server bridging OpenCode/Antigravity to LiteLLM Gateway and Tavily Web Research."""

import json
import os
import subprocess
import sys
import urllib.error
import urllib.request

GATEWAY_URL = os.environ.get("LITELLM_GATEWAY_URL", "http://100.96.121.73:4000/v1")
API_KEY = os.environ.get("LITELLM_API_KEY", "")
if not API_KEY or API_KEY == "litellm-local":
    _gateway_key_path = os.path.expanduser("~/.config/vibesetup/litellm.key")
    if os.path.isfile(_gateway_key_path):
        with open(_gateway_key_path, encoding="utf-8") as _gateway_key_file:
            API_KEY = _gateway_key_file.read().strip()

FUNCTION_CALL_SCHEMA = {
    "type": "object",
    "properties": {
        "name": {"type": "string", "minLength": 1},
        "arguments": {"type": "string"}
    },
    "required": ["name", "arguments"],
    "additionalProperties": False
}
HISTORY_SCHEMA = {
    "type": "object",
    "properties": {
        "model": {
            "type": "string", "enum": ["vibe-fast", "vibe-research", "gpt-sol-developer", "gpt-sol-architect", "gpt-astra-specialist", "gemini-developer", "gemini-architect", "cloud-gemini-flash", "cloud-gemini-argon"],
            "default": "vibe-fast"
        },
        "messages": {
            "type": "array", "minItems": 1,
            "items": {
                "type": "object",
                "properties": {
                    "role": {"type": "string", "enum": ["system", "user", "assistant", "tool"]},
                    "content": {"type": ["string", "null"]},
                    "name": {"type": "string", "minLength": 1},
                    "tool_call_id": {"type": "string", "minLength": 1},
                    "tool_calls": {
                        "type": "array", "minItems": 1,
                        "items": {
                            "type": "object",
                            "properties": {
                                "id": {"type": "string", "minLength": 1},
                                "type": {"type": "string", "enum": ["function"]},
                                "function": FUNCTION_CALL_SCHEMA
                            },
                            "required": ["id", "type", "function"],
                            "additionalProperties": False
                        }
                    }
                },
                "required": ["role"], "additionalProperties": False
            }
        },
        "tools": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "type": {"type": "string", "enum": ["function"]},
                    "function": {
                        "type": "object",
                        "properties": {
                            "name": {"type": "string", "minLength": 1},
                            "description": {"type": "string"},
                            "parameters": {"type": "object"},
                            "strict": {"type": "boolean"}
                        },
                        "required": ["name", "parameters"], "additionalProperties": False
                    }
                },
                "required": ["type", "function"], "additionalProperties": False
            }
        },
        "tool_choice": {
            "anyOf": [
                {"type": "string", "enum": ["auto", "none", "required"]},
                {
                    "type": "object",
                    "properties": {
                        "type": {"type": "string", "enum": ["function"]},
                        "function": {
                            "type": "object",
                            "properties": {"name": {"type": "string", "minLength": 1}},
                            "required": ["name"], "additionalProperties": False
                        }
                    },
                    "required": ["type", "function"], "additionalProperties": False
                }
            ]
        }
    },
    "required": ["messages"], "additionalProperties": False
}

TOOLS = [
    {
        "name": "litellm_ask",
        "description": "Stateless text delegation to LiteLLM with request-specific routing evidence. Supports the shared local, subscription and Gemini aliases. Does not forward native tool definitions, tool feedback or conversation history. Existing gateway/provider fallback policies apply.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "prompt": {
                    "type": "string",
                    "description": "The prompt or task to send to the LiteLLM model."
                },
                "model": {
                    "type": "string",
                    "enum": ["vibe-fast", "vibe-research", "gpt-sol-developer", "gpt-sol-architect", "gpt-astra-specialist", "gemini-developer", "gemini-architect", "cloud-gemini-flash", "cloud-gemini-argon"],
                    "default": "vibe-fast",
                    "description": "Which virtual model tier on LiteLLM to route to."
                },
                "system": {
                    "type": "string",
                    "description": "Optional system prompt."
                }
            },
            "required": ["prompt"],
            "additionalProperties": False
        }
    },
    {
        "name": "litellm_chat",
        "description": "Explicit text history/function-tool forwarding. Supply the complete ordered messages each call; no server session, compaction, streaming, bridge retries or tool execution. Returns JSON text with the assistant message (including tool_calls), finish_reason, usage and request-specific routing evidence (unverified, gateway-confirmed or provider-confirmed). Gateway/provider fallbacks may still occur. Caller executes tools and appends tool results. Supports text content only.",
        "inputSchema": HISTORY_SCHEMA
    },
    {
        "name": "litellm_embed",
        "description": "Generate local 768-dim semantic embeddings via 'vibe-embed' (text-embedding-nomic-embed-text-v1.5) on the LiteLLM Gateway, with request-specific routing evidence.",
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
                    "default": "basic",
                    "description": "Routine searches use basic; request advanced explicitly when additional retrieval is needed."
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
                    setting = line.strip().removeprefix("export ")
                    name, separator, value = setting.partition("=")
                    if separator and name.strip() == "TAVILY_API_KEY":
                        val = value.strip().strip('"').strip("'")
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


def call_tavily_search(query: str, search_depth: str = "basic", max_results: int = 5) -> str:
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


SUPPORTED_MODELS = ("vibe-fast", "vibe-research", "gpt-sol-developer", "gpt-sol-architect", "gpt-astra-specialist", "gemini-developer", "gemini-architect", "cloud-gemini-flash", "cloud-gemini-argon")


# Temporary Python compatibility adapter: verification logic lives in the Go
# command; only allowlisted metadata crosses stdin, never messages or tools.
def _routing_evidence(resp, data, model):
    evidence = {"verification": "unverified", "backend": "unverified",
                "retries": None, "fallbacks": None, "reason": "evidence_helper_unavailable"}
    header_names = ("x-litellm-call-id", "x-litellm-model-id", "x-litellm-model-api-base",
                    "x-litellm-attempted-retries", "x-litellm-attempted-fallbacks",
                    "x-litellm-response-cost")
    headers = getattr(resp, "headers", {})
    metadata = {"requested_model": model, "response_model": data.get("model", ""),
                "response_id": data.get("id", ""),
                "headers": {name: headers.get(name, "") for name in header_names}}
    executable = os.environ.get("VIBE_ROUTE_EVIDENCE_EXE") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)),
        "vibe-route-evidence.exe" if os.name == "nt" else "vibe-route-evidence")
    # Absence degrades attribution only; never retry a successful generation.
    if not os.path.isfile(executable):
        return evidence
    child_env = dict(os.environ, LITELLM_GATEWAY_URL=GATEWAY_URL,
                     LITELLM_API_KEY=API_KEY, VIBE_GATEWAY_KEY=API_KEY)
    try:
        result = subprocess.run([executable], input=json.dumps(metadata), text=True,
                                encoding="utf-8", capture_output=True, timeout=8,
                                env=child_env)
        if result.returncode == 0:
            value = json.loads(result.stdout)
            if (isinstance(value, dict) and value.get("verification") in
                    ("unverified", "gateway-confirmed", "provider-confirmed") and
                    isinstance(value.get("backend"), str)):
                return value
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    return evidence


def call_litellm_chat(prompt: str, model: str = "vibe-fast", system: str = "") -> str:
    if model not in SUPPORTED_MODELS:
        raise ValueError("Unsupported model requested; no request sent")
    messages = []
    if system:
        messages.append({"role": "system", "content": system})
    messages.append({"role": "user", "content": prompt})

    payload = json.dumps({
        "model": model,
        "messages": messages,
        "temperature": 0.2,
        "max_tokens": 4096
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
    with urllib.request.urlopen(req, timeout=600) as resp:
        data = json.loads(resp.read().decode("utf-8"))
        content = data["choices"][0]["message"]["content"]
        if not isinstance(content, str):
            raise ValueError("Stateless text bridge cannot handle a native tool-call response")
        response_model = data.get("model") or "unreported"
        evidence = _routing_evidence(resp, data, model)
        return (f"[Requested: {model} | Response model: {response_model}]\n"
                f"[Routing: {json.dumps(evidence, separators=(',', ':'))}]\n\n{content}")


def _validate_history_value(value, schema, path="arguments"):
    """Validate the schema subset used above without an external dependency."""
    if "anyOf" in schema:
        for option in schema["anyOf"]:
            try:
                _validate_history_value(value, option, path)
                return
            except ValueError:
                pass
        raise ValueError(f"Invalid {path}; no request sent")
    types = schema["type"]
    if isinstance(types, str):
        types = [types]
    matches = {"object": isinstance(value, dict), "array": isinstance(value, list),
               "string": isinstance(value, str), "null": value is None,
               "boolean": isinstance(value, bool)}
    if not any(matches.get(kind, False) for kind in types):
        raise ValueError(f"Invalid type for {path}; no request sent")
    if "enum" in schema and value not in schema["enum"]:
        raise ValueError(f"Unsupported {path}; no request sent")
    if isinstance(value, dict):
        properties = schema.get("properties", {})
        if any(key not in value for key in schema.get("required", [])):
            raise ValueError(f"Missing required field in {path}; no request sent")
        if schema.get("additionalProperties") is False and set(value) - set(properties):
            raise ValueError(f"Unsupported field in {path}; no request sent")
        for key in value.keys() & properties.keys():
            _validate_history_value(value[key], properties[key], f"{path}.{key}")
    elif isinstance(value, list):
        if len(value) < schema.get("minItems", 0):
            raise ValueError(f"Empty {path}; no request sent")
        for item in value:
            _validate_history_value(item, schema["items"], f"{path}[]")
    elif isinstance(value, str) and len(value) < schema.get("minLength", 0):
        raise ValueError(f"Empty {path}; no request sent")


def call_litellm_history(arguments: dict) -> str:
    _validate_history_value(arguments, HISTORY_SCHEMA)
    for message in arguments["messages"]:
        role = message["role"]
        if "tool_calls" in message and role != "assistant":
            raise ValueError("Only assistant messages may contain tool_calls; no request sent")
        if (role == "tool") != ("tool_call_id" in message):
            raise ValueError("Tool results require tool_call_id only on tool messages; no request sent")
        if not isinstance(message.get("content"), str) and not (
            role == "assistant" and message.get("tool_calls")
        ):
            raise ValueError("Text content required except for assistant tool calls; no request sent")
    tools = arguments.get("tools", [])
    names = [tool["function"]["name"] for tool in tools]
    choice = arguments.get("tool_choice")
    if len(set(names)) != len(names):
        raise ValueError("Duplicate function names; no request sent")
    if (choice in ("auto", "required") and not tools) or (
        isinstance(choice, dict) and choice["function"]["name"] not in names
    ):
        raise ValueError("tool_choice requires matching tools; no request sent")
    model = arguments.get("model", "vibe-fast")
    payload = dict(arguments, model=model, temperature=0.2, max_tokens=4096)
    req = urllib.request.Request(
        f"{GATEWAY_URL}/chat/completions",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {API_KEY}"},
        method="POST"
    )
    with urllib.request.urlopen(req, timeout=600) as resp:
        data = json.loads(resp.read().decode("utf-8"))
        evidence = _routing_evidence(resp, data, model)
    choice = data["choices"][0]
    message = choice["message"]
    response_schema = dict(HISTORY_SCHEMA["properties"]["messages"]["items"],
                           additionalProperties=True)
    _validate_history_value(message, response_schema)
    if message["role"] != "assistant" or not (
        isinstance(message.get("content"), str) or message.get("tool_calls")
    ):
        raise ValueError("Invalid assistant response from gateway")
    return json.dumps({
        "requested_model": model, "response_model": data.get("model") or "unreported",
        "backend": evidence["backend"], "routing": evidence, "message": message,
        "finish_reason": choice.get("finish_reason"), "usage": data.get("usage")
    })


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
        return json.dumps({"dimensions": len(vec), "preview_first_8": vec[:8],
                           "routing": _routing_evidence(resp, data, "vibe-embed")})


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
                if set(args) - {"prompt", "model", "system"}:
                    raise ValueError("Stateless text bridge cannot forward native messages/tools/history; no request sent")
                out = call_litellm_chat(
                    prompt=args.get("prompt", ""),
                    model=args.get("model", "vibe-fast"),
                    system=args.get("system", "")
                )
            elif name == "litellm_chat":
                out = call_litellm_history(args)
            elif name == "litellm_embed":
                out = call_litellm_embed(text=args.get("text", ""))
            elif name == "tavily_search":
                out = call_tavily_search(
                    query=args.get("query", ""),
                    search_depth=args.get("search_depth", "basic"),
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
