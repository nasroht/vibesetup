#!/usr/bin/env python3
"""
Sovereign AI Config Renderer
Reads machine definitions from inventory/*.yaml and renders:
1. Multi-node LiteLLM gateway routing configs (with multi-node vibe-fast pooling)
2. Node-specific VRAM Guard scripts
3. Standby gateway configs for Windows nodes
"""

import os
import sys
import glob

# Try importing yaml, fallback to basic parser if not installed
try:
    import yaml
except ImportError:
    # Use uv to run with pyyaml if available
    import subprocess
    cmd = ["uv", "run", "--with", "pyyaml", "python3"] + sys.argv
    res = subprocess.run(cmd)
    sys.exit(res.returncode)

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INVENTORY_DIR = os.path.join(REPO_ROOT, "inventory")
TEMPLATES_DIR = os.path.join(REPO_ROOT, "templates")

def load_inventory():
    nodes = {}
    for path in glob.glob(os.path.join(INVENTORY_DIR, "*.yaml")):
        with open(path, "r") as f:
            data = yaml.safe_load(f)
            nodes[data["name"]] = data
    return nodes

def render_mac_litellm_config(nodes):
    """Renders litellm-config.yaml for mac-llm, pooling all Windows nodes under vibe-fast."""
    mac_node = nodes.get("mac-llm", {})
    win_nodes = [n for n in nodes.values() if n.get("os") == "windows"]
    
    lines = [
        "# ==============================================================================",
        "# LiteLLM Mesh Gateway Configuration (mac-llm primary)",
        "# Generated automatically from inventory/*.yaml by scripts/render_configs.py",
        "# ==============================================================================",
        "",
        "model_list:"
    ]
    
    # Tier 1: Pool all Windows GPU nodes under 'vibe-fast'
    lines.append("  # Tier 1: High-Speed Nodes (Auto-pooled across Windows rigs)")
    for win in win_nodes:
        m = win["models"]["primary"]
        lines.extend([
            f"  - model_name: vibe-fast",
            f"    litellm_params:",
            f"      model: openai/{m['identifier']}",
            f"      api_base: \"http://{win['name']}:{m['port']}/v1\"",
            f"      api_key: lm-studio",
            f"      stream_timeout: {m['stream_timeout']}",
            f"      timeout: {m['timeout']}",
            f"      max_retries: 0",
            f"      max_input_tokens: {m['context_length']}",
            ""
        ])
    
    # Tier 2: Mac M2 Pro Deep Model
    mac_m = mac_node["models"]["primary"]
    lines.extend([
        "  # Tier 2: Deep MoE Reasoning (Apple Silicon Unified Memory)",
        "  - model_name: vibe-deep",
        "    litellm_params:",
        f"      model: openai/{mac_m['identifier']}",
        "      api_base: \"http://127.0.0.1:1234/v1\"",
        "      api_key: lm-studio",
        f"      stream_timeout: {mac_m['stream_timeout']}",
        f"      timeout: {mac_m['timeout']}",
        "      max_retries: 1",
        f"      max_input_tokens: {mac_m['context_length']}",
        ""
    ])
    
    # Cloud Safety Nets
    lines.extend([
        "  # Cloud Safety Net 1: Gemini 3.8 Flash (Free Tier: 20 RPD per model pool)",
        "  - model_name: cloud-gemini-flash",
        "    litellm_params:",
        "      model: gemini/gemini-3.8-flash",
        "      api_key: os.environ/GEMINI_API_KEY",
        "      timeout: 30",
        "      max_retries: 0",
        "",
        "  # Cloud Safety Net 2: Gemini 3.7 Flash",
        "  - model_name: cloud-gemini-flash-37",
        "    litellm_params:",
        "      model: gemini/gemini-3.7-flash",
        "      api_key: os.environ/GEMINI_API_KEY",
        "      timeout: 30",
        "      max_retries: 0",
        "",
        "  # Cloud Safety Net 3: Gemini 3.6 Flash",
        "  - model_name: cloud-gemini-flash-36",
        "    litellm_params:",
        "      model: gemini/gemini-3.6-flash",
        "      api_key: os.environ/GEMINI_API_KEY",
        "      timeout: 30",
        "      max_retries: 0",
        "",
        "  # Cloud Safety Net 4: Gemini 3.5 Flash",
        "  - model_name: cloud-gemini-flash-35",
        "    litellm_params:",
        "      model: gemini/gemini-3.5-flash",
        "      api_key: os.environ/GEMINI_API_KEY",
        "      timeout: 30",
        "      max_retries: 0",
        "",
        "  # Cloud Safety Net 5: Gemini 4 Argon (Paid Tier)",
        "  - model_name: cloud-gemini-argon",
        "    litellm_params:",
        "      model: gemini/gemini-4-argon",
        "      api_key: os.environ/GEMINI_API_KEY",
        "      timeout: 30",
        "      max_retries: 0",
        "",
        "  # Local Embeddings (Nomic Embed Text v1.5 on Mac)",
        "  - model_name: vibe-embed",
        "    litellm_params:",
        "      model: openai/text-embedding-nomic-embed-text-v1.5",
        "      api_base: \"http://127.0.0.1:1234/v1\"",
        "      api_key: lm-studio",
        "",
        "general_settings:",
        "  master_key: litellm-local",
        "  database_url: \"postgresql://nasroht@127.0.0.1:5432/litellm\"",
        "  dangerously_permit_weak_or_unset_master_key: true",
        "  disable_prisma_schema_update: true",
        "  public_routes: [\"/health\", \"/health/readiness\", \"/health/liveliness\"]",
        "",
        "litellm_settings:",
        "  request_timeout: 120",
        "  enable_pre_call_checks: false",
        "  max_budget: 15.0",
        "  budget_duration: 30d",
        "  success_callback: [\"spend_logs\"]",
        "  failure_callback: [\"spend_logs\"]",
        "",
        "router_settings:",
        "  allowed_fails: 1",
        "  cooldown_time: 60",
        "  model_group_alias:",
        "    gpt-4o: vibe-fast",
        "    gpt-4o-mini: vibe-fast",
        "  fallbacks:",
        "    - vibe-fast: [\"vibe-deep\", \"cloud-gemini-flash\", \"cloud-gemini-flash-37\", \"cloud-gemini-flash-36\", \"cloud-gemini-flash-35\"]",
        "    - vibe-deep: [\"cloud-gemini-flash\", \"cloud-gemini-flash-37\", \"cloud-gemini-flash-36\", \"cloud-gemini-flash-35\"]",
        "    - cloud-gemini-argon: [\"cloud-gemini-flash\", \"cloud-gemini-flash-37\", \"cloud-gemini-flash-36\", \"cloud-gemini-flash-35\"]",
        "    - cloud-gemini-flash: [\"cloud-gemini-flash-37\", \"cloud-gemini-flash-36\", \"cloud-gemini-flash-35\"]",
        "    - cloud-gemini-flash-37: [\"cloud-gemini-flash-36\", \"cloud-gemini-flash-35\"]",
        "    - cloud-gemini-flash-36: [\"cloud-gemini-flash-35\"]",
        "  context_window_fallbacks:",
        "    - vibe-fast: [\"vibe-deep\", \"cloud-gemini-flash\", \"cloud-gemini-flash-37\", \"cloud-gemini-flash-36\", \"cloud-gemini-flash-35\"]",
        "    - vibe-deep: [\"cloud-gemini-flash\", \"cloud-gemini-flash-37\", \"cloud-gemini-flash-36\", \"cloud-gemini-flash-35\"]",
        ""
    ])
    
    out_path = os.path.join(TEMPLATES_DIR, "litellm-config.yaml")
    with open(out_path, "w") as f:
        f.write("\n".join(lines))
    print(f"Rendered: {out_path} (Pooled nodes: {[w['name'] for w in win_nodes]})")

