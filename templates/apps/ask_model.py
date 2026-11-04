#!/usr/bin/env python3
"""
ask_model.py — Unified CLI client for querying VibeSetup mesh models.

Supported Model Targets:
  - fast    / vibe-fast           (Local RTX 5080 14B on miniwin)
  - research / vibe-research      (Sonar web research via OpenRouter)
  - argon   / cloud-gemini-argon  (Google Gemini 4 Argon - Heavy reasoning)
  - flash   / cloud-gemini-flash  (Google Gemini 3.8 Flash - Fast cloud)

Usage Examples:
  python scripts/ask_model.py -m fast "Explain the architecture in 3 bullet points"
  python scripts/ask_model.py -m flash -i scripts/vibe-server.py "Review this code for edge cases"
  python scripts/ask_model.py -m argon "Draft the initial ADR for Kandev monorepo migration" -o docs/adr/draft.md
"""

import argparse
import json
import os
import sys
import subprocess
import urllib.error
import urllib.request

GATEWAY_URL = os.environ.get("VIBE_GATEWAY_URL", "http://100.96.121.73:4000/v1")
GATEWAY_KEY = os.environ.get("VIBE_GATEWAY_KEY") or os.environ.get("LITELLM_API_KEY", "")
LOCAL_LM_URL = os.environ.get("VIBE_LOCAL_LM_URL", "http://127.0.0.1:1234/v1")

MODEL_ALIASES = {
    "fast": "vibe-fast",
    "vibe-fast": "vibe-fast",
    "14b": "vibe-fast",
    "miniwin": "vibe-fast",
    "gpt-4o": "vibe-fast",
    "gpt-4o-mini": "vibe-fast",
    "research": "vibe-research",
    "vibe-research": "vibe-research",
    "argon": "cloud-gemini-argon",
    "gemini-argon": "cloud-gemini-argon",
    "cloud-gemini-argon": "cloud-gemini-argon",
    "flash": "cloud-gemini-flash",
    "gemini-flash": "cloud-gemini-flash",
    "cloud": "cloud-gemini-flash",
    "gemini": "cloud-gemini-flash",
    "cloud-gemini-flash": "cloud-gemini-flash",
}

DEFAULT_SYSTEM_PROMPT = (
    "You are an expert AI software engineer and system architect working in the VibeSetup environment. "
    "Be concise, direct, technically rigorous, and adhere strictly to requested output formats."
)

def get_piped_input():
    """Non-blocking check and read of piped stdin across Windows and POSIX."""
    if sys.platform == "win32":
        try:
            import ctypes
            from ctypes import wintypes
            handle = ctypes.windll.kernel32.GetStdHandle(-10)  # STD_INPUT_HANDLE
            file_type = ctypes.windll.kernel32.GetFileType(handle)
            if file_type == 1:  # FILE_TYPE_DISK (redirected from file)
                return sys.stdin.read().strip()
            if file_type == 3:  # FILE_TYPE_PIPE
                avail = wintypes.DWORD()
                if ctypes.windll.kernel32.PeekNamedPipe(handle, None, 0, None, ctypes.byref(avail), None):
                    if avail.value > 0:
                        return sys.stdin.read().strip()
            return ""
        except Exception:
            return ""
    else:
        import select
        if not sys.stdin.isatty():
            r, _, _ = select.select([sys.stdin], [], [], 0)
            if r:
                return sys.stdin.read().strip()
        return ""

def query_chat_completions(api_base, api_key, model_id, messages, temperature=0.2, max_tokens=4096):
    if not api_key or api_key == "litellm-local":
        key_path = os.path.expanduser("~/.config/vibesetup/litellm.key")
        if os.path.isfile(key_path):
            with open(key_path, encoding="utf-8") as key_file:
                api_key = key_file.read().strip()
    # Temporary CLI compatibility: research orchestration is implemented in Go.
    if model_id == "vibe-research":
        query = "\n\n".join(m["content"] for m in messages if m["role"] in ("system", "user"))
        child_env = dict(os.environ, VIBE_GATEWAY_URL=api_base, VIBE_GATEWAY_KEY=api_key)
        try:
            result = subprocess.run([os.environ.get("VIBE_RESEARCH_EXE", "vibe-research"), "--json"],
                                    input=query, text=True, capture_output=True, timeout=550, env=child_env, check=True)
        except FileNotFoundError:
            raise RuntimeError("Install the Go vibe-research command before using research") from None
        except subprocess.CalledProcessError:
            raise RuntimeError("Research workflow failed; inspect vibe-research directly for the stage error") from None
        data = json.loads(result.stdout)
        if data.get("fallback_reason"):
            print("Research fallback: " + data["fallback_reason"], file=sys.stderr)
        return data["text"] + "\n\nSources:\n" + "\n".join(data["sources"]), ""
    url = f"{api_base.rstrip('/')}/chat/completions"
    payload = {
        "model": model_id,
        "messages": messages,
        "temperature": temperature,
        "max_tokens": max_tokens,
    }
    headers = {
        "Content-Type": "application/json",
        "Authorization": f"Bearer {api_key}" if api_key else "Bearer lm-studio",
    }

    req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers=headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=600) as resp:
            data = json.loads(resp.read().decode("utf-8"))
            choice = data.get("choices", [{}])[0]
            msg = choice.get("message", {})
            content = msg.get("content", "")
            reasoning = msg.get("reasoning_content", "")
            return content, reasoning
    except urllib.error.URLError as e:
        raise RuntimeError(f"Connection to {url} failed: {e}")

