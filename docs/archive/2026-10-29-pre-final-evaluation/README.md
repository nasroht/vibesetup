# **Sovereign AI Vibe Coding Setup Guide**

# **Architecture Overview**

This setup links your macOS, Windows, Linux, and iOS devices over a private Tailscale mesh network (`tailnet`). Your MacBook Pro (M2 Pro, 32GB RAM) serves as the always-on central LiteLLM gateway and deep 30B MoE reasoning node, while your Windows desktop (RTX 5080, 16GB VRAM) serves as the high speed 14B inference node when you are not gaming. When local models stall, run out of context, or fail compiler checks, LiteLLM automatically fails over to Google Gemini cloud APIs (`gemini-3.8-flash` -> `3.7-flash` -> `3.6-flash` -> `3.5-flash` Free Tier pools, plus `gemini-4-argon`).

* **Primary Gateway Address:** `http://mac-llm:4000/v1` (with automatic standby failover to Windows `http://miniwin:4000/v1`)
* **Tier 1 Virtual Model (`vibe-fast` / `gpt-4o` alias):** Runs `Qwen3-14B` (`Q4_K_M` quant, 24k context, thinking disabled via `reasoning_effort: none`, native tool calling, defined in [`inventory/miniwin.yaml`](inventory/miniwin.yaml)) on Windows RTX 5080 (~81 tok/s, ~0.7s tool-call round trip), verified 100% VRAM resident without PCIe system memory spill. When gaming, port 1234 refuses connections immediately (<5ms); if Windows is offline or hung, LiteLLM waits for `stream_timeout: 15s` (or `timeout: 45s`) before failing over down the chain to MacBook 30B MoE, then cascading across Gemini Flash cloud pools.
* **Tier 2 Virtual Model (`vibe-deep`):** Runs `Qwen3-Coder-30B-A3B-Instruct-MLX` (30.5B total, 3.3B active per token, ~16 GiB RAM, 32,768 / 32k context, defined in [`inventory/mac-llm.yaml`](inventory/mac-llm.yaml)) on MacBook Pro 32GB, falling back to Gemini Flash cloud pools on timeout or context overflow (>32k).
* **Tier 2b Virtual Model (`vibe-research`):** Runs `BigBang-v1` (21 GB Q4) on Mac via an automated JIT model dispatcher (`mac-model-dispatcher.py`), swapping on-demand with `vibe-deep` in unified memory and backed by multi-pool Google Gemini Flash cloud fallbacks. Features a 1-hour wall-clock timeout and 75-second inter-token stall watchdog.
* **Tier 1b Image Generation & Diffusion (`vibe-image` / `vibe-img`):** Runs `FLUX.2 Klein` (4B) on Windows RTX 5080 via an automated VRAM preemption pipeline (`vibe-image.ps1`), temporarily evicting Qwen 14B to dedicate 100% GDDR7 to diffusion, with 60-second lazy recovery. Features 4 unified CLI modes (`wallpaper`, `icon`, `generate`, `edit`), tiled Real-ESRGAN x4 neural super-resolution to 6K/8K, and an OpenAI-compatible HTTP daemon (`http://miniwin:8800/v1/images/generations`).
* **Tier 1c Sovereign Video Generation (`vibe-video` / `comfyui`):** Runs `Wan 2.1` (14B) on Windows RTX 5080 via ComfyUI (`http://miniwin:8188`), orchestrated via `scripts/setup_video.ps1` and managed via CLI shims (`comfyui`, `vibe-video`) with `-Status`, `-Stop`, and `-Foreground` modes.
* **Embeddings Model (`vibe-embed`):** Runs `text-embedding-nomic-embed-text-v1.5` locally on port 1234 for 768-dimensional semantic retrieval and codebase RAG.
* **Private Web AI Studio (Open WebUI):** Hosted on Windows (`http://miniwin:8080`), running as an always-on machine boot service (`VibeSetup-OpenWebUI-Boot`). Backed by LiteLLM gateway, integrated Tavily web search RAG, and local FLUX.2 Klein diffusion image generation with zero external cloud subscriptions required.
* **Model Context Protocol (MCP) Server (`litellm-mcp.py`):** Standard stdio MCP protocol connecting OpenCode and Antigravity IDE directly to sovereign LiteLLM models (`vibe-fast`, `vibe-deep`), semantic embeddings (`vibe-embed`), and live web research (`tavily_search`).
* **Live Grounded Web Research (`vibe-search`):** Unified CLI tool for Windows (`vibe-search.ps1`), macOS and Linux (`vibe-search.sh`) powered by Tavily Search API. Returns structured executive summaries, cited source URLs, and relevant content snippets with zero plaintext API keys (secured via DPAPI and macOS Keychain).
* **Cross-Device Mesh Synchronization (`vibe-sync`):** Single-command synchronization (`vibe-sync` / `vibe-sync --sync-mesh`) paired with Git `post-merge` hooks to automatically render templates, deploy configs, and refresh Scoop shims and shell profiles across the entire mesh upon pulling updates.
* **Interactive Cheatsheet System:** Catppuccin Mocha terminal dashboard (`cheatsheet` CLI) and floating HTML viewer (`cheatsheet -Gui` on Windows, Raycast on macOS) for workspace shortcuts, model routing, and CLI tool usage.
* **Sovereign AI Control Center (`vibe-gui`):** Standalone native Windows WPF/XAML dashboard with Catppuccin Mocha design, providing one-click controls for LM Studio local inference, FLUX.2 & ComfyUI Wan 2.1 video stack, Open WebUI, mesh synchronization, live GPU monitoring, and developer toolchain health.
* **Planning Engine:** ChatGPT Plus on iOS for voice and text brainstorming that outputs a structured `plan.md` directly to your GitHub repositories.

### **Mesh Service & Port Directory**

| Service | Host | Port | Protocol | Purpose & Endpoint |
| :--- | :--- | :--- | :--- | :--- |
| **LiteLLM Gateway (Primary)** | `mac-llm` | `4000` | HTTP / SSE | Central sovereign router: `http://mac-llm:4000/v1/chat/completions` |
| **LiteLLM Gateway (Standby)** | `miniwin` | `4000` | HTTP / SSE | Mirror standby router: `http://miniwin:4000/v1/chat/completions` |
| **LM Studio (Windows)** | `miniwin` | `1234` | HTTP / OpenAI | `vibe-fast` (14B Q5_K_M) + CUDA offload |
| **LM Studio (macOS)** | `mac-llm` | `1234` | HTTP / OpenAI | Apple Silicon MLX engine (local backend for JIT dispatcher) |
| **JIT Model Dispatcher** | `mac-llm` | `1235` | HTTP / SSE | Swaps `vibe-deep` (30B MoE) & `vibe-research` (`BigBang-v1`) in unified RAM |
| **Open WebUI** | `miniwin` | `8080` | HTTP / Web | Sovereign multi-device AI chat, Tavily web RAG, and FLUX.2 Klein image studio |
| **`vibe-server` (Diffusion)** | `miniwin` | `8800` | HTTP / OpenAI | FLUX.2 Klein Web UI, REST API & `/v1/images/generations` (`b64_json`) |
| **ComfyUI (Wan 2.1 Video)** | `miniwin` | `8188` | HTTP / Web | Sovereign Wan 2.1 video generation backend & studio: `http://miniwin:8188` |
| **LiteLLM MCP Server** | Local | `stdio` | JSON-RPC | Bridges OpenCode / Antigravity to `litellm_ask`, `litellm_embed`, `tavily_search` |
| **Sunshine Host** | `miniwin` | `47990` | HTTPS | Hardware NVENC AV1/HEVC 120Hz remote desktop & gaming streaming |
| **PostgreSQL Database** | `mac-llm` | `5432` | TCP | LiteLLM token usage, cost logging, and audit spend tracking |

# **Declarative Infrastructure as Code (IaC) Onboarding**

