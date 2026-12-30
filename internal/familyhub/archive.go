package familyhub

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"
)

const maxArchiveBytes = 150 << 20 // 150 MiB

var (
	slugRe      = regexp.MustCompile(`[^a-zA-Z0-9_-]+`)
	allowedExts = map[string]bool{
		".png":  true,
		".jpg":  true,
		".jpeg": true,
		".webp": true,
		".gif":  true,
		".mp4":  true,
	}
)

// ArchiveRecord describes a single logged prompt and optional generated artifact.
type ArchiveRecord struct {
	ID         string `json:"id"`
	Timestamp  string `json:"timestamp"`
	SourceHost string `json:"source_host"`
	Kind       string `json:"kind"` // "image", "video", "chat", "blocked_image", "blocked_video", "blocked_chat"
	Prompt     string `json:"prompt"`
	Style      string `json:"style,omitempty"`
	Engine     string `json:"engine,omitempty"` // "3080ti-local", "5080-offload", "family-safe-5080"
	Blocked    bool   `json:"blocked,omitempty"`
	Category   string `json:"category,omitempty"`
	MediaFile  string `json:"media_file,omitempty"`
	SizeBytes  int64  `json:"size_bytes,omitempty"`
}

// ArchiveWriter is a strictly append-only writer for parental review.
// It exposes zero list, read, overwrite, or delete operations.
type ArchiveWriter struct {
	mu      sync.Mutex
	baseDir string
}

// NewArchiveWriter constructs an ArchiveWriter targeting baseDir.
func NewArchiveWriter(baseDir string) (*ArchiveWriter, error) {
	if err := os.MkdirAll(baseDir, 0o700); err != nil {
		return nil, fmt.Errorf("create archive dir: %w", err)
	}
	return &ArchiveWriter{baseDir: baseDir}, nil
}

