#!/usr/bin/env python3
"""
Sovereign AI Config Renderer (Infrastructure as Code)
Reads machine definitions from config/profiles/*.yaml and renders:
1. miniwin gateway registry copies (Mac hosts are clients)
2. Node-specific VRAM Guard scripts
3. Client configs: Continue (~/.continue/config.yaml) & OpenCode (~/.config/opencode/opencode.json)
4. Optional --deploy flag to apply configs directly to the host machine.
"""

import glob
import hashlib
import json
import os
import subprocess
import shutil
import sys

# Try importing yaml, fallback to self-contained parser
try:
    import yaml
    def load_yaml(text):
        return yaml.safe_load(text)
except ImportError:
    def load_yaml(text):
        root = {}
        stack = [(root, -1)]
        for raw in text.splitlines():
            line = raw.rstrip()
            if not line or line.strip().startswith('#'):
                continue
            indent = len(line) - len(line.lstrip())
            content = line.strip()
            
            while stack and stack[-1][1] >= indent:
                stack.pop()
            current_dict = stack[-1][0]
            
            if ':' in content:
                key, val = content.split(':', 1)
                key = key.strip()
                val = val.strip()
                if ' #' in val:
                    val = val.split(' #', 1)[0].strip()
                if not val:
                    new_dict = {}
                    current_dict[key] = new_dict
                    stack.append((new_dict, indent))
                else:
                    if (val.startswith('"') and val.endswith('"')) or (val.startswith("'") and val.endswith("'")):
                        val = val[1:-1]
                    elif val.lower() == 'true': val = True
                    elif val.lower() == 'false': val = False
                    elif val.isdigit(): val = int(val)
                    else:
                        try: val = float(val)
                        except ValueError: pass
                    current_dict[key] = val
        return root

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INVENTORY_DIR = os.path.join(REPO_ROOT, "config", "profiles")
TEMPLATES_DIR = os.path.join(REPO_ROOT, "templates")

def find_template(name):
    """Find a template across categorized subdirectories or direct paths."""
    direct = os.path.join(TEMPLATES_DIR, name)
    if os.path.exists(direct):
        return direct
    for sub in ("guards", "services", "apps", "configs"):
        p = os.path.join(TEMPLATES_DIR, sub, name)
        if os.path.exists(p):
            return p
    return direct

def load_inventory():
    nodes = {}
    for path in sorted(glob.glob(os.path.join(INVENTORY_DIR, "*.yaml"))):
        with open(path, "r", encoding="utf-8") as f:
            data = load_yaml(f.read())
            nodes[data["name"]] = data
    return nodes

def render_gateway_config(nodes):
    """Mirror the canonical miniwin registry; never recreate Mac model serving."""
    source = os.path.join(REPO_ROOT, "config", "gateway", "litellm-config-miniwin.yaml")
    for relative in ("templates/configs/litellm-config-miniwin.yaml",
                     "templates/configs/litellm-config.yaml", "config/gateway/litellm-config.yaml",
                     "adapters/apps/litellm/litellm-config.yaml"):
        destination = os.path.join(REPO_ROOT, relative)
        shutil.copyfile(source, destination)
        print(f"Rendered: {destination} (miniwin gateway)")


def render_vram_guard(node_data):
    """Render the supported miniwin compatibility entry point without another loop."""
    if node_data['name'] != 'miniwin':
        raise ValueError('Archived guards require a reviewed node-specific config; refusing unsafe generation')
    # Keep generated entry points on the same tested lifecycle implementation.
    # Canonical guard reads the node guard JSON deployed alongside it.
    content = ('# Generated compatibility entry point; no independent lifecycle.\n'
               '$ErrorActionPreference = "Stop"\n'
               '& "$PSScriptRoot/gpu-guard.ps1"\n')
    filename = f"vram-guard-{node_data['name']}.ps1"
    out_dir = os.path.join(TEMPLATES_DIR, "guards") if os.path.isdir(os.path.join(TEMPLATES_DIR, "guards")) else TEMPLATES_DIR
    out_path = os.path.join(out_dir, filename)
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(content.strip() + "\n")
    print(f"Rendered: {out_path} (Shared guard.miniwin.json lifecycle)")