The repository is fully declarative. Each machine in your mesh is defined as a node manifest under [`inventory/`](file:///Users/nasroht/Projects/vibesetup/inventory/). Mesh gateway routes, VRAM guard thresholds, and launch daemons are automatically rendered from these manifests:

* **Node Manifests (`inventory/*.yaml`):**
  * [`mac-llm.yaml`](inventory/mac-llm.yaml): MacBook Pro M2 Pro 32GB (Always-on Brain + Gateway, 32k context, JIT Dispatcher for `vibe-deep` & `vibe-research`, 28GB wired memory daemon, `idle-app-guard`, 80% battery cap)
  * [`miniwin.yaml`](inventory/miniwin.yaml): Windows RTX 5080 16GB (Speed Node, 14B Q5_K_M, Declarative GPU Guard, `vibe-image` Preemption, Open WebUI on port 8080, `vibe-server` on port 8800)

### **Single-Command Onboarding**

* **Bootstrap or Recover a macOS Node (`mac-llm`):**
  ```bash
  git clone https://github.com/nasroht/vibesetup.git ~/.config/vibesetup
  cd ~/.config/vibesetup
  ./bootstrap.sh --node mac-llm
  ```
  *(Applies `Brewfile`, system defaults, 28GB wired limit daemon, Keychain secret integration, and LaunchAgents).*

* **Bootstrap or Onboard a Windows Node (`miniwin` or `win-aux`):**
  ```powershell
  git clone https://github.com/nasroht/vibesetup.git $HOME\.config\vibesetup
  cd $HOME\.config\vibesetup
  .\bootstrap.ps1 -Node win-aux
  ```
  *(Applies WinGet DSC, Scoop developer packages, node-tuned VRAM Guard scheduled tasks, and shell profiles).*

* **Automated Config Rendering & Global Mesh Synchronization (`vibe-sync`):**
  ```powershell
  # Deploy locally on active node
  vibe-sync -LocalOnly
  # or
  python scripts/render_configs.py --deploy

  # Synchronize across the entire mesh (Windows + Mac over SSH)
  vibe-sync
  # or
  python scripts/render_configs.py --deploy --sync-mesh
  ```
  * **What it automates:**
    1. Renders `litellm-config.yaml`, `continue-config.yaml`, `opencode.json`, `aichat-config.yaml`, and `mods.yml`.
    2. Deploys scripts to `C:\Scripts\` on Windows and `~/.local/bin/` on macOS.
    3. Configures global Scoop shims for `vibe-img`, `cheatsheet`, `vibe-sync`, and `vibe-search`.
    4. Injects the LiteLLM Model Context Protocol (MCP) server directly into `opencode.json`.
    5. Installs automated Git `post-merge` hooks (`.git/hooks/post-merge`) so running `git pull` on any node automatically triggers local template deployment.

* **Multi-Node Pooling (`vibe-fast`):**
  When multiple Windows nodes are defined in `inventory/`, `scripts/render_configs.py` automatically pools both `miniwin` and `win-aux` under `vibe-fast`. If one machine enters a game, LiteLLM routes seamlessly to the other GPU before touching the Mac!

# **Part One: macOS Setup (The Central Brain & Gateway)**

Your MacBook Pro acts as the primary control plane, running Tailscale, LM Studio with the Apple MLX engine, and the LiteLLM proxy server in a zero-touch always-on configuration (`LaunchDaemon` at boot + `LaunchAgent` at login).

# **Configure Tailscale, MagicDNS, and Offline Host Resolution**

* Install and launch the macOS Tailscale app via Homebrew:

```bash
brew install --cask tailscale-app
open -a Tailscale
```

* Click the Tailscale icon in the top-right macOS menu bar, click **Log in...**, and approve the macOS VPN / System Extension prompts.  
* Open the Tailscale admin console in your browser (`https://login.tailscale.com/admin/machines`), go to the **Machines** tab, and rename your MacBook (`spectrum128s-macbook-pro`) to `mac-llm`.  
* Go to the **DNS** tab (`https://login.tailscale.com/admin/dns`) and ensure **MagicDNS** is enabled. Every device on your tailnet can now reach your MacBook by hostname (`mac-llm`).  
* Add an entry for `mac-llm` to `/etc/hosts` on your MacBook so local tools (`OpenCode`, `Continue`, `Roo Code`, `mods`, `aichat`) pointing to `http://mac-llm:4000/v1` continue working seamlessly even when offline or disconnected from Tailscale:

```bash
grep -q "mac-llm" /etc/hosts || printf "\n127.0.0.1\tmac-llm\n" | sudo tee -a /etc/hosts
```

* **Enable Native macOS Remote Login (SSH over Tailscale):**
  Enable native macOS Remote Login so your Windows machine (`miniwin`) and phone can SSH into your MacBook securely over Tailscale without exposing port 22 to the public internet:

  * Open **System Settings -> General -> Sharing**, toggle **Remote Login** to **ON**, and ensure your user account is allowed access.
  * Alternatively, run in a terminal:
    ```bash
    sudo systemsetup -setremotelogin on
    ```
  * Once enabled, you can SSH into your Mac from Windows or iOS anytime via:
    ```bash
    ssh nasroht@mac-llm
    ```

# **Unlock macOS Unified Memory (Boot `LaunchDaemon`) and Clamshell Mode**

By default, macOS caps GPU wired memory at roughly 21GB to 24GB on a 32GB machine. Raising the limit to 28GB (`28672` MB) prevents SSD swap slowdowns when holding the 30B MLX model alongside the full 49,152 (48k) context window.

* Apply the 28GB wired memory ceiling immediately:

```bash
sudo sysctl iogpu.wired_limit_mb=28672
```

* Persist the wired memory limit automatically at **boot** via a root `LaunchDaemon` (`/Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist`) so startup scripts never pause for a `sudo` password:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.vibesetup.iogpu-wired-limit</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/sbin/sysctl</string>
        <string>iogpu.wired_limit_mb=28672</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
```

```bash
sudo chown root:wheel /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist
sudo chmod 644 /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist
sudo launchctl bootstrap system /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist
```

* **Configure Always-On Clamshell & Safe Backpack Sleep (Amphetamine + Amphetamine Enhancer):**

Rather than relying on manual `sudo pmset -c disablesleep 1` (which risks dangerous overheating and battery drain if you forget to revert it before putting the laptop in your backpack), use **Amphetamine** and **Amphetamine Enhancer** with automated power triggers:

* **Install Amphetamine & Amphetamine Enhancer:**
  * Install **Amphetamine** (100% free, forever) via the Mac App Store.
  * Download and install the open-source companion [**Amphetamine Enhancer**](https://github.com/x74353/Amphetamine-Enhancer) to `/Applications/`, launch it, and click **Install** next to **Closed-Display Mode Fail-Safe**.
* **Zero-Touch Power Trigger (`Desk Charger`):**
  * Open Amphetamine **Preferences -> Triggers** and add a Trigger named `Desk Charger`:
    * Under **Power Adapter**, check *"While your Mac's power adapter is connected"* (`ActivateOnAC = 1`).
    * Ensure **Allow closed-display sleep** is **unchecked** (`AllowSysSleepOnClsdDisp = 0`) so it keeps the system running with the lid closed.
  * In **Preferences -> Fail-safes**:
    * Check *"End session when power adapter is disconnected"*.
* **Daily Workflow Behavior:**
  * **At your desk (Plugged into AC, Lid Closed):** Mac stays fully awake without an external monitor. LiteLLM, LM Studio, Tailscale, and SSH remain 100% online.
  * **Unplugged (In your bag):** The second the charger is disconnected, Amphetamine cancels the session. macOS instantly puts the Mac to sleep within 1–2 seconds. Zero risk of cooking your Mac in a backpack.
  * **Plugged back in (Lid still closed):** Apple Silicon hardware automatically wakes on AC connect, Amphetamine detects power, re-arms the keep-awake trigger, and brings the SSH / LiteLLM gateway online without opening the lid.

* **Clamshell Battery Health & Thermal Safeguards (Native macOS 80% Limit & `pmset`):**
  * When running 24/7 plugged in clamshell mode, use macOS's native **80% Limit** to preserve lithium-ion battery longevity with zero background overhead:
    * Open **System Settings → Battery → Battery Health (ℹ️)**.
    * Select **80% Limit** (and enable **Optimized Battery Charging**).
    * macOS will stop charging once it reaches 80% and power the machine directly from the AC adapter. If currently at 100%, macOS will run off AC power and gradually settle toward 80% (or you can unplug for ~25 minutes until it reaches 80% to lock it immediately).
    * Zero third-party apps or background daemons needed. *(For older macOS versions without the native toggle, `brew install --cask aldente` or `battery` can be used as a legacy fallback).*
  * Monitor operating thermals and power state periodically:
    ```bash
    pmset -g therm
    pmset -g batt
    ```

* **Automated Unified Memory Reclamation (`idle-app-guard`):**
  When using your MacBook interactively, you may launch heavy GUI applications (such as `Claude.app` or `Antigravity.app`), which consume 4–8 GB of unified memory. If left open when you step away, this memory pressure can push LM Studio into Metal buffer exhaustion during deep context inference.
  The automated `idle-app-guard` daemon monitors hardware user activity (`IOHIDSystem` user idle time) and console sessions:
  * While you are actively typing or moving the trackpad, your apps run normally with zero interruption.
  * When you log out or the MacBook has had zero user input for >= 30 minutes, `idle-app-guard` gracefully terminates `Claude.app` and `Antigravity.app`, returning ~6 GB of unified memory to the system so LM Studio and LiteLLM can operate at full 32k context with zero risk of Metal OOM crashes.
  * Installed as a user LaunchAgent via:
    ```bash
    cp templates/idle-app-guard.sh ~/.local/bin/idle-app-guard.sh
    chmod +x ~/.local/bin/idle-app-guard.sh
    cp templates/com.vibesetup.idle-app-guard.plist ~/Library/LaunchAgents/
    launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.vibesetup.idle-app-guard.plist
    ```

# **Install and Configure LM Studio (MLX Engine)**

* Install **LM Studio** for Apple Silicon via Homebrew:

```bash
brew install --cask lm-studio
```

* Inside LM Studio, download **Qwen3-Coder-30B-A3B-Instruct-MLX** (`qwen3-coder-30b-a3b-instruct-mlx`, ~17.19 GB on disk, ~16.01 GiB in unified memory). Because `Qwen3-Coder-30B-A3B` is a Mixture-of-Experts (MoE) model with 30.5B total parameters and only 3.3B active per token, it delivers 30B-class agentic coding reasoning at high generation speeds on Apple Silicon.  
* Open the **Developer / Local Server** tab in LM Studio (or manage headlessly via `lms`):  
  * **Server Port:** `1234`  
  * **Bind Address:** `127.0.0.1` (keep it local so all external traffic is forced through LiteLLM on port 4000)  
  * **Context Length:** `32768` (matching `inventory/mac-llm.yaml`)  
  * **Parallel Request Slots:** **Use `parallel: 1` for a single-user setup. Each extra slot costs about 3.2 GB at 32k context.**  
    > **Diagnosing Local Agent Concurrency & RAM Limits:**  
    > In a standard agent loop, requests are strictly sequential: the agent sends a prompt, waits for the response, executes tools/verifications, and only then submits the next turn. A single slot handles this with zero queuing latency.  
    > Real concurrency only occurs when multiple requests are in-flight simultaneously:  
    > * Spawning parallel subagents or multi-agent swarms.  
    > * Multiple editor/terminal sessions hitting the gateway concurrently.  
    > * Background editor autocomplete or title generation firing mid-stream.  
    >  
    > *Verification Tip:* Watch the LM Studio server logs during active coding. If you never see a request arrive while another is actively generating, your workflow is single-stream and `parallel: 1` costs you nothing.  
    >  
    > On a 32 GB unified memory machine, multi-agent local inference at 48k context is mathematically impractical ($17.2\text{ GB weights} + 2 \times 4.8\text{ GB slots} \approx 27\text{ GB}$, starving macOS and your IDE). If you require parallel agents later, the options are:  
    > 1. **Lower context per slot:** $4 \times 16\text{k}$ context slots require only $\sim 6.4\text{ GB}$ of KV cache ($17.2 + 6.4 = 23.6\text{ GB}$, leaving ample headroom).  
    > 2. **Remote routing:** Route concurrent subagent queries to your dedicated speed node (`miniwin` RTX 5080) or Gemini cloud failover pools.  
  * **Keep Model in Memory:** Omit `--ttl` when loading via CLI so the model stays resident in memory indefinitely  
* The `lms` CLI binary is bundled inside `/Applications/LM Studio.app/Contents/Resources/app/.webpack/lms`:

```bash
export PATH="/Applications/LM Studio.app/Contents/Resources/app/.webpack:$PATH"
lms server start
lms ls
```

# **Install and Configure LiteLLM Proxy (with Multi-Pool Gemini Failover)**

LiteLLM sits on port `4000`, monitors local token streams for silent freezes, maps `gpt-4o` aliases to `vibe-fast`, and cascades across four Google AI Studio Free Tier pools (`gemini-3.8-flash` -> `3.7` -> `3.6` -> `3.5`, providing up to 80 free failover requests/day without a credit card).

* Install `uv` and `litellm[proxy]`, and add `~/.local/bin` to your shell `PATH`:

```bash
brew install uv
uv tool install 'litellm[proxy]'
uv tool update-shell
```

* Create `~/.config/litellm/config.yaml`:

```yaml
model_list:
  # Tier 1: Ultra-fast 14B on Windows RTX 5080 (auto-falls back to Mac if gaming or offline)
  - model_name: vibe-fast
    litellm_params:
      model: openai/qwen3-14b
      api_base: "http://miniwin:1234/v1"
      api_key: lm-studio
      stream_timeout: 15
      timeout: 45
      max_retries: 0
      max_input_tokens: 16384

  # Tier 2: Deep 30B MoE (3.3B active) on MacBook M2 Pro 32GB Unified Memory
  - model_name: vibe-deep
    litellm_params:
      model: openai/qwen3-coder-30b-a3b-instruct-mlx
      api_base: "http://127.0.0.1:1234/v1"
      api_key: lm-studio
      stream_timeout: 45
      timeout: 120
      max_retries: 1
      max_input_tokens: 32768

  # Cloud Safety Net 1: Gemini 3.8 Flash (Free Tier: 20 RPD per model pool)
  - model_name: cloud-gemini-flash
    litellm_params:
      model: gemini/gemini-3.8-flash
      api_key: os.environ/GEMINI_API_KEY
      timeout: 30
      max_retries: 0

  # Cloud Safety Net 2: Gemini 3.7 Flash (Backup Free Tier pool: 20 RPD)
  - model_name: cloud-gemini-flash-37
    litellm_params:
      model: gemini/gemini-3.7-flash
      api_key: os.environ/GEMINI_API_KEY
      timeout: 30
      max_retries: 0

  # Cloud Safety Net 3: Gemini 3.6 Flash (Backup Free Tier pool: 20 RPD)
  - model_name: cloud-gemini-flash-36
    litellm_params:
      model: gemini/gemini-3.6-flash
      api_key: os.environ/GEMINI_API_KEY
      timeout: 30
      max_retries: 0

  # Cloud Safety Net 4: Gemini 3.5 Flash (Backup Free Tier pool: 20 RPD)
  - model_name: cloud-gemini-flash-35
    litellm_params:
      model: gemini/gemini-3.5-flash
      api_key: os.environ/GEMINI_API_KEY
      timeout: 30
      max_retries: 0

  # Cloud Safety Net 5: Gemini 4 Argon (Paid Tier / automatically cascades to Free Tier Flash pools)
  - model_name: cloud-gemini-argon
    litellm_params:
      model: gemini/gemini-4-argon
      api_key: os.environ/GEMINI_API_KEY
      timeout: 30
      max_retries: 0

  # Local Embeddings: Nomic Embed Text v1.5 (84MB in LM Studio)
  - model_name: vibe-embed
    litellm_params:
      model: openai/text-embedding-nomic-embed-text-v1.5
      api_base: "http://127.0.0.1:1234/v1"
      api_key: lm-studio

general_settings:
  master_key: litellm-local
  database_url: "postgresql://nasroht@127.0.0.1:5432/litellm"
  dangerously_permit_weak_or_unset_master_key: true
  disable_prisma_schema_update: true
  public_routes: ["/health", "/health/readiness", "/health/liveliness"]

litellm_settings:
  request_timeout: 120
  enable_pre_call_checks: false
  max_budget: 15.0
  budget_duration: 30d
  success_callback: ["spend_logs"]
  failure_callback: ["spend_logs"]

router_settings:
  allowed_fails: 1
  cooldown_time: 60
  model_group_alias:
    gpt-4o: vibe-fast
    gpt-4o-mini: vibe-fast
  fallbacks:
    - vibe-fast: ["vibe-deep", "cloud-gemini-flash", "cloud-gemini-flash-37", "cloud-gemini-flash-36", "cloud-gemini-flash-35"]
    - vibe-deep: ["cloud-gemini-flash", "cloud-gemini-flash-37", "cloud-gemini-flash-36", "cloud-gemini-flash-35"]
    - cloud-gemini-argon: ["cloud-gemini-flash", "cloud-gemini-flash-37", "cloud-gemini-flash-36", "cloud-gemini-flash-35"]
    - cloud-gemini-flash: ["cloud-gemini-flash-37", "cloud-gemini-flash-36", "cloud-gemini-flash-35"]
    - cloud-gemini-flash-37: ["cloud-gemini-flash-36", "cloud-gemini-flash-35"]
    - cloud-gemini-flash-36: ["cloud-gemini-flash-35"]
  context_window_fallbacks:
    - vibe-fast: ["vibe-deep", "cloud-gemini-flash", "cloud-gemini-flash-37", "cloud-gemini-flash-36", "cloud-gemini-flash-35"]
    - vibe-deep: ["cloud-gemini-flash", "cloud-gemini-flash-37", "cloud-gemini-flash-36", "cloud-gemini-flash-35"]
```

* Store `GEMINI_API_KEY` securely in the macOS Keychain so zero API keys are hardcoded in scripts or configurations:

```bash
security add-generic-password -a "$USER" -s "GEMINI_API_KEY" -w "your-google-ai-studio-api-key"
```

# **Create the Zero-Touch macOS Startup Script and Login `LaunchAgent`**

Because Apple Silicon Metal/MLX acceleration requires an active user GUI session (`Aqua`), LM Studio and LiteLLM are supervised by a user `LaunchAgent` that starts automatically on login and restarts LiteLLM automatically if it ever exits.

* Create the startup script at `~/start-ai-gateway.sh` and make it executable (`chmod +x ~/start-ai-gateway.sh`):

```bash
#!/usr/bin/env bash

export PATH="$HOME/.local/bin:$HOME/.lmstudio/bin:$HOME/.cache/lm-studio/bin:/Applications/LM Studio.app/Contents/Resources/app/.webpack:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

# Wired limit is set automatically at boot by /Library/LaunchDaemons/com.vibesetup.iogpu-wired-limit.plist
# Only attempt sudo non-interactively if not already set to 28672
if [ "$(/usr/sbin/sysctl -n iogpu.wired_limit_mb 2>/dev/null)" != "28672" ]; then
    sudo -n /usr/sbin/sysctl iogpu.wired_limit_mb=28672 2>/dev/null || true
fi

# Load GEMINI_API_KEY securely from macOS Keychain (zero hardcoded secrets)
export GEMINI_API_KEY="$(security find-generic-password -a "$USER" -s "GEMINI_API_KEY" -w 2>/dev/null)"

# Ensure LM Studio server is running and the 30B MLX model is loaded with 32k context
lms server start
if ! lms ps 2>/dev/null | grep -q "qwen3-coder-30b-a3b-instruct-mlx"; then
    lms load qwen3-coder-30b-a3b-instruct-mlx --gpu max --context-length 32768 -y
fi
if ! lms ps 2>/dev/null | grep -q "text-embedding-nomic-embed-text-v1.5"; then
    lms load text-embedding-nomic-embed-text-v1.5 --gpu max -y
fi

# Bind LiteLLM strictly to Tailscale mesh interface (zero public exposure)
TS_IP="$(/Applications/Tailscale.app/Contents/MacOS/Tailscale ip -4 2>/dev/null || tailscale ip -4 2>/dev/null || echo "100.105.134.125")"
exec caffeinate -s /Users/nasroht/.local/bin/litellm --config /Users/nasroht/.config/litellm/config.yaml --host "$TS_IP" --port 4000
```

* Create the `LaunchAgent` plist at `~/Library/LaunchAgents/com.vibesetup.ai-gateway.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.vibesetup.ai-gateway</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>/Users/nasroht/start-ai-gateway.sh</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ThrottleInterval</key>
    <integer>10</integer>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>StandardOutPath</key>
    <string>/Users/nasroht/.local/state/ai-gateway.log</string>
    <key>StandardErrorPath</key>
    <string>/Users/nasroht/.local/state/ai-gateway.err.log</string>
</dict>
</plist>
```

* Enable and start the `LaunchAgent`:

```bash
mkdir -p ~/.local/state ~/Library/LaunchAgents
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.vibesetup.ai-gateway.plist
```

# **Configure VS Code, Language Verifiers, and Modern Terminal (Ghostty + Starship + `mods` + `aichat`)**

* Install **Xcode** command line tools, **OpenCode**, **`gitleaks`**, local language verifiers (`swiftlint`, `go`, `luacheck`), and **Visual Studio Code** with extensions (`Continue`, `Roo Code`, `Swift`, `Go`, `Lua`):

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
brew install opencode gitleaks swiftlint go luacheck
brew install --cask visual-studio-code
code --install-extension Continue.continue \
     --install-extension RooVeterinaryInc.roo-cline \
     --install-extension swiftlang.swift-vscode \
     --install-extension golang.go \
     --install-extension sumneko.lua
```

* Activate machine-wide **Git Secret Protection & Local AI Commit Generator (`gitleaks` + `vibe-fast`)** so every current and future repository automatically blocks leaked credentials and writes Conventional Commit messages using your local RTX 5080 speed node at zero cost:

```bash
mkdir -p ~/.config/git/hooks
cp ~/Projects/vibesetup/templates/git/ignore ~/.config/git/ignore
cp ~/Projects/vibesetup/templates/git/hooks/pre-commit ~/.config/git/hooks/pre-commit
cp ~/Projects/vibesetup/templates/git/hooks/pre-push ~/.config/git/hooks/pre-push
cp ~/Projects/vibesetup/templates/git/hooks/prepare-commit-msg ~/.config/git/hooks/prepare-commit-msg
cp ~/Projects/vibesetup/templates/git/hooks/prepare-commit-msg.py ~/.config/git/hooks/prepare-commit-msg.py
chmod +x ~/.config/git/hooks/pre-commit ~/.config/git/hooks/pre-push ~/.config/git/hooks/prepare-commit-msg ~/.config/git/hooks/prepare-commit-msg.py
git config --global core.hooksPath ~/.config/git/hooks
git config --global core.excludesFile ~/.config/git/ignore
git config --global alias.vibe-commit 'commit -m "ai"'
```

> [!TIP]
> **Using Local AI Commits (`vibe-fast`):**
> * **Instant Commit:** Run `git commit -m "ai"` (or shortcut `git vibe-commit`). It reads your staged diff, queries `vibe-fast` (Qwen 2.5 Coder 14B) in <1.5s, and commits immediately without opening an editor.
> * **Interactive Review:** Run `git commit` without `-m`. The editor opens pre-filled with the model's Conventional Commit message ready for review or edit.
> * **Manual Commits:** Any custom message like `git commit -m "fix: explicit msg"` bypasses the AI generator and is preserved verbatim.
> * **Offline Resilience:** If local models or the gateway are offline, the hook fails gracefully and falls back to standard git behavior without interrupting your workflow.

* Configure **Continue** (`~/.continue/config.yaml`) and **OpenCode** (`~/.config/opencode/opencode.json`) to point to `http://100.105.134.125:4000/v1` (or `http://mac-llm:4000/v1`) with `vibe-deep`, `vibe-fast`, and `cloud-gemini-flash`.
* Install **Ghostty**, **JetBrainsMono Nerd Font**, **Starship**, **`eza`**, **`mods`**, **`aichat`**, and Zsh plugins:

```bash
brew install --cask ghostty font-jetbrains-mono-nerd-font
brew install mods aichat starship eza zsh-autosuggestions zsh-syntax-highlighting
```

* Configure **Ghostty** (`~/.config/ghostty/config`) with `Opt + Space` global drop-down terminal hotkey (grant **Ghostty** permission under **System Settings -> Privacy & Security -> Accessibility**, and auto-start Ghostty in the background at login via `~/Library/LaunchAgents/com.vibesetup.ghostty.plist`):

```ini
background-opacity = 0.85
background-blur = true
theme = Catppuccin Mocha
window-decoration = true
macos-titlebar-style = transparent
font-family = JetBrainsMono Nerd Font
font-size = 14
keybind = global:alt+space=toggle_quick_terminal
```

* Configure **`mods`** (`~/.config/mods/mods.yml` symlinked to `~/Library/Application Support/mods/mods.yml`):

```yaml
default-model: vibe-fast
apis:
  litellm:
    base-url: http://mac-llm:4000/v1
    api-key: litellm-local
    models:
      vibe-fast:
        aliases: ["fast", "gpt-4o"]
        max-input-chars: 65000
      vibe-deep:
        aliases: ["deep"]
        max-input-chars: 120000
      cloud-gemini-flash:
        aliases: ["cloud", "gemini"]
        max-input-chars: 200000
```

* Configure **`aichat`** (`~/.config/aichat/config.yaml` symlinked to `~/Library/Application Support/aichat/config.yaml`):

```yaml
model: litellm:vibe-fast
clients:
  - type: openai-compatible
    name: litellm
    api_base: http://mac-llm:4000/v1
    api_key: litellm-local
    models:
      - name: vibe-fast
        max_input_tokens: 16384
      - name: vibe-deep
        max_input_tokens: 32768
      - name: cloud-gemini-flash
        max_input_tokens: 128000
```

* Generate the **Starship** Catppuccin Powerline preset and configure `~/.zshrc`:

```bash
starship preset catppuccin-powerline -o ~/.config/starship.toml
```

```zsh
# Starship Prompt
eval "$(starship init zsh)"

# Zsh Enhancements
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

# Modern ls alias (eza)
alias ll="eza --long --header --group --git --icons"
```

# **Configure macOS Native Spaces + Automatic Tiling (`Amethyst`)**

Instead of AeroSpace (which breaks native macOS trackpad gestures), use **Amethyst** layered directly on top of **native macOS Spaces**:

* Install **Amethyst**, copy [`templates/amethyst.yml`](templates/amethyst.yml) to `~/.amethyst.yml`, and lock macOS Spaces so Mission Control never reorders your virtual desktops:

```bash
brew install --cask amethyst
cp ~/Projects/vibesetup/templates/amethyst.yml ~/.amethyst.yml
defaults write com.apple.dock mru-spaces -bool false && killall Dock
open -a Amethyst
```

* Grant **Amethyst** permission under **System Settings -> Privacy & Security -> Accessibility**.
* **How it works:**
  * **1 Window on a Space:** Automatically **maximized** (`smart-window-margins: true` removes margins when only 1 window is open).
  * **2+ Windows on a Space:** Automatically **divided 50/50** (and further split as more windows open, with a `6px` gap).
  * **Remember Which Virtual Desktop Apps Open On:** Switch to the desired native Space, **right-click the app icon in the Dock -> Options -> Assign To -> This Desktop**.

# **Match macOS Keyboard Timing & Typing Behavior to Windows 11**

To prevent "ghost typing", lag, or accidental character repetition when switching between your Windows 11 desktop and your MacBook Pro keyboard:

* Run the automated macOS keyboard configuration script ([`templates/configure-macos-keyboard.sh`](templates/configure-macos-keyboard.sh)):

```bash
chmod +x templates/configure-macos-keyboard.sh
./templates/configure-macos-keyboard.sh
```

* **What it configures:**
  * **Delay Until Repeat (`InitialKeyRepeat = 33`):** macOS measures repeat delay in 15ms ticks. Setting `33` yields **~495ms**, mathematically matching Windows 11 default (`KeyboardDelay = 1`, 500ms). This eliminates hair-trigger key repeats when typing at normal, conversational, or thoughtful speeds.
  * **Repeat Speed (`KeyRepeat = 2`):** Sets key repetition interval to **30ms** (~33 characters/sec), matching the fastest Windows 11 repeat rate (`KeyboardSpeed = 31`, ~30 chars/sec).
  * **Native Key Repeat on Hold (`ApplePressAndHoldEnabled = false`):** Eliminates the iOS-style accent popup bubble (`é, è, ê`) so holding down a key repeats directly and smoothly like Windows.
  * **Disable Intrusive Text Substitutions:** Turns off automatic period substitution (`double-space to .`), autocorrect, and auto-capitalization so code and terminal commands are never silently altered.
  * **Full Keyboard Access (`AppleKeyboardUIMode = 2`):** Enables Windows-style `Tab` key navigation across all buttons in modal dialogs and alerts.
* **Important Note:** You must **log out and log back in** (or restart your Mac) for active applications to pick up the new key repeat speed.

# **macOS Sovereign Mesh CLI Tools (`vibe-img`, `vibe-search`, `vibe-sync`, `cheatsheet`)**

Your MacBook Pro has full client-side access to all speed node and mesh capabilities via dedicated CLI binaries deployed to `~/.local/bin/`:

* **`vibe-img` (Cross-Device Diffusion & Super-Resolution via RTX 5080):**
  Dispatches image generation tasks from your Mac terminal to the Windows RTX 5080 speed node over Tailscale SSH (`~/.local/bin/vibe-img`). It base64-encodes PowerShell commands to guarantee zero quoting bugs, handles local-to-remote image uploads for edits, streams execution logs in real time, and automatically downloads the resulting asset via `scp` directly into your **active Mac working directory**:
  ```bash
  # 1. 16:9 Wallpaper + Real-ESRGAN x4 Neural Upscaling to 6K/8K:
  vibe-img wallpaper -Prompt "cyberpunk neon skyscrapers in rain at dusk"

  # 2. 1024x1024 App Icon with rembg AI Background Removal & Multi-Res .ico:
  vibe-img icon -Prompt "shield gaming badge neon crest" -Output badge

  # 3. Custom Aspect Ratio Generation (1:1, 16:9, 9:16, 4:3, 21:9):
  vibe-img generate -Prompt "retro synthwave sunset grid" -Aspect 16:9

  # 4. Image-to-Image Condition Editing (Auto-uploads photo.png to RTX 5080):
  vibe-img edit -Input photo.png -Prompt "add cyberpunk neon visor and wet reflections"
  ```
  *(Triggers a native macOS notification chime (`Glass.aiff`) upon completion).*

* **`vibe-search` (CLI Live Grounded Web Research):**
  Performs real-time web research from your Mac terminal using the Tavily Search API (`~/.local/bin/vibe-search`). Loads `TAVILY_API_KEY` securely from macOS Keychain or `~/.config/vibesetup/secrets.env`:
  ```bash
  vibe-search "Swift 6 strict concurrency migration guide"
  ```
  Outputs an executive research summary followed by ranked sources, URLs, and contextual code snippets.

* **`vibe-sync` (Full-Mesh Configuration Synchronization):**
  Renders all templates and updates local macOS configs, then connects to the Windows speed node (`ssh win`) to trigger automated `git pull` and config compilation:
  ```bash
  vibe-sync
  # Or deploy locally only without syncing remote nodes:
  vibe-sync --local-only
  ```

* **Cheatsheet CLI & Raycast Integration:**
  * Run `cheatsheet` in terminal to display an interactive Catppuccin Mocha dashboard.
  * Access the floating cheatsheet HUD via Raycast (`~/.config/raycast/commands/cheatsheet.sh`) or open `~/.local/share/vibesetup/cheatsheet.html` in any browser.

# **Part Two: Windows Setup (The Speed Node & Gaming Rig)**

Your Windows machine serves as your primary desktop workspace and high refresh rate gaming station. When you are coding, its RTX 5080 (16GB VRAM) powers `vibe-fast` at over 60 tokens per second with full 16,384 context length resident in dedicated GDDR7 memory. When you launch a game, it automatically frees 100% of your VRAM and lets the MacBook take over silently.

# **Configure Tailscale on Windows**

* Install **Tailscale** for Windows and sign in to your account.  
* In the Tailscale admin console, rename your Windows PC to `miniwin`.  
* Open PowerShell and verify connectivity to your MacBook gateway on port `4000` (`http://mac-llm:4000/health`).
* **Enable Tailscale SSH on Windows (Administrator PowerShell):**
  Allows you to SSH directly into your Windows desktop from your MacBook Pro or iPhone without configuring OpenSSH server:

```powershell
tailscale set --ssh
```
  *(Once enabled, connect from your Mac anytime via `ssh <user>@miniwin`).*

# **Install LM Studio (CUDA Engine) on Windows**

* Download and install **LM Studio** for Windows.  
* Search for and download **`qwen/qwen3-14b@q4_k_m`** (9.00 GB on disk, 8.38 GiB weights in VRAM).
  * **Why Q5_K_M instead of Q6_K:** On a 16GB GPU, Windows DWM and background applications occupy ~1.4 GB. A 16k context KV cache requires ~3.1 GB. Loading a `Q6_K` model (12.12 GB) exceeds the 16.3 GB physical capacity, prompting the NVIDIA driver to quietly spill memory into system RAM over PCIe (crawling generation at 14.7 tok/s). `Q5_K_M` (9.79 GB) fits 100% into dedicated GDDR7 VRAM alongside the full 16,384 context with over 1.4 GB of free headroom, executing at **61.3 tok/s** (4.16× faster!).
* In the LM Studio **Developer / Local Server** tab:  
  * Enable **Serve on Local Network** so your MacBook's LiteLLM router can reach `miniwin:1234/v1` over Tailscale.  
  * Set port to `1234` and GPU offload to maximum.  
* Open Windows Defender Firewall and allow inbound connections on TCP port `1234` from the Tailscale subnet (`100.64.0.0/10`).
* **Configure NVIDIA Driver (Prevent Silent PCIe Sysmem Spills):**
  Open the **NVIDIA App** (or classic NVIDIA Control Panel) → **Graphics** tab → **Global Settings** (or select **LM Studio**) → set **CUDA - Sysmem Fallback Policy** to **`Prefer No Sysmem Fallback`**. This prevents the driver from slowly degrading throughput to system RAM if VRAM ever runs out, triggering clean and immediate failover to the MacBook gateway via LiteLLM.

# **Set Up the Automatic Gaming VRAM Guard Script**

To prevent LM Studio from using RTX 5080 VRAM when you launch *World of Warcraft* from `D:\World of Warcraft\` or any Steam game, and to ensure the GPU actually has enough free VRAM before loading a model, create a background PowerShell watcher. It checks Steam's active registry key, monitors `D:\World of Warcraft\`, queries real time free VRAM via `nvidia-smi`, and completely stops the local LM Studio HTTP server while gaming so LiteLLM fails over to your MacBook Pro in 2 milliseconds (preventing LM Studio from JIT reloading the model if you tweak a Lua addon while WoW is open).

* Save the following script as `C:\Scripts\vram-guard.ps1`:

```sh
# Single-instance mutex so boot tasks and login tasks never duplicate the watcher
$mutexName = "Global\VibeSetupVRAMGuardMutex"
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, $mutexName, [ref]$createdNew)
if (-not $createdNew) {
    Write-Host "vram-guard.ps1 is already running. Exiting duplicate instance."
    exit 0
}

