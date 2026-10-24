#!/usr/bin/env python3
"""
Sovereign Gateway Eval Runner (3-Tier Verification Suite)
Progressive ladder:
  Tier 1: Syntax (gofmt -e / luac -p)
  Tier 2: Static Analysis & Type Checking (go vet / luacheck)
  Tier 3: Behavioral Execution & Concurrency Safety (go test -race / WoW stub runtime)

Runs N iterations per model (discarding initial cold-start warm-up) and reports
median speeds, median TTFT, and pass rates across all verification tiers.
"""

import argparse
import json
import os
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
import urllib.request

GATEWAY_URL = os.environ.get("GATEWAY_URL", "http://100.105.134.125:4000/v1/chat/completions")
API_KEY = os.environ.get("GATEWAY_KEY", "litellm-local")
TASKS_FILE = os.path.join(os.path.dirname(__file__), "tasks.json")
RESULTS_FILE = os.path.join(os.path.dirname(__file__), "results.md")
HARNESS_DIR = os.path.join(os.path.dirname(__file__), "harness")

MODELS = [
    ("vibe-fast", "RTX 5080 (14B Q5_K_M)"),
    ("vibe-deep", "M2 Pro (30B MLX MoE)"),
    ("cloud-gemini-flash", "Gemini 3.8 Flash"),
]

def load_tasks():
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

