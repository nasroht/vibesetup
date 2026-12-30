package familyhub

import (
	"bytes"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestArchiveWriter_RejectsNonPost(t *testing.T) {
	aw, err := NewArchiveWriter(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	for _, method := range []string{http.MethodGet, http.MethodPut, http.MethodDelete, http.MethodPatch} {
		req := httptest.NewRequest(method, "/v1/archive", nil)
		rr := httptest.NewRecorder()
		aw.ServeHTTP(rr, req)
		if rr.Code != http.StatusMethodNotAllowed {
			t.Errorf("%s /v1/archive: got %d, want 405", method, rr.Code)
		}
	}
}

func TestArchiveWriter_MultipartAppendAndSidecar(t *testing.T) {
	dir := t.TempDir()
	aw, err := NewArchiveWriter(dir)
	if err != nil {
		t.Fatal(err)
	}

	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	meta := `{"source_host":"3080ti","kind":"image","prompt":"lego dragon castle","style":"LEGO","engine":"3080ti-local"}`
	if err := mw.WriteField("meta", meta); err != nil {
		t.Fatal(err)
	}
	fw, err := mw.CreateFormFile("file", "evil/../../dragon.png")
	if err != nil {
		t.Fatal(err)
	}
	pngBytes := []byte("\x89PNG\r\n\x1a\nfake")
	_, _ = fw.Write(pngBytes)
	_ = mw.Close()

	req := httptest.NewRequest(http.MethodPost, "/v1/archive", &buf)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	rr := httptest.NewRecorder()
	aw.ServeHTTP(rr, req)
	if rr.Code != http.StatusCreated {
		t.Fatalf("POST /v1/archive: got %d body=%s", rr.Code, rr.Body.String())
	}

	var resp map[string]any
	if err := json.Unmarshal(rr.Body.Bytes(), &resp); err != nil {
		t.Fatal(err)
	}
	rel, _ := resp["media_file"].(string)
	if rel == "" || strings.Contains(rel, "..") {
		t.Fatalf("unexpected media_file %q", rel)
	}
	stored, err := os.ReadFile(filepath.Join(dir, filepath.FromSlash(rel)))
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(stored, pngBytes) {
		t.Fatalf("stored media mismatch")
	}

	jsonl, err := os.ReadFile(filepath.Join(dir, "prompts.jsonl"))
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(jsonl), "lego dragon castle") {
		t.Fatalf("prompts.jsonl missing prompt: %s", jsonl)
	}
}

func TestArchiveWriter_RejectsBadExtension(t *testing.T) {
	aw, err := NewArchiveWriter(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	_ = mw.WriteField("meta", `{"kind":"image","prompt":"ok"}`)
	fw, _ := mw.CreateFormFile("file", "payload.exe")
	_, _ = fw.Write([]byte("MZ"))
	_ = mw.Close()

	req := httptest.NewRequest(http.MethodPost, "/v1/archive", &buf)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	rr := httptest.NewRecorder()
	aw.ServeHTTP(rr, req)
	if rr.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for .exe, got %d", rr.Code)
	}
}
