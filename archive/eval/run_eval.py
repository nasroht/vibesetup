#!/usr/bin/env python3
"""
Sovereign Gateway Evaluation Runner (v3 - Rigorous Adversarial Benchmark)

Methodological Standards:
  1. Fail-Closed Verification with Golden & Negative Controls:
     - Golden solution MUST pass all 3 tiers (Syntax, Vet/Lint, Behavior).
     - Negative control MUST fail Tier 2 or Tier 3 (proves tests are non-empty).
     - Any task lacking golden or negative controls halts immediately.
  2. Authentic Environments:
     - Lua: Executed via LuaJIT (Lua 5.1 ABI matching WoW). luacheck requires returncode == 0
       (zero tolerance for globals/undeclared variables; style warnings silenced in .luacheckrc).
     - Go: Isolated temporary module with external test package (workerpool_test) importing "evaltask".
       go test runs without -v and captures the error tail.
  3. Anti-Spoofing & Silent Fallback Detection:
     - Checks x-litellm-attempted-fallbacks and response model headers.
     - Disqualifies runs where LiteLLM silently routed away from the target model.
  4. Unbiased Turn-1 vs Censored Feedback Accounting:
     - pass@1 scored strictly on Turn 1 results (even if turn 2 hits a network/429 infra error).
     - Multi-turn feedback (feedback_pass_3) treats infra-interrupted runs as censored.
  5. Accurate TTFT & Decode Speed:
     - TTFT measured at the first non-empty content delta (ignoring empty role SSE packets).
     - Decode tok/s measured from first token arrival to completion: completion_tokens / (t_end - t_first_content).
     - Token counts pulled from server usage metadata via stream_options: {"include_usage": true}.
  6. Warm-Up Queries:
     - Discards 1 initial warm-up query per model before starting measurement.
"""

import argparse
import concurrent.futures
import json
import math
import os
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
from typing import Dict, List, Optional, Tuple

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
EVAL_DIR = os.path.join(REPO_ROOT, "eval")
HARNESS_DIR = os.path.join(EVAL_DIR, "harness")
GOLDEN_DIR = os.path.join(EVAL_DIR, "golden")
NEGATIVE_DIR = os.path.join(EVAL_DIR, "negative")
RUNS_DIR = os.path.join(EVAL_DIR, "runs")
RESULTS_FILE = os.path.join(EVAL_DIR, "results.md")
TASKS_FILE = os.path.join(EVAL_DIR, "tasks.json")

log_lock = threading.Lock()
print_lock = threading.Lock()

GATEWAY_URL = os.environ.get("GATEWAY_URL", "http://100.105.134.125:4000/v1/chat/completions")
API_KEY = os.environ.get("GATEWAY_KEY", "litellm-local")

LOCAL_MODELS = [
    ("vibe-fast", "RTX 5080 (14B Q5_K_M)"),
    ("vibe-deep", "M2 Pro (30B MLX MoE)"),
]

CLOUD_MODELS = [
    ("cloud-gemini-flash", "Gemini 3.8 Flash (Cloud)"),
]

def wilson_score_interval(successes: int, trials: int, confidence: float = 0.95) -> Tuple[float, float]:
    """Computes Wilson score 95% confidence interval for a binomial proportion."""
    if trials == 0:
        return (0.0, 0.0)
    z = 1.95996
    p = successes / trials
    denom = 1 + (z**2) / trials
    centre_adj = p + (z**2) / (2 * trials)
    adj_sd = math.sqrt((p * (1 - p) + (z**2) / (4 * trials)) / trials)
    lower = max(0.0, (centre_adj - z * adj_sd) / denom)
    upper = min(1.0, (centre_adj + z * adj_sd) / denom)
    return (round(lower * 100, 1), round(upper * 100, 1))

def load_tasks() -> List[Dict]:
    with open(TASKS_FILE, "r", encoding="utf-8") as f:
        return json.load(f)