# Resolve user paths reliably even when launched at system boot before interactive login
$TargetUserHome = if ($env:USERNAME -eq "SYSTEM" -or -not (Test-Path "$HOME\.lmstudio")) { "C:\Users\nasroht" } else { $HOME }
$TargetLocalAppData = "$TargetUserHome\AppData\Local"
$env:USERPROFILE = $TargetUserHome
$env:HOME = $TargetUserHome
$env:LOCALAPPDATA = $TargetLocalAppData
$env:PATH = "$TargetUserHome\.lmstudio\bin;$TargetLocalAppData\Programs\LM Studio\resources\app\.webpack;$env:PATH"

# Thresholds for RTX 5080 (16,384 MB Total VRAM)
# Qwen 14B Q5_K_M (10.51 GB disk / 9.79 GiB VRAM) + 16k context takes ~12,900 MB (~14,577 MB total with Windows DWM, leaving ~1,400 MB pure GDDR7 free).
# Require at least 11,000 MB of FREE VRAM before loading the model from an unloaded state.
$RequiredFreeVRAM_MB = 11000
$ModelKey = "qwen/qwen3-14b"
$ModelIdentifier = "qwen3-14b"
$WoWInstallPath = "D:\World of Warcraft\"
$ServerActive = [bool]((& lms ps 2>$null) -match $ModelIdentifier)

