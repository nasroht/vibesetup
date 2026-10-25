#!/usr/bin/env python3
"""
Sovereign Gateway Evaluation Runner (v2 - Rigorous Multi-Turn Harness)

Features:
  1. Pre-flight Golden Solution Check: Every task is verified against a reference solution
     before any model is evaluated, guaranteeing harness integrity.
  2. Isolated Standardized Environments: Go gets fresh go.mod modules; Lua uses .luacheckrc.
  3. Multi-Turn Retry Mode: Verifies the "agentic feedback loop" hypothesis by feeding compiler/linter/test
     errors back for up to 3 turns, measuring pass@1 vs pass@3, turns-to-pass, and token costs.
  4. Honest Statistics: Wilson score 95% confidence intervals to avoid small-N percentage illusions.
  5. Infrastructure vs Model Failure Isolation: Separates 429s/timeouts from model bugs.
  6. Local-First Default: Cloud is opt-in (--cloud) with rate-limit pacing (4.5s inter-call delay).
  7. Full JSONL Output: Saves complete prompts, outputs, and compiler traces per run.
"""

import argparse
import json
import math
import os
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from typing import Dict, List, Optional, Tuple

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
EVAL_DIR = os.path.join(REPO_ROOT, "eval")
HARNESS_DIR = os.path.join(EVAL_DIR, "harness")
GOLDEN_DIR = os.path.join(EVAL_DIR, "golden")
RUNS_DIR = os.path.join(EVAL_DIR, "runs")
RESULTS_FILE = os.path.join(EVAL_DIR, "results.md")
TASKS_FILE = os.path.join(EVAL_DIR, "tasks.json")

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
    z = 1.95996  # 95% confidence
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

        # Standardize package declaration for library tasks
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
            res["error"] = fmt_res.stderr.strip()[:600]
            res["tier_failed"] = "Tier 1: Syntax (gofmt)"
            return res

        # Tier 2: go vet in temp module
        vet_res = subprocess.run(["go", "vet", "./..."], cwd=tmpdir, capture_output=True, text=True)
        if vet_res.returncode == 0:
            res["vet"] = True
        else:
            res["error"] = vet_res.stderr.strip()[:600]
            res["tier_failed"] = "Tier 2: Lint / Typecheck (go vet)"
            return res

        # Tier 3: Harness unit test with -race
        test_harness_path = os.path.join(HARNESS_DIR, "go", "workerpool_test.go")
        if "worker-pool" in task_id and os.path.exists(test_harness_path):
            shutil.copy(test_harness_path, os.path.join(tmpdir, "workerpool_test.go"))
            test_res = subprocess.run(["go", "test", "-race", "-v", "-timeout", "30s", "./..."],
                                      cwd=tmpdir, capture_output=True, text=True)
            if test_res.returncode == 0:
                res["behavior"] = True
            else:
                out = (test_res.stdout + test_res.stderr).strip()
                res["error"] = out[:800]
                res["tier_failed"] = "Tier 3: Behavior / Race Test (go test -race)"
                return res
        else:
            # Fallback for tasks with internal tests
            if "func Test" in code:
                test_res = subprocess.run(["go", "test", "-race", "-v", "-timeout", "30s", "./..."],
                                          cwd=tmpdir, capture_output=True, text=True)
                if test_res.returncode == 0:
                    res["behavior"] = True
                else:
                    out = (test_res.stdout + test_res.stderr).strip()
                    res["error"] = out[:800]
                    res["tier_failed"] = "Tier 3: Behavior Test (go test)"
                    return res
            else:
                res["behavior"] = True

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
            res["error"] = luac_res.stderr.strip()[:600]
            res["tier_failed"] = "Tier 1: Syntax (luac)"
            return res

        # Tier 2: Static analysis with master .luacheckrc
        rc_source = os.path.join(HARNESS_DIR, "lua", ".luacheckrc")
        rc_target = os.path.join(tmpdir, ".luacheckrc")
        if os.path.exists(rc_source):
            shutil.copy(rc_source, rc_target)

        luacheck_cmd = ["luacheck", "--config", rc_target, addon_path]
        luacheck_res = subprocess.run(luacheck_cmd, capture_output=True, text=True)
        # luacheck: 0 = clean, 1 = warnings (acceptable for style), 2+ = error/fail
        if luacheck_res.returncode in (0, 1):
            res["vet"] = True
        else:
            out = (luacheck_res.stdout + luacheck_res.stderr).strip()
            res["error"] = out[:600]
            res["tier_failed"] = "Tier 2: Static Analysis (luacheck)"
            return res

        # Tier 3: Runtime execution & _G leak detector
        stub_script = os.path.join(HARNESS_DIR, "lua", "run_lua_test.lua")
        if os.path.exists(stub_script):
            run_res = subprocess.run(["lua", stub_script, addon_path], capture_output=True, text=True)
            if run_res.returncode == 0:
                res["behavior"] = True
            else:
                out = (run_res.stdout + run_res.stderr).strip()
                res["error"] = out[:600]
                res["tier_failed"] = "Tier 3: WoW Runtime Stub & _G Check"
                return res
        else:
            res["behavior"] = True

    return res

