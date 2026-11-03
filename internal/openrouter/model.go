package openrouter

import (
	"fmt"
	"time"
)

// In Java terms:
// - A Go struct is like a POJO or Record with public fields (capitalized).
// - Struct tags like `json:"hash"` are like Jackson's @JsonProperty("hash").

// KeyMetadata represents metadata for an OpenRouter API key.
type KeyMetadata struct {
	Hash           string     `json:"hash"`
	Name           string     `json:"name,omitempty"`
	Label          string     `json:"label,omitempty"`
	Disabled       bool       `json:"disabled"`
	Limit          *float64   `json:"limit,omitempty"`
	LimitRemaining *float64   `json:"limit_remaining,omitempty"`
	LimitReset     string     `json:"limit_reset,omitempty"`
	Usage          float64    `json:"usage"`
	CreatedAt      string     `json:"created_at,omitempty"`
	ExpiresAt      *string    `json:"expires_at,omitempty"`
}

// ExpiryTime parses the ISO 8601 UTC timestamp of the key.
// Returns nil if no expiration date is set.
func (k *KeyMetadata) ExpiryTime() (*time.Time, error) {
	if k.ExpiresAt == nil || *k.ExpiresAt == "" {
		return nil, nil
	}
	t, err := time.Parse(time.RFC3339, *k.ExpiresAt)
	if err != nil {
		return nil, fmt.Errorf("failed to parse expires_at %q: %w", *k.ExpiresAt, err)
	}
	utc := t.UTC()
	return &utc, nil
}

// HoursUntilExpiry calculates hours left before expiration relative to `now`.
// Positive value = time remaining, Negative value = expired.
func (k *KeyMetadata) HoursUntilExpiry(now time.Time) (*float64, error) {
	exp, err := k.ExpiryTime()
	if err != nil {
		return nil, err
	}
	if exp == nil {
		return nil, nil // No expiry configured
	}
	hours := exp.Sub(now.UTC()).Hours()
	return &hours, nil
}

// IsExpiringSoon checks if the key expires within the given threshold in hours.
func (k *KeyMetadata) IsExpiringSoon(thresholdHours float64, now time.Time) (bool, error) {
	hours, err := k.HoursUntilExpiry(now)
	if err != nil {
		return false, err
	}
	if hours == nil {
		return false, nil
	}
	return *hours <= thresholdHours, nil
}

// PoolRole indicates whether a key is Primary, Secondary, or in Draining state.
type PoolRole string

const (
	RolePrimary   PoolRole = "primary"
	RoleSecondary PoolRole = "secondary"
	RoleDraining  PoolRole = "draining"
	RoleRetired   PoolRole = "retired"
)

// PooledKey represents an active key managed within the local multi-key pool.
type PooledKey struct {
	Hash       string    `json:"hash"`
	SecretKey  string    `json:"secret_key"` // Plaintext key sk-or-v1-...
	Role       PoolRole  `json:"role"`
	CreatedAt  time.Time `json:"created_at"`
	ExpiresAt  time.Time `json:"expires_at"`
	LastError  string    `json:"last_error,omitempty"`
	FailCount  int       `json:"fail_count"`
	IsDisabled bool      `json:"is_disabled"`
}

// KeyPoolState is the persistent state file schema (config/openrouter_keys.json).
type KeyPoolState struct {
	UpdatedAt   time.Time   `json:"updated_at"`
	Primary     *PooledKey  `json:"primary,omitempty"`
	Secondary   *PooledKey  `json:"secondary,omitempty"`
	Draining    []PooledKey `json:"draining,omitempty"`
	HistoryHashes []string  `json:"history_hashes,omitempty"`
}