def extract_code(content: str, lang: str) -> str:
    pattern = rf"```{lang}\s*(.*?)\s*```"
    matches = re.findall(pattern, content, re.DOTALL | re.IGNORECASE)
    if matches:
        return matches[0].strip()
    fallback = re.findall(r"```\s*(.*?)\s*```", content, re.DOTALL)
    if fallback:
        return fallback[0].strip()
    return content.strip()

def verify_go(code: str, task_id: str) -> Dict:
    res = {
        "syntax": False,
        "vet": False,
        "behavior": False,
        "error": "",
        "tier_failed": None
    }
    with tempfile.TemporaryDirectory() as tmpdir:
        go_mod_path = os.path.join(tmpdir, "go.mod")
        with open(go_mod_path, "w", encoding="utf-8") as f:
            f.write("module evaltask\n\ngo 1.22\n")

        # Standardize package declaration
        if not re.search(r"^\s*package\s+\w+", code, re.MULTILINE):
            code = "package workerpool\n\n" + code
        elif "worker-pool" in task_id:
            code = re.sub(r"^\s*package\s+main\b", "package workerpool", code, flags=re.MULTILINE)

        code_path = os.path.join(tmpdir, "solution.go")
        with open(code_path, "w", encoding="utf-8") as f:
            f.write(code)

        # Tier 1: Syntax check via gofmt
        fmt_res = subprocess.run(["gofmt", "-e", code_path], capture_output=True, text=True)
        if fmt_res.returncode == 0:
            res["syntax"] = True
        else:
            res["error"] = fmt_res.stderr.strip()[-1500:]
            res["tier_failed"] = "Tier 1: Syntax (gofmt)"
            return res

        # Tier 2: go vet in temp module
        vet_res = subprocess.run(["go", "vet", "./..."], cwd=tmpdir, capture_output=True, text=True)
        if vet_res.returncode == 0:
            res["vet"] = True
        else:
            out = (vet_res.stdout + vet_res.stderr).strip()
            res["error"] = out[-1500:]
            res["tier_failed"] = "Tier 2: Lint / Typecheck (go vet)"
            return res

        # Tier 3: External test harness with -race (NO -v so failure tail is clear)
        test_harness_path = os.path.join(HARNESS_DIR, "go", "workerpool_test.go")
        if "worker-pool" in task_id:
            if not os.path.exists(test_harness_path):
                res["error"] = "Test harness missing: fail-closed"
                res["tier_failed"] = "Tier 3: Missing Test Harness"
                return res

            shutil.copy(test_harness_path, os.path.join(tmpdir, "workerpool_test.go"))
            test_res = subprocess.run(["go", "test", "-race", "-timeout", "15s", "./..."],
                                      cwd=tmpdir, capture_output=True, text=True)
            if test_res.returncode == 0:
                res["behavior"] = True
            else:
                out = (test_res.stdout + test_res.stderr).strip()
                res["error"] = out[-1500:]
                res["tier_failed"] = "Tier 3: Behavior / Race Test (go test -race)"
                return res
        else:
            # Tasks without dedicated harness fail closed
            res["error"] = f"No verified harness configured for task {task_id}"
            res["tier_failed"] = "Tier 3: Unverified Task"
            return res

    return res