def render_continue_config(nodes):
    """Renders continue-config.yaml for VS Code Continue extension."""
    gateway_node = nodes["miniwin"]
    gateway_ip = gateway_node["tailscale_ip"]
    win_node = nodes.get("miniwin", {})
    fast_ctx = win_node.get("models", {}).get("primary", {}).get("context_length", 16384)

    content = f"""name: Sovereign AI Vibe Coding Setup
version: 1.0.0
schema: v1
models:
  - name: vibe-local (RTX 5080 14B -> Gemini Flash -> Sol)
    provider: openai
    model: vibe-local
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
      - autocomplete
      - summarize
    defaultCompletionOptions:
      contextLength: {fast_ctx}
      temperature: 0.2
  - name: vibe-fast (GPT-6 Luna via OpenRouter -> Gemini Flash -> Sol)
    provider: openai
    model: vibe-fast
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
      - autocomplete
      - summarize
    defaultCompletionOptions:
      contextLength: {fast_ctx}
      temperature: 0.2
  - name: vibe-coding (GPT-6.2 Sol Medium via OpenRouter Credits)
    provider: openai
    model: vibe-coding
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
  - name: vibe-review (GPT-6.2 Sol High via OpenRouter Credits)
    provider: openai
    model: vibe-review
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
  - name: vibe-reasoning (GPT-6.2 Astra Medium via OpenRouter Credits)
    provider: openai
    model: vibe-reasoning
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
  - name: vibe-research (Sonar web research)
    provider: openai
    model: vibe-research
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
  - name: subs-gpt-developer (GPT-6.2 Sol Medium - OpenRouter Credits)
    provider: openai
    model: subs-gpt-developer
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
  - name: subs-gpt-architect (GPT-6.2 Sol High - OpenRouter Credits)
    provider: openai
    model: subs-gpt-architect
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
  - name: subs-gpt-specialist (GPT-6.2 Astra Medium - OpenRouter Credits)
    provider: openai
    model: subs-gpt-specialist
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
  - name: cred-gemini-developer (Gemini 3.8 Flash - OpenRouter Credits)
    provider: openai
    model: cred-gemini-developer
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
    defaultCompletionOptions:
      contextLength: 1000000
  - name: cred-gemini-architect (Gemini 4 Argon - OpenRouter Credits)
    provider: openai
    model: cred-gemini-architect
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
    defaultCompletionOptions:
      contextLength: 1000000
  - name: gpt-sol-developer (GPT-6.2 Sol Medium - OpenRouter Credits)
    provider: openai
    model: gpt-sol-developer
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
  - name: gpt-sol-architect (GPT-6.2 Sol High - OpenRouter Credits)
    provider: openai
    model: gpt-sol-architect
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
  - name: gpt-astra-specialist (GPT-6.2 Astra Medium - OpenRouter Credits)
    provider: openai
    model: gpt-astra-specialist
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
  - name: gemini-developer (Gemini 3.8 Flash Failover)
    provider: openai
    model: gemini-developer
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
    defaultCompletionOptions:
      contextLength: 1000000
  - name: gemini-architect (Gemini 4 Argon Paid Tier)
    provider: openai
    model: gemini-architect
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
    defaultCompletionOptions:
      contextLength: 1000000
  - name: cloud-gemini-flash (Legacy Alias)
    provider: openai
    model: cloud-gemini-flash
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - chat
      - edit
      - apply
    defaultCompletionOptions:
      contextLength: 1000000
  - name: vibe-embed (Local Nomic Embeddings)
    provider: openai
    model: vibe-embed
    apiBase: http://{gateway_ip}:4000/v1
    apiKey: ${{{{ secrets.LITELLM_API_KEY }}}}
    roles:
      - embed
context:
  - provider: code
  - provider: docs
  - provider: diff
  - provider: terminal
  - provider: problems
  - provider: folder
  - provider: codebase
"""
    out_path = os.path.join(TEMPLATES_DIR, "configs", "continue-config.yaml")
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(content)
    print(f"Rendered: {out_path} (Gateway: {gateway_ip}:4000)")

def render_opencode_config(nodes):
    """Renders opencode.json with auto-compaction and LiteLLM gateway."""
    gateway_node = nodes["miniwin"]
    gateway_ip = gateway_node["tailscale_ip"]
    fast_ctx = nodes.get("miniwin", {}).get("models", {}).get("primary", {}).get("context_length", 24576)

    # Keep repository template OS-deterministic so git status never drifts between miniwin and mac-llm.
    # Host-specific MCP paths are applied in deploy_configs().
    mcp_servers = {
        "litellm-gateway": {
            "type": "local",
            "command": ["python", "C:\\Scripts\\litellm-mcp.py"],
            "codemode": False
        }
    }

    cfg = {
        "$schema": "https://opencode.ai/config.json",
        "enabled_providers": ["litellm"],
        "disabled_providers": ["opencode", "google", "lmstudio"],
        "provider": {
            "litellm": {
                "npm": "@ai-sdk/openai-compatible",
                "name": "Sovereign LiteLLM Gateway",
                "options": {
                    "baseURL": f"http://{gateway_ip}:4000/v1",
                    "apiKey": "{file:~/.config/vibesetup/litellm.key}",
                    "timeout": 600000
                },
                "models": {
                    "vibe-local": {
                        "name": "vibe-local (Win 14B -> Gemini Flash -> Sol)",
                        "limit": {"context": fast_ctx, "output": 4096}
                    },
                    "vibe-fast": {
                        "name": "vibe-fast (GPT-6 Luna via OpenRouter -> Gemini Flash -> Sol)",
                        "limit": {"context": fast_ctx, "output": 4096}
                    },
                    "vibe-coding": {
                        "name": "vibe-coding (GPT-6.2 Sol Medium - OpenRouter)",
                        "limit": {"context": 1000000, "output": 16384}
                    },
                    "vibe-review": {
                        "name": "vibe-review (GPT-6.2 Sol High - OpenRouter)",
                        "limit": {"context": 1000000, "output": 16384}
                    },
                    "vibe-reasoning": {
                        "name": "vibe-reasoning (GPT-6.2 Astra Medium - OpenRouter)",
                        "limit": {"context": 1000000, "output": 16384}
                    },
                    "subs-gpt-developer": {
                        "name": "subs-gpt-developer (GPT-6.2 Sol Medium - OpenRouter)"
                    },
                    "subs-gpt-architect": {
                        "name": "subs-gpt-architect (GPT-6.2 Sol High - OpenRouter)"
                    },
                    "subs-gpt-specialist": {
                        "name": "subs-gpt-specialist (GPT-6.2 Astra Medium - OpenRouter)"
                    },
                    "cred-gemini-developer": {
                        "name": "cred-gemini-developer (Gemini 3.8 Flash - OpenRouter)"
                    },
                    "cred-gemini-architect": {
                        "name": "cred-gemini-architect (Gemini 4 Argon - OpenRouter)"
                    },
                    "gpt-sol-developer": {
                        "name": "gpt-sol-developer (Legacy Alias)"
                    },
                    "gpt-sol-architect": {
                        "name": "gpt-sol-architect (Legacy Alias)"
                    },
                    "gpt-astra-specialist": {
                        "name": "gpt-astra-specialist (Legacy Alias)"
                    },
                    "gemini-developer": {
                        "name": "gemini-developer (Legacy Alias)"
                    },
                    "gemini-architect": {
                        "name": "gemini-architect (Legacy Alias)"
                    },
                    "cloud-gemini-flash": {
                        "name": "cloud-gemini-flash (Legacy Alias)"
                    },
                    "cloud-gemini-argon": {
                        "name": "cloud-gemini-argon (Legacy Alias)"
                    }
                }
            }
        },
        "model": "litellm/vibe-fast",
        "small_model": "litellm/vibe-fast",
        "tools": {
            "execute": True
        },
        "compaction": {
            "auto": True,
            "keep": {
                "tokens": 12000
            },
            "buffer": 4000
        },
        "agents": {
            "compaction": {
                "model": "litellm/vibe-fast"
            },
            "title": {
                "model": "litellm/vibe-fast"
            },
            "summary": {
                "model": "litellm/vibe-fast"
            }
        },
        "mcp": mcp_servers
    }

    out_path = os.path.join(TEMPLATES_DIR, "configs", "opencode.json")
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2)
        f.write("\n")
    print(f"Rendered: {out_path} (Gateway: {gateway_ip}:4000, Auto-Compaction: Enabled)")

