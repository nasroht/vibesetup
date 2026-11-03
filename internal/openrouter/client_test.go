package openrouter

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

// In Java terms:
// - httptest.Server is like OkHttp MockWebServer.
// - *testing.T is like org.junit.jupiter.api.Assertions.

func TestClient_CreateKey(t *testing.T) {
	var capturedBody map[string]any

	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/keys" || r.Method != http.MethodPost {
			t.Fatalf("unexpected request: %s %s", r.Method, r.URL.Path)
		}

		_ = json.NewDecoder(r.Body).Decode(&capturedBody)

		res := map[string]any{
			"data": map[string]any{
				"hash":       "hash_created123",
				"key":        "sk-or-v1-secretnew123",
				"name":       capturedBody["name"],
				"expires_at": capturedBody["expires_at"],
			},
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(res)
	}))
	defer server.Close()

	client := NewClient("mgmt_secret_key", server.URL, server.Client())
	now := time.Date(2026, 11, 2, 20, 0, 0, 0, time.UTC)
	expiry := now.Add(48 * time.Hour)

	resp, err := client.CreateKey(context.Background(), CreateKeyRequest{
		Name:      "test-rotation-key",
		ExpiresAt: &expiry,
	})
	if err != nil {
		t.Fatalf("CreateKey failed: %v", err)
	}

	if resp.Key != "sk-or-v1-secretnew123" {
		t.Errorf("expected secret sk-or-v1-secretnew123, got %s", resp.Key)
	}
	if resp.Hash != "hash_created123" {
		t.Errorf("expected hash hash_created123, got %s", resp.Hash)
	}

	// Verify formatted UTC ISO 8601 with seconds
	expectedExpiry := "2026-11-04T20:00:00Z"
	if capturedBody["expires_at"] != expectedExpiry {
		t.Errorf("expected ISO UTC string %s, got %v", expectedExpiry, capturedBody["expires_at"])
	}
}

func TestInspectErrorResponse(t *testing.T) {
	// Case 1: 401 Expired key
	body401 := []byte(`{"error": {"code": 401, "message": "API key expired", "metadata": {}}}`)
	sig := InspectErrorResponse(http.StatusUnauthorized, body401, http.Header{})
	if !sig.IsExpired {
		t.Errorf("expected IsExpired to be true for 401 with 'expired'")
	}

	// Case 2: 429 Rate limited with Retry-After
	headers429 := http.Header{}
	headers429.Set("Retry-After", "15")
	sig429 := InspectErrorResponse(http.StatusTooManyRequests, []byte(`Rate limit exceeded`), headers429)
	if !sig429.IsRateLimited {
		t.Errorf("expected IsRateLimited to be true for 429")
	}
	if sig429.RetryAfter != 15*time.Second {
		t.Errorf("expected RetryAfter 15s, got %v", sig429.RetryAfter)
	}
}
