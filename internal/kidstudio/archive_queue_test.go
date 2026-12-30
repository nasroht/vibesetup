package kidstudio

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
)

func TestArchiveQueue_QueuesOfflineThenFlushes(t *testing.T) {
	var failMode atomic.Bool
	failMode.Store(true)
	var received atomic.Int32

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("Authorization") != "Bearer test-token-123" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		if failMode.Load() {
			w.WriteHeader(http.StatusServiceUnavailable)
			return
		}
		received.Add(1)
		w.WriteHeader(http.StatusCreated)
	}))
	defer srv.Close()

	qDir := filepath.Join(t.TempDir(), "queue")
	media := filepath.Join(t.TempDir(), "cat.png")
	if err := os.WriteFile(media, []byte("\x89PNGfake"), 0o600); err != nil {
		t.Fatal(err)
	}

	q := &ArchiveQueue{
		HubURL:   srv.URL,
		Token:    "test-token-123",
		QueueDir: qDir,
	}

	// Offline attempt should persist locally.
	if ok := q.Enqueue(context.Background(), ArchiveMeta{Kind: "image", Prompt: "space cat"}, media); ok {
		t.Fatalf("expected Enqueue to return false while hub offline")
	}
	if q.PendingCount() != 1 {
		t.Fatalf("expected 1 pending item, got %d", q.PendingCount())
	}

	// Hub comes back online -> FlushOnce clears queue.
	failMode.Store(false)
	n := q.FlushOnce(context.Background())
	if n != 1 || q.PendingCount() != 0 || received.Load() != 1 {
		t.Fatalf("flush failed: uploaded=%d pending=%d received=%d", n, q.PendingCount(), received.Load())
	}
}
