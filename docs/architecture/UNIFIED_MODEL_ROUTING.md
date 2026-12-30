# Unified Model Routing Architecture & Client Isolation

**Status:** Approved Architecture Specification (Updated 2026-11-27)  
**Scope:** Multi-client model taxonomy, 100% local sovereign gateway routing on `miniwin` (Windows RTX 5080), native Google AI Pro inside Antigravity, and client isolation across `miniwin` and `mac-llm` (macOS client).

---

## 1. Executive Summary & Purpose

VibeSetup operates across multiple development and creative environments: **Antigravity**, **Paseo**, **OpenCode**, **Continue**, **AIChat**, **Mods**, and **Codex CLI**.

Historically, mixing local silicon, ChatGPT Plus OAuth (`chatgpt/*`), and OpenRouter metered credits created billing ambiguity and unexpected `HTTP 403` budget-cap failures. On **2026-11-27**, VibeSetup standardized on two clean layers:
1. **100% Local LiteLLM Gateway (`vibe-`):** `miniwin`'s RTX 5080 (16 GB VRAM) serves all LiteLLM routes locally at `$0.00` metered cost via LM Studio (`:1234`).
2. **Native Subscription (`Antigravity`):** Cloud coding, review, complex reasoning, and multimodal inspection run natively inside Antigravity using **Google AI Pro**. OpenRouter and ChatGPT Plus OAuth bridges are retired.

---

## 2. The 2-Layer Model Taxonomy

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                             UNIFIED TAXONOMY                                │
├──────────────────────────────────────┬──────────────────────────────────────┤
│        vibe- (Local Silicon)         │     Antigravity (Google AI Pro)      │
│      miniwin RTX 5080 (LM Studio)    │       Native Cloud Subscription      │
│           $0.00 Metered              │      Included in Google AI Pro       │
└──────────────────────────────────────┴──────────────────────────────────────┘
```

### Layer 1: Local Silicon (`vibe-` via LiteLLM on `miniwin`)
- **Host:** `miniwin` (RTX 5080 16 GB VRAM, LM Studio serving on `:1234`, LiteLLM on `100.96.121.73:4000`).
- **Cost:** **$0.00** metered credits. Completely local, private, and unlimited.
- **Models:**
  - `vibe-local` / `vibe-fast`: `openai/gpt-oss-20b` (24,576-token context). Fast, low-latency code completion, refactoring, and routine text (`reasoning_effort: low`).
  - `vibe-research`: `openai/google/gemma-4-26b-a4b` (16,384-token context; configure **KV Cache Quantization = Q4/Q8** in LM Studio). Used by the `vibe-research` CLI after Tavily MCP web retrieval for cited synthesis.
  - `vibe-embed`: `openai/text-embedding-nomic-embed-text-v1.5` (8,192-token context) for local 768-dim vector embeddings.

### Layer 2: Native Subscription (`Google AI Pro` in Antigravity)
- **Client:** Antigravity (native quota; not proxied through LiteLLM).
- **Workloads:** Interactive coding, architecture, code review, complex reasoning, multimodal `read_file` inspection, and built-in Google Search (`search_web`).

---

## 3. Comprehensive Model Routing Matrix

| Model Identifier | Prefix | Backend Target Engine | Metered Cost | Context Limit | Primary Client / Purpose | Legacy Aliases |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `vibe-local` | `vibe-` | LM Studio `gpt-oss-20b` on `miniwin` | **$0.00** | 24,576 | Direct local text/code via MCP & CLI | `gpt-4o` |
| `vibe-fast` | `vibe-` | LM Studio `gpt-oss-20b` on `miniwin` | **$0.00** | 24,576 | OpenCode, Paseo, Continue, AIChat, Mods default | `fast`, `14b`, `gpt-4o-mini` |
| `vibe-research` | `vibe-` | LM Studio `google/gemma-4-26b-a4b` + Tavily | **$0.00** (Tavily free/key) | 16,384 | `vibe-research` CLI, Paseo/OpenCode Research Agent | `research`, `gemma4` |
| `vibe-embed` | `vibe-` | LM Studio `nomic-embed-text-v1.5` | **$0.00** | 8,192 | Local semantic search, RAG | — |

---

## 4. Client Architecture & Boundary Isolation

```
                   ┌───────────────────────────────────┐
                   │     Windows / macOS Clients       │
                   └─────────────────┬─────────────────┘
                                     │
           ┌─────────────────────────┴─────────────────────────┐
           │                                                   │
           ▼                                                   ▼
