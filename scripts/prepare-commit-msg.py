#!/usr/bin/env python3
"""
prepare-commit-msg hook powered by local sovereign model (vibe-fast).
Executes with zero marginal cost on macOS and Windows.
"""

import json
import os
import subprocess
import sys
import urllib.error
import urllib.request

# AI trigger keywords when passed via -m
TRIGGER_KEYWORDS = {"ai", "auto", "vibe", "gen", "generate", ""}

# Endpoints to attempt in priority order
ENDPOINTS = [
    # 1. Primary LiteLLM Gateway (Tailscale DNS)
    ("http://mac-llm:4000/v1/chat/completions", "vibe-fast", "Bearer litellm-local"),
    # 2. Primary LiteLLM Gateway (Tailscale IP direct)
    ("http://100.105.134.125:4000/v1/chat/completions", "vibe-fast", "Bearer litellm-local"),
    # 3. LiteLLM local loopback (when running on mac-llm gateway)
    ("http://127.0.0.1:4000/v1/chat/completions", "vibe-fast", "Bearer litellm-local"),
    # 4. Direct LM Studio Speed Node on Windows (RTX 5080 local)
    ("http://127.0.0.1:1234/v1/chat/completions", "qwen3-14b", "Bearer lm-studio"),
    # 5. Direct LM Studio Speed Node on Windows via Tailscale (from Mac)
    ("http://miniwin:1234/v1/chat/completions", "qwen3-14b", "Bearer lm-studio"),
    ("http://100.96.121.73:1234/v1/chat/completions", "qwen3-14b", "Bearer lm-studio"),
]

SYSTEM_PROMPT = """You are an expert developer generating a concise Conventional Commit message (e.g., feat:, fix:, docs:, refactor:, test:, chore:, style:).
Rules:
1. Output ONLY the commit message. No explanations, no markdown fences (no ```), no intro.
2. First line: Type and imperative summary under 72 characters (e.g., 'feat: add user auth').
3. Optional body: Separated by a blank line, concise bullet points explaining WHAT and WHY."""


def get_staged_diff():
    try:
        # Check if there are staged changes
        res = subprocess.run(["git", "diff", "--cached", "--quiet"], capture_output=True)
        if res.returncode == 0:
            return None  # Nothing staged
        
        stat = subprocess.check_output(
            ["git", "diff", "--cached", "--no-color", "--no-ext-diff", "--stat"],
            text=True, encoding="utf-8", errors="replace"
        )
        diff_patch = subprocess.check_output(
            ["git", "diff", "--cached", "--no-color", "--no-ext-diff"],
            text=True, encoding="utf-8", errors="replace"
        )
        # Keep diff within ~8,000 chars to guarantee sub-second TTFT on vibe-fast
        if len(diff_patch) > 8000:
            diff_patch = diff_patch[:8000] + "\n... [diff truncated]"
        return f"Summary of changes:\n{stat}\n\nPatch:\n{diff_patch}"
    except Exception as e:
        sys.stderr.write(f"[vibe-commit] Error inspecting git diff: {e}\n")
        return None


def generate_commit_message(diff_text):
    prompt = f"Generate a conventional commit message for the following staged changes:\n\n{diff_text}"
    
    for url, model, auth in ENDPOINTS:
        payload = {
            "model": model,
            "messages": [
                {"role": "system", "content": SYSTEM_PROMPT},
                {"role": "user", "content": prompt}
            ],
            "temperature": 0.2,
            "max_tokens": 150,
            "reasoning_effort": "none"  # Qwen3: skip thinking so the 150-token budget goes to the message
        }
        data = json.dumps(payload).encode("utf-8")
        req = urllib.request.Request(
            url,
            data=data,
            headers={
                "Content-Type": "application/json",
                "Authorization": auth
            }
        )
        try:
            with urllib.request.urlopen(req, timeout=8) as resp:
                result = json.loads(resp.read().decode("utf-8"))
                msg = result["choices"][0]["message"]["content"].strip()
                # Clean up markdown code block fencing if hallucinated
                if msg.startswith("```"):
                    lines = msg.splitlines()
                    if lines and lines[0].startswith("```"):
                        lines = lines[1:]
                    if lines and lines[-1].startswith("```"):
                        lines = lines[:-1]
                    msg = "\n".join(lines).strip()
                return msg, url
        except Exception:
            continue
    return None, None


def main():
    if len(sys.argv) < 2:
        sys.exit(0)

    commit_msg_filepath = sys.argv[1]
    commit_source = sys.argv[2] if len(sys.argv) > 2 else ""

    # Ignore merges, squashes, and amends
    if commit_source in ("merge", "squash", "commit"):
        sys.exit(0)

    # Read current message file content if it exists
    existing_msg = ""
    if os.path.exists(commit_msg_filepath):
        with open(commit_msg_filepath, "r", encoding="utf-8", errors="replace") as f:
            existing_msg = f.read().strip()

    should_generate = False
    is_explicit_flag = False

    if commit_source == "message":
        # User supplied -m or -F. Check if it matches an AI trigger keyword
        first_line = existing_msg.splitlines()[0].strip().lower() if existing_msg else ""
        if first_line in TRIGGER_KEYWORDS:
            should_generate = True
            is_explicit_flag = True
        else:
            # User gave a real manual message, respect it!
            sys.exit(0)
    elif commit_source in ("", "template"):
        # Interactive git commit (no -m supplied)
        should_generate = True

    if not should_generate:
        sys.exit(0)

    diff_text = get_staged_diff()
    if not diff_text:
        sys.exit(0)

    sys.stderr.write("[vibe-commit] Generating commit message via local model (vibe-fast)... ")
    sys.stderr.flush()

    generated_msg, endpoint_used = generate_commit_message(diff_text)
    if not generated_msg:
        sys.stderr.write("failed (endpoints unavailable). Proceeding with standard git workflow.\n")
        sys.exit(0)

    sys.stderr.write(f"done! (via {endpoint_used})\n")

    if is_explicit_flag:
        # Overwrite with generated message so commit finishes immediately without opening editor
        with open(commit_msg_filepath, "w", encoding="utf-8") as f:
            f.write(f"{generated_msg}\n")
    else:
        # Prepend to template for interactive review
        template_remainder = ""
        if os.path.exists(commit_msg_filepath):
            with open(commit_msg_filepath, "r", encoding="utf-8", errors="replace") as f:
                template_remainder = f.read()

        with open(commit_msg_filepath, "w", encoding="utf-8") as f:
            f.write(f"{generated_msg}\n\n# Generated by vibe-fast (local sovereign model)\n# Edit or save to complete the commit.\n\n{template_remainder}")

if __name__ == "__main__":
    main()
