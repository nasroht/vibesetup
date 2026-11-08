# Unified Model Routing Architecture & Client Isolation

**Status:** Approved Architecture Specification  
**Date:** 2026-11-08  
**Scope:** Multi-client model taxonomy, sovereign gateway routing, and application boundaries across `miniwin` (Windows RTX 5080) and `mac-llm` (macOS client).

---

## 1. Executive Summary & Purpose

VibeSetup operates across multiple development and creative environments: **Paseo**, **OpenCode**, **Antigravity**, **Codex CLI**, and native **ChatGPT.app** on macOS. 

Historically, inconsistent naming conventions ("is this model free?", "does this consume API credits?", "why is ChatGPT.app crashing?") created severe cognitive friction and operational failures:
1. **Model Catalog Pollution:** Injecting LiteLLM gateway catalogs into `~/.codex/config.toml` broke the native `/Applications/ChatGPT.app` UI, stripping default OpenAI subscription models (`GPT-6.1-Sol`, `GPT-6-Astra`).
2. **Cross-Model Reasoning Leaks:** Local Qwen (`vibe-fast`) reasoning tokens persisted into session rollouts, causing OpenAI's backend to reject subsequent turns with `HTTP 400: Invalid 'input[x].content': array too long`.
3. **Billing Ambiguity:** Lack of prefix clarity obscured whether an agent was using free local VRAM, flat subscription quota, or metered OpenRouter credits.

This document establishes the authoritative **3-tier taxonomy (`vibe-`, `subs-`, `cred-`)**, defines strict client boundaries, and provides operational runbooks to prevent future regressions.

---

## 2. The 3-Tier Model Taxonomy

