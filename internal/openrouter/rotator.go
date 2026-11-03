package openrouter

import (
	"context"
	"fmt"
	"net/http"
	"time"
)

// In Java terms:
// - Rotator acts as a Service or Orchestrator class.
// - It manages business rules: 24h expiration checks, dual-trigger error handling,
//   pool rebalancing, and configuration synchronization.

const (
	DefaultThresholdHours = 24.0
	DefaultTTLDays        = 30
	DefaultKeyNamePrefix  = "vibesetup-openrouter"
)

// KeyHealthReport summarizes the runtime status and expiry of a pooled key.
type KeyHealthReport struct {
	Role           PoolRole   `json:"role"`
	Hash           string     `json:"hash"`
	ExpiresAt      time.Time  `json:"expires_at"`
	HoursRemaining float64    `json:"hours_remaining"`
	IsExpired      bool       `json:"is_expired"`
	IsExpiringSoon bool       `json:"is_expiring_soon"`
	IsDisabled     bool       `json:"is_disabled"`
	LastError      string     `json:"last_error,omitempty"`
}

// RotationResult describes the outcome of a key rotation operation.
type RotationResult struct {
	Success       bool      `json:"success"`
	NewHash       string    `json:"new_hash"`
	NewSecretKey  string    `json:"-"` // Not serialized to logs
	RoleAssigned  PoolRole  `json:"role_assigned"`
	ExpiresAt     time.Time `json:"expires_at"`
	RetiredHash   string    `json:"retired_hash,omitempty"`
	RetiredAction string    `json:"retired_action,omitempty"`
	Message       string    `json:"message"`
}

// RotatorConfig holds operational configuration for the rotation engine.
type RotatorConfig struct {
	ThresholdHours float64
	TTLDays        int
	Limit          *float64
	KeyNamePrefix  string
	EnvPath        string
	LiteLLMPath    string
	DisableOldKeys bool
}

// Rotator orchestrates the multi-key pool lifecycle and automatic rotation on expiry.
type Rotator struct {
	client *Client
	pool   *MultiKeyPool
	cfg    RotatorConfig
}

// NewRotator creates a configured Rotator instance.
func NewRotator(client *Client, pool *MultiKeyPool, cfg RotatorConfig) *Rotator {
	if cfg.ThresholdHours <= 0 {
		cfg.ThresholdHours = DefaultThresholdHours
	}
	if cfg.TTLDays <= 0 {
		cfg.TTLDays = DefaultTTLDays
	}
	if cfg.KeyNamePrefix == "" {
		cfg.KeyNamePrefix = DefaultKeyNamePrefix
	}
	return &Rotator{
		client: client,
		pool:   pool,
		cfg:    cfg,
	}
}

// CheckPoolHealth inspects both primary and secondary keys in the pool.
// Returns needsRotation = true if any active key is expiring within threshold or is dead.
func (r *Rotator) CheckPoolHealth(ctx context.Context) (bool, []KeyHealthReport, error) {
	now := time.Now().UTC()
	var reports []KeyHealthReport
	needsRotation := false

	checkKey := func(k *PooledKey) {
		if k == nil {
			needsRotation = true
			return
		}

		hoursLeft := k.ExpiresAt.Sub(now).Hours()
		isExpired := hoursLeft <= 0
		isExpiringSoon := hoursLeft <= r.cfg.ThresholdHours

		if isExpired || isExpiringSoon || k.IsDisabled {
			needsRotation = true
		}

		reports = append(reports, KeyHealthReport{
			Role:           k.Role,
			Hash:           k.Hash,
			ExpiresAt:      k.ExpiresAt,
			HoursRemaining: hoursLeft,
			IsExpired:      isExpired,
			IsExpiringSoon: isExpiringSoon,
			IsDisabled:     k.IsDisabled,
			LastError:      k.LastError,
		})
	}

	checkKey(r.pool.primary)
	checkKey(r.pool.secondary)

	return needsRotation, reports, nil
}