def render_aichat_config(nodes):
    """Renders aichat-config.yaml with automatic session summarization / pruning."""
    gateway_node = nodes["miniwin"]
    gateway_ip = gateway_node["tailscale_ip"]
    win_node = nodes.get("miniwin", {})
    fast_ctx = win_node.get("models", {}).get("primary", {}).get("context_length", 16384)

    content = f"""# ==============================================================================
# AIChat Sovereign Mesh Configuration
# Automatically rendered by scripts/render_configs.py
# ==============================================================================

model: litellm:vibe-fast

clients:
  - type: openai-compatible
    name: litellm
    api_base: http://{gateway_ip}:4000/v1
    models:
      - name: vibe-local
        max_input_tokens: {fast_ctx}
      - name: vibe-fast
        max_input_tokens: {fast_ctx}
      - name: vibe-coding
      - name: vibe-review
      - name: vibe-reasoning
      - name: vibe-research
      - name: subs-gpt-developer
      - name: subs-gpt-architect
      - name: subs-gpt-specialist
      - name: cred-gemini-developer
      - name: cred-gemini-architect
      - name: gpt-sol-developer
      - name: gpt-sol-architect
      - name: gpt-astra-specialist
      - name: gemini-developer
      - name: gemini-architect
      - name: cloud-gemini-argon
      - name: cloud-gemini-flash
        max_input_tokens: 1000000

# ---- Session Management & Context Window Pruning ----
# Automatically saves sessions and compresses/summarizes when approaching ceilings
save_session: true
compress_threshold: 12000
summarize_prompt: 'Summarize the discussion concisely in 200 words or less to preserve key decisions, context, and code state for future turns.'
summary_prompt: 'This is a summary of earlier conversation history: '
"""
    out_path = os.path.join(TEMPLATES_DIR, "configs", "aichat-config.yaml")
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(content)
    print(f"Rendered: {out_path} (Compress Threshold: 12,000 tokens)")

def render_mods_config(nodes):
    """Renders mods.yml configured for LiteLLM gateway with 1M character overflow safety net."""
    gateway_node = nodes["miniwin"]
    gateway_ip = gateway_node["tailscale_ip"]
    fast_ctx = nodes.get("miniwin", {}).get("models", {}).get("primary", {}).get("context_length", 24576)

    content = f"""# ==============================================================================
# Charm Mods Sovereign Mesh Configuration
# Automatically rendered by scripts/render_configs.py
# ==============================================================================

default-model: vibe-fast
no-limit: true

apis:
  litellm:
    base-url: http://{gateway_ip}:4000/v1
    api-key-cmd: vibe-gateway-key
    models:
      vibe-local:
        aliases: ["local", "14b"]
        max-input-chars: {fast_ctx * 4}
      vibe-fast:
        aliases: ["fast", "gpt-4o"]
        max-input-chars: 4000000
      vibe-coding:
        aliases: ["coding"]
      vibe-review:
        aliases: ["review"]
      vibe-reasoning:
        aliases: ["reasoning"]
      vibe-research:
        aliases: ["research"]
      subs-gpt-developer:
        aliases: ["developer", "subs-sol"]
      subs-gpt-architect:
        aliases: ["architect"]
      subs-gpt-specialist:
        aliases: ["specialist"]
      cred-gemini-developer:
        aliases: ["flash", "cred-flash"]
      cred-gemini-architect:
        aliases: ["argon", "cred-argon"]
      gpt-sol-developer: {{}}
      gpt-sol-architect: {{}}
      gpt-astra-specialist: {{}}
      gemini-developer: {{}}
      gemini-architect: {{}}
      cloud-gemini-argon:
        aliases: ["legacy-argon"]
      cloud-gemini-flash:
        aliases: ["cloud", "gemini"]
        max-input-chars: 4000000
"""
    out_path = os.path.join(TEMPLATES_DIR, "configs", "mods.yml")
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(content)
    print(f"Rendered: {out_path} (Gateway: {gateway_ip}:4000, Max Input Chars: 4M)")