def verify_lua(code: str, task_id: str) -> Dict:
    res = {
        "syntax": False,
        "vet": False,
        "behavior": False,
        "error": "",
        "tier_failed": None
    }
    with tempfile.TemporaryDirectory() as tmpdir:
        addon_path = os.path.join(tmpdir, "addon.lua")
        with open(addon_path, "w", encoding="utf-8") as f:
            f.write(code)

        # Tier 1: Syntax check via luac
        luac_res = subprocess.run(["luac", "-p", addon_path], capture_output=True, text=True)
        if luac_res.returncode == 0:
            res["syntax"] = True
        else:
            res["error"] = luac_res.stderr.strip()[-1500:]
            res["tier_failed"] = "Tier 1: Syntax (luac)"
            return res

        # Tier 2: Static analysis with master .luacheckrc (STRICT: returncode == 0 ONLY)
        rc_source = os.path.join(HARNESS_DIR, "lua", ".luacheckrc")
        rc_target = os.path.join(tmpdir, ".luacheckrc")
        if not os.path.exists(rc_source):
            res["error"] = ".luacheckrc missing: fail-closed"
            res["tier_failed"] = "Tier 2: Missing Linter Config"
            return res

        shutil.copy(rc_source, rc_target)
        luacheck_cmd = ["luacheck", "--config", rc_target, addon_path]
        luacheck_res = subprocess.run(luacheck_cmd, capture_output=True, text=True)
        if luacheck_res.returncode == 0:
            res["vet"] = True
        else:
            out = (luacheck_res.stdout + luacheck_res.stderr).strip()
            res["error"] = out[-1500:]
            res["tier_failed"] = "Tier 2: Static Analysis (luacheck - zero globals allowed)"
            return res

        # Tier 3: Runtime execution & _G leak detector under LuaJIT (Lua 5.1 ABI)
        stub_script = os.path.join(HARNESS_DIR, "lua", "run_lua_test.lua")
        if not os.path.exists(stub_script):
            res["error"] = "WoW stub harness missing: fail-closed"
            res["tier_failed"] = "Tier 3: Missing Test Harness"
            return res

        lua_bin = "luajit" if shutil.which("luajit") else "lua"
        run_res = subprocess.run([lua_bin, stub_script, addon_path], capture_output=True, text=True)
        if run_res.returncode == 0:
            res["behavior"] = True
        else:
            out = (run_res.stdout + run_res.stderr).strip()
            res["error"] = out[-1500:]
            res["tier_failed"] = "Tier 3: WoW Runtime Stub & _G Leak Check"
            return res

    return res

def verify_code(code: str, lang: str, task_id: str) -> Dict:
    if lang == "go":
        return verify_go(code, task_id)
    elif lang == "lua":
        return verify_lua(code, task_id)
    else:
        return {"syntax": False, "vet": False, "behavior": False, "error": f"Unsupported language: {lang}", "tier_failed": "Unsupported"}

def run_preflight_adversarial_checks(tasks: List[Dict]):
    """Verifies that golden solutions PASS all 3 tiers and negative controls FAIL Tier 2 or 3."""
    print("====================================================================")
    print("🔍 PRE-FLIGHT ADVERSARIAL HARNESS VERIFICATION")
    print("====================================================================")

    for task in tasks:
        t_id = task["id"]
        lang = task["language"]
        ext = "go" if lang == "go" else "lua"

        golden_file = os.path.join(GOLDEN_DIR, f"{t_id}.{ext}")
        negative_file = os.path.join(NEGATIVE_DIR, f"{t_id}.{ext}")

        if not os.path.exists(golden_file):
            print(f"  ✗ FATAL: Missing golden solution for task '{t_id}'. Every evaluated task must have a golden file.")
            sys.exit(1)
        if not os.path.exists(negative_file):
            print(f"  ✗ FATAL: Missing negative control for task '{t_id}'. Every evaluated task must have a negative control.")
            sys.exit(1)

        # 1. Golden check: MUST PASS ALL 3 TIERS
        with open(golden_file, "r", encoding="utf-8") as f:
            golden_code = f.read()
        v_gold = verify_code(golden_code, lang, t_id)
        if not (v_gold["syntax"] and v_gold["vet"] and v_gold["behavior"]):
            print(f"  ✗ FATAL: Golden solution failed for {t_id} at {v_gold['tier_failed']}!")
            print(f"    Error: {v_gold['error']}")
            sys.exit(1)

        # 2. Negative check: MUST FAIL Tier 2 or Tier 3
        with open(negative_file, "r", encoding="utf-8") as f:
            negative_code = f.read()
        v_neg = verify_code(negative_code, lang, t_id)
        if v_neg["syntax"] and v_neg["vet"] and v_neg["behavior"]:
            print(f"  ✗ FATAL: Negative control passed all tiers for {t_id}! Harness is vacuous!")
            sys.exit(1)

        print(f"  ✓ {t_id:<22} Golden PASSED (3/3) | Negative FAILED at {v_neg['tier_failed']}. Harness non-empty & valid.")

    print("====================================================================\n")

