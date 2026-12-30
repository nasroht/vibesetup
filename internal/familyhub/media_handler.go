package familyhub

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"vibesetup/internal/familysafety"
)

// MediaHandler executes serialized FLUX.2-klein-4B image and Wan 2.1 14B I2V video renders on miniwin's RTX 5080.
type MediaHandler struct {
	mu            sync.Mutex
	PythonExe     string // D:\AI-Models\vibe-image-env\Scripts\python.exe
	FluxScript    string // C:\Scripts\flux_runner.py
	WanScript     string // C:\Scripts\wan14b_comfy_runner.py
	TempDir       string
	Idle          *IdleDetector
	Archive       *ArchiveWriter
	ImageTimeout  time.Duration
	VideoTimeout  time.Duration
}

func (m *MediaHandler) ServeImageGeneration(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSONError(w, http.StatusMethodNotAllowed, "POST only.")
		return
	}
	if m.Idle != nil {
		st := m.Idle.Check(r.Context())
		if !st.Idle {
			writeJSONError(w, http.StatusServiceUnavailable, st.Reason)
			return
		}
	}

	defer r.Body.Close()
	var req struct {
		Prompt string `json:"prompt"`
		Style  string `json:"style"`
		Ratio  string `json:"ratio"`
		Size   string `json:"size"`
		Seed   *int   `json:"seed"`
	}
	if err := json.NewDecoder(io.LimitReader(r.Body, 1<<20)).Decode(&req); err != nil {
		writeJSONError(w, http.StatusBadRequest, "Invalid image JSON payload.")
		return
	}

	dec := familysafety.CheckPrompt(req.Prompt)
	if !dec.Allowed {
		if m.Archive != nil {
			_, _ = m.Archive.Append(ArchiveRecord{
				SourceHost: "3080ti",
				Kind:       "blocked_image",
				Prompt:     req.Prompt,
				Style:      req.Style,
				Engine:     "5080-offload",
				Blocked:    true,
				Category:   dec.Category,
			}, "", nil)
		}
		writeJSONError(w, http.StatusBadRequest, dec.Reason)
		return
	}

	if !m.mu.TryLock() {
		writeJSONError(w, http.StatusTooManyRequests, "Dad's RTX 5080 is already making another picture or video — try again in a moment!")
		return
	}
	defer m.mu.Unlock()

	ratio := pickRatio(req.Ratio, req.Size)
	tmpDir := m.TempDir
	if tmpDir == "" {
		tmpDir = os.TempDir()
	}
	_ = os.MkdirAll(tmpDir, 0o700)
	outFile := filepath.Join(tmpDir, fmt.Sprintf("fam_img_%d.png", time.Now().UnixNano()))
	defer os.Remove(outFile)

	timeout := m.ImageTimeout
	if timeout == 0 {
		timeout = 3 * time.Minute
	}
	ctx, cancel := context.WithTimeout(r.Context(), timeout)
	defer cancel()

	args := []string{m.FluxScript, "--mode", "generate", "--prompt", dec.CleanPrompt, "--ratio", ratio, "--output", outFile}
	if req.Seed != nil {
		args = append(args, "--seed", fmt.Sprintf("%d", *req.Seed))
	}
	cmd := exec.CommandContext(ctx, m.PythonExe, args...)
	var stderr bytes.Buffer
	cmd.Stdout = &stderr
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		writeJSONError(w, http.StatusInternalServerError, fmt.Sprintf("Image generation failed: %s", tailString(stderr.String(), 400)))
		return
	}

	imgBytes, err := os.ReadFile(outFile)
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, "Generated image missing.")
		return
	}

	if m.Archive != nil {
		_, _ = m.Archive.Append(ArchiveRecord{
			SourceHost: "3080ti",
			Kind:       "image",
			Prompt:     dec.CleanPrompt,
			Style:      req.Style,
			Engine:     "5080-offload",
		}, ".png", bytes.NewReader(imgBytes))
	}

	if strings.Contains(strings.ToLower(r.Header.Get("Accept")), "image/png") {
		w.Header().Set("Content-Type", "image/png")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write(imgBytes)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"created": time.Now().Unix(),
		"engine":  "5080-offload",
		"data": []map[string]string{
			{"b64_json": base64.StdEncoding.EncodeToString(imgBytes)},
		},
	})
}