def deploy_configs():
    """Applies rendered templates directly to the current user's environment."""
    home = os.path.expanduser("~")
    continue_dir = os.path.join(home, ".continue")
    opencode_dir = os.path.join(home, ".config", "opencode")
    aichat_dir = os.path.join(home, ".config", "aichat")
    
    os.makedirs(continue_dir, exist_ok=True)
    os.makedirs(opencode_dir, exist_ok=True)
    os.makedirs(aichat_dir, exist_ok=True)
    
    src_continue = find_template("configs/continue-config.yaml")
    dst_continue = os.path.join(continue_dir, "config.yaml")
    shutil.copy2(src_continue, dst_continue)
    print(f"Deployed -> {dst_continue}")

    src_opencode = find_template("configs/opencode.json")
    dst_opencode = os.path.join(opencode_dir, "opencode.json")
    try:
        with open(src_opencode, "r", encoding="utf-8") as f:
            oc_cfg = json.load(f)
        if sys.platform == "win32":
            oc_cfg["mcp"] = {
                "litellm-gateway": {
                    "type": "local",
                    "command": ["python", "C:\\Scripts\\litellm-mcp.py"],
                    "codemode": False
                }
            }
        else:
            oc_cfg["mcp"] = {
                "litellm-gateway": {
                    "type": "local",
                    "command": ["/usr/bin/python3", "/Users/nasroht/.local/bin/litellm-mcp.py"]
                },
                "git": {
                    "type": "local",
                    "command": ["/Users/nasroht/.local/bin/mcp-server-git"]
                },
                "fetch": {
                    "type": "local",
                    "command": ["/Users/nasroht/.local/bin/mcp-server-fetch"]
                },
                "sqlite": {
                    "type": "local",
                    "command": ["/Users/nasroht/.local/bin/mcp-server-sqlite", "--db-path", "./db/development.sqlite3"]
                }
            }
        with open(dst_opencode, "w", encoding="utf-8") as f:
            json.dump(oc_cfg, f, indent=2)
            f.write("\n")
        print(f"Deployed ({sys.platform} adapted) -> {dst_opencode}")
    except Exception:
        shutil.copy2(src_opencode, dst_opencode)
        print(f"Deployed -> {dst_opencode}")

    # Remove legacy ~/.config/opencode/config.json if present so it cannot override opencode.json
    legacy_oc_cfg = os.path.join(opencode_dir, "config.json")
    if os.path.exists(legacy_oc_cfg):
        try:
            os.remove(legacy_oc_cfg)
            print(f"Removed legacy split-brain config -> {legacy_oc_cfg}")
        except OSError:
            pass

    # Deploy canonical global policy (AGENTS.md) to OpenCode/Paseo, Antigravity, and Codex
    src_global_agents_md = find_template("configs/global-AGENTS.md")
    if not os.path.exists(src_global_agents_md):
        src_global_agents_md = find_template("configs/opencode-AGENTS.md")

    if os.path.exists(src_global_agents_md):
        # 1. OpenCode & Paseo
        dst_oc_agents_md = os.path.join(opencode_dir, "AGENTS.md")
        shutil.copy2(src_global_agents_md, dst_oc_agents_md)
        print(f"Deployed -> {dst_oc_agents_md}")

        # 2. Antigravity Global
        gemini_cfg_dir = os.path.join(home, ".gemini", "config")
        if os.path.isdir(gemini_cfg_dir):
            dst_gemini_agents = os.path.join(gemini_cfg_dir, "AGENTS.md")
            shutil.copy2(src_global_agents_md, dst_gemini_agents)
            print(f"Deployed -> {dst_gemini_agents}")

        # 3. Codex CLI Global
        codex_cfg_dir = os.path.join(home, ".codex")
        if os.path.isdir(codex_cfg_dir):
            dst_codex_agents = os.path.join(codex_cfg_dir, "AGENTS.md")
            shutil.copy2(src_global_agents_md, dst_codex_agents)
            print(f"Deployed -> {dst_codex_agents}")

    repo_agents_dir = os.path.join(REPO_ROOT, ".opencode", "agents")
    global_agents_dir = os.path.join(opencode_dir, "agents")
    if os.path.isdir(repo_agents_dir):
        os.makedirs(global_agents_dir, exist_ok=True)
        expected_agents = set()
        for agent_file in sorted(glob.glob(os.path.join(repo_agents_dir, "*.md"))):
            bname = os.path.basename(agent_file)
            expected_agents.add(bname)
            shutil.copy2(agent_file, os.path.join(global_agents_dir, bname))
        for existing in glob.glob(os.path.join(global_agents_dir, "*.md")):
            if os.path.basename(existing) not in expected_agents:
                os.remove(existing)
        print(f"Deployed {len(expected_agents)} OpenCode agent profiles -> {global_agents_dir}")

    # Synchronize Paseo daemon.listen (<tailscale_ip>:6767) if ~/.paseo is present on this host
    paseo_dir = os.path.join(home, ".paseo")
    if os.path.isdir(paseo_dir):
        try:
            sys.path.insert(0, os.path.join(REPO_ROOT, "src"))
            from vibesetup.paseo.config import get_expected_daemon_listen, sync_paseo_config
            node_key = "miniwin" if sys.platform == "win32" else "mac-llm"
            listen_addr = get_expected_daemon_listen(node_key, 6767)
            sync_paseo_config(os.path.join(paseo_dir, "config.json"), listen_address=listen_addr)
            print(f"Synchronized Paseo daemon.listen ({listen_addr}) -> {os.path.join(paseo_dir, 'config.json')}")
        except Exception as e:
            print(f"Notice: Paseo config sync skipped ({e})")

    src_aichat = find_template("configs/aichat-config.yaml")
    dst_aichat = os.path.join(aichat_dir, "config.yaml")
    shutil.copy2(src_aichat, dst_aichat)
    print(f"Deployed -> {dst_aichat}")

    # Mods deployment
    mods_dir = os.path.join(home, ".config", "mods")
    os.makedirs(mods_dir, exist_ok=True)
    src_mods = find_template("configs/mods.yml")
    dst_mods = os.path.join(mods_dir, "mods.yml")
    shutil.copy2(src_mods, dst_mods)
    print(f"Deployed -> {dst_mods}")

    # On Windows, deploy GPU Guard & Vibe Image runner to C:\Scripts
    if sys.platform == "win32":
        scripts_dir = "C:\\Scripts"
        try:
            os.makedirs(scripts_dir, exist_ok=True)
            win_files = [
                "gpu-guard.ps1", "gpu-guard-hidden.vbs", "guard-lifecycle.ps1", "vram-guard.ps1", "guard.miniwin.json", "vibe-image.ps1", "vibe-notify.ps1",
                "vibe-img.ps1", "image_admission.py", "flux_runner.py", "sdxl_runner.py",
                "vibe-sync.ps1", "vibe-gui.ps1", "vibe-deck.ps1",
                "vibe-server.py", "run-vibe-server.ps1", "start-vibe-server.ps1", "litellm-mcp.py", "run-open-webui.ps1", "register-open-webui-task.ps1",
                "vibe-search.ps1", "vibe-search.cmd", "openwebui-action-run-windows.py", "openwebui-action-run-mac.py",
                "run-comfyui.ps1", "start-comfyui.ps1", "start-ai-gateway.ps1", "start-ai-gateway-hidden.vbs", "register-ai-gateway-task.ps1", "ask_model.py", "Ask-Model.ps1",
                "fix-keyboard-and-accessibility.ps1", "register-keyboard-guard-task.ps1",
                "litellm-config-miniwin.yaml"
            ]
            for f in win_files:
                s = find_template(f)
                if os.path.exists(s):
                    shutil.copy2(s, os.path.join(scripts_dir, f))
                    print(f"Deployed -> {os.path.join(scripts_dir, f)}")

            # Deploy Scoop shims for global CLI accessibility
            scoop_shims = os.path.join(home, "scoop", "shims")
            if os.path.exists(scoop_shims):
                with open(os.path.join(scoop_shims, "vibe-img.cmd"), "w", encoding="utf-8") as f:
                    f.write('@pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "C:\\Scripts\\vibe-img.ps1" %*\n')
                with open(os.path.join(scoop_shims, "vibe-img.ps1"), "w", encoding="utf-8") as f:
                    f.write('& "C:\\Scripts\\vibe-img.ps1" @args\n')
                with open(os.path.join(scoop_shims, "vibe-gui.cmd"), "w", encoding="utf-8") as f:
                    f.write('@pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "C:\\Scripts\\vibe-gui.ps1" %*\n')
                with open(os.path.join(scoop_shims, "vibe-gui.ps1"), "w", encoding="utf-8") as f:
                    f.write('& "C:\\Scripts\\vibe-gui.ps1" @args\n')
                with open(os.path.join(scoop_shims, "vibe-sync.cmd"), "w", encoding="utf-8") as f:
                    f.write('@pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "C:\\Scripts\\vibe-sync.ps1" %*\n')
                with open(os.path.join(scoop_shims, "vibe-sync.ps1"), "w", encoding="utf-8") as f:
                    f.write('& "C:\\Scripts\\vibe-sync.ps1" @args\n')
                with open(os.path.join(scoop_shims, "vibe-search.cmd"), "w", encoding="utf-8") as f:
                    f.write('@pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "C:\\Scripts\\vibe-search.ps1" %*\n')
                with open(os.path.join(scoop_shims, "vibe-search.ps1"), "w", encoding="utf-8") as f:
                    f.write('& "C:\\Scripts\\vibe-search.ps1" @args\n')
                with open(os.path.join(scoop_shims, "vibe-video.cmd"), "w", encoding="utf-8") as f:
                    f.write('@pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "C:\\Scripts\\start-comfyui.ps1" %*\n')
                with open(os.path.join(scoop_shims, "vibe-video.ps1"), "w", encoding="utf-8") as f:
                    f.write('& "C:\\Scripts\\start-comfyui.ps1" @args\n')
                with open(os.path.join(scoop_shims, "comfyui.cmd"), "w", encoding="utf-8") as f:
                    f.write('@pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "C:\\Scripts\\start-comfyui.ps1" %*\n')
                with open(os.path.join(scoop_shims, "comfyui.ps1"), "w", encoding="utf-8") as f:
                    f.write('& "C:\\Scripts\\start-comfyui.ps1" @args\n')
                with open(os.path.join(scoop_shims, "vibe-deck.cmd"), "w", encoding="utf-8") as f:
                    f.write('@pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "C:\\Scripts\\vibe-deck.ps1" %*\n')
                with open(os.path.join(scoop_shims, "vibe-deck.ps1"), "w", encoding="utf-8") as f:
                    f.write('& "C:\\Scripts\\vibe-deck.ps1" @args\n')
                print(f"Deployed Scoop shims -> {scoop_shims} (vibe-img, vibe-sync, vibe-search, vibe-video, comfyui, vibe-deck)")
        except Exception as e:
            print(f"Notice: C:\\Scripts deployment skipped ({e})")

    # On Windows, mods also checks %LOCALAPPDATA%\mods
    local_app_data = os.environ.get("LOCALAPPDATA")
    if local_app_data:
        win_mods_dir = os.path.join(local_app_data, "mods")
        os.makedirs(win_mods_dir, exist_ok=True)
        shutil.copy2(src_mods, os.path.join(win_mods_dir, "mods.yml"))

        # Deploy Windows Terminal settings if installed
        wt_dir = os.path.join(local_app_data, "Packages", "Microsoft.WindowsTerminal_8wekyb3d8bbwe", "LocalState")
        wt_src = find_template("configs/windows-terminal-settings.json")
        if os.path.exists(wt_dir) and os.path.exists(wt_src):
            shutil.copy2(wt_src, os.path.join(wt_dir, "settings.json"))
            print(f"Deployed Windows Terminal settings -> {os.path.join(wt_dir, 'settings.json')}")

        # Deploy PowerShell 7 profile with dynamic tab titles
        pwsh_prof_dir = os.path.join(home, "Documents", "PowerShell")
        os.makedirs(pwsh_prof_dir, exist_ok=True)
        pwsh_prof_src = find_template("configs/Microsoft.PowerShell_profile.ps1")
        if os.path.exists(pwsh_prof_src):
            shutil.copy2(pwsh_prof_src, os.path.join(pwsh_prof_dir, "Microsoft.PowerShell_profile.ps1"))
            print(f"Deployed PowerShell profile -> {os.path.join(pwsh_prof_dir, 'Microsoft.PowerShell_profile.ps1')}")

        # Deploy Windows desktop startup launcher (launch_workspaces.vbs)
        lw_src = find_template("configs/windows/launch_workspaces.vbs")
        if os.path.exists(lw_src):
            shutil.copy2(lw_src, os.path.join(home, "launch_workspaces.vbs"))
            print(f"Deployed desktop launcher -> {os.path.join(home, 'launch_workspaces.vbs')}")

        # Deploy Catppuccin Mocha TUI Suite & Cava WASAPI config on Windows
        app_data = os.environ.get("APPDATA", os.path.join(home, "AppData", "Roaming"))

        cava_src = find_template("configs/cava/config")
        if os.path.exists(cava_src):
            cava_dir = os.path.join(home, ".config", "cava")
            os.makedirs(cava_dir, exist_ok=True)
            with open(cava_src, "r", encoding="utf-8") as cf:
                cava_txt = (
                    cf.read()
                    .replace("method = portaudio", "# method = wasapi (default on Windows)")
                    .replace("source = auto", "# source = auto")
                )
            with open(os.path.join(cava_dir, "config"), "w", encoding="utf-8", newline="\n") as cf:
                cf.write(cava_txt)
            print(f"Deployed (WASAPI) -> {os.path.join(cava_dir, 'config')}")

        ff_src = find_template("configs/fastfetch/config.jsonc")
        if os.path.exists(ff_src):
            ff_dir = os.path.join(home, ".config", "fastfetch")
            os.makedirs(ff_dir, exist_ok=True)
            with open(ff_src, "r", encoding="utf-8") as fff:
                ff_txt = fff.read()
            ff_txt = ff_txt.replace(
                '"text": "printf \'mac-llm (:4000) · \'; if curl -s -m 0.3 http://100.121.236.57:1234/v1/models >/dev/null 2>&1; then printf \'miniwin RTX 5080 (ONLINE)\'; else printf \'miniwin RTX 5080 (STANDBY)\'; fi"',
                '"text": "curl.exe -s -m 1 http://127.0.0.1:1234/v1/models >nul 2>&1 && echo miniwin (:4000) · RTX 5080 Qwen3-14B (ONLINE) || echo miniwin (:4000) · RTX 5080 (STANDBY)"'
            )
            with open(os.path.join(ff_dir, "config.jsonc"), "w", encoding="utf-8", newline="\n") as fff:
                fff.write(ff_txt)
            print(f"Deployed -> {os.path.join(ff_dir, 'config.jsonc')}")

        yazi_cfg_dir = os.path.join(app_data, "yazi", "config")
        os.makedirs(yazi_cfg_dir, exist_ok=True)
        for yf in ["yazi.toml", "theme.toml"]:
            ysrc = find_template(f"configs/yazi/{yf}")
            if os.path.exists(ysrc):
                shutil.copy2(ysrc, os.path.join(yazi_cfg_dir, yf))
                print(f"Deployed -> {os.path.join(yazi_cfg_dir, yf)}")

        lg_src = find_template("configs/lazygit/config.yml")
        if os.path.exists(lg_src):
            lg_dir = os.path.join(local_app_data, "lazygit")
            os.makedirs(lg_dir, exist_ok=True)
            shutil.copy2(lg_src, os.path.join(lg_dir, "config.yml"))
            print(f"Deployed -> {os.path.join(lg_dir, 'config.yml')}")

        bat_src = find_template("configs/bat/config")
        if os.path.exists(bat_src):
            for bdir in [os.path.join(app_data, "bat"), os.path.join(home, "scoop", "apps", "bat", "current")]:
                if os.path.exists(os.path.dirname(bdir)):
                    os.makedirs(bdir, exist_ok=True)
                    shutil.copy2(bat_src, os.path.join(bdir, "config"))

        btop_src = find_template("configs/btop/themes/catppuccin_mocha.theme")
        btop_dir = os.path.join(home, "scoop", "apps", "btop", "current", "themes")
        if os.path.exists(btop_src) and os.path.exists(os.path.dirname(btop_dir)):
            os.makedirs(btop_dir, exist_ok=True)
            shutil.copy2(btop_src, os.path.join(btop_dir, "catppuccin_mocha.theme"))
            print(f"Deployed -> {os.path.join(btop_dir, 'catppuccin_mocha.theme')}")

    # Mac is a client; do not install model-serving services or LaunchAgents.
    if sys.platform == "darwin":
        local_bin = os.path.join(home, ".local", "bin")
        os.makedirs(local_bin, exist_ok=True)

        shutil.copy2(find_template("services/litellm-mcp.py"), os.path.join(local_bin, "litellm-mcp.py"))

        # Deploy the Mac image CLI; the cheatsheet is the Windows native HUD.
        if os.path.exists(find_template("apps/vibe-img-mac.py")):
            d = os.path.join(local_bin, "vibe-img")
            shutil.copy2(find_template("apps/vibe-img-mac.py"), d)
            os.chmod(d, 0o755)
            print(f"Deployed -> {d}")

        if os.path.exists(find_template("apps/vibe-sync.sh")):
            d = os.path.join(local_bin, "vibe-sync")
            shutil.copy2(find_template("apps/vibe-sync.sh"), d)
            os.chmod(d, 0o755)
            print(f"Deployed -> {d}")


        if os.path.exists(find_template("apps/vibe-search.sh")):
            d = os.path.join(local_bin, "vibe-search")
            shutil.copy2(find_template("apps/vibe-search.sh"), d)
            os.chmod(d, 0o755)
            print(f"Deployed -> {d}")

        if os.path.exists(find_template("apps/ask_model.py")):
            d_ask = os.path.join(local_bin, "ask-model")
            shutil.copy2(find_template("apps/ask_model.py"), d_ask)
            os.chmod(d_ask, 0o755)
            print(f"Deployed -> {d_ask}")
            for alias, tier in [("ask-fast", "fast"), ("ask-research", "research"), ("ask-flash", "flash"), ("ask-argon", "argon")]:
                alias_path = os.path.join(local_bin, alias)
                with open(alias_path, "w", encoding="utf-8", newline="\n") as af:
                    af.write(f"#!/bin/sh\nexec python3 \"{d_ask}\" -m {tier} \"$@\"\n")
                os.chmod(alias_path, 0o755)


    # Install in Git's effective hooks directory, which may be global/shared.
    try:
        hooks_dir = subprocess.check_output(
            ["git", "rev-parse", "--git-path", "hooks"],
            cwd=REPO_ROOT,
            text=True,
            stderr=subprocess.DEVNULL,
        ).strip()
    except (OSError, subprocess.CalledProcessError):
        hooks_dir = ""

    if hooks_dir:
        if not os.path.isabs(hooks_dir):
            hooks_dir = os.path.join(REPO_ROOT, hooks_dir)
        os.makedirs(hooks_dir, exist_ok=True)
        post_merge = os.path.join(hooks_dir, "post-merge")
        repo_root = REPO_ROOT.replace("\\", "/").replace('"', '\\"')
        renderer = os.path.join(REPO_ROOT, "scripts", "render_configs.py").replace("\\", "/").replace('"', '\\"')
        with open(post_merge, "w", encoding="utf-8", newline="\n") as f:
            f.write("#!/bin/sh\n")
            f.write(f'REPO_ROOT="{repo_root}"\n')
            f.write(f'RENDERER="{renderer}"\n')
            f.write('MERGE_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0\n')
            f.write('[ "$MERGE_ROOT" = "$REPO_ROOT" ] || exit 0\n')
            if sys.platform == "win32":
                f.write('python "$RENDERER" --deploy\n')
            else:
                f.write('python3 "$RENDERER" --deploy\n')
        try:
            os.chmod(post_merge, 0o755)
        except OSError:
            pass
        print(f"Configured Git post-merge auto-deployment hook -> {post_merge}")

        post_commit = os.path.join(hooks_dir, "post-commit")
        with open(post_commit, "w", encoding="utf-8", newline="\n") as f:
            f.write("#!/bin/sh\n")
            f.write(f'REPO_ROOT="{repo_root}"\n')
            f.write(f'RENDERER="{renderer}"\n')
            f.write('COMMIT_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0\n')
            f.write('[ "$COMMIT_ROOT" = "$REPO_ROOT" ] || exit 0\n')
            f.write("if git diff-tree -r --no-commit-id --name-only HEAD | grep -E '^(templates|config|scripts)/' >/dev/null 2>&1; then\n")
            if sys.platform == "win32":
                f.write('    python "$RENDERER" --deploy\n')
            else:
                f.write('    python3 "$RENDERER" --deploy\n')
            f.write("fi\n")
        try:
            os.chmod(post_commit, 0o755)
        except OSError:
            pass
        print(f"Configured Git post-commit auto-deployment hook -> {post_commit}")

