package kidstudio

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
	"regexp"
	"strings"
	"sync"
	"time"
)

var fileSlugRe = regexp.MustCompile(`[^a-zA-Z0-9_-]+`)

// HubStatus mirrors miniwin's /v1/status JSON response.
type HubStatus struct {
	Idle       bool   `json:"idle"`
	Reason     string `json:"reason"`
	GPUUtilPct int    `json:"gpu_util_pct"`
	FreeVRAMMB int    `json:"free_vram_mb"`
	Reachable  bool   `json:"reachable"`
}

// RenderResult describes a completed local or offloaded image/video render.
type RenderResult struct {
	ID        string `json:"id"`
	Kind      string `json:"kind"` // "image" or "video"
	Prompt    string `json:"prompt"`
	Style     string `json:"style,omitempty"`
	Engine    string `json:"engine"` // "3080ti-local" or "5080-offload"
	Notice    string `json:"notice,omitempty"`
	FileURL   string `json:"file_url"`
	LocalPath string `json:"-"`
	MediaB64  string `json:"b64_json,omitempty"`
	CreatedAt string `json:"created_at"`
}

// Runner coordinates local 3080 Ti renders (unloading Ollama VRAM first) and optional 5080 offload.
type Runner struct {
	mu          sync.Mutex
	PythonExe   string // D:\AI-Models\studio-env\Scripts\python.exe
	FluxScript  string // D:\AI-Models\scripts\kid_flux_runner.py
	WanScript   string // D:\AI-Models\scripts\kid_wan_runner.py
	OutputsDir  string // D:\AI-Models\outputs
	OllamaURL   string // http://127.0.0.1:11434
	HubURL      string // http://100.96.121.73:8850
	Token       string
	Archive     *ArchiveQueue
	HTTPClient  *http.Client
}