def resolve_target(model_alias):
    return MODEL_ALIASES.get(model_alias.lower(), model_alias)

def main():
    parser = argparse.ArgumentParser(description="Query local or mesh models in VibeSetup.")
    parser.add_argument("-V", "--version", action="version", version="vibesetup-ask 0.2.0")
    parser.add_argument("prompt", nargs="*", help="Prompt to send to the model")
    parser.add_argument("-m", "--model", default="fast", help="Target model alias (fast, research, argon, flash). Default: fast")
    parser.add_argument("-s", "--system", default=DEFAULT_SYSTEM_PROMPT, help="Custom system prompt")
    parser.add_argument("-i", "--input-file", help="Path to input context file")
    parser.add_argument("-o", "--output-file", help="Path to write the model output")
    parser.add_argument("-t", "--temperature", type=float, default=0.2, help="Sampling temperature")
    parser.add_argument("--max-tokens", type=int, default=4096, help="Max completion tokens")
    parser.add_argument("--show-reasoning", action="store_true", help="Print reasoning/thinking process if present")
    args = parser.parse_args()

    # Collect prompt from args
    prompt_text = " ".join(args.prompt).strip() if args.prompt else ""
    prompt_parts = [prompt_text] if prompt_text else []
    
    # Check for non-blocking piped stdin
    piped_input = get_piped_input()
    if piped_input:
        prompt_parts.append(f"[Piped Input]:\n{piped_input}")

    # Check for file context
    if args.input_file:
        if not os.path.exists(args.input_file):
            print(f"Error: input file '{args.input_file}' not found.", file=sys.stderr)
            sys.exit(1)
        with open(args.input_file, "r", encoding="utf-8", errors="replace") as fp:
            file_content = fp.read()
        prompt_parts.append(f"[File: {os.path.basename(args.input_file)}]:\n{file_content}")

    full_user_content = "\n\n".join(filter(None, prompt_parts)).strip()
    if not full_user_content:
        print("Error: No prompt provided. Provide text as arguments, pipe stdin, or specify --input-file.", file=sys.stderr)
        sys.exit(1)

    model_id = resolve_target(args.model)
    messages = [
        {"role": "system", "content": args.system},
        {"role": "user", "content": full_user_content},
    ]

    content = None
    reasoning = None
    try:
        content, reasoning = query_chat_completions(
            GATEWAY_URL, GATEWAY_KEY, model_id, messages,
            temperature=args.temperature, max_tokens=args.max_tokens
        )
    except Exception as gateway_err:
        if model_id == "vibe-fast":
            sys.stderr.write(f"Gateway unavailable ({gateway_err}), attempting direct local fallback...\n")
            try:
                content, reasoning = query_chat_completions(
                    LOCAL_LM_URL, "lm-studio", "qwen3-14b", messages,
                    temperature=args.temperature, max_tokens=args.max_tokens
                )
            except Exception as local_err:
                sys.stderr.write(f"Local fallback failed: {local_err}\n")
                sys.exit(1)
        else:
            sys.stderr.write(f"Failed to query {model_id} via {GATEWAY_URL}: {gateway_err}\n")
            sys.exit(1)

    if args.show_reasoning and reasoning:
        sys.stderr.write(f"\n--- Reasoning ---\n{reasoning}\n-----------------\n\n")

    if args.output_file:
        os.makedirs(os.path.dirname(os.path.abspath(args.output_file)), exist_ok=True)
        with open(args.output_file, "w", encoding="utf-8") as out_fp:
            out_fp.write(content.strip() + "\n")
        print(f"Output saved to {args.output_file}")
    else:
        print(content.strip())

if __name__ == "__main__":
    main()