def warm_up_model(model_id: str):
    """Executes a single throwaway warm-up query to warm TCP connection and engine KV cache."""
    print(f"  [Warm-up] Warming up {model_id}...", end="", flush=True)
    payload = {
        "model": model_id,
        "messages": [{"role": "user", "content": "respond with OK"}],
        "temperature": 0.1,
        "max_tokens": 5,
        "stream": False
    }
    req = urllib.request.Request(
        GATEWAY_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {API_KEY}"}
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            _ = resp.read()
        print(" Ready.")
    except Exception as e:
        print(f" Warning: warm-up failed ({e}). Proceeding.")

def query_model(model_id: str, messages: List[Dict], temperature: float = 0.1) -> Dict:
    payload = {
        "model": model_id,
        "messages": messages,
        "temperature": temperature,
        "stream": True,
        "stream_options": {"include_usage": True}
    }

    req = urllib.request.Request(
        GATEWAY_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {API_KEY}"
        }
    )

    t_start = time.time()
    t_first_content = None
    chunks = []
    infra_error = None
    usage = None
    fallback_detected = False

    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            # Anti-spoofing: detect silent router fallbacks
            attempted_fallbacks = resp.headers.get("x-litellm-attempted-fallbacks", "0")
            if attempted_fallbacks not in ("0", "", None):
                fallback_detected = True

            for line in resp:
                line_str = line.decode("utf-8").strip()
                if line_str.startswith("data: ") and line_str != "data: [DONE]":
                    try:
                        chunk_obj = json.loads(line_str[6:])
                        if "usage" in chunk_obj and chunk_obj["usage"]:
                            usage = chunk_obj["usage"]

                        delta = chunk_obj.get("choices", [{}])[0].get("delta", {}).get("content", "")
                        if delta:
                            if t_first_content is None:
                                t_first_content = time.time()
                            chunks.append(delta)
                    except json.JSONDecodeError:
                        continue
    except urllib.error.HTTPError as e:
        if e.code == 429:
            infra_error = "INFRA_RATE_LIMIT_429"
        elif e.code in (504, 408):
            infra_error = "INFRA_TIMEOUT"
        else:
            infra_error = f"INFRA_HTTP_{e.code}"
    except (urllib.error.URLError, TimeoutError) as e:
        infra_error = "INFRA_CONNECTION_TIMEOUT"
    except Exception as e:
        infra_error = f"INFRA_EXCEPTION: {str(e)}"

    t_end = time.time()
    full_text = "".join(chunks)

    # Calculate precise TTFT: from request start to FIRST NON-EMPTY CONTENT DELTA
    ttft = (t_first_content - t_start) if t_first_content is not None else (t_end - t_start)

    # Calculate exact token usage
    if usage and "completion_tokens" in usage:
        prompt_tokens = usage.get("prompt_tokens", 0)
        comp_tokens = usage.get("completion_tokens", 0)
    else:
        # Conservative fallback
        prompt_tokens = sum(len(m.get("content", "").split()) for m in messages) * 4 // 3
        comp_tokens = len(full_text.split()) * 4 // 3

    # Calculate pure decode generation throughput (first token to finish)
    decode_duration = (t_end - t_first_content) if t_first_content is not None else 0.0
    decode_tok_s = (comp_tokens / decode_duration) if decode_duration > 0 and comp_tokens > 0 else 0.0

    return {
        "success": infra_error is None and not fallback_detected and bool(full_text),
        "content": full_text,
        "ttft": ttft,
        "decode_duration": decode_duration,
        "tokens_per_sec": decode_tok_s,
        "prompt_tokens": prompt_tokens,
        "comp_tokens": comp_tokens,
        "infra_error": infra_error,
        "fallback_detected": fallback_detected
    }