def check_drift():
    """Checks whether deployed host scripts and client configs match repo templates."""
    print("=== Sovereign AI Mesh Drift Check ===")
    home = os.path.expanduser("~")
    drifted = []
    checked = 0

    if sys.platform == "win32":
        scripts_dir = "C:\\Scripts"
        win_files = [
            "gpu-guard.ps1", "gpu-guard-hidden.vbs", "guard-lifecycle.ps1", "vram-guard.ps1", "guard.miniwin.json", "vibe-image.ps1", "vibe-notify.ps1",
            "vibe-img.ps1", "image_admission.py", "flux_runner.py", "sdxl_runner.py",
            "vibe-sync.ps1", "vibe-gui.ps1", "vibe-deck.ps1",
            "vibe-server.py", "run-vibe-server.ps1", "start-vibe-server.ps1", "litellm-mcp.py", "run-open-webui.ps1", "register-open-webui-task.ps1",
            "vibe-search.ps1", "vibe-search.cmd", "openwebui-action-run-windows.py", "openwebui-action-run-mac.py",
            "run-comfyui.ps1", "start-comfyui.ps1", "start-ai-gateway.ps1", "start-ai-gateway-hidden.vbs", "register-ai-gateway-task.ps1",
            "fix-keyboard-and-accessibility.ps1", "register-keyboard-guard-task.ps1",
            "litellm-config-miniwin.yaml"
        ]
        for f in win_files:
            tmpl = find_template(f)
            deployed = os.path.join(scripts_dir, f)
            checked += 1
            if not os.path.exists(deployed):
                drifted.append((f, "MISSING_ON_HOST", tmpl, deployed))
            elif not os.path.exists(tmpl):
                drifted.append((f, "MISSING_IN_REPO", tmpl, deployed))
            else:
                with open(tmpl, "rb") as t_fp, open(deployed, "rb") as d_fp:
                    if hashlib.sha256(t_fp.read()).hexdigest() != hashlib.sha256(d_fp.read()).hexdigest():
                        drifted.append((f, "CONTENT_DRIFT", tmpl, deployed))

    elif sys.platform == "darwin":
        local_bin = os.path.join(home, ".local", "bin")
        mac_files = [
            ("vibe-notify.sh", os.path.join(local_bin, "vibe-notify.sh")),
            ("litellm_notify_callback.py", os.path.join(local_bin, "litellm_notify_callback.py")),
            ("vibe-img", os.path.join(local_bin, "vibe-img")),
            ("vibe-sync", os.path.join(local_bin, "vibe-sync")),
            ("vibe-search", os.path.join(local_bin, "vibe-search")),
            ("ask-model", os.path.join(local_bin, "ask-model")),
        ]
        mac_mappings = {
            "vibe-img": "apps/vibe-img-mac.py",
            "vibe-sync": "apps/vibe-sync.sh",
            "vibe-search": "apps/vibe-search.sh",
            "ask-model": "apps/ask_model.py",
        }
        for name, deployed in mac_files:
            tmpl_name = mac_mappings.get(name, name)
            tmpl = find_template(tmpl_name)
            checked += 1
            if not os.path.exists(deployed):
                drifted.append((name, "MISSING_ON_HOST", tmpl, deployed))
            elif not os.path.exists(tmpl):
                drifted.append((name, "MISSING_IN_REPO", tmpl, deployed))
            else:
                with open(tmpl, "rb") as t_fp, open(deployed, "rb") as d_fp:
                    if hashlib.sha256(t_fp.read()).hexdigest() != hashlib.sha256(d_fp.read()).hexdigest():
                        drifted.append((name, "CONTENT_DRIFT", tmpl, deployed))

    # Cross-host global agent policy checks (OpenCode/Paseo, Antigravity, Codex)
    global_agents_tmpl = find_template("configs/global-AGENTS.md")
    if not os.path.exists(global_agents_tmpl):
        global_agents_tmpl = find_template("configs/opencode-AGENTS.md")

    oc_dir = os.path.join(home, ".config", "opencode")
    target_global_policies = [
        ("opencode/AGENTS.md", os.path.join(oc_dir, "AGENTS.md")),
    ]
    gemini_cfg_dir = os.path.join(home, ".gemini", "config")
    if os.path.isdir(gemini_cfg_dir):
        target_global_policies.append(("gemini/AGENTS.md", os.path.join(gemini_cfg_dir, "AGENTS.md")))
    codex_cfg_dir = os.path.join(home, ".codex")
    if os.path.isdir(codex_cfg_dir):
        target_global_policies.append(("codex/AGENTS.md", os.path.join(codex_cfg_dir, "AGENTS.md")))

    if os.path.exists(global_agents_tmpl):
        with open(global_agents_tmpl, "rb") as t_fp:
            tmpl_hash = hashlib.sha256(t_fp.read().replace(b"\r\n", b"\n")).hexdigest()
        for label, dep_path in target_global_policies:
            checked += 1
            if not os.path.exists(dep_path):
                drifted.append((label, "MISSING_ON_HOST", global_agents_tmpl, dep_path))
            else:
                with open(dep_path, "rb") as d_fp:
                    dep_hash = hashlib.sha256(d_fp.read().replace(b"\r\n", b"\n")).hexdigest()
                    if tmpl_hash != dep_hash:
                        drifted.append((label, "CONTENT_DRIFT", global_agents_tmpl, dep_path))

    repo_oc_agents = os.path.join(REPO_ROOT, ".opencode", "agents")
    host_oc_agents = os.path.join(oc_dir, "agents")
    if os.path.isdir(repo_oc_agents):
        for af in sorted(glob.glob(os.path.join(repo_oc_agents, "*.md"))):
            bname = os.path.basename(af)
            dep_af = os.path.join(host_oc_agents, bname)
            checked += 1
            if not os.path.exists(dep_af):
                drifted.append((f"opencode/agents/{bname}", "MISSING_ON_HOST", af, dep_af))
            else:
                with open(af, "rb") as t_fp, open(dep_af, "rb") as d_fp:
                    if hashlib.sha256(t_fp.read().replace(b"\r\n", b"\n")).hexdigest() != hashlib.sha256(d_fp.read().replace(b"\r\n", b"\n")).hexdigest():
                        drifted.append((f"opencode/agents/{bname}", "CONTENT_DRIFT", af, dep_af))

    print(f"Checked {checked} scripts on host ({sys.platform}).")
    if not drifted:
        print("SUCCESS: 0 drift detected. Host is 100% in sync with repository.")
        return 0
    else:
        print(f"FAILED: Found {len(drifted)} drifted script(s):")
        for name, status, tmpl, deployed in drifted:
            print(f"  - [{status}] {name}")
            print(f"      Template: {tmpl}")
            print(f"      Deployed: {deployed}")
        return 1