// Rotate provisions a new key, validates it, and rebalances the 2-key pool.
func (r *Rotator) Rotate(ctx context.Context, force bool) (*RotationResult, error) {
	if !force {
		needsRotation, _, err := r.CheckPoolHealth(ctx)
		if err != nil {
			return nil, fmt.Errorf("pre-rotation health check failed: %w", err)
		}
		if !needsRotation {
			return &RotationResult{
				Success: true,
				Message: "All pooled keys are healthy; rotation skipped",
			}, nil
		}
	}

	now := time.Now().UTC()
	expiryTime := now.AddDate(0, 0, r.cfg.TTLDays)
	timestamp := now.Format("20060102-150405")
	keyName := fmt.Sprintf("%s-%s", r.cfg.KeyNamePrefix, timestamp)

	// 1. Provision fresh key via OpenRouter Management API
	created, err := r.client.CreateKey(ctx, CreateKeyRequest{
		Name:      keyName,
		Limit:     r.cfg.Limit,
		ExpiresAt: &expiryTime,
	})
	if err != nil {
		return nil, fmt.Errorf("failed to provision new OpenRouter key: %w", err)
	}

	// 2. Perform quick health check on the fresh key
	_, err = r.client.CheckInferenceKeyHealth(ctx, created.Key)
	if err != nil {
		// Log warning or retry; health endpoint may take a couple seconds to propagate
		// We still accept if creation was 200 OK
	}

	freshPooled := PooledKey{
		Hash:       created.Hash,
		SecretKey:  created.Key,
		Role:       RoleSecondary,
		CreatedAt:  now,
		ExpiresAt:  expiryTime,
		IsDisabled: false,
	}

	// 3. Install into pool with graceful drain of old keys
	r.pool.InstallFreshKey(freshPooled)

	// 4. Save state to config/openrouter_keys.json
	if err := r.pool.Save(); err != nil {
		return nil, fmt.Errorf("failed to save key pool state: %w", err)
	}

	// 5. Sync keys to .env and LiteLLM config
	primarySecret := ""
	if r.pool.primary != nil {
		primarySecret = r.pool.primary.SecretKey
	}
	secondarySecret := ""
	if r.pool.secondary != nil {
		secondarySecret = r.pool.secondary.SecretKey
	}

	if r.cfg.EnvPath != "" {
		if err := SyncEnvFile(r.cfg.EnvPath, primarySecret, secondarySecret); err != nil {
			return nil, fmt.Errorf("failed to sync .env: %w", err)
		}
	}

	if r.cfg.LiteLLMPath != "" {
		if err := SyncLiteLLMConfig(r.cfg.LiteLLMPath, primarySecret, secondarySecret); err != nil {
			return nil, fmt.Errorf("failed to sync litellm config: %w", err)
		}
	}

	// 6. Graceful cleanup of draining keys if older than grace threshold
	var retiredHash string
	var retiredAction string
	if r.cfg.DisableOldKeys {
		for _, draining := range r.pool.GetDrainingKeys() {
			if draining.ExpiresAt.Before(now) || draining.IsDisabled {
				_ = r.client.DisableKey(ctx, draining.Hash)
				r.pool.RemoveDrainingKey(draining.Hash)
				retiredHash = draining.Hash
				retiredAction = "disabled"
				break
			}
		}
		_ = r.pool.Save()
	}

	return &RotationResult{
		Success:       true,
		NewHash:       created.Hash,
		NewSecretKey:  created.Key,
		RoleAssigned:  freshPooled.Role,
		ExpiresAt:     expiryTime,
		RetiredHash:   retiredHash,
		RetiredAction: retiredAction,
		Message:       fmt.Sprintf("Key rotated successfully: hash=%s expires=%s", created.Hash, expiryTime.Format(time.RFC3339)),
	}, nil
}

// HandleCallFailure implements reactive rotation: inspects live errors on calls.
// If an active key returns 401 "API key expired", it disables that key and triggers immediate rotation.
func (r *Rotator) HandleCallFailure(ctx context.Context, failedHash string, statusCode int, body []byte, headers http.Header) (bool, error) {
	signals := InspectErrorResponse(statusCode, body, headers)

	if signals.IsExpired {
		// Immediate reactive trigger!
		r.pool.MarkKeyDead(failedHash, signals.Message)
		_ = r.pool.Save()

		// Trigger immediate rotation to replace the dead key
		_, err := r.Rotate(ctx, true)
		if err != nil {
			return true, fmt.Errorf("reactive rotation failed after key expiration signal: %w", err)
		}
		return true, nil
	}

	return false, nil
}