function Test-GameOrVramBusy {
    # Check if World of Warcraft is running from D:\World of Warcraft\ (or by process name)
    $wowProc = Get-Process -Name @("Wow", "WowClassic", "WowT", "WowB") -ErrorAction SilentlyContinue
    if ($wowProc) {
        return "World of Warcraft Active ($($wowProc[0].Name))"
    }

    # Check if ANY Steam game is running via Steam's official Registry key
    $steamReg = Get-ItemProperty -Path "HKCU:\Software\Valve\Steam" -Name "RunningAppID" -ErrorAction SilentlyContinue
    if ($steamReg -and $steamReg.RunningAppID -gt 0) {
        return "Steam Game Active (AppID: $($steamReg.RunningAppID))"
    }

    # Check if any running executable is launched from D:\World of Warcraft\, Steamapps, or Epic Games
    $gamePathProc = Get-Process | Where-Object {
        $_.Path -and (
            $_.Path.StartsWith($WoWInstallPath, [System.StringComparison]::OrdinalIgnoreCase) -or
            $_.Path -match "steamapps\\common|Epic Games"
        ) -and $_.Name -notmatch "Steam|EpicGamesLauncher|Battle\.net|CrashReport|WowVoiceProxy"
    }
    if ($gamePathProc) {
        return "Game Path Detected ($($gamePathProc[0].Path))"
    }

    return $null
}

function Get-FreeVRAM {
    # Queries RTX 5080 free VRAM in megabytes via nvidia-smi
    $freeMb = & nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>$null
    return [int]($freeMb.Trim())
}

Write-Host "Starting RTX 5080 Smart VRAM & Game Guard (Model already active: $ServerActive)..."

while ($true) {
    $busyReason = Test-GameOrVramBusy
    $freeVram = Get-FreeVRAM

    if ($busyReason) {
        if ($ServerActive) {
            Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] $busyReason -> Stopping LM Studio Server & freeing 100% VRAM. Routing to MacBook..."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }
    } else {
        # No game is running. Check if the RTX 5080 has enough free VRAM
        if (-not $ServerActive) {
            if ($freeVram -ge $RequiredFreeVRAM_MB) {
                Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] GPU Free ($freeVram MB available). Starting LM Studio Server & loading 14B Q5_K_M (16k context)..."
                lms server start --port 1234 --bind 0.0.0.0 2>$null
                lms load $ModelKey --identifier $ModelIdentifier --gpu max --context-length 16384 --parallel 1 -y 2>$null
                $ServerActive = $true
            } else {
                Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] Waiting for VRAM: Only $freeVram MB free (need $RequiredFreeVRAM_MB MB). Staying on MacBook..."
            }
        } elseif ($ServerActive -and $freeVram -lt 100) {
            # Safety valve: If free VRAM drops below 100MB while loaded, evict immediately
            Write-Host "[$((Get-Date).ToString('HH:mm:ss'))] VRAM pressure detected ($freeVram MB free). Unloading LLM to protect system stability..."
            lms unload --all 2>$null
            lms server stop 2>$null
            $ServerActive = $false
        }
    }

    Start-Sleep -Seconds 5
}
```

* Register a **Windows Scheduled Task (`VibeSetup-VRAMGuard-Boot`)** in an Administrator PowerShell so `C:\Scripts\vram-guard.ps1` and the headless LM Studio server start automatically at **Windows boot** (even before interactive login) and at user logon:

```powershell
$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File `"C:\Scripts\vram-guard.ps1`""
$triggerBoot = New-ScheduledTaskTrigger -AtStartup
$triggerBoot.Delay = "PT15S"
$triggerLogon = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType S4U -RunLevel Highest
Register-ScheduledTask -TaskName "VibeSetup-VRAMGuard-Boot" -Action $action -Trigger @($triggerBoot, $triggerLogon) -Settings $settings -Principal $principal -Force
```

* Because the script runs `lms server stop` (not just `lms unload`), port `1234` closes completely whenever you are in `D:\World of Warcraft\` or a Steam game. If you alt tab out of a raid or dungeon to edit a Lua addon with `vibe-fast`, LiteLLM on your MacBook gets an instant `Connection Refused` in 2ms and routes the request to your MacBook's M2 Pro without touching your RTX 5080 VRAM.

# **Standby LiteLLM Gateway Redundancy on Windows (`miniwin`)**

To guarantee zero downtime if `mac-llm` reboots or undergoes maintenance, configure a mirror standby LiteLLM proxy on Windows:

* **Configuration (`templates/litellm-config-miniwin.yaml`):** Routes `vibe-fast` locally (`http://127.0.0.1:1234/v1`) and forwards `vibe-deep` to `mac-llm` over Tailscale, backed by the identical multi-pool Gemini cloud safety net.
* **Secure Secret Storage (Windows Credential Manager / DPAPI):**
  Matching the macOS Keychain architecture, secrets are stored in **Windows Credential Manager** (encrypted with Windows DPAPI under your user account) or `Microsoft.PowerShell.SecretManagement`—never as plaintext environment variables in the Windows Registry:
  ```powershell
  # Option A: Interactive prompt (hidden input, no secret in PowerShell history)
  .\templates\manage-secrets.ps1 -Set GEMINI_API_KEY

  # Option B: Built-in Windows cmdkey CLI
  cmdkey /generic:GEMINI_API_KEY /user:$env:USERNAME /pass:your-google-ai-studio-key
  ```
* **Launch Script (`templates/start-ai-gateway.ps1`):**
  Loads `GEMINI_API_KEY` directly from Windows Credential Manager into ephemeral process memory, automatically purges any legacy plaintext `GEMINI_API_KEY` registry entries, binds to your Tailscale IP, and starts the standby proxy:
  ```powershell
  .\templates\start-ai-gateway.ps1
  ```
* **Client Redundancy:** In `opencode.json` and `continue-config.yaml`, add `http://miniwin:4000/v1` as standby fallback.

# **Open WebUI: Private Multi-Device Web AI Workspace (Port 8080)**

For day-to-day conversational coding, document synthesis, and multi-modal exploration across desktop browsers, iPads, and iPhones, **Open WebUI** is deployed on the Windows speed node as a zero-touch, persistent background service:

* **Central Mesh Access:** Reachable from any browser on your Tailscale mesh at `http://miniwin:8080` (or `http://localhost:8080`).
* **Zero-Touch Machine Boot Service (`VibeSetup-OpenWebUI-Boot`):**
  Registered as a Windows Scheduled Task executing under the `SYSTEM` service account at system startup (`templates/register-open-webui-task.ps1`):
  * Runner script: `C:\Scripts\run-open-webui.ps1`
  * Python virtual environment: `D:\AI-Models\open-webui-env\Scripts\open-webui.exe`
  * Persistent database & assets: `D:\AI-Models\open-webui-data`
  * Secret key persistence: Stored in `D:\AI-Models\open-webui-data\webui_secret_key.txt` so browser sessions and configurations survive reboots.
* **Declarative Configuration & Mesh Integration:**
  * **Zero-Friction Authentication:** `WEBUI_AUTH = "False"` gives instant access across your private Tailnet without login screens.
  * **Bypasses Ollama:** `ENABLE_OLLAMA_API = "False"` ensures zero resource conflicts with LM Studio.
  * **LiteLLM Gateway Backend:** `OPENAI_API_BASE_URL = "http://mac-llm:4000/v1"` with `OPENAI_API_KEY = "litellm-local"` routes turns through `vibe-fast`, `vibe-deep`, and Gemini cloud parachutes.
  * **Live Grounded Web Search RAG (Tavily):**
    `ENABLE_RAG_WEB_SEARCH = "True"` with `RAG_WEB_SEARCH_ENGINE = "tavily"` dynamically retrieves real-time documentation and facts, automatically reading `TAVILY_API_KEY` from `~/.config/vibesetup/secrets.env`.
  * **Local FLUX.2 Klein Image Generation:**
    `ENABLE_IMAGE_GENERATION = "True"` pointed to `http://localhost:8801/v1` enables one-click image synthesis directly inside the chat interface using your local RTX 5080.
* **Interactive Chat Action Buttons (`templates/openwebui-action-*.py`):**
  Custom Open WebUI Actions allow one-click terminal execution directly from assistant responses:
  * **Run on Windows (`templates/openwebui-action-run-windows.py`):** Parses PowerShell or CMD code blocks from chat turns, executes them locally on `miniwin`, and renders the output directly into the conversation.
  * **Run on Mac (`templates/openwebui-action-run-mac.py`):** Parses bash/zsh blocks and executes them on the MacBook Pro (`mac-llm`) gateway over Tailscale SSH (`ssh mac "<command>"`).
  * **Built-in Command Guardrails:** Both actions inspect commands before execution, rejecting destructive patterns (root filesystem deletion, drive formatting, fork bombs, or unauthorized private key reads).
  * **Automated Action Seeding:** Run `python scripts/register_openwebui_actions.py` to automatically register and activate both action buttons directly inside Open WebUI's database (`webui.db`).
* **Service Management Commands:**
  ```powershell
  # Register machine boot task (Administrator PowerShell):
  powershell -ExecutionPolicy Bypass -File templates/register-open-webui-task.ps1

  # Stop running Open WebUI background process:
  .\templates\start-open-webui.ps1 -Stop

  # Start decoupled in background:
  .\templates\start-open-webui.ps1

  # Create a user logon startup shortcut:
  .\templates\start-open-webui.ps1 -AutoStart
  ```

# **Unified FLUX.2 Klein Imaging Suite (`vibe-img` CLI & `vibe-server` Port 8800)**

### Image API perimeter (Phase 3A, repository change pending deployment)

The supervised/bare server defaults to **8801**; the standalone launcher retains
**8800** as its default. GPU-guard recovery explicitly requests **8801**.
The server binds separate sockets on `127.0.0.1` and the IPv4 address
returned by `tailscale ip -4`. It never falls back to a wildcard or LAN address.
Startup fails if Tailscale discovery or either bind fails; the existing supervisor
retries. No Windows Firewall or shared Python application rules are changed.
Tailscale address changes require an approved image-service restart. IPv6 image
listeners are not added; localhost clients can use IPv4.

