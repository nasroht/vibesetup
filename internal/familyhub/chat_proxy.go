package familyhub

import (
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"time"

	"vibesetup/internal/familysafety"
)

const FamilyChatModelID = "family-safe-5080"

// ChatProxy exposes a single kid-safe OpenAI-compatible chat model backed by miniwin's LiteLLM gateway.
// It enforces IdleDetector, prompt filtering, strips tool/function calls, injects KidSafeChatSystemPrompt,
// and logs user prompts to D:\Family-Archive\chat-prompts.jsonl.
type ChatProxy struct {
	LiteLLMBaseURL string // e.g., http://100.96.121.73:4000/v1
	LiteLLMKey     string // read server-side ONLY on miniwin; never exposed to 3080TI
	TargetModel    string // e.g., vibe-research
	Idle           *IdleDetector
	Archive        *ArchiveWriter
	Client         *http.Client
}

// ServeModels returns only the single approved family model.
func (c *ChatProxy) ServeModels(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeJSONError(w, http.StatusMethodNotAllowed, "GET only.")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"object": "list",
		"data": []map[string]any{
			{
				"id":       FamilyChatModelID,
				"object":   "model",
				"created":  time.Now().Unix(),
				"owned_by": "miniwin-family",
			},
		},
	})
}

// ServeChatCompletions proxies safe chat requests to LiteLLM.
func (c *ChatProxy) ServeChatCompletions(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSONError(w, http.StatusMethodNotAllowed, "POST only.")
		return
	}
	if c.Idle != nil {
		st := c.Idle.Check(r.Context())
		if !st.Idle {
			writeJSONError(w, http.StatusServiceUnavailable, "Dad's RTX 5080 is busy gaming right now — switch to your local 3080 Ti model!")
			return
		}
	}

	defer r.Body.Close()
	var payload map[string]any
	if err := json.NewDecoder(io.LimitReader(r.Body, 2<<20)).Decode(&payload); err != nil {
		writeJSONError(w, http.StatusBadRequest, "Invalid chat JSON payload.")
		return
	}

	// Extract latest user message text for safety filtering and archival.
	latestUser := extractLatestUserText(payload["messages"])
	if latestUser != "" {
		dec := familysafety.CheckPrompt(latestUser)
		if c.Archive != nil {
			kind := "chat"
			if !dec.Allowed {
				kind = "blocked_chat"
			}
			_, _ = c.Archive.Append(ArchiveRecord{
				SourceHost: "3080ti",
				Kind:       kind,
				Prompt:     latestUser,
				Engine:     FamilyChatModelID,
				Blocked:    !dec.Allowed,
				Category:   dec.Category,
			}, "", nil)
		}
		if !dec.Allowed {
			writeJSONError(w, http.StatusBadRequest, dec.Reason)
			return
		}
	}

	// Enforce kid-safe model routing and disable tool/function calling completely.
	targetModel := c.TargetModel
	if targetModel == "" {
		targetModel = "vibe-research"
	}
	payload["model"] = targetModel
	delete(payload, "tools")
	delete(payload, "tool_choice")
	delete(payload, "functions")
	delete(payload, "function_call")
	delete(payload, "parallel_tool_calls")

	// Prepend locked kid-safe system prompt as the first system message.
	var msgs []any
	if existing, ok := payload["messages"].([]any); ok {
		msgs = make([]any, 0, len(existing)+1)
		msgs = append(msgs, map[string]any{
			"role":    "system",
			"content": familysafety.KidSafeChatSystemPrompt,
		})
		for _, m := range existing {
			if mm, ok := m.(map[string]any); ok {
				// Prevent caller from overriding the safety system role.
				if strings.EqualFold(stringVal(mm["role"]), "system") {
					continue
				}
			}
			msgs = append(msgs, m)
		}
	} else {
		msgs = []any{
			map[string]any{"role": "system", "content": familysafety.KidSafeChatSystemPrompt},
		}
	}
	payload["messages"] = msgs

	body, err := json.Marshal(payload)
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, "Failed to encode upstream request.")
		return
	}

	upstreamURL := strings.TrimRight(c.LiteLLMBaseURL, "/") + "/chat/completions"
	upReq, err := http.NewRequestWithContext(r.Context(), http.MethodPost, upstreamURL, bytes.NewReader(body))
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, "Failed to build upstream request.")
		return
	}
	upReq.Header.Set("Content-Type", "application/json")
	if strings.TrimSpace(c.LiteLLMKey) != "" {
		upReq.Header.Set("Authorization", "Bearer "+strings.TrimSpace(c.LiteLLMKey))
	}

	client := c.Client
	if client == nil {
		client = &http.Client{Timeout: 180 * time.Second}
	}
	resp, err := client.Do(upReq)
	if err != nil {
		writeJSONError(w, http.StatusBadGateway, "Dad's RTX 5080 chat model isn't reachable right now — try your local 3080 Ti model!")
		return
	}
	defer resp.Body.Close()

	ct := resp.Header.Get("Content-Type")
	if ct != "" {
		w.Header().Set("Content-Type", ct)
	}
	w.WriteHeader(resp.StatusCode)

	// Flush SSE chunks immediately for streaming responses.
	if flusher, ok := w.(http.Flusher); ok && strings.Contains(strings.ToLower(ct), "text/event-stream") {
		buf := make([]byte, 4096)
		for {
			n, rerr := resp.Body.Read(buf)
			if n > 0 {
				_, _ = w.Write(buf[:n])
				flusher.Flush()
			}
			if rerr != nil {
				break
			}
		}
		return
	}
	_, _ = io.Copy(w, resp.Body)
}

func extractLatestUserText(raw any) string {
	arr, ok := raw.([]any)
	if !ok {
		return ""
	}
	for i := len(arr) - 1; i >= 0; i-- {
		m, ok := arr[i].(map[string]any)
		if !ok {
			continue
		}
		if !strings.EqualFold(stringVal(m["role"]), "user") {
			continue
		}
		if s, ok := m["content"].(string); ok {
			return s
		}
		if parts, ok := m["content"].([]any); ok {
			var sb strings.Builder
			for _, p := range parts {
				if pm, ok := p.(map[string]any); ok {
					if stringVal(pm["type"]) == "text" {
						sb.WriteString(stringVal(pm["text"]))
						sb.WriteByte(' ')
					}
				}
			}
			return strings.TrimSpace(sb.String())
		}
	}
	return ""
}

func stringVal(v any) string {
	if s, ok := v.(string); ok {
		return s
	}
	return ""
}