┌──────────────────────┐                           ┌───────────────────────┐
│     Antigravity      │                           │ Paseo / OpenCode / CLI│
│   (Google AI Pro)    │                           │ (100% Local AI Mesh)  │
├──────────────────────┤                           ├───────────────────────┤
│ • Native Google Sub  │                           │ • Gateway: :4000/v1   │
│ • Built-in Search    │                           │ • Models: vibe-local, │
│ • MCP to miniwin     │                           │   vibe-fast,          │
│   (vibe-local/tavily)│                           │   vibe-research       │
└──────────┬───────────┘                           └───────────┬───────────┘
           │                                                   │
           └─────────────────────────┬─────────────────────────┘
                                     ▼
                         ┌───────────────────────┐
                         │    miniwin Gateway    │
                         │  LiteLLM (Port 4000)  │
                         │  LM Studio (:1234)    │
                         └───────────────────────┘
```

### 1. Antigravity (Google DeepMind Coding Assistant)
- **Role:** Primary interactive coding, review, and deep-reasoning agent.
- **Inference:** Native Google AI Pro internal quota (cannot be proxied via LiteLLM).
- **Tool Reachability:** Southbound MCP bridge connecting to `litellm-gateway` (`vibe-local`, `vibe-embed`, `tavily_search`), local filesystem, git, and local shell execution.

### 2. Paseo & OpenCode (Worktree Agent Control Plane)
- **Role:** Local coding IDEs and controlled worktree executors.
- **Gateway Endpoint:** `http://100.96.121.73:4000/v1` (Tailscale private mesh).
- **Configuration:** Managed via `scripts/render_configs.py` deploying to `~/.config/opencode/opencode.json` and `~/.paseo/config.json`.
- **Model Selection:** Exposes `vibe-fast` and `vibe-local`, plus the `research` agent invoking `vibe-research` (Tavily → Gemma 4 26B-A4B).

### 3. `/Applications/ChatGPT.app` & Codex CLI
- **Rule:** Never inject custom `model_catalog_json` into `~/.codex/config.toml` if native `ChatGPT.app` is installed.

---

## 5. Escalation & Resource Policy

LiteLLM performs **zero** automatic cloud fallbacks (`fallbacks: []`, `num_retries: 0`).
- **Busy GPU / Swapping:** When FLUX/ComfyUI or gaming occupies VRAM, local work parks with backoff or interactive tasks run natively inside Antigravity (Google AI Pro).
- **Advisory Escalation:** Following [MODEL_ESCALATION.md](../agent-guides/MODEL_ESCALATION.md), when a local worker (`vibe-local` / `vibe-fast`) fails two distinct repair/check cycles on the same acceptance criterion, it saves a sanitized handoff under `.vibesetup/handoffs/<task-id>/` and suggests escalating to **Antigravity (Google AI Pro)**.

---

## 6. Operational Runbooks & Troubleshooting

### Runbook 1: Loading Gemma 4 26B-A4B on `miniwin` (16 GB VRAM)

**Requirement:** `vibe-research` routes to `openai/google/gemma-4-26b-a4b` with `max_input_tokens: 16384`.
1. Download the GGUF checkpoint:
   ```powershell
   lms get google/gemma-4-26b-a4b --gguf
   ```
2. In LM Studio Model Settings before loading on RTX 5080 (16 GB VRAM):
   - Set **KV Cache Quantization** to **Q4** or **Q8**.
   - Set **Context Length** to **16384**.
   - Set **GPU Offload** to maximum.

### Runbook 2: Configuration Drift Verification

```bash
python scripts/render_configs.py --check-drift
```

If drifted, redeploy templates:
```bash
python scripts/render_configs.py --deploy
```

---

## 7. CLI & Cheatsheet Quick Reference

| Tier | Model | CLI Usage | Purpose |
| :--- | :--- | :--- | :--- |
| **Local Silicon (`vibe-`)** | `vibe-local` / `vibe-fast` | `mods -m vibe-fast "prompt"`<br>`aichat -m litellm:vibe-fast`<br>`vibe-ask -m fast "question"` | Local coding, refactoring, routine text (RTX 5080 gpt-oss-20b, \$0 metered) |
| **Local Research (`vibe-`)** | `vibe-research` | `vibe-research "topic"`<br>`vibe-ask -m research "topic"` | Tavily web search → local Gemma 4 26B-A4B synthesis (\$0 OpenRouter) |
| **Local Embeddings (`vibe-`)** | `vibe-embed` | `litellm_embed` MCP | 768-dim local semantic embeddings (Nomic v1.5) |
| **Native Cloud** | Google AI Pro | Antigravity native session | Complex coding, architecture, code review, built-in `search_web` |

### Hotkey Triggers
- **macOS:** `Super + >` or `Super + <` toggles the AeroSpace floating Cheatsheet HUD overlay.
- **Windows:** `Super + SC056` (`Win + <`) toggles the native Komorebi AutoHotkey HUD overlay.