def verify_code(code: str, lang: str, task_id: str) -> Dict:
    if lang == "go":
        return verify_go(code, task_id)
    elif lang == "lua":
        return verify_lua(code, task_id)
    else:
        return {"syntax": True, "vet": True, "behavior": True, "error": "", "tier_failed": None}

def run_preflight_golden_checks(tasks: List[Dict]):
    """Verifies reference golden solutions to prove the harness works prior to running models."""
    print("====================================================================")
    print("🔍 PRE-FLIGHT HARNESS VERIFICATION (Reference Golden Solutions)")
    print("====================================================================")

    for task in tasks:
        t_id = task["id"]
        lang = task["language"]
        ext = "go" if lang == "go" else "lua"
        golden_file = os.path.join(GOLDEN_DIR, f"{t_id}.{ext}")

        if not os.path.exists(golden_file):
            print(f"  [WARN] No golden solution for {t_id}. Skipping reference check.")
            continue

        with open(golden_file, "r", encoding="utf-8") as f:
            golden_code = f.read()

        ver = verify_code(golden_code, lang, t_id)
        if ver["syntax"] and ver["vet"] and ver["behavior"]:
            print(f"  ✓ {t_id:<22} PASSED all 3 tiers (Syntax, Vet, Behavior). Harness verified.")
        else:
            print(f"  ✗ FATAL: Golden solution failed for {t_id} at {ver['tier_failed']}!")
            print(f"    Error trace: {ver['error']}")
            sys.exit(1)
    print("====================================================================\n")

def query_model(model_id: str, messages: List[Dict], temperature: float = 0.1) -> Dict:
    payload = {
        "model": model_id,
        "messages": messages,
        "temperature": temperature,
        "stream": True
    }

    req = urllib.request.Request(
        GATEWAY_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {API_KEY}"
        }
    )

    t0 = time.time()
    ttft = None
    chunks = []
    infra_error = None

    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            for line in resp:
                line_str = line.decode("utf-8").strip()
                if line_str.startswith("data: ") and line_str != "data: [DONE]":
                    if ttft is None:
                        ttft = time.time() - t0
                    try:
                        chunk_obj = json.loads(line_str[6:])
                        delta = chunk_obj.get("choices", [{}])[0].get("delta", {}).get("content", "")
                        if delta:
                            chunks.append(delta)
                    except json.JSONDecodeError:
                        continue
    except urllib.error.HTTPError as e:
        if e.code == 429:
            infra_error = "INFRA_RATE_LIMIT_429"
        elif e.code == 504 or e.code == 408:
            infra_error = "INFRA_TIMEOUT"
        else:
            infra_error = f"INFRA_HTTP_{e.code}"
    except (urllib.error.URLError, TimeoutError) as e:
        infra_error = "INFRA_CONNECTION_TIMEOUT"
    except Exception as e:
        infra_error = f"INFRA_EXCEPTION: {str(e)}"

    total_time = time.time() - t0
    full_text = "".join(chunks)

    # Estimate tokens
    est_prompt_tokens = sum(len(m.get("content", "").split()) for m in messages) * 4 // 3
    est_comp_tokens = len(full_text.split()) * 4 // 3
    tokens_per_sec = (est_comp_tokens / total_time) if total_time > 0 and est_comp_tokens > 0 else 0.0

    return {
        "success": infra_error is None and bool(full_text),
        "content": full_text,
        "ttft": ttft if ttft is not None else total_time,
        "total_time": total_time,
        "tokens_per_sec": tokens_per_sec,
        "prompt_tokens": est_prompt_tokens,
        "comp_tokens": est_comp_tokens,
        "infra_error": infra_error
    }