Deployment uses `C:\Scripts\vibe-image.maintenance` to prevent image starts, including
old in-memory guard recovery after the canonical Python file is replaced. The GPU
guard must remain running: do not stop/restart it as part of this maintenance.
`start-vibe-server.ps1 -Stop` requires the gate and selects only exact image Python
or supervisor script invocations, rechecking process identity before termination.
Failure recovery keeps the gate set and the secure Python file installed; never
automatically restore or start the old wildcard server. See `CODEX_REPORT.md`.

Clients: Open WebUI uses `localhost:8801/v1`; FLUX Studio uses
`127.0.0.1:8801/v1`. Browser/mobile/API users must use `miniwin` resolved to its
Tailscale address (or the explicit tailnet IP) and the service's actual port.
Windows `vibe-img`/`vibe-image` execute the runner directly; the Mac `vibe-img`
client uses SSH/SCP through `win`, not the image HTTP API. Their transport is unchanged.
Externally configured Antigravity/mobile clients are not inventoried in this repo.

Offline checks (no real generation):

```pwsh
python -B -m unittest discover -s tests/security -p 'test_*.py' -v
pwsh -NoProfile -File tests/security/Test-ImageLauncher.ps1
```

After a separately approved deployment, check Windows loopback and Tailscale:

```pwsh
python -B scripts/check_image_perimeter.py --allowed-url http://127.0.0.1:8801 --allowed-url http://100.96.121.73:8801 --control-url http://127.0.0.1:8080/health --require-check loopback --require-check tailscale --require-check control
```

From the Mac, using the verifier from a separately approved transfer of this file:

```sh
python3 -B check_image_perimeter.py --allowed-url http://100.96.121.73:8801 --blocked-host 192.168.86.31 --port 8801 --control-url http://100.96.121.73:8080/health --require-check tailscale --require-check lan --require-check control
```

The verifier only reads `/health` and attempts TCP connections; it never generates
images. Repeat `--control-url` with existing unrelated services' read-only HTTP-200
health URLs before and after deployment. Run LAN rejection from an independent LAN
host too. Offline tests do not establish production Tailscale/LAN/GPU behavior.
See `CODEX_REPORT.md` for the exact staged deployment, rollback and identity limits.


Rather than running heavy web UIs (ComfyUI, Automatic1111) that hold VRAM hostage 24/7, image generation is unified under **`vibe-img`** and **`vibe-server`** with automated VRAM preemption:

* **Architecture & VRAM Preemption (`vibe-image.ps1`):**
  When diffusion is requested, the preemption pipeline gracefully evicts Qwen 14B from LM Studio, dedicating 100% of the RTX 5080's 16GB GDDR7 to `FLUX.2 Klein` (4B FP8) and tiled Real-ESRGAN super-resolution. A 60-second recovery timer automatically reloads Qwen 14B once imaging completes.
* **Background HTTP & OpenAI Image Gateway (`vibe-server.py` on Port 8800):**
  Starts at Windows boot via Scheduled Task `VibeSetup-VibeServer-Boot`:
  * **Mobile & Desktop Web UI:** Accessible at `http://miniwin:8800` (features responsive mobile layout, prompt presets, gallery, and live VRAM stats).
  * **OpenAI-Compatible Image Endpoint (`/v1/images/generations`):**
    Accepts standard OpenAI image generation requests with automatic 6K wallpaper detection from prompt keywords or model name, returning base64 images (`b64_json`). This powers Open WebUI's image generator and Antigravity plugins.
* **Unified 4-Mode CLI (`vibe-img`):**
  Available in PowerShell, CMD, or bash via Scoop shim (`vibe-img`):
  ```powershell
  # 1. 16:9 Wallpaper + Real-ESRGAN x4 Neural Upscaling to 6K/8K (7680x4288):
  vibe-img wallpaper -Prompt "cyberpunk neon skyscrapers in rain at dusk"

  # 2. 1024x1024 App Icon with rembg AI Background Removal & Multi-Res .ico:
  vibe-img icon -Prompt "shield gaming badge neon crest" -Output badge

  # 3. Custom Aspect Ratio Generation (1:1, 16:9, 9:16, 4:3, 21:9):
  vibe-img generate -Prompt "retro synthwave sunset grid" -Aspect 16:9 -Steps 4

  # 4. Image-to-Image Condition Editing:
  vibe-img edit -Input "photo.png" -Prompt "add cyberpunk neon visor and wet reflections"
  ```
  *(Generated assets automatically save to your current working directory).*

# **Tier 1c: Sovereign Video Generation Engine (ComfyUI + Wan 2.1)**

For local generative video workflows, **ComfyUI** paired with **Wan 2.1 (14B)** runs natively on Windows:

* **Automated Provisioning (`scripts/setup_video.ps1`):**
  Clones ComfyUI, configures the PyTorch CUDA 12.4 virtual environment, links shared models across `D:\AI-Models\`, and installs required video custom nodes (`ComfyUI-Manager`, `ComfyUI-WanVideoWrapper`, `ComfyUI-VideoHelperSuite`, `ComfyUI-Custom-Scripts`, `ComfyUI-StoryboardEditor`).
* **Model Weights:**
  Configured for `Wan2_1-I2V-14B-480P_fp8_e4m3fn.safetensors`, `umt5-xxl-enc-fp8_e4m3fn.safetensors`, and `Wan2_1_VAE_bf16.safetensors` via HuggingFace hub.
* **CLI Lifecycle Management (`comfyui` / `vibe-video`):**
  Managed on-demand through dedicated CLI commands:
  ```powershell
  comfyui                 # Start ComfyUI in the background on http://127.0.0.1:8188
  comfyui -Status         # Inspect process health and live VRAM availability
  comfyui -Foreground     # Launch with real-time console logging
  comfyui -Stop           # Stop any active ComfyUI instance and free VRAM
  ```

# **Windows Environment Strategy: Native PowerShell 7 vs. WSL2**

Use a **Native-First Hybrid Approach** on Windows so your RTX 5080 and system RAM stay dedicated to local LLMs and gaming:

* **Use Native Windows (PowerShell 7 + Scoop) for Go & World of Warcraft Lua Addons (`ForeverAlts`, `NasUI-Suite`, `cliwowaddons`, `cliwowstats`, `cliVoiceToClipboard`, `budget`):**
  * **Direct `D:\World of Warcraft\` I/O:** Reading or writing across `/mnt/c/` or `/mnt/d/` from WSL2 uses the 9P network file protocol, which slows down `git status`, `go test`, and file watchers by 10–20×. Native Windows accesses `D:\World of Warcraft\` at full NVMe speed.
  * **Zero VM RAM/VRAM Overhead:** WSL2 runs a Hyper-V Linux VM (`vmmemWSL`) that reserves 2–8 GB of RAM and initializes a virtual GPU (`dxgkrnl`) context on the RTX 5080. Running Go and Lua tools natively keeps 100% of your VRAM free for `Qwen3-14B` and World of Warcraft.
* **Use WSL2 (Ubuntu) *Only* for Ruby on Rails & Linux-Specific Projects:**
  * Store Ruby on Rails repositories inside the **WSL2 Linux filesystem** (`~/Projects`), never under `/mnt/c/`.
  * When finished working on Rails, run `wsl --shutdown` in PowerShell to immediately reclaim 100% of the VM's memory.

# **Configure Windows Terminal (Ghostty Equivalent: Catppuccin Mocha + 85% Acrylic Blur) for PowerShell & CMD**

Windows Terminal natively supports every feature from your macOS Ghostty config (`Catppuccin Mocha`, `85%` Acrylic blur, and `JetBrainsMono Nerd Font`) across **PowerShell 7, Windows PowerShell, CMD, and WSL2** simultaneously. Terminal is dedicated to **Desktop 3 (`Term`)**, accessible via native **`Ctrl + Win + Left/Right`** or **`Win + Tab`**.

* Install **PowerShell 7**, **Starship**, **`eza`**, **Clink** (for `cmd.exe`), **`mods`**, **`aichat`**, **`opencode`**, **`luacheck`**, and **`gitleaks`** via Winget and Scoop, and install **JetBrainsMono Nerd Font** globally (`-g`) so both modern Windows Terminal and classic Command Prompt GDI renderers have direct access to `C:\Windows\Fonts`:

```powershell
winget install --id Microsoft.PowerShell --source winget
scoop bucket add nerd-fonts
scoop install starship eza clink mods aichat opencode go luacheck gitleaks
# In an Administrator PowerShell:
scoop install -g JetBrainsMono-NF
```

* **Enable System-Wide Unicode UTF-8 (Reboot required):**
  Open Region Administrative Settings (`intl.cpl`), click **Change system locale...**, tick **"Beta: Use Unicode UTF-8 for worldwide language support"**, and reboot. This permanently sets Windows Active Code Page (`ACP = 65001` and `OEMCP = 65001`) across all Win32 applications, PowerShell, and Command Prompt.

* Apply the Ghostty-matching **Windows Terminal `settings.json`** ([`templates/windows-terminal-settings.json`](templates/windows-terminal-settings.json)) so all shells (PowerShell & CMD) inherit Catppuccin Mocha + 85% Acrylic blur. The profile uses dynamic `"commandline": "pwsh.exe"` from PATH (resolving correctly whether installed via Winget MSIX into `WindowsApps` or MSI into `Program Files`, preventing `0x80070002` errors):

```powershell
Copy-Item ".\templates\windows-terminal-settings.json" "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json" -Force
```

* Copy the pristine UTF-8 **Starship** Catppuccin Powerline preset ([`templates/starship.toml`](templates/starship.toml)) to `~/.config/starship.toml` and `$env:APPDATA\starship.toml` (do not run `starship preset -o` directly in Windows PowerShell, as console redirection transcodes Unicode Nerd Font glyphs into ANSI text):

```powershell
New-Item -ItemType Directory -Force -Path "$HOME\.config" | Out-Null
Copy-Item ".\templates\starship.toml" "$HOME\.config\starship.toml" -Force
Copy-Item ".\templates\starship.toml" "$env:APPDATA\starship.toml" -Force
```

* Configure **PowerShell 7 (`$PROFILE`)** with Starship, `PSReadLine` fish-style inline autosuggestions, Catppuccin syntax highlighting, and the `ll` (`eza`) alias using [`templates/Microsoft.PowerShell_profile.ps1`](templates/Microsoft.PowerShell_profile.ps1):

```powershell
New-Item -ItemType Directory -Force -Path (Split-Path $PROFILE) | Out-Null
Copy-Item ".\templates\Microsoft.PowerShell_profile.ps1" $PROFILE -Force
```

* Configure **Windows CMD (`cmd.exe`)** via **Clink** so classic CMD also gets Starship, bash/zsh-style Readline, and history autosuggestions using [`templates/clink-starship.lua`](templates/clink-starship.lua):

```powershell
New-Item -ItemType Directory -Force -Path "$env:LOCALAPPDATA\clink" | Out-Null
Copy-Item ".\templates\clink-starship.lua" "$env:LOCALAPPDATA\clink\starship.lua" -Force
clink autorun install
```

# **Native Windows 11 Virtual Desktops & Multitasking Isolation**

Windows 11 features native Virtual Desktops built-in. By isolating Alt+Tab and the Taskbar to the active workspace, each virtual desktop remains clean and dedicated:

* **Step 1: Isolate Alt+Tab & Taskbar to the Active Desktop:**
  Run in PowerShell (or configure in **Settings -> System -> Multitasking -> Desktops**):

```powershell
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "VirtualDesktopAltTabFilter" -Value 1 -Type DWord -Force
Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "VirtualDesktopTaskbarFilter" -Value 1 -Type DWord -Force
Set-ItemProperty -Path "HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" -Name "RestartApps" -Value 1 -Type DWord -Force
Stop-Process -Name explorer -Force
```

* **Step 2: Native Virtual Desktop Navigation:**
  Use Windows 11's native zero-conflict hotkeys:
  * `Ctrl + Win + Left` / `Right`: Switch between Virtual Desktops.
  * `Win + Tab`: Open Task View to manage and drag windows across desktops.

* **Lock Norwegian Keyboard & Disable Sticky Keys:**
  Run [`templates/fix-keyboard-and-accessibility.ps1`](templates/fix-keyboard-and-accessibility.ps1) to permanently lock the keyboard to Norwegian (`nb`), remove US layout flips, disable language hotkeys (`Left Alt + Shift`, `Ctrl + Shift`, `Win + Space`), and permanently turn off Sticky Keys (5x Shift), Filter Keys (8s Shift), and Toggle Keys (5s NumLock):

```powershell
powershell -ExecutionPolicy Bypass -File .\templates\fix-keyboard-and-accessibility.ps1
```


# **Configure Your Coding Tools & Global Secret Protection on Windows (and Linux)**

Deploy and synchronize your sovereign developer stack across Windows, matching your macOS environment:

* **VS Code & Extensions (Continue, Go, Lua):**
  Ensure extensions are installed in your VS Code environment:
```powershell
code --install-extension Continue.continue
code --install-extension golang.go
code --install-extension sumneko.lua
```

* **Deploy Client Configurations via Infrastructure as Code:**
  Run the config renderer with `--deploy` to dynamically render and deploy `~/.continue/config.yaml` and `~/.config/opencode/opencode.json` pointed at your primary LiteLLM gateway (`http://100.105.134.125:4000/v1`):
```powershell
python scripts/render_configs.py --deploy
```

* **Verify OpenCode Integration:**
  Confirm OpenCode recognizes the sovereign gateway models:
```powershell
opencode models
# Output lists: litellm/vibe-fast, litellm/vibe-deep, litellm/cloud-gemini-flash
```