def verify_go(code: str, task_id: str) -> dict:
    """3-tier verification ladder for Go code:
       Tier 1: gofmt -e
       Tier 2: go vet
       Tier 3: go test -race (with task test harness)
    """
    res = {
        "syntax": False,
        "vet": False,
        "behavior": False,
        "details": ""
    }
    
    with tempfile.TemporaryDirectory() as tmpdir:
        # 1. Write go.mod
        go_mod_path = os.path.join(tmpdir, "go.mod")
        with open(go_mod_path, "w", encoding="utf-8") as f:
            f.write("module evaltask\n\ngo 1.22\n")
            
        # Ensure code has package declaration
        if not re.search(r"^\s*package\s+\w+", code, re.MULTILINE):
            code = "package workerpool\n\n" + code

        # If package is main, convert to workerpool for library tasks
        if "worker-pool" in task_id:
            code = re.sub(r"^\s*package\s+main\b", "package workerpool", code, flags=re.MULTILINE)

        code_path = os.path.join(tmpdir, "solution.go")
        with open(code_path, "w", encoding="utf-8") as f:
            f.write(code)

        # Tier 1: Syntax check via gofmt
        fmt_res = subprocess.run(["gofmt", "-e", code_path], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        if fmt_res.returncode == 0:
            res["syntax"] = True
        else:
            res["details"] = f"gofmt failed: {fmt_res.stderr.strip()[:200]}"
            return res

        # Tier 2: go vet (type checks, copylocks, printfs)
        vet_res = subprocess.run(["go", "vet", "./..."], cwd=tmpdir, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        if vet_res.returncode == 0:
            res["vet"] = True
        else:
            res["details"] = f"go vet failed: {vet_res.stderr.strip()[:200]}"

        # Tier 3: Behavioral Test Suite with -race
        harness_test_file = os.path.join(HARNESS_DIR, "go", "workerpool_test.go")
        if os.path.exists(harness_test_file):
            shutil.copy(harness_test_file, os.path.join(tmpdir, "workerpool_test.go"))
            test_res = subprocess.run(["go", "test", "-race", "-v", "-timeout", "30s", "./..."], cwd=tmpdir, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            if test_res.returncode == 0:
                res["behavior"] = True
            else:
                out = (test_res.stdout + test_res.stderr).strip()
                res["details"] = f"go test -race failed: {out[:200]}"
        elif "func Test" in code:
            test_res = subprocess.run(["go", "test", "-race", "-v", "-timeout", "30s", "./..."], cwd=tmpdir, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            if test_res.returncode == 0:
                res["behavior"] = True
            else:
                out = (test_res.stdout + test_res.stderr).strip()
                res["details"] = f"go test -race failed: {out[:200]}"
                
    return res

def verify_lua(code: str, task_id: str) -> dict:
    """3-tier verification ladder for Lua code:
       Tier 1: luac -p (Syntax)
       Tier 2: luacheck (Global variable & static analysis)
       Tier 3: WoW stub runtime test (Execution & _G pollution check)
    """
    res = {
        "syntax": False,
        "vet": False,
        "behavior": False,
        "details": ""
    }

    with tempfile.TemporaryDirectory() as tmpdir:
        addon_path = os.path.join(tmpdir, "addon.lua")
        with open(addon_path, "w", encoding="utf-8") as f:
            f.write(code)

        # Tier 1: Syntax check
        luac_res = subprocess.run(["luac", "-p", addon_path], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        if luac_res.returncode == 0:
            res["syntax"] = True
        else:
            res["details"] = f"luac syntax failed: {luac_res.stderr.strip()[:200]}"
            return res

        # Tier 2: Static analysis via luacheck
        luacheck_res = subprocess.run(["luacheck", "--globals", "CreateFrame", "C_Timer", "DEFAULT_CHAT_FRAME", "SlashCmdList", addon_path], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        # luacheck return codes: 0 = clean, 1 = warnings (e.g. globals), 2 = syntax error
        if luacheck_res.returncode in (0, 1):
            res["vet"] = True
            if luacheck_res.returncode == 1:
                res["details"] = "luacheck warnings reported"
        else:
            res["details"] = f"luacheck failed: {luacheck_res.stdout.strip()[:200]}"

        # Tier 3: WoW stub runtime execution
        stub_script = os.path.join(HARNESS_DIR, "lua", "run_lua_test.lua")
        if os.path.exists(stub_script):
            run_res = subprocess.run(["lua", stub_script, addon_path], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
            if run_res.returncode == 0:
                res["behavior"] = True
            else:
                out = (run_res.stdout + run_res.stderr).strip()
                res["details"] = f"WoW stub failed: {out[:200]}"

    return res

def query_model(model_name: str, prompt: str, temperature: float = 0.2):
    payload = {
        "model": model_name,
        "messages": [
            {"role": "system", "content": "You are an expert systems engineer. Output production-ready, clean, idiomatic code without global variable pollution."},
            {"role": "user", "content": prompt}
        ],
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
        t1 = time.time()
        full_content = "".join(chunks)
        total_time = t1 - t0
        token_count = max(len(full_content) // 4, len(chunks))
        tok_sec = token_count / total_time if total_time > 0 else 0
        return {
            "success": True,
            "ttft": ttft or total_time,
            "total_time": total_time,
            "tokens": token_count,
            "tokens_per_sec": tok_sec,
            "content": full_content
        }
    except Exception as e:
        return {
            "success": False,
            "error": str(e),
            "ttft": 0,
            "total_time": time.time() - t0,
            "tokens": 0,
            "tokens_per_sec": 0,
            "content": ""
        }

def run_eval(tasks_to_run=None, iterations: int = 3, models_to_run=None):
    global MODELS
    if models_to_run:
        MODELS = [m for m in MODELS if m[0] in models_to_run]
    tasks = load_tasks()
    if tasks_to_run:
        tasks = [t for t in tasks if t["id"] in tasks_to_run]
    
    print(f"================================================================================")
    print(f"Sovereign AI Gateway Eval Suite (Rigor Ladder: Syntax -> Vet -> Behavior)")
    print(f"Iterations: {iterations} per task (warm-up run discarded)")
    print(f"Tasks: {[t['id'] for t in tasks]}")
    print(f"================================================================================\n")

    summary_data = {m[0]: [] for m in MODELS}

    # 1. Warm-up request per model to discard cold start
    print("Executing warm-up requests to prime caches and connections...")
    for model_id, model_desc in MODELS:
        print(f"  Warming up {model_id}...", end="", flush=True)
        warmup_res = query_model(model_id, "package main; func main() {}")
        print(f" Done ({warmup_res['ttft']:.2f}s TTFT)")
    print("Warm-up complete. Starting measured benchmark iterations.\n")

    # 2. Main benchmark loop
    for task in tasks:
        t_id = task["id"]
        lang = task["language"]
        print(f"--- Task [{t_id}]: {task['name']} ({lang}) ---")

        for model_id, model_desc in MODELS:
            print(f"  Testing {model_id} ({iterations} runs):")
            model_task_runs = []

            for run_idx in range(iterations):
                print(f"    [Run {run_idx+1}/{iterations}] Querying...", end="", flush=True)
                res = query_model(model_id, task["prompt"])

                if res["success"]:
                    code = extract_code(res["content"], lang)
                    if lang == "go":
                        ver = verify_go(code, t_id)
                    elif lang == "lua":
                        ver = verify_lua(code, t_id)
                    else:
                        ver = {"syntax": True, "vet": True, "behavior": True, "details": ""}
                    
                    res.update(ver)
                    res["extracted_code"] = code
                    print(f" Done in {res['total_time']:.2f}s ({res['tokens_per_sec']:.1f} tok/s, TTFT: {res['ttft']:.2f}s) | "
                          f"Syntax: {'✓' if ver['syntax'] else '✗'} Vet: {'✓' if ver['vet'] else '✗'} Test: {'✓' if ver['behavior'] else '✗'}")
                else:
                    res["syntax"] = False
                    res["vet"] = False
                    res["behavior"] = False
                    print(f" FAILED: {res.get('error', 'unknown error')}")

                model_task_runs.append(res)

            summary_data[model_id].append({
                "task_id": t_id,
                "task_name": task["name"],
                "language": lang,
                "runs": model_task_runs
            })

    write_report(tasks, summary_data, iterations)

def write_report(tasks, summary_data, iterations):
    lines = [
        "# Sovereign AI Gateway Model Evaluation Report",
        f"**Run Date:** {time.strftime('%Y-%m-%d %H:%M:%S')}",
        f"**Methodology:** 3-Tier Verification Ladder (Syntax -> Vet/Lint -> Behavior Test) with {iterations} measured runs per model (initial warm-up discarded).",
        "",
        "## Summary Metrics",
        "",
        "| Model Tier | Hardware Node | Median TTFT | Median Speed | Syntax Pass | Vet Pass | Behavior Pass |",
        "| :--- | :--- | :---: | :---: | :---: | :---: | :---: |"
    ]

    for model_id, model_desc in MODELS:
        all_runs = []
        for task_summary in summary_data[model_id]:
            all_runs.extend(task_summary["runs"])

        successful = [r for r in all_runs if r["success"]]
        total_runs = len(all_runs)

        if successful:
            med_ttft = statistics.median(r["ttft"] for r in successful)
            med_speed = statistics.median(r["tokens_per_sec"] for r in successful)
            syntax_pct = sum(1 for r in successful if r.get("syntax")) / total_runs * 100
            vet_pct = sum(1 for r in successful if r.get("vet")) / total_runs * 100
            behavior_pct = sum(1 for r in successful if r.get("behavior")) / total_runs * 100
        else:
            med_ttft, med_speed, syntax_pct, vet_pct, behavior_pct = 0, 0, 0, 0, 0

        lines.append(f"| `{model_id}` | {model_desc} | **{med_ttft:.2f}s** | **{med_speed:.1f} tok/s** | {syntax_pct:.0f}% | {vet_pct:.0f}% | **{behavior_pct:.0f}%** |")

    lines.extend([
        "",
        "## Detailed Task Verification Matrix",
        "",
        "| Task ID | Task Description | Model | Median TTFT | Median tok/s | Syntax | Vet / Lint | Behavior / Race Test |",
        "| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: |"
    ])

    for task in tasks:
        t_id = task["id"]
        for model_id, model_desc in MODELS:
            t_data = next((item for item in summary_data[model_id] if item["task_id"] == t_id), None)
            if not t_data:
                continue
            runs = t_data["runs"]
            succ = [r for r in runs if r["success"]]
            if succ:
                m_ttft = f"{statistics.median(r['ttft'] for r in succ):.2f}s"
                m_spd = f"{statistics.median(r['tokens_per_sec'] for r in succ):.1f}"
                syn = "✓ PASS" if all(r.get("syntax") for r in succ) else f"{sum(1 for r in succ if r.get('syntax'))}/{len(runs)}"
                vet = "✓ PASS" if all(r.get("vet") for r in succ) else f"{sum(1 for r in succ if r.get('vet'))}/{len(runs)}"
                beh = "✓ PASS" if all(r.get("behavior") for r in succ) else f"{sum(1 for r in succ if r.get('behavior'))}/{len(runs)}"
            else:
                m_ttft, m_spd, syn, vet, beh = "FAIL", "0", "✗", "✗", "✗"

            lines.append(f"| `{t_id}` | {task['name']} | `{model_id}` | {m_ttft} | {m_spd} | {syn} | {vet} | {beh} |")

    lines.append("")
    with open(RESULTS_FILE, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print(f"\nEvaluation complete. Full report written to {RESULTS_FILE}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Sovereign AI Gateway Evaluation Suite")
    parser.add_argument("tasks", nargs="*", help="Task IDs to evaluate (e.g. go-01-worker-pool)")
    parser.add_argument("--iterations", type=int, default=3, help="Number of repeat iterations per task (default: 3)")
    parser.add_argument("--models", nargs="*", help="Subset of models to test (e.g. vibe-fast vibe-deep)")
    args = parser.parse_args()

    run_eval(tasks_to_run=args.tasks if args.tasks else None, iterations=args.iterations, models_to_run=args.models if args.models else None)
