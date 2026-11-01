"""Offline negative controls for the preregistered acceptance trace oracle.

Synthetic receipts below are not runtime evidence. No network/client is invoked.
"""
import copy
import unittest


SENTINEL = "S2_NATIVE_HISTORY_6d91"


def accepted(trace):
    """Check normalized receipts; raw evidence still needs independent review."""
    if trace["model"] != "litellm/vibe-fast" or trace["compaction_model"] != trace["model"]:
        return False
    if trace["fallback"] or trace["backend"] != "qwen3-14b" or not trace["local_only_verified"]:
        return False
    if not (trace["native_read"] and trace["native_edit"] and trace["test_exit"] == 0):
        return False
    if trace["output"] != SENTINEL or trace["recall"] != SENTINEL or trace["reread_after_compaction"]:
        return False
    calls = trace["mcp"]
    if [call["name"] for call in calls] != ["litellm_ask", "litellm_chat"]:
        return False
    if any(call["model"] != "vibe-fast" or not call["success"] for call in calls):
        return False
    history = calls[1]["messages"]
    if len(history) != 3 or history[0]["role"] != "user":
        return False
    if history[1]["role"] != "assistant" or history[2]["role"] != "tool":
        return False
    if history[1]["tool_calls"][0]["id"] != history[2]["tool_call_id"]:
        return False
    if history[2]["content"] != SENTINEL or calls[1]["reply"] != SENTINEL:
        return False
    if not trace["compaction_event"] or len(set(trace["session_ids"])) != 1:
        return False
    if not trace["session_ids"] or not trace["cleanup"] or not trace["finished"]:
        return False
    if not (0 < trace["requests"] <= 6 and trace["elapsed_seconds"] <= 180):
        return False
    return (trace["max_input_tokens"] <= 4096 and trace["max_output_tokens"] <= 512
            and bool(trace["raw_evidence"]))


def synthetic_trace():
    return dict(
        model="litellm/vibe-fast", compaction_model="litellm/vibe-fast",
        backend="qwen3-14b", local_only_verified=True, fallback=False,
        native_read=True, native_edit=True, test_exit=0, output=SENTINEL,
        recall=SENTINEL, reread_after_compaction=False,
        mcp=[dict(name="litellm_ask", model="vibe-fast", success=True),
             dict(name="litellm_chat", model="vibe-fast", success=True, reply=SENTINEL,
                  messages=[dict(role="user", content="Recall fixture result"),
                            dict(role="assistant", tool_calls=[dict(id="fixture-read-1")]),
                            dict(role="tool", tool_call_id="fixture-read-1", content=SENTINEL)])],
        compaction_event=True, session_ids=["owned-1", "owned-1"], cleanup=True,
        finished=True, requests=5, elapsed_seconds=90, max_input_tokens=2048,
        max_output_tokens=512, raw_evidence=["SYNTHETIC_CONTROL_ONLY"],
    )


class AcceptanceOracleControls(unittest.TestCase):
    def test_complete_synthetic_control(self):
        self.assertTrue(accepted(synthetic_trace()))

    def test_native_tools_cannot_substitute_for_mcp(self):
        trace = synthetic_trace()
        trace["mcp"] = []
        self.assertFalse(accepted(trace))

    def test_stateless_call_cannot_substitute_for_history(self):
        trace = synthetic_trace()
        trace["mcp"][1]["name"] = "litellm_ask"
        self.assertFalse(accepted(trace))

    def test_rejects_wrong_tool_linkage_and_lost_history(self):
        for field, value in [("tool_call_id", "another-call"), ("content", "lost")]:
            trace = synthetic_trace()
            trace["mcp"][1]["messages"][2][field] = value
            self.assertFalse(accepted(trace))

    def test_rejects_unverified_or_cloud_paths(self):
        for field, value in [("model", "cloud/model"), ("compaction_model", "cloud/model"),
                             ("backend", "vibe-fast"), ("local_only_verified", False),
                             ("fallback", True)]:
            with self.subTest(field=field):
                trace = synthetic_trace()
                trace[field] = value
                self.assertFalse(accepted(trace))

    def test_rejects_compaction_claim_without_continuity(self):
        for field, value in [("compaction_event", False), ("session_ids", ["a", "b"]),
                             ("recall", "lost"), ("reread_after_compaction", True)]:
            trace = synthetic_trace()
            trace[field] = value
            self.assertFalse(accepted(trace))

    def test_rejects_unbounded_or_incomplete_runs(self):
        for field, value in [("requests", 7), ("elapsed_seconds", 181),
                             ("max_output_tokens", 4096), ("max_input_tokens", 4097),
                             ("cleanup", False), ("finished", False), ("test_exit", 1),
                             ("raw_evidence", [])]:
            trace = copy.deepcopy(synthetic_trace())
            trace[field] = value
            self.assertFalse(accepted(trace))


if __name__ == "__main__":
    unittest.main()