// CheckHub queries miniwin's /v1/status with a short timeout.
func (r *Runner) CheckHub(ctx context.Context) HubStatus {
	if strings.TrimSpace(r.HubURL) == "" || strings.TrimSpace(r.Token) == "" {
		return HubStatus{Reachable: false, Idle: false, Reason: "Dad's RTX 5080 isn't connected yet — using your 3080 Ti!"}
	}
	c, cancel := context.WithTimeout(ctx, 4*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(c, http.MethodGet, strings.TrimRight(r.HubURL, "/")+"/v1/status", nil)
	if err != nil {
		return HubStatus{Reachable: false, Idle: false, Reason: "Dad's RTX 5080 isn't reachable."}
	}
	req.Header.Set("Authorization", "Bearer "+strings.TrimSpace(r.Token))
	resp, err := r.httpClient(5 * time.Second).Do(req)
	if err != nil {
		return HubStatus{Reachable: false, Idle: false, Reason: "Dad's PC is offline or asleep — using your 3080 Ti!"}
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return HubStatus{Reachable: true, Idle: false, Reason: "Dad's RTX 5080 isn't available right now."}
	}
	var st HubStatus
	if err := json.NewDecoder(resp.Body).Decode(&st); err != nil {
		return HubStatus{Reachable: false, Idle: false, Reason: "Could not read 5080 status."}
	}
	st.Reachable = true
	return st
}

// FreeOllamaVRAM unloads any currently resident Ollama models so the 12 GB 3080 Ti is free for diffusion.
func (r *Runner) FreeOllamaVRAM(ctx context.Context) {
	base := strings.TrimRight(r.OllamaURL, "/")
	if base == "" {
		return
	}
	c, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	psReq, err := http.NewRequestWithContext(c, http.MethodGet, base+"/api/ps", nil)
	if err != nil {
		return
	}
	resp, err := r.httpClient(5 * time.Second).Do(psReq)
	if err != nil {
		return
	}
	defer resp.Body.Close()
	var ps struct {
		Models []struct {
			Name string `json:"name"`
		} `json:"models"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&ps); err != nil {
		return
	}
	for _, m := range ps.Models {
		if m.Name == "" {
			continue
		}
		payload, _ := json.Marshal(map[string]any{"model": m.Name, "keep_alive": 0})
		req, err := http.NewRequestWithContext(ctx, http.MethodPost, base+"/api/generate", bytes.NewReader(payload))
		if err != nil {
			continue
		}
		req.Header.Set("Content-Type", "application/json")
		if ur, err := r.httpClient(15 * time.Second).Do(req); err == nil {
			_, _ = io.Copy(io.Discard, ur.Body)
			_ = ur.Body.Close()
		}
	}
}

// GenerateImage generates a kid-safe image on either the 5080 (if requested and idle) or local 3080 Ti.
func (r *Runner) GenerateImage(ctx context.Context, prompt, style, ratio, target string, wantB64 bool) (RenderResult, error) {
	if !r.mu.TryLock() {
		return RenderResult{}, fmt.Errorf("Already creating something right now — please wait a moment!")
	}
	defer r.mu.Unlock()

	fullPrompt := applyStyle(prompt, style)
	now := time.Now().UTC()
	id := fmt.Sprintf("%s_%d", now.Format("20060102_150405"), now.UnixNano()%1_000_000)
	day := now.Format("2006-01-02")
	outDir := filepath.Join(r.OutputsDir, day)
	if err := os.MkdirAll(outDir, 0o700); err != nil {
		return RenderResult{}, err
	}
	fileName := fmt.Sprintf("%s_img_%s.png", id, slug(prompt))
	outPath := filepath.Join(outDir, fileName)
	relURL := "/outputs/" + day + "/" + fileName

	res := RenderResult{
		ID:        id,
		Kind:      "image",
		Prompt:    prompt,
		Style:     style,
		Engine:    "3080ti-local",
		FileURL:   relURL,
		LocalPath: outPath,
		CreatedAt: now.Format(time.RFC3339),
	}

	if target == "5080" || target == "auto" {
		st := r.CheckHub(ctx)
		if st.Reachable && st.Idle {
			imgBytes, err := r.callHubImage(ctx, fullPrompt, style, ratio)
			if err == nil && len(imgBytes) > 0 {
				if werr := os.WriteFile(outPath, imgBytes, 0o600); werr != nil {
					return RenderResult{}, werr
				}
				res.Engine = "5080-offload"
				res.Notice = "Rendered on Dad's RTX 5080!"
				if wantB64 {
					res.MediaB64 = base64.StdEncoding.EncodeToString(imgBytes)
				}
				writeSidecar(outPath, res)
				return res, nil
			}
			res.Notice = "Dad's RTX 5080 was busy — made it on your 3080 Ti instead!"
		} else if target == "5080" {
			res.Notice = st.Reason
		}
	}

	// Local 3080 Ti render.
	r.FreeOllamaVRAM(ctx)
	c, cancel := context.WithTimeout(ctx, 4*time.Minute)
	defer cancel()
	args := []string{r.FluxScript, "--prompt", fullPrompt, "--ratio", pickRatio(ratio), "--output", outPath}
	cmd := exec.CommandContext(c, r.PythonExe, args...)
	var outBuf bytes.Buffer
	cmd.Stdout = &outBuf
	cmd.Stderr = &outBuf
	if err := cmd.Run(); err != nil {
		return RenderResult{}, fmt.Errorf("Local image render failed: %s", tail(outBuf.String(), 400))
	}
	imgBytes, err := os.ReadFile(outPath)
	if err != nil {
		return RenderResult{}, fmt.Errorf("Generated image not found")
	}
	if wantB64 {
		res.MediaB64 = base64.StdEncoding.EncodeToString(imgBytes)
	}
	writeSidecar(outPath, res)
	if r.Archive != nil {
		r.Archive.Enqueue(ctx, ArchiveMeta{
			ID:        id,
			Timestamp: res.CreatedAt,
			Kind:      "image",
			Prompt:    prompt,
			Style:     style,
			Engine:    "3080ti-local",
		}, outPath)
	}
	return res, nil
}

// GenerateVideo generates a kid-safe MP4 video locally (Wan 2.1 1.3B) or on miniwin (Wan 2.1 14B I2V).
func (r *Runner) GenerateVideo(ctx context.Context, prompt, style, target string, frames int) (RenderResult, error) {
	if !r.mu.TryLock() {
		return RenderResult{}, fmt.Errorf("Already creating something right now — please wait a moment!")
	}
	defer r.mu.Unlock()

	fullPrompt := applyStyle(prompt, style)
	now := time.Now().UTC()
	id := fmt.Sprintf("%s_%d", now.Format("20060102_150405"), now.UnixNano()%1_000_000)
	day := now.Format("2006-01-02")
	outDir := filepath.Join(r.OutputsDir, day)
	if err := os.MkdirAll(outDir, 0o700); err != nil {
		return RenderResult{}, err
	}
	fileName := fmt.Sprintf("%s_vid_%s.mp4", id, slug(prompt))
	outPath := filepath.Join(outDir, fileName)
	relURL := "/outputs/" + day + "/" + fileName

	if frames <= 0 || frames > 65 {
		frames = 33
	}

	res := RenderResult{
		ID:        id,
		Kind:      "video",
		Prompt:    prompt,
		Style:     style,
		Engine:    "3080ti-local",
		FileURL:   relURL,
		LocalPath: outPath,
		CreatedAt: now.Format(time.RFC3339),
	}

	if target == "5080" || target == "auto" {
		st := r.CheckHub(ctx)
		if st.Reachable && st.Idle {
			mp4Bytes, err := r.callHubVideo(ctx, fullPrompt, style, frames)
			if err == nil && len(mp4Bytes) > 0 {
				if werr := os.WriteFile(outPath, mp4Bytes, 0o600); werr != nil {
					return RenderResult{}, werr
				}
				res.Engine = "5080-offload"
				res.Notice = "Made with Wan 14B on Dad's RTX 5080!"
				writeSidecar(outPath, res)
				return res, nil
			}
			res.Notice = "Dad's RTX 5080 was busy — made it on your 3080 Ti instead!"
		} else if target == "5080" {
			res.Notice = st.Reason
		}
	}

	// Local 3080 Ti Wan 2.1 T2V 1.3B render.
	r.FreeOllamaVRAM(ctx)
	c, cancel := context.WithTimeout(ctx, 10*time.Minute)
	defer cancel()
	args := []string{r.WanScript, "--prompt", fullPrompt, "--frames", fmt.Sprintf("%d", frames), "--output", outPath}
	cmd := exec.CommandContext(c, r.PythonExe, args...)
	var outBuf bytes.Buffer
	cmd.Stdout = &outBuf
	cmd.Stderr = &outBuf
	if err := cmd.Run(); err != nil {
		return RenderResult{}, fmt.Errorf("Local video render failed: %s", tail(outBuf.String(), 450))
	}
	if _, err := os.Stat(outPath); err != nil {
		return RenderResult{}, fmt.Errorf("Generated video not found")
	}
	writeSidecar(outPath, res)
	if r.Archive != nil {
		r.Archive.Enqueue(ctx, ArchiveMeta{
			ID:        id,
			Timestamp: res.CreatedAt,
			Kind:      "video",
			Prompt:    prompt,
			Style:     style,
			Engine:    "3080ti-local",
		}, outPath)
	}
	return res, nil
}

func (r *Runner) callHubImage(ctx context.Context, prompt, style, ratio string) ([]byte, error) {
	payload, _ := json.Marshal(map[string]any{"prompt": prompt, "style": style, "ratio": pickRatio(ratio)})
	c, cancel := context.WithTimeout(ctx, 3*time.Minute)
	defer cancel()
	req, err := http.NewRequestWithContext(c, http.MethodPost, strings.TrimRight(r.HubURL, "/")+"/v1/images/generations", bytes.NewReader(payload))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "image/png")
	req.Header.Set("Authorization", "Bearer "+strings.TrimSpace(r.Token))
	resp, err := r.httpClient(3 * time.Minute).Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("hub image status %d", resp.StatusCode)
	}
	return io.ReadAll(resp.Body)
}

func (r *Runner) callHubVideo(ctx context.Context, prompt, style string, frames int) ([]byte, error) {
	payload, _ := json.Marshal(map[string]any{"prompt": prompt, "style": style, "frames": frames})
	c, cancel := context.WithTimeout(ctx, 12*time.Minute)
	defer cancel()
	req, err := http.NewRequestWithContext(c, http.MethodPost, strings.TrimRight(r.HubURL, "/")+"/v1/videos/generations", bytes.NewReader(payload))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+strings.TrimSpace(r.Token))
	resp, err := r.httpClient(12 * time.Minute).Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("hub video status %d", resp.StatusCode)
	}
	return io.ReadAll(resp.Body)
}

func (r *Runner) httpClient(timeout time.Duration) *http.Client {
	if r.HTTPClient != nil {
		return r.HTTPClient
	}
	return &http.Client{Timeout: timeout}
}

func applyStyle(prompt, style string) string {
	p := strings.TrimSpace(prompt)
	switch strings.ToLower(strings.TrimSpace(style)) {
	case "cartoon":
		return p + ", vibrant 3D animated cartoon movie style, cheerful lighting, family friendly"
	case "lego":
		return p + ", built entirely out of colorful LEGO plastic bricks, miniature toy photography, bright studio lighting"
	case "pixel art":
		return p + ", crisp retro 16-bit pixel art illustration, vibrant colors, indie game art"
	case "sci-fi":
		return p + ", imaginative futuristic sci-fi concept art, glowing lights, family friendly adventure"
	case "anime":
		return p + ", colorful studio anime illustration, crisp linework, bright daylight, wholesome"
	case "watercolor":
		return p + ", soft storybook watercolor painting on textured paper, warm colors"
	case "realistic":
		return p + ", crisp realistic photograph, natural lighting, high detail"
	default:
		return p
	}
}

func pickRatio(ratio string) string {
	switch strings.TrimSpace(ratio) {
	case "1:1", "16:9", "9:16", "4:3", "3:2":
		return strings.TrimSpace(ratio)
	}
	return "1:1"
}

func slug(s string) string {
	s = fileSlugRe.ReplaceAllString(strings.ToLower(strings.TrimSpace(s)), "_")
	s = strings.Trim(s, "_")
	if len(s) > 32 {
		s = s[:32]
	}
	if s == "" {
		return "art"
	}
	return s
}

func writeSidecar(mediaPath string, res RenderResult) {
	ext := filepath.Ext(mediaPath)
	sc := strings.TrimSuffix(mediaPath, ext) + ".json"
	if b, err := json.MarshalIndent(res, "", "  "); err == nil {
		_ = os.WriteFile(sc, append(b, '\n'), 0o600)
	}
}

func tail(s string, max int) string {
	s = strings.TrimSpace(s)
	if len(s) <= max {
		return s
	}
	return s[len(s)-max:]
}
