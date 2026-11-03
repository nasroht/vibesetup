package openrouter

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestMultiKeyPool_Rebalancing(t *testing.T) {
	tmpDir := t.TempDir()
	stateFile := filepath.Join(tmpDir, "keys.json")

	pool := NewMultiKeyPool(stateFile)

	now := time.Now().UTC()
	k1 := PooledKey{
		Hash:      "hash_1",
		SecretKey: "sk-or-v1-key1",
		Role:      RolePrimary,
		ExpiresAt: now.Add(10 * time.Hour), // Expiring in 10h!
	}
	k2 := PooledKey{
		Hash:      "hash_2",
		SecretKey: "sk-or-v1-key2",
		Role:      RoleSecondary,
		ExpiresAt: now.Add(400 * time.Hour),
	}
	pool.SetKeys(&k1, &k2)

	// Install fresh key
	fresh := PooledKey{
		Hash:      "hash_3",
		SecretKey: "sk-or-v1-key3",
		ExpiresAt: now.Add(720 * time.Hour),
	}
	pool.InstallFreshKey(fresh)

	// k1 (which had 10h left) should be moved to draining
	// k2 (which had 400h left) should be promoted to Primary
	// fresh key should become Secondary
	if pool.primary == nil || pool.primary.Hash != "hash_2" {
		t.Fatalf("expected k2 to be promoted to Primary, got %+v", pool.primary)
	}
	if pool.secondary == nil || pool.secondary.Hash != "hash_3" {
		t.Fatalf("expected fresh key to be Secondary, got %+v", pool.secondary)
	}
	if len(pool.draining) != 1 || pool.draining[0].Hash != "hash_1" {
		t.Fatalf("expected k1 in draining, got %+v", pool.draining)
	}

	// Save and reload
	if err := pool.Save(); err != nil {
		t.Fatalf("failed to save pool: %v", err)
	}

	reloaded := NewMultiKeyPool(stateFile)
	if err := reloaded.Load(); err != nil {
		t.Fatalf("failed to load pool: %v", err)
	}
	if reloaded.primary.Hash != "hash_2" {
		t.Errorf("expected reloaded primary to be hash_2, got %s", reloaded.primary.Hash)
	}
}

func TestRotator_DualTriggerReactiveFailure(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/keys" && r.Method == http.MethodPost {
			res := map[string]any{
				"data": map[string]any{
					"hash":       "hash_reactive_new",
					"key":        "sk-or-v1-reactive999",
					"expires_at": time.Now().UTC().Add(720 * time.Hour).Format(time.RFC3339),
				},
			}
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(res)
			return
		}
		if r.URL.Path == "/key" {
			w.Header().Set("Content-Type", "application/json")
			_ = json.NewEncoder(w).Encode(map[string]any{"data": map[string]any{"hash": "ok"}})
			return
		}
		w.WriteHeader(http.StatusOK)
	}))
	defer server.Close()

	tmpDir := t.TempDir()
	stateFile := filepath.Join(tmpDir, "keys.json")
	envFile := filepath.Join(tmpDir, ".env")

	client := NewClient("mgmt_key", server.URL, server.Client())
	pool := NewMultiKeyPool(stateFile)

	pool.SetKeys(
		&PooledKey{Hash: "dead_hash", SecretKey: "sk-or-v1-dead", Role: RolePrimary, ExpiresAt: time.Now().UTC().Add(1 * time.Hour)},
		&PooledKey{Hash: "backup_hash", SecretKey: "sk-or-v1-backup", Role: RoleSecondary, ExpiresAt: time.Now().UTC().Add(200 * time.Hour)},
	)

	rotator := NewRotator(client, pool, RotatorConfig{
		ThresholdHours: 24.0,
		TTLDays:        30,
		EnvPath:        envFile,
	})

	// Simulate incoming live error: 401 "API key expired"
	body401 := []byte(`{"error": {"code": 401, "message": "API key expired", "metadata": {}}}`)
	rotated, err := rotator.HandleCallFailure(context.Background(), "dead_hash", http.StatusUnauthorized, body401, http.Header{})
	if err != nil {
		t.Fatalf("HandleCallFailure returned error: %v", err)
	}
	if !rotated {
		t.Fatalf("expected reactive rotation to occur on 401 expired")
	}

	// Verify dead key was marked disabled and fresh key was provisioned
	if !pool.primary.IsDisabled && pool.primary.Hash == "dead_hash" {
		t.Errorf("dead key should not remain healthy primary")
	}

	envBytes, err := os.ReadFile(envFile)
	if err != nil {
		t.Fatalf("failed to read synced env file: %v", err)
	}
	if string(envBytes) == "" {
		t.Errorf("expected env file to be populated")
	}
}