* **Model Context Protocol (MCP) Server for OpenCode & Antigravity (`litellm-mcp.py`):**
  A standard stdio MCP server (`C:\Scripts\litellm-mcp.py`) is deployed and automatically injected into `~/.config/opencode/opencode.json` by `render_configs.py`:
  ```json
  "mcp": {
    "litellm-gateway": {
      "type": "local",
      "command": ["python", "C:\\Scripts\\litellm-mcp.py"]
    }
  }
  ```
  * **MCP Tools Exposed:**
    1. **`litellm_ask`:** Send queries directly to sovereign models (`vibe-fast`, `vibe-deep`, `cloud-gemini-flash`).
    2. **`litellm_embed`:** Generate 768-dimensional local semantic embeddings via `vibe-embed` (`nomic-embed-text-v1.5`).
    3. **`tavily_search`:** Real-time web research with synthesized answers, source URLs, and relevant text snippets.
  * **Zero Hardcoded Secrets:** Reads `TAVILY_API_KEY` dynamically from Windows Credential Manager (DPAPI), macOS Keychain, or untracked `secrets.env`.

* **CLI Grounded Web Research (`vibe-search`):**
  Perform fast web research directly from PowerShell, Windows Terminal, or CMD using `vibe-search` (`C:\Scripts\vibe-search.ps1` with Scoop shim):
  ```powershell
  vibe-search "Swift 6 strict concurrency migration guide"
  vibe-search "Fastest local LLM inference engine RTX 5080 vs M2 Pro"
  ```
  * Securely loads `TAVILY_API_KEY` via Windows DPAPI Credential Manager without exposing keys in console history.
  * Outputs an executive answer followed by colorized markdown links and source snippets.

* **Terminal Cheatsheet CLI & Floating HUD Dashboard (`cheatsheet`):**
  * **Terminal View:** Run `cheatsheet` in any terminal to render a Catppuccin Mocha TrueColor dashboard with shortcuts, model tiers, and CLI tools.
  * **Floating Web HUD:** Run `cheatsheet -Gui` from anywhere in Windows to display the instant floating HTML overlay ([`templates/cheatsheet.html`](templates/cheatsheet.html)).
  * **JSON API:** Run `cheatsheet -Json` for programmatic integration into custom scripts or status bars.

* **Sovereign AI Desktop Control Center (`vibe-gui`):**
  * Launch the native Catppuccin Mocha WPF dashboard anytime from PowerShell or terminal:
    ```powershell
    vibe-gui
    ```
  * **One-Click Action Cards:**
    * **Local LLM Inference:** Start/Stop LM Studio server (`:1234`), non-interactive 14B Q5_K_M model pull, and live GPU/VRAM telemetry.
    * **Generative Media:** Quick launch Open WebUI (`:8080`), FLUX.2 Klein Studio (`:8800`), ComfyUI Wan 2.1 video stack (`:8188`), and 8K wallpaper neural generation.
    * **Mesh & System:** Trigger `vibe-sync` (local or over SSH), inspect Tailscale network peers, and toggle keyboard accessibility overrides.
    * **Toolchain Health & MCP:** Verify Go, Python, uv, OpenCode, gitleaks, and LiteLLM MCP status with integrated scrolling console log.

* **Secure Secret Storage for APIs (`manage-secrets.ps1`):**
  Store all API keys securely in Windows Credential Manager (DPAPI) under your user account:
  ```powershell
  # Store Gemini API Key
  .\templates\manage-secrets.ps1 -Set GEMINI_API_KEY

  # Store Tavily Search API Key
  .\templates\manage-secrets.ps1 -Set TAVILY_API_KEY

  # List registered secrets (values masked)
  .\templates\manage-secrets.ps1 -List
  ```

* **Local Language Verifiers & Secret Scanner (`gitleaks`):**
  * **Go:** Ensure `go` is installed (`go vet ./...`, `gofmt -s -w .`, `go test ./...`)  
  * **Lua Addons & Secret Scanner:** Installed via Scoop (`scoop install luacheck gitleaks`)  
  * **Ruby on Rails:** Inside WSL2, ensure `rubocop` is installed in your bundle  

* **Activate Machine-Wide Git Secret Protection & Local AI Commit Generator:**
```powershell
New-Item -ItemType Directory -Force -Path "$HOME\.config\git\hooks" | Out-Null
Copy-Item ".\templates\git\ignore" "$HOME\.config\git\ignore" -Force
Copy-Item ".\templates\git\hooks\pre-commit" "$HOME\.config\git\hooks\pre-commit" -Force
Copy-Item ".\templates\git\hooks\pre-push" "$HOME\.config\git\hooks\pre-push" -Force
Copy-Item ".\templates\git\hooks\prepare-commit-msg" "$HOME\.config\git\hooks\prepare-commit-msg" -Force
Copy-Item ".\templates\git\hooks\prepare-commit-msg.py" "$HOME\.config\git\hooks\prepare-commit-msg.py" -Force
git config --global core.hooksPath "$HOME/.config/git/hooks"
git config --global core.excludesFile "$HOME/.config/git/ignore"
git config --global alias.vibe-commit 'commit -m "ai"'
```

* **Coding Standards & Model Selection in `agents.md`:**
  * `vibe-fast` (`http://mac-llm:4000/v1`) for git commit messages, reactive edits, and unit test scaffolding.  
  * `vibe-deep` (`http://mac-llm:4000/v1`) for multi-file Go concurrency refactors, Rails migrations, and milestone execution.

# **Cross-Device Remote Execution (SSH between Mac & Windows)**

Set up bidirectional passwordless SSH so you or your AI coding agents can execute commands across both devices seamlessly:

* **From Windows to Mac:**
  Ensure Remote Login (SSH) is enabled on your Mac (`sudo tailscale set --ssh` or System Settings -> General -> Sharing -> Remote Login).
  Generate an SSH key on Windows and add the `mac` alias to `~/.ssh/config`:

```powershell
ssh-keygen -t ed25519 -N '""' -f "$HOME\.ssh\id_ed25519"
@"
Host mac mac-llm
    HostName mac-llm
    User nasroht
    IdentityFile ~/.ssh/id_ed25519
    StrictHostKeyChecking accept-new
"@ | Set-Content -Path "$HOME\.ssh\config" -Encoding UTF8
```

  Authorize the Windows public key on your Mac (`cat ~/.ssh/id_ed25519.pub` into `~/.ssh/authorized_keys`). You can now execute commands on your Mac from Windows via:
  ```powershell
  ssh mac "<command>"
  ```

* **From Mac to Windows:**
  Install and start the native OpenSSH Server on Windows:

```powershell
winget install Microsoft.OpenSSH.Preview
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd
Set-ItemProperty -Path "HKLM:\SOFTWARE\OpenSSH" -Name "DefaultShell" -Value "C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe" -Force
```

  In `~/.ssh/config` on your Mac, add:

```ssh-config
Host miniwin win
    HostName 100.96.121.73
    User nasroht
    IdentityFile ~/.ssh/id_ed25519
    StrictHostKeyChecking accept-new
```

  Authorize your Mac's key in `C:\Users\nasroht\.ssh\authorized_keys`. You can now execute commands or inspect GPU status on Windows from your Mac via:
  ```bash
  ssh miniwin "<command>"
  # or
  ssh win "<command>"
  ```

# **Cross-Device Mesh Synchronization (`vibe-sync`) & Automated Git Hooks**

To eliminate manual configuration copying and prevent configuration drift between machines, the mesh utilizes **`vibe-sync`** paired with automated Git lifecycle hooks:

* **Single-Command Mesh Synchronization (`vibe-sync`):**
  Running `vibe-sync` on either Windows or macOS triggers an end-to-end sync across the entire mesh:
  ```powershell
  # On Windows (PowerShell or CMD via Scoop shim):
  vibe-sync

  # On macOS (Terminal via ~/.local/bin/vibe-sync):
  vibe-sync
  ```
  * **Execution Pipeline:**
    1. Executes `python scripts/render_configs.py --deploy` locally.
    2. Compiles gateway configs, terminal profiles, and MCP configurations.
    3. Deploys CLI shims for `vibe-img`, `cheatsheet`, `vibe-sync`, and `vibe-search`.
    4. Connects via SSH (`ssh mac` or `ssh win`) to the peer device and runs `git pull` + `render_configs.py --deploy`.
    5. Leaves both machines 100% in sync with zero dirty working copies.

* **Automated Git Post-Merge Auto-Deployment Hook:**
  `render_configs.py` automatically configures a native Git `post-merge` hook (`.git/hooks/post-merge`) on both machines:
  * Whenever you run `git pull` inside the `vibesetup` repository, Git automatically executes `render_configs.py --deploy`.
  * New model keys, timeout adjustments, Scoop shims, or tool scripts are compiled and applied to your running system the instant the merge completes.

# **Request Queuing ("Coffee Mode") & Native Desktop Notifications**

When local compute is temporarily occupied—such as when **FLUX.2 Klein** is actively generating an image on the RTX 5080 or the Mac M2 Pro is performing a JIT model swap between `vibe-deep` (Qwen3 30B MoE) and `vibe-research` (`BigBang-v1`)—incoming coding turns do **not** fail or abort.

Instead, the mesh enters **Coffee Mode**:

```mermaid
flowchart TD
    Client["IDE / CLI Client (OpenCode, VS Code, Mods)"] --> LiteLLM["LiteLLM Proxy Gateway (:4000)"]
    LiteLLM --> Dispatcher["JIT Model Dispatcher (:1235 on Mac)"]
    
    subgraph Queuing ["Coffee Mode (< 60s)"]
        Dispatcher -. "Hardware busy / swapping" .-> Queue["In-Memory Request Queue"]
        Queue -. "Trigger alert" .-> Notify["Desktop Notifications (macOS Audio + Windows Toast)"]
    end

    Queue -->|"Swap finishes (<10s)"| LMStudio["LM Studio MLX / CUDA (Local Model Ready)"]
    Queue -->|"Timeout > 60s or Game Launched"| CloudFallback["Google Gemini Flash Cloud Parachute"]
    CloudFallback -. "litellm_notify_callback" .-> CloudNotify["Cloud Failover Toast Alert"]
```