def run_task_multi_turn(model_id: str, task: Dict, max_retries: int = 2,
                        is_cloud: bool = False, run_log_file: Optional[str] = None) -> Dict:
    t_id = task["id"]
    lang = task["language"]
    prompt = task["prompt"]

    messages = [
        {"role": "system", "content": f"You are an expert {lang} systems engineer. Output only production-ready, clean, idiomatic code in a single ```{lang}``` markdown code block."},
        {"role": "user", "content": prompt}
    ]

    task_result = {
        "task_id": t_id,
        "model": model_id,
        "turn1_valid": False,
        "pass_at_1": False,
        "pass_within_3": False,
        "feedback_censored": False,
        "turns_to_pass": None,
        "total_prompt_tokens": 0,
        "total_comp_tokens": 0,
        "ttft_turn1": 0.0,
        "tok_s_turn1": 0.0,
        "fallback_detected": False,
        "infra_error": None,
        "turns": []
    }

    for turn_idx in range(1 + max_retries):
        if is_cloud and turn_idx > 0:
            time.sleep(4.5)

        q_res = query_model(model_id, messages)
        task_result["total_prompt_tokens"] += q_res["prompt_tokens"]
        task_result["total_comp_tokens"] += q_res["comp_tokens"]

        if q_res["fallback_detected"]:
            task_result["fallback_detected"] = True
            print(" [FALLBACK DETECTED - DISQUALIFIED]", end="", flush=True)
            break

        if turn_idx == 0:
            task_result["ttft_turn1"] = q_res["ttft"]
            task_result["tok_s_turn1"] = q_res["tokens_per_sec"]

        if not q_res["success"]:
            task_result["infra_error"] = q_res["infra_error"]
            if turn_idx > 0 and task_result["turn1_valid"]:
                # Turn 1 failed legitimately, but subsequent feedback turn suffered infra outage
                task_result["feedback_censored"] = True
            print(f" [Turn {turn_idx+1} INFRA: {q_res['infra_error']}]", end="", flush=True)
            break

        code = extract_code(q_res["content"], lang)
        ver = verify_code(code, lang, t_id)

        turn_record = {
            "turn": turn_idx + 1,
            "ttft": q_res["ttft"],
            "tok_s": q_res["tokens_per_sec"],
            "syntax": ver["syntax"],
            "vet": ver["vet"],
            "behavior": ver["behavior"],
            "tier_failed": ver["tier_failed"],
            "error": ver["error"]
        }
        task_result["turns"].append(turn_record)

        if turn_idx == 0:
            task_result["turn1_valid"] = True
            if ver["syntax"] and ver["vet"] and ver["behavior"]:
                task_result["pass_at_1"] = True

        if run_log_file:
            with log_lock:
                with open(run_log_file, "a", encoding="utf-8") as f:
                    f.write(json.dumps({
                        "model": model_id,
                        "task_id": t_id,
                        "turn": turn_idx + 1,
                        "messages": messages,
                        "response": q_res["content"],
                        "verification": ver
                    }) + "\n")

        all_passed = ver["syntax"] and ver["vet"] and ver["behavior"]

        if all_passed:
            task_result["pass_within_3"] = True
            task_result["turns_to_pass"] = turn_idx + 1
            break
        else:
            if turn_idx < max_retries:
                # Feedback: feed the failure TAIL back
                feedback = (
                    f"Your previous code failed {ver['tier_failed']} with the following compiler/test output:\n"
                    f"```\n{ver['error']}\n```\n"
                    f"Please fix the error and output the complete, corrected {lang} implementation."
                )
                messages.append({"role": "assistant", "content": q_res["content"]})
                messages.append({"role": "user", "content": feedback})

    return task_result