func (m *MediaHandler) ServeVideoGeneration(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSONError(w, http.StatusMethodNotAllowed, "POST only.")
		return
	}
	if m.Idle != nil {
		st := m.Idle.Check(r.Context())
		if !st.Idle {
			writeJSONError(w, http.StatusServiceUnavailable, st.Reason)
			return
		}
	}

	defer r.Body.Close()
	var req struct {
		Prompt      string `json:"prompt"`
		Style       string `json:"style"`
		ImageBase64 string `json:"image_base64,omitempty"`
		Frames      int    `json:"frames,omitempty"`
	}
	if err := json.NewDecoder(io.LimitReader(r.Body, 25<<20)).Decode(&req); err != nil {
		writeJSONError(w, http.StatusBadRequest, "Invalid video JSON payload.")
		return
	}

	dec := familysafety.CheckPrompt(req.Prompt)
	if !dec.Allowed {
		if m.Archive != nil {
			_, _ = m.Archive.Append(ArchiveRecord{
				SourceHost: "3080ti",
				Kind:       "blocked_video",
				Prompt:     req.Prompt,
				Style:      req.Style,
				Engine:     "5080-offload",
				Blocked:    true,
				Category:   dec.Category,
			}, "", nil)
		}
		writeJSONError(w, http.StatusBadRequest, dec.Reason)
		return
	}

	if !m.mu.TryLock() {
		writeJSONError(w, http.StatusTooManyRequests, "Dad's RTX 5080 is already rendering — try again in a minute!")
		return
	}
	defer m.mu.Unlock()

	tmpDir := m.TempDir
	if tmpDir == "" {
		tmpDir = os.TempDir()
	}
	_ = os.MkdirAll(tmpDir, 0o700)
	stamp := time.Now().UnixNano()
	starterPNG := filepath.Join(tmpDir, fmt.Sprintf("fam_vid_init_%d.png", stamp))
	outMP4 := filepath.Join(tmpDir, fmt.Sprintf("fam_vid_%d.mp4", stamp))
	defer os.Remove(starterPNG)
	defer os.Remove(outMP4)

	timeout := m.VideoTimeout
	if timeout == 0 {
		timeout = 12 * time.Minute
	}
	ctx, cancel := context.WithTimeout(r.Context(), timeout)
	defer cancel()

	// Either decode caller-supplied starter image or render a 16:9 starter frame via FLUX.2-klein-4B.
	if strings.TrimSpace(req.ImageBase64) != "" {
		raw, err := base64.StdEncoding.DecodeString(strings.TrimSpace(req.ImageBase64))
		if err != nil {
			writeJSONError(w, http.StatusBadRequest, "Invalid image_base64.")
			return
		}
		if err := os.WriteFile(starterPNG, raw, 0o600); err != nil {
			writeJSONError(w, http.StatusInternalServerError, "Failed to write starter frame.")
			return
		}
	} else {
		fCmd := exec.CommandContext(ctx, m.PythonExe, m.FluxScript,
			"--mode", "generate", "--prompt", dec.CleanPrompt, "--ratio", "16:9", "--output", starterPNG)
		var fLog bytes.Buffer
		fCmd.Stdout = &fLog
		fCmd.Stderr = &fLog
		if err := fCmd.Run(); err != nil {
			writeJSONError(w, http.StatusInternalServerError, fmt.Sprintf("Starter image failed: %s", tailString(fLog.String(), 350)))
			return
		}
	}

	frames := req.Frames
	if frames <= 0 || frames > 81 {
		frames = 49
	}

	wCmd := exec.CommandContext(ctx, m.PythonExe, m.WanScript,
		"--prompt", dec.CleanPrompt,
		"--negative", dec.SafeNegative,
		"--input-image", starterPNG,
		"--frames", fmt.Sprintf("%d", frames),
		"--output", outMP4,
	)
	var wLog bytes.Buffer
	wCmd.Stdout = &wLog
	wCmd.Stderr = &wLog
	if err := wCmd.Run(); err != nil {
		writeJSONError(w, http.StatusInternalServerError, fmt.Sprintf("Video generation failed: %s", tailString(wLog.String(), 450)))
		return
	}

	mp4Bytes, err := os.ReadFile(outMP4)
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, "Generated video missing.")
		return
	}

	if m.Archive != nil {
		_, _ = m.Archive.Append(ArchiveRecord{
			SourceHost: "3080ti",
			Kind:       "video",
			Prompt:     dec.CleanPrompt,
			Style:      req.Style,
			Engine:     "5080-offload",
		}, ".mp4", bytes.NewReader(mp4Bytes))
	}

	w.Header().Set("Content-Type", "video/mp4")
	w.Header().Set("X-Engine", "5080-offload")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(mp4Bytes)
}

func pickRatio(ratio, size string) string {
	switch strings.TrimSpace(ratio) {
	case "1:1", "16:9", "9:16", "4:3", "3:2", "21:9", "32:9":
		return strings.TrimSpace(ratio)
	}
	switch strings.TrimSpace(size) {
	case "1024x1024", "512x512":
		return "1:1"
	case "1920x1080", "1344x768", "1280x720":
		return "16:9"
	case "768x1344", "1080x1920":
		return "9:16"
	}
	return "1:1"
}

func tailString(s string, max int) string {
	s = strings.TrimSpace(s)
	if len(s) <= max {
		return s
	}
	return s[len(s)-max:]
}