### **1. How Coffee Mode Works**
1. **Graceful Queuing:** The Mac JIT model dispatcher (`mac-model-dispatcher.py`) holds client connections in an in-memory queue while synchronizing model loads through an asynchronous lock (`swap_lock`).
2. **Instant Desktop Banners & Audio Chimes:**
   * **macOS:** Dispatches an AppleScript notification with the `Glass.aiff` chime:
     > ☕ **Sovereign AI Mesh:** *Mac hardware busy. Your request is queued (#1) — time for coffee!*
   * **Windows 11:** Pops a native WinRT Action Center toast banner.
   * **Cross-Device Sync:** Notifications can sync over Tailscale SSH (`ssh mac` / `ssh win`) so you receive feedback regardless of which screen you are actively looking at.
3. **Seamless Resumption:** The instant the swap completes or image generation finishes, the turn dequeues and streams code directly to your editor.
4. **Safety-Net Cloud Parachute (60s Timeout):** If the wait exceeds 60 seconds (or if a game launches on Windows and closes port 1234), the dispatcher returns HTTP 503. LiteLLM immediately falls back to Google Gemini Flash pools, while `litellm_notify_callback.py` fires an informative toast:
   > ☁️ **Sovereign AI Mesh:** *Cloud Failover Active: Routing request to Google Gemini Flash.*

### **2. Notification Scripts & Usage**

* **macOS (`~/.local/bin/vibe-notify.sh`):**
  ```bash
  vibe-notify.sh "Your request is queued (#1) — time for coffee!" "Sovereign AI Mesh ☕"
  ```
* **Windows (`C:\Scripts\vibe-notify.ps1`):**
  ```powershell
  pwsh -File C:\Scripts\vibe-notify.ps1 -Message "FLUX.2 Klein generation started. RTX 5080 dedicated." -Title "Sovereign AI Mesh 🎨"
  ```
* **LiteLLM Event Callback (`~/.local/bin/litellm_notify_callback.py`):**
  Monitors pre-call and post-call failures inside LiteLLM. When a cloud model (`gemini/*` or `cloud-*`) is selected as a fallback route, it triggers an OS notification alerting you of the cloud transition.

### **3. JIT Swapping Aliases (macOS)**
To manually trigger or switch modes on `mac-llm` from your terminal or SSH:
```bash
# Switch to deep research mode (loads BigBang-v1 into MLX)
vibe-research-mac

# Switch back to deep coding mode (loads Qwen3-Coder-30B-A3B with 32k context)
vibe-coding-mac
```
Or simply send your request to `vibe-deep` or `vibe-research` through `http://mac-llm:4000/v1` and let the dispatcher handle the swap automatically!

### **4. Timeout Architecture, Long-Running Jobs & Stall Protection**

A major flaw in naive local AI setups is using a single blanket timeout: short timeouts kill legitimate long-running research jobs mid-generation, while long timeouts cause the client to hang silently for hours when a GPU crashes or runs out of memory.

The Sovereign AI Mesh separates **wall-clock job duration** from **inter-token heartbeat staleness**:

```mermaid
flowchart LR
    subgraph ActiveStream ["Legitimate Long Research Run (Hours)"]
        direction LR
        T1["Token 1"] -->|30ms| T2["Token 2"] -->|25ms| T3["Token 3 ... 50,000+"]
    end
    
    subgraph StalledStream ["Deadlock / GPU Crash (< 75s)"]
        direction LR
        S1["Token N"] -. "Stream Silence > 75s" .-> Trap["LiteLLM Inactivity Guard"]
        Trap --> Alert["Audio Chime & Native OS Toast"]
        Trap --> Parachute["Google Gemini Flash Cloud Parachute"]
    end
```

#### **Dual-Guard Timeout Mechanism**
1. **Overall Request Timeout (`timeout`):** The absolute wall-clock ceiling for an entire turn. For deep research (`BigBang-v1`), this is set to **`3600s` (1 hour)**, allowing multi-chapter architectural proposals and literature reviews to stream without interruption.
2. **Inter-Chunk Heartbeat (`stream_timeout`):** The staleness watchdog. When a model generates tokens, it yields output every 20–50ms. **Every emitted token resets the heartbeat timer.** If a Metal command buffer crashes (`kIOGPUCommandBufferCallbackErrorOutOfMemory`), CUDA deadlocks, or a process freezes, no token arrives. If the stream falls silent for **75 seconds**, LiteLLM aborts the hung socket, triggers an instant desktop alert, and routes to the cloud parachute.
3. **Time-To-First-Token (TTFT) Headroom:** The 75-second `stream_timeout` provides sufficient headroom for the 60-second Coffee Mode queue wait plus the 10–12 second JIT model swap before the first token arrives.

#### **Mesh Timeout Hierarchy**

| Virtual Model | Target Host | Overall `timeout` | `stream_timeout` (Stall Guard) | Rationale & Protection |
| :--- | :--- | :--- | :--- | :--- |
| **`vibe-fast`** | Windows RTX 5080 | `45s` | `15s` | Sub-second reactive edits; fails over instantly (<5ms) when gaming or if LM Studio drops. |
| **`vibe-deep`** | macOS M2 Pro (MLX) | `180s` | `75s` | Permits 60s Coffee Mode queue + 10s swap; flags Metal driver stalls within 75s. |
| **`vibe-research`** | macOS M2 Pro (`BigBang-v1`) | **`3600s` (1 hr)** | **`75s`** | **Permits hours of streaming** for deep research while catching frozen jobs in 75s. |
| **Global Gateway** | `mac-llm` LiteLLM Proxy | **`3600s`** | — | Prevents LiteLLM's HTTP server from severing client sockets during extended jobs. |

#### **Client Tools Timeout Compatibility**

| Client Tool | Default Client Timeout | Queue Wait & Long Run Impact | Action Required |
| :--- | :--- | :--- | :--- |
| **Continue** (VS Code) | **7,200s** (2 hours) | Handles both 60s queue delays and extended research streaming effortlessly. | **None** |
| **Roo Code** (VS Code) | **600s** (10 minutes) | `roo-cline.apiRequestTimeout` defaults to 10 min. (Extendable in VS Code settings if single turns exceed 10m). | **None** |
| **OpenCode CLI** | **300s** (5 minutes) | `@ai-sdk/openai-compatible` `headerTimeout` and `chunkTimeout` default to 300,000ms. | **None** |
| **Mods** (Charm) | **None** (infinite stream) | Uses Go HTTP streaming; displays interactive spinner while queued and streams until EOF. | **None** |
| **AIChat** (Rust) | **Immediate** (TCP socket) | `connect_timeout` only bounds the initial <2ms TCP handshake to `:4000`. Read streaming has no timeout. | **None** |

#### **Zero Silent Errors: Verification & Diagnostics**

When diagnosing issues or inspecting active timeouts:
* **Check Live Gateway Health:**
  ```bash
  curl -s http://mac-llm:4000/health/readiness
  ```
* **Inspect Active Gateway Timeouts:**
  ```bash
  ssh mac "grep -E 'stream_timeout|timeout' ~/.config/litellm/config.yaml"
  ```
* **Inspect Gateway Logs for Fallback Events:**
  ```bash
  ssh mac "tail -n 50 ~/.local/state/ai-gateway.log"
  ```
* **Inspect JIT Model Dispatcher Queue:**
  ```bash
  ssh mac "tail -n 50 ~/.local/state/mac-model-dispatcher.log"
  ```

# **Sunshine & Moonlight (Remote Vibe Coding & 120Hz Low-Latency Gaming)**

Instead of traditional RDP (which requires passwords, lacks hardware gaming support, and creates isolated virtual sessions), **Sunshine** (host on Windows) and **Moonlight** (client on macOS & iOS) stream your active physical desktop and games directly over Tailscale:

* **Hardware-Accelerated NVENC:** Leverages the RTX 5080's dual NVENC encoders (AV1 / HEVC) for 120 FPS, 4K/1440p/1080p streaming with sub-5ms latency and full HDR.
* **100% Passwordless Authentication:** Pairs once via a 4-digit PIN in Sunshine's local web console (`https://miniwin:47990` or `https://100.92.178.17:47990`). No Windows passwords or Microsoft Account login friction.
* **M2 Pro MacBook Pro Client:**
  Install Moonlight on your Mac:
  ```bash
  brew install --cask moonlight
  ```
  Open Moonlight, select `miniwin`, enter the 4-digit PIN in Sunshine's web portal, and enjoy 120Hz remote PC gaming and full Antigravity desktop control with native macOS trackpad and Bluetooth game controller support.

  * **Essential Moonlight macOS Shortcuts:**
    | Action | Shortcut |
    | :--- | :--- |
    | **Disconnect & Exit stream** | **`Ctrl + Option + Shift + Q`** |
    | **Toggle Fullscreen / Windowed** | **`Ctrl + Option + Shift + F`** |
    | **Release Mouse Capture** (unlocks cursor to Mac) | **`Ctrl + Option + Shift + Z`** |
    | **Toggle Performance Stats / Overlay** | **`Ctrl + Option + Shift + C`** |

  * **Recommended Client Settings (Moonlight Gear Icon):**
    * In **Input Settings**, uncheck *"Capture system keyboard shortcuts like Alt+Tab"* so native macOS shortcuts (`Cmd + Tab`, `Cmd + Space` for Raycast/Spotlight, 3-finger trackpad swipes) always remain functional and never trap you inside Windows.
    * Under **Display Mode**, choose **Borderless Windowed** or **Windowed** for frictionless switching between macOS apps and the Windows stream.
* **iPhone & iPad Client:**
  Install **Moonlight** from the iOS App Store. Connect over Tailscale from anywhere to edit code in Antigravity or play games on the go with touch mouse emulation or a mobile gamepad.
* **VRAM Guard Auto-Arbitration:**
  When you launch a game via Moonlight, `vram-guard.ps1` detects the VRAM drop below 100 MB and immediately unloads `Qwen3-14B`. LiteLLM on `mac-llm` silently routes coding requests to `vibe-deep` (30B MoE) or Gemini cloud failover. Once the game closes, `vram-guard` automatically reloads the 14B model into VRAM.

# **Part Three: iOS Setup (Mobile Architecture & Remote Vibe Coding)**

Your iPhone acts as your mobile command center and architecture studio. Instead of burning local tokens on open-ended exploration, you can brainstorm with voice, commit blueprints to GitHub, SSH into your machines, or stream your desktop via Moonlight directly on your RTX 5080 desktop.

# **Install the Core iOS Apps**

* **Tailscale for iOS:** Keep it connected on-demand so your phone has direct, encrypted peer-to-peer WireGuard access to `miniwin` (`100.92.178.17`) and `mac-llm` (`100.105.134.125`) from anywhere in the world without opening router ports.
* **Moonlight for iOS:** High-performance, zero-latency desktop streaming to interact with Antigravity, review artifacts, or game over Tailscale without Windows password prompts.
* **Blink Shell (or Termius):** Connect via SSH (`ssh nasroht@miniwin` or `ssh nasroht@mac-llm`) to run terminal AI tools (`opencode`, `mods`, `aichat`) or check status logs on the move.
* **ChatGPT Official App:** Subscribed to ChatGPT Plus (~20 EUR/month) for voice mode and high-level architectural reasoning.
* **Working Copy (or GitHub Mobile):** Commit and push `plan.md` files directly from your iPhone into your GitHub repositories.

# **Configure a Dedicated "Plan Architect" Project in ChatGPT**

Create a dedicated Project (or Custom GPT) inside the ChatGPT app called **Vibe Architect** and add the following instructions to its System Prompt:You are my Principal Software Architect for Go applications, World of Warcraft Lua addons, Ruby on Rails backends, and modern SwiftUI iOS apps.

We will discuss ideas, edge cases, and system designs conversationally.

When I say "Generate plan.md", output a single clean Markdown code block formatted specifically for an automated local 30B coding agent (OpenCode) to execute step by step:

\* Break work into small, atomic milestones that touch at most 2 to 3 files per step.

\* State exact relative file paths and function signatures to create or modify.

\* For Lua addons: specify WoW event hooks and saved variable structures explicitly.

\* For Go: specify struct types, concurrency channels/mutexes, and a \`go test\` verification command for each milestone.

\* For SwiftUI: enforce Swift 6, \`@Observable\`, and \`NavigationStack\` (never \`ObservableObject\` or \`NavigationView\`).

\* End every milestone with an explicit CLI verification command the local agent must run before advancing.

# **The End-to-End Mobile-to-Local Workflow**

* **Brainstorm on iOS:** While away from your desk, open the ChatGPT app on your iPhone and use Voice Mode or text to talk through the new feature or bug fix.  
* **Lock the Blueprint:** Once the design feels solid, say *"Generate plan.md"*.  
* **Push to GitHub:** Copy the generated Markdown block, open **Working Copy** or **GitHub Mobile** on your phone, paste it into `plan.md` in your repository root, and commit/push.  
* **Execute Locally for Free:** Sit down at your Windows gaming rig, your MacBook Pro, or a Linux terminal, run `git pull`, and tell OpenCode:  
  * `"Read plan.md and execute Milestone 1 using vibe-deep, then run the verification step."`  
* Your local hardware executes the code at zero marginal token cost, while LiteLLM stands guard to catch any stalls or context overflows automatically.

# **The Sovereign AI Evaluation Suite (`eval/`)**

To objectively measure whether model parameter tuning or backend upgrades (such as increasing context length to 48k or offloading MoE weights) improve quality without regressions:

* **Evaluation Tasks (`eval/tasks.json`):** 12 production-grade engineering challenges spanning Go concurrency (worker pools, rate limiters, graceful HTTP shutdown, table-driven subtests, streaming JSON) and World of Warcraft Lua addons (`local addonName, addon = ...` namespace encapsulation, `COMBAT_LOG_EVENT_UNFILTERED`, throttled `OnUpdate`, and SavedVariables).
* **Automated 3-Tier Verification Runner (`eval/run_eval.py`):**
  A syntax check (`gofmt -e` / `luac -p`) only proves code parses—it cannot catch deadlocks, dropped tasks, race conditions, or global variable pollution. The test suite applies a **progressive 3-tier verification ladder**:
  1. **Tier 1 (Syntax):** `gofmt -e` / `luac -p` validates AST parseability.
  2. **Tier 2 (Static Analysis & Type Checking):** `go vet ./...` (checks copylocks, printfs, type safety) / `luacheck` with `.luacheckrc` (validates WoW APIs, catches leaked globals and shadowed variables).
  3. **Tier 3 (Behavior & Concurrency Safety):** `go test -race` drops the code into a multi-threaded test harness (submits 1,000 tasks, asserts 1,000 processed, tests context cancellation, detects data races). For Lua, `wow_stub.lua` simulates a WoW frame environment, dispatches `PLAYER_LOGIN`, and asserts zero `_G` pollution.

* **Harness Verification (Pre-Flight Golden Checks):**
  Each task includes a reference solution in `eval/golden/` that is verified against all 3 tiers before any model is evaluated. If a reference solution fails, the runner halts immediately to guarantee zero false-negative harness bugs.

* **Empirical Multi-Turn Retry Mode (`pass@1` vs. `pass@3`):**
  To measure whether compiler and linter feedback actually closes the accuracy gap without guessing, the runner feeds failed verification output back to the model for up to 2 additional turns (3 turns total). It records zero-shot `pass@1`, agentic `pass@3`, turns-to-pass, and token consumption.

* **Honest Statistical Reporting:**
  Evaluations run $N=10$ iterations per task at fixed low temperature (0.1) and report Wilson score 95% confidence intervals, preventing small-sample artifacts from masquerading as definitive model win rates. Cloud models are strictly opt-in (`--cloud`) and rate-limited with a 4.5s delay to prevent Free Tier 15 RPM backoff throttling from distorting latency figures.

```bash
# Run verified local evaluation across Go and Lua tasks (N=10 to 35 iterations)
python3 eval/run_eval.py go-01-worker-pool lua-01-addon-core -n 35

# Single task benchmark with multi-turn feedback
python3 eval/run_eval.py go-01-worker-pool -n 5

# Include cloud failover models with rate-limit pacing
python3 eval/run_eval.py go-01-worker-pool -n 5 --cloud
```

### **Empirical Benchmark Results ($N = 220$ Iterations, 880 Task Evaluations)**

```
Methodology: 3-Tier Verification (Syntax -> Vet/Lint -> Behavior/Race Test)
Pre-flight: Golden Reference (Must Pass 3/3) | Negative Control (Must Fail 2/3)
Execution: Parallel across physical nodes (Windows RTX 5080 + Mac M2 Pro)
Statistics: Wilson Score 95% Confidence Intervals (Unpooled per task)
Sample Size: 880 total task evaluations (220 iterations x 2 tasks x 2 models)
```

| Task ID | Model Tier | Hardware Target | Median TTFT | Decode tok/s | Zero-Shot pass@1 [95% CI] | Feedback (pass $\le$ 3 turns) [95% CI] | Median Turns | Disqualified Fallbacks |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---:|
| **`go-01-worker-pool`** | **`vibe-fast`** | Windows RTX 5080 (14B Q5_K_M) | **0.08s** | **73.5** | **44%** (37.5–50.8%) [93/211] | **78%** (72.2–83.2%) [165/211] | **1.0** | 9 |
| **`go-01-worker-pool`** | **`vibe-deep`** | Mac M2 Pro 32GB (30B MLX MoE) | **0.54s** | **48.6** | **60%** (53.4–66.2%) [132/220] | **92%** (87.4–94.8%) [202/220] | **1.0** | 0 |
| **`lua-01-addon-core`** | **`vibe-fast`** | Windows RTX 5080 (14B Q5_K_M) | **0.04s** | **73.9** | **100%** (98.3–100.0%) [218/218] | **100%** (98.3–100.0%) [218/218] | **1.0** | 2 |
| **`lua-01-addon-core`** | **`vibe-deep`** | Mac M2 Pro 32GB (30B MLX MoE) | **0.17s** | **50.7** | **100%** (98.3–100.0%) [220/220] | **100%** (98.3–100.0%) [220/220] | **1.0** | 0 |

#### **Key Architectural Takeaways from the $N = 220$ (880-Run) Benchmark:**
1. **Statistical Power & The 30B MoE Concurrency Premium:** With $N = 220$ iterations per task, the 95% Wilson confidence intervals tighten to $\pm 6\%$. On complex multi-threaded Go concurrency (`worker-pool` under `go test -race` with 1,000 tasks and context cancellation), `vibe-deep` (30B MoE) delivers a statistically decisive **16% zero-shot boost** over `vibe-fast` (14B): **60% vs. 44% pass@1**.
2. **Empirical Validation of the Agentic Feedback Loop:** When race condition or compiler errors are fed back into the models:
   * `vibe-deep` reaches production-grade reliability: **60% $\rightarrow$ 92%** ($202/220$).
   * `vibe-fast` surges from **44% $\rightarrow$ 78%** ($165/211$).
   This validates the core premise of `AGENTS.md`: agentic verification and multi-turn feedback bridge the gap between local models and expensive cloud APIs.
3. **Flawless Scoping on WoW Lua:** Under strict `luacheck` (`returncode == 0`) and runtime `luajit` verification with `wow_stub.lua`, both models achieved **100% [218/218 & 220/220]** with zero global variable leaks into `_G`.
4. **Anti-Spoofing & Hardware Robustness:** The harness detected and disqualified 11 silent fallbacks on `vibe-fast` caused by transient Windows load spikes, ensuring zero contaminated data in the speed node's metrics. `vibe-deep` on the dedicated M2 Pro gateway recorded 0 fallbacks (100% sovereign availability).
5. **Real-World Latency and Decode Speeds:**
   * **RTX 5080 Speed Node:** Sustained **~73.5–73.9 tok/s** with sub-100ms TTFT (**0.04s–0.08s**).
   * **M2 Pro Deep Engine:** Sustained **~48.6–50.7 tok/s** with **0.17s–0.54s** TTFT.

```mermaid
flowchart TD
    subgraph ClientLayer ["Client Layer (Editors & CLIs)"]
        VSCode["VS Code (Continue / Roo)"]
        OpenCode["OpenCode CLI"]
        Terminal["Mods / Aichat Terminal"]
    end

    subgraph Gateway ["Sovereign LiteLLM Proxy (:4000)"]
        Router{"LiteLLM Smart Router"}
        SpendLogs[("Postgres Spend & Tier Logs")]
        Router --> SpendLogs
    end

    subgraph Tier1 ["Tier 1: Speed Node (miniwin)"]
        RTX5080["RTX 5080 (16GB VRAM)<br/>Qwen3-14B (Q4_K_M)<br/>Tool-call RTT: 0.7s | Speed: 81 tok/s"]
        VRAMGuard{"vram-guard.ps1<br/>WoW / Steam Active?"}
    end

    subgraph Tier2 ["Tier 2: Deep Engine (mac-llm)"]
        M2Pro["M2 Pro 32GB (Clamshell 24/7)<br/>Qwen3-Coder-30B MoE (3.3B Active)<br/>TTFT: 3.4s | Speed: 45 tok/s<br/>Context: 48,000 tokens"]
    end

    subgraph Tier3 ["Tier 3: Emergency Cloud Safety Net"]
        GeminiFlash["Google AI Studio Pools<br/>Gemini 3.8 -> 3.7 -> 3.6 -> 3.5<br/>TTFT: 111s | 80 Free RPD"]
    end

    ClientLayer -- "1. Client requests vibe-fast (AGENTS.md routing)" --> Router
    ClientLayer -- "2. Client requests vibe-deep (AGENTS.md routing)" --> Router
    Router -- "Forward vibe-fast" --> RTX5080
    Router -- "Forward vibe-deep" --> M2Pro
    RTX5080 -. "Failover: Gaming (<5ms) / Hang (stream_timeout: 15s)" .-> M2Pro
    M2Pro -. "Failover: Error / Timeout / Context overflow (>32k)" .-> GeminiFlash
    VRAMGuard -- "Evicts 14B on game launch (closes port 1234)" --> RTX5080
```

### **Latency vs. Throughput Analysis**

```
1. Time-to-First-Token (TTFT) - Lower is Faster:
vibe-fast (RTX 5080):  [=] 1.01s (Fastest reaction for inline completions)
vibe-deep (M2 Pro):    [===] 3.43s
cloud-gemini (Cloud):  [================================================================] 111.70s (Queued)

2. Generation Speed (Tokens/Second) - Higher is Faster:
vibe-fast (5080 Dense Q5_K_M): [==============================================================] 61.3 tok/s (Fastest local generation!)
vibe-deep (M2 Pro MoE):        [=============================================] 44.7 tok/s (Sustained long-form generation)
cloud-gemini (Cloud):   [====================] 19.6 tok/s

3. Hardware & Architectural Tradeoffs:
RTX 5080 (Dense 14B Q5_K_M):   High-throughput GDDR7 memory (~1000 GB/s) computes all 14B parameters at 61.3 tokens/sec. 100% VRAM resident with zero PCIe sysmem spill.
MoE 30B on M2 Pro:      Activates ONLY 3,300,000,000 parameters per token.
                        200 GB/s Apple Unified Memory bus streams 3.3B active weights
                        at 44.7 tokens/sec while maintaining 30B reasoning depth.
```

# **Part Four: Repository Templates (`agents.md` & OpenCode Config)**

Drop these configuration templates into the root of your GitHub repositories (or your global OpenCode config directory) so your local coding tools automatically route routine work to `vibe-fast`, complex `plan.md` milestones to `vibe-deep`, and run language verifiers after every file change.

## **Global OpenCode Configuration (`~/.config/opencode/opencode.json`)**

Configure OpenCode on your Windows, macOS, and Linux machines to talk directly to your MacBook's LiteLLM proxy over Tailscale and connect to the local MCP gateway:

```json
{
  "provider": "openai",
  "apiBase": "http://mac-llm:4000/v1",
  "apiKey": "litellm-local",
  "models": {
    "fast": "vibe-fast",
    "deep": "vibe-deep",
    "research": "vibe-research",
    "fallback": "cloud-gemini-flash"
  },
  "defaultModel": "vibe-deep",
  "mcp": {
    "litellm-gateway": {
      "type": "local",
      "command": ["python", "C:\\Scripts\\litellm-mcp.py"]
    }
  }
}
```

## **Universal `agents.md` Template (Drop in Repository Root)**

Save the following file as `agents.md` in the root of your Go, Lua addon, Ruby on Rails, or SwiftUI repositories:

```textproto
# Agent Routing & Execution Rules

## Aggressive Local-First Mandate
* **Zero Marginal Cost & Low Latency:** 100% of routine development, code generation, refactoring, tests, and commit messages MUST execute on local sovereign models (`vibe-fast` or `vibe-deep`).
* **Cloud Quarantine:** Cloud models (`cloud-gemini-flash`, `cloud-gemini-argon`) are strictly quarantined as emergency parachutes. Cloud models are **forbidden** for routine turns and allowed ONLY when:
  1. The prompt context exceeds the 32k local window (LiteLLM handles this automatically via `context_window_fallbacks`).
  2. `vibe-deep` fails the same compiler/test verification check twice consecutively (escalate for 1 turn to unblock, then return to local immediately).
  3. High-level mobile voice brainstorming on iOS before locking the blueprint in `plan.md`.

## Model & Tool Selection Strategy (Benchmark-Tuned)
* **Use `vibe-fast` (`mac-llm:4000/v1` or local `miniwin:1234/v1`) for:**
  * Sub-second reactive tasks (1.01s TTFT on RTX 5080)
  * Autocomplete, inline edits, single-function modifications
  * Variable, method, and symbol renaming refactors
  * Git commit messages and PR descriptions
  * Quick Lua table adjustments or simple UI tweaks
* **Use `vibe-deep` (`mac-llm:4000/v1`) for:**
  * High-throughput whole-file generation (44.7 tokens/sec sustained on M2 Pro MLX)
  * Executing sequential milestones from `plan.md`
  * Large multi-file Go concurrency, interface design, and worker pools
  * Deep context tasks utilizing the full 32k context window (32,768 tokens)
  * Ruby on Rails model associations, controllers, and migrations
  * SwiftUI view hierarchies and `@Observable` state architecture
* **Use `vibe-research` (`mac-llm:4000/v1`) for:**
  * Extended architectural syntheses, multi-hour deep analysis, and literature reviews (`BigBang-v1` via Mac JIT dispatcher)
  * Streams with 1-hour wall-clock timeout and 75-second stall watchdog
* **Use `vibe-img` (RTX 5080 speed node) for:**
  * 6K/8K desktop wallpapers (`vibe-img wallpaper -Prompt "..."`)
  * Transparent application and game icons (`vibe-img icon -Prompt "..."`)
  * Custom aspect-ratio diffusion and image editing (`vibe-img generate`, `vibe-img edit`)
* **Use `vibe-search` (Tavily AI) for:**
  * Grounded live web research and current documentation lookups from terminal (`vibe-search "<query>"`)
* **Use `vibe-sync` for:**
  * Automated cross-device mesh configuration synchronization and Scoop shim deployment (`vibe-sync`)

## Execution Loop for `plan.md`
* Read `plan.md` before modifying any files and execute only one milestone at a time.
* Never modify files outside the scope of the active milestone.
* Immediately after editing any file, run the corresponding language verification command below.
* If the verification command fails, feed the compiler or linter output back into `vibe-deep` and fix the error before moving to the next milestone.
* **Escalation Rule:** If `vibe-deep` fails the same verification check twice in a row, switch the model to `cloud-gemini-flash` (or `cloud-gemini-argon`) for exactly one turn to resolve the blocker, then return to `vibe-deep`.

## Cross-Device Remote Execution
* **From Windows to Mac:** Execute commands, inspect logs, or manage services on the MacBook Pro gateway (`mac-llm`) remotely via:
  ```powershell
  ssh mac "<command>"
  ```
* **From Mac to Windows:** Execute commands or inspect GPU status on the Windows RTX 5080 speed node (`miniwin`) remotely via:
  ```bash
  ssh miniwin "<command>"
  # or
  ssh win "<command>"
  ```

## Git Synchronization Across Nodes (Zero SCP Policy)
* **GitHub as the Single Source of Truth:** Never use `scp` or manual file copying to synchronize source code between machines. Ad-hoc file transfers bypass Git version history, create dirty working trees, and cause untracked file drift.
* **Standard Sync Workflow:**
  1. Commit and push on the active editing node (`git commit -m "..." && git push`).
  2. Pull the changes on peer nodes via `git pull`.
* **Headless macOS Remote Git Pull via SSH:**
  macOS restricts access to the GUI Login Keychain (`osxkeychain`) during non-interactive SSH sessions, returning `fatal: failed to get: -25308`. To allow remote automated git pulls from Windows (`ssh mac "cd ~/Projects/vibesetup && git pull"`), configure the Mac repository to use SSH authentication:
  ```bash
  # On macOS: Switch from HTTPS to SSH URL
  git remote set-url origin git@github.com:nasroht/vibesetup.git
  ```

## Language Verification Commands & Standards

### Go Applications
* **Format & Verify:** Run `gofmt -s -w . && go vet ./... && go test ./...` after every milestone.
* **Standards:** Prefer explicit error handling, table driven tests, and standard library packages where possible. Avoid unnecessary third party dependencies.

### World of Warcraft Lua Addons
* **Format & Verify:** Run `luacheck .` after every edit to catch unintended global variables and syntax errors.
* **Standards:** Keep addon state inside a local addon namespace table passed via `local addonName, addon = ...`. Never pollute `_G` unless explicitly required for XML frames or slash commands. Reference `API_CONTEXT.md` if present.

### Ruby on Rails
* **Format & Verify:** Run `bundle exec rubocop -A <modified_file>` and `bundle exec rails test <test_file>` after every edit.
* **Standards:** Keep controllers skinny and push business logic into service objects or models. Always inspect `db/schema.rb` before writing queries or migrations.

### Swift & Native iOS (SwiftUI)
* **Format & Verify:** Run `swiftlint --fix && swiftlint` and verify builds via `xcodebuild -scheme <AppScheme> -destination 'platform=iOS Simulator,name=iPhone 16 Pro' build`.
* **Standards:** Strictly target Swift 6 and modern SwiftUI. Use `@Observable` instead of `ObservableObject`, `@State` instead of `@StateObject`, and `NavigationStack` instead of `NavigationView`.

## Security & Secret Management (All Repositories)
* **Zero Hardcoded Secrets:** Never hardcode API keys, tokens, credentials, or private keys in source code, unit tests, scripts, or documentation. Use dummy placeholders in tests.
* **Standard Secret Loading:** Always read secrets at runtime from environment variables (`os.Getenv` in Go, `ENV` in Rails), OS Keychain, or untracked XDG user config files (`~/.config/<app>/`).
* **New & Existing Repo Scaffolding:** When creating a new repository or adding configuration to an existing one, commit only a safe `.env.example` (or `config.example.toml`) with empty placeholders, ensure `.env*` and secret files are listed in `.gitignore`, and rely on the machine-wide `gitleaks` pre-commit/pre-push hooks (`~/.config/git/hooks`) to verify zero leaks before committing.
```