// Append writes metadata to prompts.jsonl (or chat-prompts.jsonl for chat) and optionally stores media bytes.
func (a *ArchiveWriter) Append(rec ArchiveRecord, origExt string, media io.Reader) (ArchiveRecord, error) {
	now := time.Now().UTC()
	if rec.Timestamp == "" {
		rec.Timestamp = now.Format(time.RFC3339)
	}
	if rec.ID == "" {
		rec.ID = fmt.Sprintf("%s_%d", now.Format("20060102_150405"), now.UnixNano()%1_000_000)
	}
	if rec.SourceHost == "" {
		rec.SourceHost = "3080ti"
	}

	dayDir := filepath.Join(a.baseDir, now.Format("2006-01-02"))
	if err := os.MkdirAll(dayDir, 0o700); err != nil {
		return rec, fmt.Errorf("create day dir: %w", err)
	}

	stem := sanitizeSlug(rec.ID + "_" + rec.Kind + "_" + rec.Prompt)
	ext := strings.ToLower(strings.TrimSpace(origExt))
	if media != nil && allowedExts[ext] {
		mediaName := stem + ext
		fullPath := uniquePath(dayDir, stem, ext)
		relPath, err := filepath.Rel(a.baseDir, fullPath)
		if err != nil {
			relPath = filepath.Join(now.Format("2006-01-02"), mediaName)
		}

		f, err := os.OpenFile(fullPath, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
		if err != nil {
			return rec, fmt.Errorf("create media file: %w", err)
		}
		n, copyErr := io.Copy(f, io.LimitReader(media, maxArchiveBytes+1))
		closeErr := f.Close()
		if copyErr != nil {
			_ = os.Remove(fullPath)
			return rec, fmt.Errorf("write media file: %w", copyErr)
		}
		if closeErr != nil {
			return rec, fmt.Errorf("close media file: %w", closeErr)
		}
		if n > maxArchiveBytes {
			_ = os.Remove(fullPath)
			return rec, fmt.Errorf("media exceeds max size %d bytes", maxArchiveBytes)
		}
		rec.MediaFile = filepath.ToSlash(relPath)
		rec.SizeBytes = n

		sidecarPath := strings.TrimSuffix(fullPath, ext) + ".json"
		if sb, err := json.MarshalIndent(rec, "", "  "); err == nil {
			_ = writeFileExclusive(sidecarPath, append(sb, '\n'))
		}
	}

	logName := "prompts.jsonl"
	if rec.Kind == "chat" || rec.Kind == "blocked_chat" {
		logName = "chat-prompts.jsonl"
	}
	line, err := json.Marshal(rec)
	if err != nil {
		return rec, err
	}

	a.mu.Lock()
	defer a.mu.Unlock()
	lf, err := os.OpenFile(filepath.Join(a.baseDir, logName), os.O_CREATE|os.O_APPEND|os.O_WRONLY, 0o600)
	if err != nil {
		return rec, fmt.Errorf("open %s: %w", logName, err)
	}
	defer lf.Close()
	if _, err := lf.Write(append(line, '\n')); err != nil {
		return rec, fmt.Errorf("append %s: %w", logName, err)
	}
	return rec, nil
}

// ServeHTTP handles POST /v1/archive only. All other HTTP methods return 405 Method Not Allowed.
func (a *ArchiveWriter) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		w.Header().Set("Allow", "POST")
		writeJSONError(w, http.StatusMethodNotAllowed, "Archive is append-only (POST only).")
		return
	}

	ct := strings.ToLower(r.Header.Get("Content-Type"))
	var rec ArchiveRecord
	var ext string
	var media io.Reader

	if strings.HasPrefix(ct, "multipart/form-data") {
		if err := r.ParseMultipartForm(16 << 20); err != nil {
			writeJSONError(w, http.StatusBadRequest, "Invalid multipart upload.")
			return
		}
		defer func() {
			if r.MultipartForm != nil {
				_ = r.MultipartForm.RemoveAll()
			}
		}()
		metaRaw := r.FormValue("meta")
		if metaRaw != "" {
			if err := json.Unmarshal([]byte(metaRaw), &rec); err != nil {
				writeJSONError(w, http.StatusBadRequest, "Invalid meta JSON.")
				return
			}
		}
		file, header, err := r.FormFile("file")
		if err == nil {
			defer file.Close()
			ext = strings.ToLower(filepath.Ext(header.Filename))
			if !allowedExts[ext] {
				writeJSONError(w, http.StatusBadRequest, "Unsupported media file extension.")
				return
			}
			media = file
		}
	} else {
		defer r.Body.Close()
		if err := json.NewDecoder(io.LimitReader(r.Body, 1<<20)).Decode(&rec); err != nil {
			writeJSONError(w, http.StatusBadRequest, "Invalid JSON body.")
			return
		}
	}

	saved, err := a.Append(rec, ext, media)
	if err != nil {
		writeJSONError(w, http.StatusInternalServerError, err.Error())
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{
		"ok":         true,
		"id":         saved.ID,
		"media_file": saved.MediaFile,
		"timestamp":  saved.Timestamp,
	})
}

func sanitizeSlug(s string) string {
	s = strings.TrimSpace(s)
	s = slugRe.ReplaceAllString(s, "_")
	s = strings.Trim(s, "_")
	if len(s) > 72 {
		s = s[:72]
	}
	if s == "" {
		return "item"
	}
	return s
}

func uniquePath(dir, stem, ext string) string {
	cand := filepath.Join(dir, stem+ext)
	if _, err := os.Stat(cand); os.IsNotExist(err) {
		return cand
	}
	for i := 1; i < 1000; i++ {
		c := filepath.Join(dir, fmt.Sprintf("%s_%d%s", stem, i, ext))
		if _, err := os.Stat(c); os.IsNotExist(err) {
			return c
		}
	}
	return filepath.Join(dir, fmt.Sprintf("%s_%d%s", stem, time.Now().UnixNano(), ext))
}

func writeFileExclusive(path string, data []byte) error {
	f, err := os.OpenFile(path, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
	if err != nil {
		return err
	}
	_, err = f.Write(data)
	cerr := f.Close()
	if err != nil {
		return err
	}
	return cerr
}
