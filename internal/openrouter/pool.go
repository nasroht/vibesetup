package openrouter

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"time"
)

// In Java terms:
// - sync.RWMutex is like java.util.concurrent.locks.ReentrantReadWriteLock.
// - atomic.Uint64 is like java.util.concurrent.atomic.AtomicLong.
// - Defers in Go execute when the enclosing function returns, like try-finally in Java.

var (
	ErrNoActiveKeys = errors.New("no healthy active keys available in pool")
)

// MultiKeyPool manages primary, secondary, and draining keys in memory with thread safety.
type MultiKeyPool struct {
	mu           sync.RWMutex
	statePath    string
	primary      *PooledKey
	secondary    *PooledKey
	draining     []PooledKey
	requestIndex atomic.Uint64
}

// NewMultiKeyPool creates an empty multi-key pool.
func NewMultiKeyPool(statePath string) *MultiKeyPool {
	return &MultiKeyPool{
		statePath: statePath,
		draining:  make([]PooledKey, 0),
	}
}

// Load reads the key pool state from JSON file on disk.
func (p *MultiKeyPool) Load() error {
	p.mu.Lock()
	defer p.mu.Unlock()

	if p.statePath == "" {
		return nil
	}

	data, err := os.ReadFile(p.statePath)
	if err != nil {
		if os.IsNotExist(err) {
			return nil // Brand new state
		}
		return fmt.Errorf("failed to read key pool state: %w", err)
	}

	var state KeyPoolState
	if err := json.Unmarshal(data, &state); err != nil {
		return fmt.Errorf("failed to parse key pool state: %w", err)
	}

	p.primary = state.Primary
	p.secondary = state.Secondary
	p.draining = state.Draining
	return nil
}

// Save writes current key pool state atomically to disk.
func (p *MultiKeyPool) Save() error {
	p.mu.RLock()
	defer p.mu.RUnlock()

	if p.statePath == "" {
		return nil
	}

	dir := filepath.Dir(p.statePath)
	if err := os.MkdirAll(dir, 0755); err != nil {
		return fmt.Errorf("failed to create config dir: %w", err)
	}

	state := KeyPoolState{
		UpdatedAt: time.Now().UTC(),
		Primary:   p.primary,
		Secondary: p.secondary,
		Draining:  p.draining,
	}

	data, err := json.MarshalIndent(state, "", "  ")
	if err != nil {
		return fmt.Errorf("failed to serialize key pool state: %w", err)
	}

	// Atomic write via temporary file
	tmpPath := p.statePath + ".tmp"
	if err := os.WriteFile(tmpPath, data, 0600); err != nil {
		return fmt.Errorf("failed to write tmp key state: %w", err)
	}
	return os.Rename(tmpPath, p.statePath)
}

// GetActiveKeys returns the list of healthy active keys.
func (p *MultiKeyPool) GetActiveKeys() []*PooledKey {
	p.mu.RLock()
	defer p.mu.RUnlock()

	var active []*PooledKey
	if p.primary != nil && !p.primary.IsDisabled {
		active = append(active, p.primary)
	}
	if p.secondary != nil && !p.secondary.IsDisabled {
		active = append(active, p.secondary)
	}
	return active
}

// GetNextKey selects an active key using round-robin pooling across healthy keys.
func (p *MultiKeyPool) GetNextKey() (*PooledKey, error) {
	p.mu.RLock()
	defer p.mu.RUnlock()

	var candidates []*PooledKey
	if p.primary != nil && !p.primary.IsDisabled {
		candidates = append(candidates, p.primary)
	}
	if p.secondary != nil && !p.secondary.IsDisabled {
		candidates = append(candidates, p.secondary)
	}

	if len(candidates) == 0 {
		return nil, ErrNoActiveKeys
	}

	idx := p.requestIndex.Add(1) - 1
	selected := candidates[idx%uint64(len(candidates))]
	return selected, nil
}

// SetKeys sets or updates the primary and optional secondary keys directly.
func (p *MultiKeyPool) SetKeys(primary *PooledKey, secondary *PooledKey) {
	p.mu.Lock()
	defer p.mu.Unlock()

	p.primary = primary
	p.secondary = secondary
}

// InstallFreshKey integrates a newly provisioned key into the 2-key active pool.
// If the primary was expiring or dead, the previous primary moves to draining,
// secondary promotes to primary, and the fresh key becomes the new secondary.
func (p *MultiKeyPool) InstallFreshKey(fresh PooledKey) {
	p.mu.Lock()
	defer p.mu.Unlock()

	now := time.Now().UTC()

	// If no primary exists, fresh becomes primary
	if p.primary == nil {
		fresh.Role = RolePrimary
		p.primary = &fresh
		return
	}

	// If no secondary exists, fresh becomes secondary
	if p.secondary == nil {
		fresh.Role = RoleSecondary
		p.secondary = &fresh
		return
	}

	// Both primary and secondary exist: determine who to retire
	primaryHours := p.primary.ExpiresAt.Sub(now).Hours()
	secondaryHours := p.secondary.ExpiresAt.Sub(now).Hours()

	if primaryHours <= secondaryHours || p.primary.IsDisabled {
		// Primary is more urgent to replace
		p.primary.Role = RoleDraining
		p.draining = append(p.draining, *p.primary)

		// Secondary promotes to Primary
		p.secondary.Role = RolePrimary
		p.primary = p.secondary

		// Fresh key becomes new Secondary
		fresh.Role = RoleSecondary
		p.secondary = &fresh
	} else {
		// Secondary is more urgent to replace
		p.secondary.Role = RoleDraining
		p.draining = append(p.draining, *p.secondary)

		fresh.Role = RoleSecondary
		p.secondary = &fresh
	}
}

// MarkKeyDead marks a specific key as disabled due to expiration or fatal 401 error.
func (p *MultiKeyPool) MarkKeyDead(hash string, reason string) {
	p.mu.Lock()
	defer p.mu.Unlock()

	if p.primary != nil && p.primary.Hash == hash {
		p.primary.IsDisabled = true
		p.primary.LastError = reason
	}
	if p.secondary != nil && p.secondary.Hash == hash {
		p.secondary.IsDisabled = true
		p.secondary.LastError = reason
	}
}

// GetDrainingKeys returns keys currently in graceful drain state.
func (p *MultiKeyPool) GetDrainingKeys() []PooledKey {
	p.mu.RLock()
	defer p.mu.RUnlock()
	copied := make([]PooledKey, len(p.draining))
	copy(copied, p.draining)
	return copied
}

// RemoveDrainingKey removes a key from draining after its grace period or deletion.
func (p *MultiKeyPool) RemoveDrainingKey(hash string) {
	p.mu.Lock()
	defer p.mu.Unlock()

	var remaining []PooledKey
	for _, k := range p.draining {
		if k.Hash != hash {
			remaining = append(remaining, k)
		}
	}
	p.draining = remaining
}