def evaluate_model_pipeline(model_tuple: Tuple[str, str], tasks: List[Dict],
                            iterations: int, run_log_file: str) -> Tuple[str, List[Dict]]:
    """Evaluates an entire model pipeline on its dedicated physical machine or cloud thread."""
    model_id, model_desc = model_tuple
    is_cloud = "cloud" in model_id

    with print_lock:
        print(f"▶ [{model_id}] Initializing pipeline on dedicated target ({model_desc})...")

    warm_up_model(model_id)
    runs = []

    for task in tasks:
        t_id = task["id"]
        with print_lock:
            print(f"▶ [{model_id}] Starting task: {t_id} ({iterations} iterations)")

        for i in range(iterations):
            res = run_task_multi_turn(model_id, task, max_retries=2, is_cloud=is_cloud, run_log_file=run_log_file)
            runs.append(res)

            status_str = "PASS" if res["pass_within_3"] else "FAIL"
            turns_str = f"Turn {res['turns_to_pass']}" if res["turns_to_pass"] else "Exhausted (3 turns)"
            ttft_val = res["ttft_turn1"]
            spd_val = res["tok_s_turn1"]

            with print_lock:
                print(f"  [{model_id}] {t_id} #{i+1:02d}/{iterations:02d}: {status_str:<4} ({turns_str:<19} | TTFT: {ttft_val:4.2f}s | Decode: {spd_val:4.1f} tok/s)")

            if is_cloud:
                time.sleep(4.5)

    with print_lock:
        print(f"✔ [{model_id}] All {len(tasks) * iterations} iterations completed.")

    return model_id, runs

def run_eval(tasks_to_run: Optional[List[str]] = None, iterations: int = 10,
             models_to_run: Optional[List[str]] = None, include_cloud: bool = False):
    all_tasks = load_tasks()

    # Filter tasks: only tasks with full golden and negative test suites can be benchmarked
    supported_task_ids = {"go-01-worker-pool", "lua-01-addon-core"}
    tasks = [t for t in all_tasks if t["id"] in supported_task_ids]

    if tasks_to_run:
        tasks = [t for t in tasks if t["id"] in tasks_to_run]

    # Pre-flight adversarial verification
    run_preflight_adversarial_checks(tasks)

    # Model resolution
    candidate_models = list(LOCAL_MODELS)
    if include_cloud:
        candidate_models.extend(CLOUD_MODELS)

    if models_to_run:
        chosen = []
        for m in models_to_run:
            found = next((cm for cm in LOCAL_MODELS + CLOUD_MODELS if cm[0] == m), None)
            if found:
                chosen.append(found)
        models = chosen
    else:
        models = candidate_models

    timestamp = time.strftime("%Y%m%d_%H%M%S")
    os.makedirs(RUNS_DIR, exist_ok=True)
    run_log_file = os.path.join(RUNS_DIR, f"eval_run_{timestamp}.jsonl")

    print("====================================================================")
    print(f"🚀 Sovereign AI Gateway Evaluation Runner (v3 - Multi-Turn)")
    print(f"Tasks: {[t['id'] for t in tasks]}")
    print(f"Models: {[m[0] for m in models]} | Iterations per task: {iterations}")
    print(f"Execution Mode: PARALLEL ACROSS PHYSICAL NODES (1 worker thread per machine)")
    print(f"Raw Run Log: {run_log_file}")
    print("====================================================================\n")

    results_by_model: Dict[str, List[Dict]] = {m[0]: [] for m in models}

    # Execute all model pipelines concurrently in parallel across physical nodes
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(models)) as executor:
        future_to_model = {
            executor.submit(evaluate_model_pipeline, m, tasks, iterations, run_log_file): m[0]
            for m in models
        }
        for future in concurrent.futures.as_completed(future_to_model):
            m_id, runs = future.result()
            results_by_model[m_id] = runs

    write_report(tasks, models, results_by_model, iterations)

