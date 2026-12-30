package kidstudio

import (
	_ "embed"
	"encoding/json"
	"io/fs"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"vibesetup/internal/familysafety"
)

//go:embed ui.html
var studioUIHTML []byte

// Server serves the kid-friendly Creative Studio UI, gallery, and OpenAI-compatible image endpoint.
type Server struct {
	Runner  *Runner
	Archive *ArchiveQueue
}

// Handler returns the HTTP mux for vibe-kid-studio (bound to 127.0.0.1:8860 on 3080TI).
func (s *Server) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write(studioUIHTML)
	})

	mux.HandleFunc("/api/status", func(w http.ResponseWriter, r *http.Request) {
		st := s.Runner.CheckHub(r.Context())
		pending := 0
		if s.Archive != nil {
			pending = s.Archive.PendingCount()
		}
		writeJSON(w, http.StatusOK, map[string]any{
			"ok":            true,
			"hub":           st,
			"pending_sync":  pending,
		})
	})

	mux.HandleFunc("/api/gallery", func(w http.ResponseWriter, r *http.Request) {
		items := listGallery(s.Runner.OutputsDir, 48)
		writeJSON(w, http.StatusOK, map[string]any{"items": items})
	})

	mux.HandleFunc("/api/generate", s.handleStudioGenerate)
	mux.HandleFunc("/v1/images/generations", s.handleOpenAIImages)

	// Serve generated outputs read-only from D:\AI-Models\outputs.
	fileSrv := http.StripPrefix("/outputs/", http.FileServer(http.Dir(s.Runner.OutputsDir)))
	mux.HandleFunc("/outputs/", func(w http.ResponseWriter, r *http.Request) {
		if strings.HasSuffix(strings.ToLower(r.URL.Path), ".json") {
			http.NotFound(w, r)
			return
		}
		fileSrv.ServeHTTP(w, r)
	})

	return mux
}

func (s *Server) handleStudioGenerate(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSONError(w, http.StatusMethodNotAllowed, "POST only.")
		return
	}
	defer r.Body.Close()
	var req struct {
		Kind   string `json:"kind"` // "image" or "video"
		Prompt string `json:"prompt"`
		Style  string `json:"style"`
		Ratio  string `json:"ratio"`
		Target string `json:"target"` // "3080ti", "5080", "auto"
		Frames int    `json:"frames"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeJSONError(w, http.StatusBadRequest, "Invalid request.")
		return
	}

	kind := strings.ToLower(strings.TrimSpace(req.Kind))
	if kind != "video" {
		kind = "image"
	}

	dec := familysafety.CheckPrompt(req.Prompt)
	if !dec.Allowed {
		if s.Archive != nil {
			s.Archive.Enqueue(r.Context(), ArchiveMeta{
				Kind:     "blocked_" + kind,
				Prompt:   req.Prompt,
				Style:    req.Style,
				Engine:   req.Target,
				Blocked:  true,
				Category: dec.Category,
			}, "")
		}
		writeJSONError(w, http.StatusBadRequest, dec.Reason)
		return
	}

	target := strings.ToLower(strings.TrimSpace(req.Target))
	if target == "" {
		target = "3080ti"
	}

	var res RenderResult
	var err error
	if kind == "video" {
		res, err = s.Runner.GenerateVideo(r.Context(), dec.CleanPrompt, req.Style, target, req.Frames)
	} else {
		res, err = s.Runner.GenerateImage(r.Context(), dec.CleanPrompt, req.Style, req.Ratio, target, false)
	}
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, res)
}

func (s *Server) handleOpenAIImages(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSONError(w, http.StatusMethodNotAllowed, "POST only.")
		return
	}
	defer r.Body.Close()
	var req struct {
		Prompt string `json:"prompt"`
		Size   string `json:"size"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeJSONError(w, http.StatusBadRequest, "Invalid image JSON.")
		return
	}
	dec := familysafety.CheckPrompt(req.Prompt)
	if !dec.Allowed {
		if s.Archive != nil {
			s.Archive.Enqueue(r.Context(), ArchiveMeta{
				Kind:     "blocked_image",
				Prompt:   req.Prompt,
				Engine:   "open-webui-inline",
				Blocked:  true,
				Category: dec.Category,
			}, "")
		}
		writeJSONError(w, http.StatusBadRequest, dec.Reason)
		return
	}

	ratio := "1:1"
	if strings.Contains(req.Size, "1920") || strings.Contains(req.Size, "1280") || strings.Contains(req.Size, "1344") {
		ratio = "16:9"
	}
	res, err := s.Runner.GenerateImage(r.Context(), dec.CleanPrompt, "", ratio, "3080ti", true)
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"created": time.Now().Unix(),
		"data": []map[string]string{
			{"b64_json": res.MediaB64},
		},
	})
}

func listGallery(outputsDir string, limit int) []RenderResult {
	var items []RenderResult
	_ = filepath.WalkDir(outputsDir, func(path string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() || !strings.HasSuffix(strings.ToLower(d.Name()), ".json") {
			return nil
		}
		raw, err := os.ReadFile(path)
		if err != nil {
			return nil
		}
		var rr RenderResult
		if err := json.Unmarshal(raw, &rr); err != nil || rr.FileURL == "" {
			return nil
		}
		items = append(items, rr)
		return nil
	})
	sort.Slice(items, func(i, j int) bool {
		return items[i].CreatedAt > items[j].CreatedAt
	})
	if len(items) > limit {
		items = items[:limit]
	}
	return items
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
			"type":    "kid_studio_error",
		},
	})
}
