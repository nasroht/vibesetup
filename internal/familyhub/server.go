package familyhub

import (
	"encoding/json"
	"net/http"
)

// Config holds wiring parameters for miniwin's family hub server.
type Config struct {
	Token   string
	Idle    *IdleDetector
	Archive *ArchiveWriter
	Chat    *ChatProxy
	Media   *MediaHandler
}

// NewMux builds the scoped HTTP handler for vibe-family-hub.
// Only /v1/health is unauthenticated; every other route requires the family bearer token.
func NewMux(cfg Config) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/v1/health", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, http.StatusOK, map[string]any{"ok": true, "service": "vibe-family-hub"})
	})

	authed := http.NewServeMux()
	authed.HandleFunc("/v1/status", func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodGet {
			writeJSONError(w, http.StatusMethodNotAllowed, "GET only.")
			return
		}
		if cfg.Idle == nil {
			writeJSON(w, http.StatusOK, IdleStatus{Idle: true, Reason: "Ready."})
			return
		}
		writeJSON(w, http.StatusOK, cfg.Idle.Check(r.Context()))
	})

	if cfg.Archive != nil {
		authed.Handle("/v1/archive", cfg.Archive)
	}
	if cfg.Chat != nil {
		authed.HandleFunc("/v1/models", cfg.Chat.ServeModels)
		authed.HandleFunc("/v1/chat/completions", cfg.Chat.ServeChatCompletions)
	}
	if cfg.Media != nil {
		authed.HandleFunc("/v1/images/generations", cfg.Media.ServeImageGeneration)
		authed.HandleFunc("/v1/videos/generations", cfg.Media.ServeVideoGeneration)
	}

	mux.Handle("/v1/", RequireBearer(cfg.Token, authed))
	return mux
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func writeJSONError(w http.ResponseWriter, code int, msg string) {
	writeJSON(w, code, map[string]any{
		"error": map[string]any{
			"message": msg,
			"type":    "family_hub_error",
		},
	})
}