Every model accessible across the Sovereign AI Mesh adheres to an explicit billing prefix:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                             UNIFIED TAXONOMY                                │
├───────────────────┬───────────────────────────┬─────────────────────────────┤
│   vibe- (Local)   │    subs- (Subscription)   │       cred- (Metered)       │
│  RTX 5080 Silicon │  Flat ChatGPT Plus OAuth  │   OpenRouter Paid Credits   │
│   $0.00 Metered   │       $0.00 Metered       │    Strict Budget Caps       │
└───────────────────┴───────────────────────────┴─────────────────────────────┘
```

### Tier 1: Local Silicon (`vibe-`)
- **Host:** `miniwin` (RTX 5080 16GB VRAM, LM Studio serving on `:1234`).
- **Cost:** **$0.00** metered credits. Completely local, private, and unlimited.
- **Models:**
  - `vibe-fast`: Qwen 3 14B (Fast, low-latency code completion, refactoring, formatting). `reasoning_effort: none` enforced for instant responses.
  - `vibe-research`: Perplexity Sonar via OpenRouter / workflow-level Tavily + Sol High for internet research.
  - `vibe-embed`: Nomic Embed Text v1.5 for local vector embeddings.

### Tier 2: Flat Subscription Quotas (`subs-`)
- **Provider:** OpenAI ChatGPT Plus OAuth bridge proxied through LiteLLM's `chatgpt/*` provider.
- **Cost:** **$0.00** metered credits (flat monthly subscription).
- **Models:**
  - `subs-gpt-developer`: GPT-6.1 Sol Medium (`reasoning_effort: medium`). Primary interactive development and implementation workhorse.
  - `subs-gpt-architect`: GPT-6.1 Sol High (`reasoning_effort: high`). Complex architectural design, deep refactoring, and multi-file analysis.
  - `subs-gpt-specialist`: GPT-6 Astra Medium (`reasoning_effort: medium`). Focused edge-case review and final quality escalation.

### Tier 3: Metered Cloud Credits (`cred-`)
- **Provider:** OpenRouter API backed by Google Gemini models.
- **Cost:** **Metered API credits** subject to a strict hard budget cap enforced at the router ($15.00/month).
- **Models:**
  - `cred-gemini-developer`: Google Gemini 3.8 Flash (1,000,000 token context window). Ultra-fast fallback when local silicon and subscription queues are occupied or context is exceeded.
  - `cred-gemini-architect`: Google Gemini 4 Argon (1,000,000 token context window). High-capacity deep reasoning model for massive context audits and terminal fallback.

---

## 3. Comprehensive Model Routing Matrix

| Model Identifier | Prefix | Backend Target Engine | Metered Cost | Context Limit | Primary Client / Purpose | Legacy Aliases |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `vibe-fast` | `vibe-` | LM Studio `qwen3-14b` on `miniwin` | **$0.00** | 24,576 | OpenCode, Paseo, AIChat default | `fast`, `gpt-4o`, `gpt-4o-mini` |
| `vibe-research` | `vibe-` | OpenRouter `perplexity/sonar` | Metered (free tier/low) | 128,000 | Research CLI, Paseo Research Agent | `research` |
| `vibe-embed` | `vibe-` | LM Studio `nomic-embed-text-v1.5` | **$0.00** | 8,192 | Local semantic search, RAG | — |
| `subs-gpt-developer` | `subs-` | LiteLLM `chatgpt/gpt-6.1-sol` (Medium) | **$0.00** (Sub) | 128,000 | OpenCode, Paseo Developer mode | `gpt-sol-developer`, `cloud-chatgpt-sol` |
| `subs-gpt-architect` | `subs-` | LiteLLM `chatgpt/gpt-6.1-sol` (High) | **$0.00** (Sub) | 128,000 | OpenCode, Paseo Architect mode | `gpt-sol-architect` |
| `subs-gpt-specialist` | `subs-` | LiteLLM `chatgpt/gpt-6-astra` | **$0.00** (Sub) | 128,000 | OpenCode, Paseo Specialist mode | `gpt-astra-specialist` |
| `cred-gemini-developer` | `cred-` | OpenRouter `google/gemini-3.8-flash` | **Metered** (Capped) | 1,000,000 | Automated failover, large files | `gemini-developer`, `cloud-gemini-flash` |
| `cred-gemini-architect` | `cred-` | OpenRouter `google/gemini-4-argon` | **Metered** (Capped) | 1,000,000 | Terminal failover, deep audit | `gemini-architect`, `cloud-gemini-argon` |

---

## 4. Subscription Asymmetry & Provider Mechanics

A critical architectural constraint governs how subscriptions interact with external tools:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                          SUBSCRIPTION REACHABILITY                          │
├──────────────────────────────────────┬──────────────────────────────────────┤
│          OpenAI ChatGPT Plus         │            Google AI Pro             │
├──────────────────────────────────────┼──────────────────────────────────────┤
│  ✓ Can be bridged into LiteLLM      │  ✗ CANNOT be bridged into LiteLLM   │
│  ✓ Uses OAuth access token           │  ✗ No public OAuth chat API bridge   │
│  ✓ Proxied via `chatgpt/*`           │  ✓ Native to Google Antigravity only │
│  ✓ Accessible to Paseo & OpenCode    │  ✓ Antigravity reaches mesh via MCP  │
└──────────────────────────────────────┴──────────────────────────────────────┘
```

1. **Why ChatGPT Plus works in LiteLLM:**
   LiteLLM features a dedicated `chatgpt/*` provider that authenticates via user OAuth session tokens extracted from OpenAI logins. This allows IDEs like Paseo and OpenCode to route prompts through the ChatGPT Plus subscription quota at zero marginal credit cost.
2. **Why Google AI Pro cannot be proxied:**
   Google AI Pro subscriptions are strictly tied to Google identity and proprietary client environments. There is no supported OAuth bridge to proxy Google subscription quotas through LiteLLM to third-party tools.
3. **The Solution:**
   - **Antigravity** runs natively on its internal Google AI Pro quota. It reaches outward into the mesh for tools, shell execution, and git operations via MCP (`litellm-gateway`, `mcp-server-git`, etc.).
   - **Paseo & OpenCode** access Gemini models strictly via OpenRouter API credits (`cred-gemini-developer`, `cred-gemini-architect`) with strict spending limits.

---

## 5. Client Architecture & Boundary Isolation

```
                   ┌───────────────────────────────────┐
                   │        macOS Native Desktop       │
                   └─────────────────┬─────────────────┘
                                     │
           ┌─────────────────────────┴─────────────────────────┐
           │                                                   │
           ▼                                                   ▼
┌──────────────────────┐                           ┌───────────────────────┐
│     ChatGPT.app      │                           │  Paseo / OpenCode IDE │
│  (Pure OpenAI Sub)   │                           │ (Sovereign AI Mesh)   │
├──────────────────────┤                           ├───────────────────────┤
│ • Decoupled config   │                           │ • Gateway: :4000/v1   │
│ • Native catalog     │                           │ • Models: vibe-,      │
│ • No custom JSON     │                           │   subs-, cred-        │
│ • No foreign tokens  │                           │ • Full MCP tool suite │
└──────────────────────┘                           └───────────┬───────────┘
                                                               │
                                                               ▼
                                                   ┌───────────────────────┐
                                                   │    miniwin Gateway    │
                                                   │  LiteLLM (Port 4000)  │
                                                   └───────────────────────┘
```

### 1. `/Applications/ChatGPT.app` (macOS Native Client)
- **Role:** Pure, unadulterated native OpenAI experience.
- **Rule:** **Never modify `ChatGPT.app`'s model configuration or inject `model_catalog_json`.**
- **Configuration (`~/.codex/config.toml`):**
  - Default model: `model = "gpt-6.1-sol"`, `model_reasoning_effort = "low"`.
  - Top-level `model_provider` is unset (defaults to native OpenAI).
  - No `model_catalog_json` entry.
- **Integrity Guarantee:** The native model dropdown cleanly displays all OpenAI subscription models (`GPT-6.1-Sol`, `GPT-6-Astra`, `GPT-5.6-Sol`, etc.) without schema corruption or crashes.

### 2. Paseo & OpenCode (Worktree Agent Control Plane)
- **Role:** Primary multi-agent coding IDEs and automated worktree executors.
- **Gateway Endpoint:** `http://100.96.121.73:4000/v1` (Tailscale private mesh).
- **Configuration:** Managed via `scripts/render_configs.py` deploying to `~/.config/opencode/opencode.json` and `~/.paseo/config.json`.
- **Model Selection:** Exposes `vibe-fast`, `subs-gpt-developer`, `subs-gpt-architect`, `subs-gpt-specialist`, `cred-gemini-developer`, and `cred-gemini-architect`.

### 3. Antigravity (Google DeepMind Coding Assistant)
- **Role:** Interactive pair-programming agent running on Mac.
- **Inference:** Native Google AI Pro internal quota.
- **Tool Reachability:** Southbound MCP bridge connecting to `litellm-gateway`, local filesystem, git, and local shell execution.

### 4. Codex CLI (`codex`)
- **Role:** Command-line tool for autonomous tasks and planning.
- **Configuration:** Dual-mode capability.
  - Bare `codex` runs on native OpenAI subscription.
  - Profiled `codex -p developer`, `codex -p architect`, `codex -p fast` routes through LiteLLM.

---

## 6. Failover & Escalation Hierarchy

LiteLLM router enforces deterministic, acyclic fallback chains to prevent endless loops and credit exhaustion:

```mermaid
flowchart TD
    VF["vibe-fast (Local Qwen3 14B)"] -->|Busy / Fail| SGD["subs-gpt-developer (Sol Medium)"]
    SGD -->|Fail / Context Exceeded| CGD["cred-gemini-developer (Gemini Flash 1M)"]
    CGD -->|Fail / Complex Review| CGA["cred-gemini-architect (Gemini Argon 1M)"]
    CGA -->|Terminal| STOP["Hard Stop / Error"]
```

### Advisory Escalation Workflow
Advisory escalation follows the [MODEL_ESCALATION.md](file:///Users/nasroht/Projects/vibesetup/docs/agent-guides/MODEL_ESCALATION.md) policy:
1. **Developer Tier (`subs-gpt-developer`):** Scaffolding and unit testing. If two distinct repair cycles fail against the same acceptance criterion, the agent suggests escalation to Architect.
2. **Architect Tier (`subs-gpt-architect`):** Architectural refactoring and edge-case review. If Architect remains stuck, it recommends Specialist.
3. **Specialist Tier (`subs-gpt-specialist`):** Final bounded review. If Specialist cannot resolve the blocker, the workflow stops and requests human direction.

---

## 7. Operational Runbooks & Troubleshooting

### Runbook 1: OpenRouter Monthly Budget Cap Exceeded (`HTTP 403 Forbidden`)

**Symptom:**
Calls to `cred-gemini-developer` or `cred-gemini-architect` fail with:
```
LiteLLM: Provider error OpenRouterException - Key limit exceeded ($15.01 of $15.00 used)
```

**Cause:**
OpenRouter API keys have a hard monthly spending limit configured (e.g. \$15.00). When metered usage reaches \$15.01, OpenRouter denies further completions.

**Resolution:**
1. Check usage at `https://openrouter.ai/settings/keys`.
2. Do not silently switch to unauthorized cloud providers.
3. Switch active client to `subs-gpt-developer` (free flat subscription) or `vibe-fast` (free local silicon).
4. If Gemini usage is explicitly required, increase the key limit at `openrouter.ai/settings/keys`.

---

### Runbook 2: Rollout Reasoning Token Sanitization (`Invalid input[x].content: array too long`)

**Symptom:**
Switching between local models (`vibe-fast`) and OpenAI subscription models (`gpt-6.1-sol`) inside Codex or ChatGPT.app results in:
```
HTTP 400: Invalid 'input[6].content': array too long. Expected at most 0 items, but got 1 items.
```

**Cause:**
Local Qwen output includes reasoning objects formatted as:
```json
{"type": "reasoning", "reasoning": "Thinking Process: ..."}
```
OpenAI's chat completion schema expects `reasoning` arrays in session rollouts to be empty. When submitted back to OpenAI, validation fails.

**Resolution:**
Run the following cleanup snippet across the affected session rollout JSONL file:
```python
import json
from pathlib import Path

rollout_path = Path("~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl").expanduser()
lines = rollout_path.read_text(encoding="utf-8").splitlines()
fixed = []
for line in lines:
    obj = json.loads(line)
    if obj.get("type") == "turn_context" and "input" in obj.get("turn", {}):
        for msg in obj["turn"]["input"]:
            if "content" in msg and isinstance(msg["content"], list):
                msg["content"] = [c for c in msg["content"] if c.get("type") != "reasoning"]
    fixed.append(json.dumps(obj))
rollout_path.write_text("\n".join(fixed) + "\n", encoding="utf-8")
```

---

### Runbook 3: Restoring Native ChatGPT.app / Codex Configuration

**Symptom:**
ChatGPT.app dropdown only lists custom models or crashes on startup.

**Resolution:**
1. Verify `~/.codex/config.toml` has no `model_catalog_json` line.
2. Ensure top-level settings are native:
   ```toml
   model = "gpt-6.1-sol"
   model_reasoning_effort = "low"
   ```
3. Remove or archive any stale `~/.codex/vibesetup-models.json`.
4. Relaunch `/Applications/ChatGPT.app`.

---

### Runbook 4: Configuration Drift Verification

**Symptom:**
Client configuration files out of sync with repository templates.

**Verification Command:**
```bash
python3 scripts/render_configs.py --check-drift
```

**Expected Result:**
```
=== Sovereign AI Mesh Drift Check ===
Checked 17 scripts on host (darwin).
SUCCESS: 0 drift detected. Host is 100% in sync with repository.
```

**Remediation (if drifted):**
```bash
python3 scripts/render_configs.py --deploy
```

---

## 8. CLI & Cheatsheet Quick Reference

Quick commands across terminal tools and IDEs:

| Tier | Model | CLI Usage | Purpose |
| :--- | :--- | :--- | :--- |
| **Local Silicon (`vibe-`)** | `vibe-fast` | `mods -m vibe-fast "prompt"`<br>`aichat -m litellm:vibe-fast`<br>`ask-fast "question"` | Scaffolding, quick review, formatting (RTX 5080, $0 metered) |
| **Local Silicon (`vibe-`)** | `vibe-research` | `vibe-research "topic"`<br>`ask-research "question"` | Internet search & cited research (Sonar + Tavily fallback) |
| **Flat Subscription (`subs-`)** | `subs-gpt-developer` | `codex -p developer`<br>`aichat -m litellm:subs-gpt-developer` | Core interactive implementation (ChatGPT Plus sub, $0 metered) |
| **Flat Subscription (`subs-`)** | `subs-gpt-architect` | `codex -p architect`<br>`aichat -m litellm:subs-gpt-architect` | Complex architecture, large refactoring (ChatGPT Plus sub) |
| **Flat Subscription (`subs-`)** | `subs-gpt-specialist` | `codex -p specialist`<br>`aichat -m litellm:subs-gpt-specialist` | High-stakes edge-case review (ChatGPT Plus sub) |
| **Metered Credits (`cred-`)** | `cred-gemini-developer` | `aichat -m litellm:cred-gemini-developer`<br>`ask-flash "question"` | Large context failover (1M tokens, OpenRouter credits) |
| **Metered Credits (`cred-`)** | `cred-gemini-architect` | `aichat -m litellm:cred-gemini-architect`<br>`ask-argon "question"` | Deep reasoning audit failover (1M tokens, OpenRouter credits) |

### Hotkey Triggers
- **macOS:** `Super + >` or `Super + <` toggles the AeroSpace floating Cheatsheet HUD overlay.
- **Windows:** `Super + SC056` (`Win + <`) toggles the native Komorebi AutoHotkey HUD overlay.