def render_vram_guard(node_data):
    """Renders node-tuned vram-guard.ps1 based on GPU VRAM and model parameters."""
    m = node_data["models"]["primary"]
    vram_mb = node_data["hardware"]["vram_mb"]
    req_vram = m.get("vram_required_mb", int(vram_mb * 0.8))
    model_key = m.get("model_key", m["identifier"])
    
    content = f"""# ==============================================================================
# VRAM Guard for {node_data['name']} ({node_data['hardware']['gpu']} - {vram_mb} MB VRAM)
# Automatically rendered by scripts/render_configs.py
# ==============================================================================

$mutexName = "Global\\VibeSetupVRAMGuardMutex"
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, $mutexName, [ref]$createdNew)
if (-not $createdNew) {{ exit 0 }}

$TargetUserHome = if ($env:USERNAME -eq "SYSTEM" -or -not (Test-Path "$HOME\\.lmstudio")) {{ "C:\\Users\\tingh" }} else {{ $HOME }}
$TargetLocalAppData = "$TargetUserHome\\AppData\\Local"
$env:USERPROFILE = $TargetUserHome
$env:HOME = $TargetUserHome
$env:LOCALAPPDATA = $TargetLocalAppData
$env:PATH = "$TargetUserHome\\.lmstudio\\bin;$TargetLocalAppData\\Programs\\LM Studio\\resources\\app\\.webpack;$env:PATH"

$LogFile = "{node_data['features']['vram_guard_log']}"
function Log-Msg ($msg) {{
    $line = "[$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))] $msg"
    Write-Host $line
    Add-Content -Path $LogFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}}

$RequiredFreeVRAM_MB = {req_vram}
$ModelKey = "{model_key}"
$ModelIdentifier = "{m['identifier']}"
$ContextLength = {m['context_length']}
$WoWInstallPath = "D:\\World of Warcraft\\"
$ServerActive = [bool]((& lms ps 2>$null) -match $ModelIdentifier)

function Test-GameOrVramBusy {{
    $wowProc = Get-Process -Name @("Wow", "WowClassic", "WowT", "WowB") -ErrorAction SilentlyContinue
    if ($wowProc) {{ return "World of Warcraft Active ($($wowProc[0].Name))" }}

    $steamReg = Get-ItemProperty -Path "HKCU:\\Software\\Valve\\Steam" -Name "RunningAppID" -ErrorAction SilentlyContinue
    if ($steamReg -and $steamReg.RunningAppID -gt 0) {{ return "Steam Game Active (AppID: $($steamReg.RunningAppID))" }}

    $gamePathProc = Get-Process | Where-Object {{
        $_.Path -and (
            $_.Path.StartsWith($WoWInstallPath, [System.StringComparison]::OrdinalIgnoreCase) -or
            $_.Path -match "steamapps\\\\common|Epic Games"
        ) -and $_.Name -notmatch "Steam|EpicGamesLauncher|Battle\\.net|CrashReport|WowVoiceProxy"
    }}
    if ($gamePathProc) {{ return "Game Path Detected ($($gamePathProc[0].Path))" }}

    return $null
}}

function Get-FreeVRAM {{
    $freeMb = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
    return [int]($freeMb.Trim())
}}

$initialFree = Get-FreeVRAM
Log-Msg "=== VRAM Guard Started ({node_data['name']}, PID: $PID, Active: $ServerActive, FreeVRAM: $initialFree MB) ==="

while ($true) {{
    $busyReason = Test-GameOrVramBusy
    $freeVram = Get-FreeVRAM

    if ($busyReason) {{
        if ($ServerActive) {{
            Log-Msg "$busyReason -> Stopping LM Studio Server & freeing 100% VRAM. Routing to Mesh..."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }}
    }} else {{
        if (-not $ServerActive) {{
            if ($freeVram -ge $RequiredFreeVRAM_MB) {{
                Log-Msg "GPU Free ($freeVram MB available). Starting LM Studio Server & loading $ModelIdentifier..."
                lms server start --port 1234 --bind 0.0.0.0 2>$null
                lms load $ModelKey --identifier $ModelIdentifier --gpu max --context-length $ContextLength --parallel 1 -y 2>$null
                $ServerActive = $true
                Log-Msg "LM Studio Server active on 0.0.0.0:1234 ($ModelIdentifier loaded)."
            }} else {{
                Log-Msg "Waiting for VRAM: Only $freeVram MB free (need $RequiredFreeVRAM_MB MB). Staying on Mesh..."
            }}
        }} elseif ($ServerActive -and $freeVram -lt 100) {{
            Log-Msg "VRAM pressure detected ($freeVram MB free). Evicting model to protect system stability..."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }}
    }}

    Start-Sleep -Seconds 5
}}
"""
    filename = f"vram-guard-{node_data['name']}.ps1"
    out_path = os.path.join(TEMPLATES_DIR, filename)
    with open(out_path, "w") as f:
        f.write(content.strip() + "\n")
    print(f"Rendered: {out_path} (Threshold: {req_vram} MB)")

def main():
    print("=== Sovereign AI Mesh Config Renderer ===")
    nodes = load_inventory()
    print(f"Loaded {len(nodes)} nodes from {INVENTORY_DIR}: {list(nodes.keys())}")
    
    render_mac_litellm_config(nodes)
    
    for name, node in nodes.items():
        if node.get("features", {}).get("vram_guard"):
            render_vram_guard(node)

if __name__ == "__main__":
    main()
