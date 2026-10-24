#!/usr/bin/env python3
"""
Sovereign Gateway Eval Runner
Benchmarks 12 real Go & Lua tasks against vibe-fast, vibe-deep, and cloud-gemini-flash.
Measures TTFT, throughput (tok/s), and syntax correctness (gofmt / luacheck).
"""

import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.request

GATEWAY_URL = os.environ.get("GATEWAY_URL", "http://100.105.134.125:4000/v1/chat/completions")
API_KEY = os.environ.get("GATEWAY_KEY", "litellm-local")
TASKS_FILE = os.path.join(os.path.dirname(__file__), "tasks.json")
RESULTS_FILE = os.path.join(os.path.dirname(__file__), "results.md")

MODELS = [
    ("vibe-fast", "RTX 5080 (14B Dense)"),
    ("vibe-deep", "M2 Pro (30B MLX MoE)"),
    ("cloud-gemini-flash", "Gemini 3.8 Flash"),
]

def load_tasks():
    with open(TASKS_FILE, "r") as f:
        return json.load(f)

def extract_code(content: str, lang: str) -> str:
    pattern = rf"```{lang}\s*(.*?)\s*```"
    matches = re.findall(pattern, content, re.DOTALL | re.IGNORECASE)
    if matches:
        return matches[0]
    # Fallback to general block
    fallback = re.findall(r"```\s*(.*?)\s*```", content, re.DOTALL)
    if fallback:
        return fallback[0]
    return content

def verify_syntax(code: str, lang: str) -> bool:
    with tempfile.TemporaryDirectory() as tmpdir:
        if lang == "go":
            filepath = os.path.join(tmpdir, "main.go")
            with open(filepath, "w") as f:
                f.write(code)
            res = subprocess.run(["gofmt", "-e", filepath], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            return res.returncode == 0
        elif lang == "lua":
            filepath = os.path.join(tmpdir, "addon.lua")
            with open(filepath, "w") as f:
                f.write(code)
            if subprocess.run(["which", "luacheck"], stdout=subprocess.PIPE).returncode == 0:
                res = subprocess.run(["luacheck", filepath], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                return res.returncode == 0
            # fallback to luac
            res = subprocess.run(["luac", "-p", filepath], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            return res.returncode == 0
    return False

def query_model(model_name: str, prompt: str):
    payload = {
        "model": model_name,
        "messages": [
            {"role": "system", "content": "You are an expert systems engineer. Output high-quality, production-ready code with no global variable pollution and idiomatic structure."},
            {"role": "user", "content": prompt}
        ],
        "temperature": 0.2,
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

def run_eval(tasks_to_run=None):
    tasks = load_tasks()
    if tasks_to_run:
        tasks = [t for t in tasks if t["id"] in tasks_to_run]
    
    results = {m[0]: [] for m in MODELS}
    
    print(f"Running Sovereign AI Gateway Evaluation Suite ({len(tasks)} tasks)...")
    for task in tasks:
        print(f"\n--- Task [{task['id']}]: {task['name']} ({task['language']}) ---")
        for model_id, model_desc in MODELS:
            print(f"  Querying {model_id} ({model_desc})...", end="", flush=True)
            res = query_model(model_id, task["prompt"])
            if res["success"]:
                code = extract_code(res["content"], task["language"])
                syntax_valid = verify_syntax(code, task["language"])
                res["syntax_valid"] = syntax_valid
                print(f" Done in {res['total_time']:.2f}s (TTFT: {res['ttft']:.2f}s, {res['tokens_per_sec']:.1f} tok/s) - Syntax: {'PASS' if syntax_valid else 'WARN'}")
            else:
                res["syntax_valid"] = False
                print(f" FAILED: {res.get('error', 'unknown error')}")
            
            res["task_id"] = task["id"]
            res["task_name"] = task["name"]
            res["language"] = task["language"]
            results[model_id].append(res)
    
    write_report(tasks, results)

def write_report(tasks, results):
    lines = [
        "# Sovereign AI Gateway Model Evaluation Report",
        f"**Run Date:** {time.strftime('%Y-%m-%d %H:%M:%S')}",
        "",
        "## Summary Metrics",
        "",
        "| Model Tier | Host / Backend | Tasks Completed | Avg TTFT | Avg Speed (tok/s) | Syntax Pass Rate |",
        "| :--- | :--- | :---: | :---: | :---: | :---: |"
    ]
    
    for model_id, model_desc in MODELS:
        m_results = results[model_id]
        successful = [r for r in m_results if r["success"]]
        total_tasks = len(m_results)
        completed = len(successful)
        avg_ttft = sum(r["ttft"] for r in successful) / completed if completed > 0 else 0
        avg_speed = sum(r["tokens_per_sec"] for r in successful) / completed if completed > 0 else 0
        pass_syntax = sum(1 for r in successful if r.get("syntax_valid", False))
        syntax_rate = (pass_syntax / completed * 100) if completed > 0 else 0
        lines.append(f"| `{model_id}` | {model_desc} | {completed}/{total_tasks} | {avg_ttft:.2f}s | {avg_speed:.1f} | {syntax_rate:.0f}% |")
    
    lines.extend([
        "",
        "## Detailed Task Results",
        "",
        "| Task ID | Task Description | vibe-fast TTFT | vibe-deep TTFT | Gemini TTFT | Syntax Verification |",
        "| :--- | :--- | :---: | :---: | :---: | :---: |"
    ])
    
    for task in tasks:
        t_id = task["id"]
        v_fast = next((r for r in results["vibe-fast"] if r["task_id"] == t_id), None)
        v_deep = next((r for r in results["vibe-deep"] if r["task_id"] == t_id), None)
        v_gem = next((r for r in results["cloud-gemini-flash"] if r["task_id"] == t_id), None)
        
        f_ttft = f"{v_fast['ttft']:.2f}s" if v_fast and v_fast["success"] else "FAIL"
        d_ttft = f"{v_deep['ttft']:.2f}s" if v_deep and v_deep["success"] else "FAIL"
        g_ttft = f"{v_gem['ttft']:.2f}s" if v_gem and v_gem["success"] else "FAIL"
        
        syntax_summary = f"Fast: {'✓' if v_fast and v_fast.get('syntax_valid') else '✗'} | Deep: {'✓' if v_deep and v_deep.get('syntax_valid') else '✗'} | Gem: {'✓' if v_gem and v_gem.get('syntax_valid') else '✗'}"
        lines.append(f"| `{t_id}` | {task['name']} | {f_ttft} | {d_ttft} | {g_ttft} | {syntax_summary} |")
    
    lines.append("")
    with open(RESULTS_FILE, "w") as f:
        f.write("\n".join(lines))
    print(f"\nEvaluation complete. Full report written to {RESULTS_FILE}")

if __name__ == "__main__":
    tasks_filter = sys.argv[1:] if len(sys.argv) > 1 else None
    run_eval(tasks_filter)