def main():
    print("=== Sovereign AI Mesh Config Renderer ===")
    if "--check-drift" in sys.argv:
        sys.exit(check_drift())
    nodes = load_inventory()
    print(f"Loaded {len(nodes)} nodes from {INVENTORY_DIR}: {list(nodes.keys())}")
    
    render_gateway_config(nodes)
    render_continue_config(nodes)
    render_opencode_config(nodes)
    render_aichat_config(nodes)
    render_mods_config(nodes)
    
    for name, node in nodes.items():
        if (node.get("features", {}).get("vram_guard") or node.get("features", {}).get("gpu_guard")) and node.get("os") == "windows":
            render_vram_guard(node)

    if "--deploy" in sys.argv:
        print("\n=== Deploying Client Configs to Host ===")
        deploy_configs()

    if "--sync-mesh" in sys.argv:
        print("\n=== Synchronizing Across Sovereign AI Mesh ===")
        import subprocess
        if sys.platform == "win32":
            print("Connecting to Mac gateway (mac) to git pull & deploy...")
            subprocess.run(["ssh", "-o", "BatchMode=yes", "mac", "cd ~/Projects/vibesetup && git pull origin main && python3 scripts/render_configs.py --deploy"], check=False)
        else:
            print("Connecting to Windows speed node (win) to git pull & deploy...")
            subprocess.run(["ssh", "-o", "BatchMode=yes", "win", "pwsh -NoProfile -Command \"$repo = if (Test-Path $HOME\\Documents\\antigravity\\vibesetup) { $HOME\\Documents\\antigravity\\vibesetup } else { (Get-ChildItem C:\\Users -Directory -Filter vibesetup -Recurse -Depth 4 -ErrorAction SilentlyContinue | Select-Object -First 1).FullName }; cd $repo; git pull origin main; python scripts\\render_configs.py --deploy\""], check=False)
        print("Mesh synchronization complete.")

if __name__ == "__main__":
    main()