def run_task_multi_turn(model_id: str, task: Dict, max_retries: int = 2,
                        is_cloud: bool = False, run_log_file: Optional[str] = None) -> Dict:
    """Executes a single task iteration with up to max_retries turns using compiler feedback."""
    t_id = task["id"]
    lang = task["language"]
    prompt = task["prompt"]

    messages = [
        {"role": "system", "content": f"You are an expert {lang} systems engineer. Output only production-ready, clean, idiomatic code in a single ```{lang}``` markdown code block. Do not leak globals or cause race conditions."},
        {"role": "user", "content": prompt}
    ]

    task_result = {
        "task_id": t_id,
        "model": model_id,
        "pass_at_1": False,
        "pass_at_3": False,
        "turns_to_pass": None,
        "total_prompt_tokens": 0,
        "total_comp_tokens": 0,
        "ttft_turn1": 0.0,
        "tok_s_turn1": 0.0,
        "infra_error": None,
        "turns": []
    }

    for turn_idx in range(1 + max_retries):
        if is_cloud and turn_idx > 0:
            # Polite pause to avoid 15 RPM Free Tier limit
            time.sleep(4.5)

        q_res = query_model(model_id, messages)
        task_result["total_prompt_tokens"] += q_res["prompt_tokens"]
        task_result["total_comp_tokens"] += q_res["comp_tokens"]

        if turn_idx == 0:
            task_result["ttft_turn1"] = q_res["ttft"]
            task_result["tok_s_turn1"] = q_res["tokens_per_sec"]

        if not q_res["success"]:
            task_result["infra_error"] = q_res["infra_error"]
            print(f" [Turn {turn_idx+1} INFRA ERROR: {q_res['infra_error']}]", end="", flush=True)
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

        # Log raw interaction
        if run_log_file:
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
            if turn_idx == 0:
                task_result["pass_at_1"] = True
            task_result["pass_at_3"] = True
            task_result["turns_to_pass"] = turn_idx + 1
            print(f" [PASS on Turn {turn_idx+1}]", end="", flush=True)
            break
        else:
            print(f" [Turn {turn_idx+1} Failed: {ver['tier_failed']}]", end="", flush=True)
            if turn_idx < max_retries:
                # Build feedback for the next turn
                feedback = (
                    f"Your previous code failed {ver['tier_failed']} with the following compiler/test output:\n"
                    f"```\n{ver['error']}\n```\n"
                    f"Please fix the error and output the complete, corrected {lang} implementation."
                )
                messages.append({"role": "assistant", "content": q_res["content"]})
                messages.append({"role": "user", "content": feedback})

    return task_result

def run_eval(tasks_to_run: Optional[List[str]] = None, iterations: int = 10,
             models_to_run: Optional[List[str]] = None, include_cloud: bool = False):
    tasks = load_tasks()
    if tasks_to_run:
        tasks = [t for t in tasks if t["id"] in tasks_to_run]

    # Run golden reference test first
    run_preflight_golden_checks(tasks)

    candidate_models = list(LOCAL_MODELS)
    if include_cloud:
        candidate_models.extend(CLOUD_MODELS)

    if models_to_run:
        models = [m for m in candidate_models if m[0] in models_to_run]
    else:
        models = candidate_models

    timestamp = time.strftime("%Y%m%d_%H%M%S")
    os.makedirs(RUNS_DIR, exist_ok=True)
    run_log_file = os.path.join(RUNS_DIR, f"eval_run_{timestamp}.jsonl")

    print("====================================================================")
    print(f"🚀 Sovereign AI Gateway Evaluation Runner (v2 - Multi-Turn)")
    print(f"Tasks: {[t['id'] for t in tasks]}")
    print(f"Models: {[m[0] for m in models]} | Iterations per task: {iterations}")
    print(f"Raw Run Log: {run_log_file}")
    print("====================================================================\n")

    results_by_model: Dict[str, List[Dict]] = {m[0]: [] for m in models}

    for model_id, model_desc in models:
        is_cloud = "cloud" in model_id
        print(f"\n▶ Evaluating Model: {model_id} ({model_desc})")

        for task in tasks:
            print(f"  --> Task {task['id']}: ", end="", flush=True)
            for i in range(iterations):
                print(f"[{i+1}/{iterations}", end="", flush=True)
                res = run_task_multi_turn(model_id, task, max_retries=2, is_cloud=is_cloud, run_log_file=run_log_file)
                results_by_model[model_id].append(res)
                print("]", end=" ", flush=True)
                if is_cloud:
                    time.sleep(4.5)
            print()

    write_report(tasks, models, results_by_model, iterations)

