package kidstudio

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"mime/multipart"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// ArchiveMeta matches miniwin's familyhub.ArchiveRecord JSON schema.
type ArchiveMeta struct {
	ID         string `json:"id"`
	Timestamp  string `json:"timestamp"`
	SourceHost string `json:"source_host"`
	Kind       string `json:"kind"`
	Prompt     string `json:"prompt"`
	Style      string `json:"style,omitempty"`
	Engine     string `json:"engine,omitempty"`
	Blocked    bool   `json:"blocked,omitempty"`
	Category   string `json:"category,omitempty"`
	MediaFile  string `json:"media_file,omitempty"`
}

type queuedEntry struct {
	Meta      ArchiveMeta `json:"meta"`
	MediaPath string      `json:"media_path,omitempty"`
}

// ArchiveQueue persists every prompt & output copy locally on 3080TI and mirrors it
// append-only to miniwin's vibe-family-hub with a background retry loop.
type ArchiveQueue struct {
	mu       sync.Mutex
	HubURL   string // e.g. http://100.96.121.73:8850
	Token    string // read from C:\ProgramData\VibeFamily\secrets\family-hub.token
	QueueDir string // D:\AI-Models\archive-queue
	Client   *http.Client
}

// Enqueue writes a retry-safe entry to QueueDir and immediately attempts upload once.
func (q *ArchiveQueue) Enqueue(ctx context.Context, meta ArchiveMeta, mediaPath string) bool {
	if meta.Timestamp == "" {
		meta.Timestamp = time.Now().UTC().Format(time.RFC3339)
	}
	if meta.ID == "" {
		meta.ID = fmt.Sprintf("%s_%d", time.Now().UTC().Format("20060102_150405"), time.Now().UnixNano()%1_000_000)
	}
	if meta.SourceHost == "" {
		meta.SourceHost = "3080ti"
	}

	if err := os.MkdirAll(q.QueueDir, 0o700); err != nil {
		log.Printf("[archive-queue] mkdir %s failed: %v", q.QueueDir, err)
		return false
	}

	entry := queuedEntry{Meta: meta, MediaPath: mediaPath}
	data, err := json.MarshalIndent(entry, "", "  ")
	if err != nil {
		return false
	}
	qPath := filepath.Join(q.QueueDir, meta.ID+".json")
	if err := os.WriteFile(qPath, data, 0o600); err != nil {
		log.Printf("[archive-queue] write %s failed: %v", qPath, err)
		return false
	}

	if q.tryUpload(ctx, entry) {
		_ = os.Remove(qPath)
		return true
	}
	return false
}

// FlushOnce attempts to upload all pending queue entries. Returns count uploaded.
func (q *ArchiveQueue) FlushOnce(ctx context.Context) int {
	q.mu.Lock()
	defer q.mu.Unlock()
	entries, err := os.ReadDir(q.QueueDir)
	if err != nil {
		return 0
	}
	uploaded := 0
	for _, de := range entries {
		if de.IsDir() || !strings.HasSuffix(strings.ToLower(de.Name()), ".json") {
			continue
		}
		qPath := filepath.Join(q.QueueDir, de.Name())
		raw, err := os.ReadFile(qPath)
		if err != nil {
			continue
		}
		var entry queuedEntry
		if err := json.Unmarshal(raw, &entry); err != nil {
			continue
		}
		if q.tryUpload(ctx, entry) {
			_ = os.Remove(qPath)
			uploaded++
		}
	}
	return uploaded
}

// StartRetryLoop periodically flushes pending archive entries until ctx is cancelled.
func (q *ArchiveQueue) StartRetryLoop(ctx context.Context, interval time.Duration) {
	if interval <= 0 {
		interval = 30 * time.Second
	}
	go func() {
		ticker := time.NewTicker(interval)
		defer ticker.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				if n := q.FlushOnce(ctx); n > 0 {
					log.Printf("[archive-queue] synced %d pending item(s) to miniwin archive", n)
				}
			}
		}
	}()
}

// PendingCount returns how many archive items are waiting to sync to miniwin.
func (q *ArchiveQueue) PendingCount() int {
	entries, err := os.ReadDir(q.QueueDir)
	if err != nil {
		return 0
	}
	n := 0
	for _, e := range entries {
		if !e.IsDir() && strings.HasSuffix(strings.ToLower(e.Name()), ".json") {
			n++
		}
	}
	return n
}

func (q *ArchiveQueue) tryUpload(ctx context.Context, entry queuedEntry) bool {
	if strings.TrimSpace(q.HubURL) == "" || strings.TrimSpace(q.Token) == "" {
		return false
	}

	metaBytes, err := json.Marshal(entry.Meta)
	if err != nil {
		return false
	}

	var body bytes.Buffer
	var contentType string
	if entry.MediaPath != "" {
		f, err := os.Open(entry.MediaPath)
		if err == nil {
			defer f.Close()
			mw := multipart.NewWriter(&body)
			_ = mw.WriteField("meta", string(metaBytes))
			fw, err := mw.CreateFormFile("file", filepath.Base(entry.MediaPath))
			if err != nil {
				return false
			}
			if _, err := io.Copy(fw, f); err != nil {
				return false
			}
			_ = mw.Close()
			contentType = mw.FormDataContentType()
		}
	}
	if contentType == "" {
		body.Write(metaBytes)
		contentType = "application/json"
	}

	url := strings.TrimRight(q.HubURL, "/") + "/v1/archive"
	c, cancel := context.WithTimeout(ctx, 45*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(c, http.MethodPost, url, &body)
	if err != nil {
		return false
	}
	req.Header.Set("Content-Type", contentType)
	req.Header.Set("Authorization", "Bearer "+strings.TrimSpace(q.Token))

	client := q.Client
	if client == nil {
		client = &http.Client{Timeout: 60 * time.Second}
	}
	resp, err := client.Do(req)
	if err != nil {
		return false
	}
	defer resp.Body.Close()
	_, _ = io.Copy(io.Discard, resp.Body)
	return resp.StatusCode >= 200 && resp.StatusCode < 300
}