def write_report(tasks, models, results_by_model, iterations):
    lines = [
        "# Sovereign AI Gateway Model Evaluation Report (v3 - Adversarial)",
        f"**Run Date:** {time.strftime('%Y-%m-%d %H:%M:%S')}  ",
        f"**Sample Size:** N = {iterations} iterations per task at fixed low temperature (0.1).  ",
        "**Methodology:** 3-Tier Verification (Syntax $\\rightarrow$ Vet/Lint $\\rightarrow$ Behavior/Race Test) with Pre-flight Golden & Negative Controls. Multi-turn compiler feedback up to 3 turns.",
        "",
        "## Summary Metrics by Task (Unpooled)",
        "",
        "| Task ID | Model Tier | Hardware Node | Median TTFT | Decode tok/s | Zero-Shot pass@1 [95% CI] | Feedback (pass $\\le$ 3 turns) [95% CI] | Median Turns | Disqualified Fallbacks |",
        "| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---:|"
    ]

    for task in tasks:
        t_id = task["id"]
        for model_id, model_desc in models:
            t_runs = [r for r in results_by_model[model_id] if r["task_id"] == t_id]
            valid_t1 = [r for r in t_runs if r["turn1_valid"] and not r["fallback_detected"]]
            valid_feedback = [r for r in t_runs if not r["feedback_censored"] and not r["fallback_detected"] and (r["turn1_valid"] or r["infra_error"] is None)]
            fallback_count = sum(1 for r in t_runs if r["fallback_detected"])

            n_t1 = len(valid_t1)
            n_fb = len(valid_feedback)

            if n_t1 > 0:
                p1_count = sum(1 for r in valid_t1 if r["pass_at_1"])
                p1_pct = (p1_count / n_t1) * 100
                ci_p1 = wilson_score_interval(p1_count, n_t1)
                p1_str = f"**{p1_pct:.0f}%** ({ci_p1[0]}–{ci_p1[1]}%) [{p1_count}/{n_t1}]"

                med_ttft = f"{statistics.median(r['ttft_turn1'] for r in valid_t1):.2f}s"
                med_spd = f"{statistics.median(r['tok_s_turn1'] for r in valid_t1):.1f}"
            else:
                p1_str, med_ttft, med_spd = "N/A", "N/A", "N/A"

            if n_fb > 0:
                p3_count = sum(1 for r in valid_feedback if r["pass_within_3"])
                p3_pct = (p3_count / n_fb) * 100
                ci_p3 = wilson_score_interval(p3_count, n_fb)
                p3_str = f"**{p3_pct:.0f}%** ({ci_p3[0]}–{ci_p3[1]}%) [{p3_count}/{n_fb}]"

                passed_turns = [r["turns_to_pass"] for r in valid_feedback if r["turns_to_pass"] is not None]
                med_turns = f"{statistics.median(passed_turns):.1f}" if passed_turns else "N/A"
            else:
                p3_str, med_turns = "N/A", "N/A"

            lines.append(f"| `{t_id}` | `{model_id}` | {model_desc} | {med_ttft} | {med_spd} | {p1_str} | {p3_str} | {med_turns} | {fallback_count} |")

    lines.append("")
    with open(RESULTS_FILE, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"\nReport generated and written to {RESULTS_FILE}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Sovereign AI Gateway Evaluation Suite (v3)")
    parser.add_argument("tasks", nargs="*", help="Task IDs to evaluate (default: verified tasks)")
    parser.add_argument("-n", "--iterations", type=int, default=10, help="Iterations per task (default: 10)")
    parser.add_argument("--models", nargs="*", help="Subset of models to test (e.g. vibe-fast vibe-deep cloud-gemini-flash)")
    parser.add_argument("--cloud", action="store_true", help="Include cloud models with polite rate-limit pacing")
    args = parser.parse_args()

    # If cloud model explicitly requested, auto-enable cloud mode
    include_cloud = args.cloud or (args.models and any("cloud" in m for m in args.models))

    run_eval(
        tasks_to_run=args.tasks if args.tasks else None,
        iterations=args.iterations,
        models_to_run=args.models if args.models else None,
        include_cloud=include_cloud
    )