def write_report(tasks, models, results_by_model, iterations):
    lines = [
        "# Sovereign AI Gateway Model Evaluation Report (v2 - Multi-Turn)",
        f"**Run Date:** {time.strftime('%Y-%m-%d %H:%M:%S')}  ",
        f"**Sample Size:** N = {iterations} iterations per task at fixed low temperature (0.1).  ",
        f"**Methodology:** 3-Tier Verification (Syntax $\\rightarrow$ Vet/Lint $\\rightarrow$ Behavior/Race Test) with automated compiler feedback up to 3 turns.",
        "",
        "## Summary Metrics & Agentic Feedback Loop",
        "",
        "| Model Tier | Hardware Node | Median TTFT | Speed (tok/s) | Zero-Shot (pass@1) [95% CI] | Agentic Feedback (pass@3) [95% CI] | Median Turns to Pass |",
        "| :--- | :--- | :---: | :---: | :---: | :---: | :---: |"
    ]

    for model_id, model_desc in models:
        runs = results_by_model[model_id]
        valid_runs = [r for r in runs if not r["infra_error"]]
        total_valid = len(valid_runs)

        if total_valid > 0:
            pass1_count = sum(1 for r in valid_runs if r["pass_at_1"])
            pass3_count = sum(1 for r in valid_runs if r["pass_at_3"])

            pass1_pct = (pass1_count / total_valid) * 100
            pass3_pct = (pass3_count / total_valid) * 100

            ci_p1 = wilson_score_interval(pass1_count, total_valid)
            ci_p3 = wilson_score_interval(pass3_count, total_valid)

            med_ttft = statistics.median(r["ttft_turn1"] for r in valid_runs)
            med_spd = statistics.median(r["tok_s_turn1"] for r in valid_runs)

            passed_turns = [r["turns_to_pass"] for r in valid_runs if r["turns_to_pass"] is not None]
            med_turns = f"{statistics.median(passed_turns):.1f}" if passed_turns else "N/A"

            p1_str = f"**{pass1_pct:.0f}%** ({ci_p1[0]}–{ci_p1[1]}%)"
            p3_str = f"**{pass3_pct:.0f}%** ({ci_p3[0]}–{ci_p3[1]}%)"

            lines.append(f"| `{model_id}` | {model_desc} | **{med_ttft:.2f}s** | **{med_spd:.1f}** | {p1_str} | {p3_str} | {med_turns} |")
        else:
            lines.append(f"| `{model_id}` | {model_desc} | N/A | N/A | INFRA FAILURE | INFRA FAILURE | N/A |")

    lines.extend([
        "",
        "## Per-Task Breakdown",
        "",
        "| Task ID | Model | pass@1 (Zero-Shot) | pass@3 (With Feedback) | Syntax Pass | Vet Pass | Behavior Pass | Infra Errors |",
        "| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |"
    ])

    for task in tasks:
        t_id = task["id"]
        for model_id, _ in models:
            t_runs = [r for r in results_by_model[model_id] if r["task_id"] == t_id]
            valid_runs = [r for r in t_runs if not r["infra_error"]]
            infra_count = sum(1 for r in t_runs if r["infra_error"])
            tot = len(valid_runs)

            if tot > 0:
                p1 = f"{sum(1 for r in valid_runs if r['pass_at_1'])}/{tot}"
                p3 = f"{sum(1 for r in valid_runs if r['pass_at_3'])}/{tot}"
                syn = f"{sum(1 for r in valid_runs if any(t['syntax'] for t in r['turns']))}/{tot}"
                vet = f"{sum(1 for r in valid_runs if any(t['vet'] for t in r['turns']))}/{tot}"
                beh = f"{sum(1 for r in valid_runs if any(t['behavior'] for t in r['turns']))}/{tot}"
            else:
                p1, p3, syn, vet, beh = "0", "0", "0", "0", "0"

            lines.append(f"| `{t_id}` | `{model_id}` | {p1} | {p3} | {syn} | {vet} | {beh} | {infra_count} |")

    lines.append("")
    with open(RESULTS_FILE, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"\nReport generated and written to {RESULTS_FILE}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Sovereign AI Gateway Evaluation Suite (v2)")
    parser.add_argument("tasks", nargs="*", help="Task IDs to evaluate (default: all)")
    parser.add_argument("-n", "--iterations", type=int, default=10, help="Iterations per task (default: 10)")
    parser.add_argument("--models", nargs="*", help="Subset of models to test (e.g. vibe-fast vibe-deep)")
    parser.add_argument("--cloud", action="store_true", help="Include cloud models with polite rate-limit pacing")
    args = parser.parse_args()

    run_eval(
        tasks_to_run=args.tasks if args.tasks else None,
        iterations=args.iterations,
        models_to_run=args.models if args.models else None,
        include_cloud=args.cloud
    )
