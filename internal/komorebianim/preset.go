package komorebianim

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Preset defines a named Komorebi movement animation profile.
type Preset struct {
	ID         string `json:"preset"`
	OSDCode    uint32 `json:"-"`
	Title      string `json:"title"`
	ShortLabel string `json:"short_label"`
	Enabled    bool   `json:"enabled"`
	Style      string `json:"style"`
	DurationMS int    `json:"duration_ms"`
	FPS        int    `json:"fps"`
}

// State represents the persisted user animation preset selection.
type State struct {
	Preset    string `json:"preset"`
	UpdatedAt string `json:"updated_at"`
}

// StatusReport summarizes the effective animation preset and persistence state.
type StatusReport struct {
	Preset     string `json:"preset"`
	Title      string `json:"title"`
	ShortLabel string `json:"short_label"`
	Enabled    bool   `json:"enabled"`
	Style      string `json:"style"`
	DurationMS int    `json:"duration_ms"`
	FPS        int    `json:"fps"`
	Persisted  bool   `json:"persisted"`
}

// Runner executes komorebic subcommands.
type Runner interface {
	Run(args ...string) error
}

var orderedPresets = []Preset{
	{
		ID:         "none",
		OSDCode:    0,
		Title:      "None (Instant)",
		ShortLabel: "None",
		Enabled:    false,
		Style:      "",
		DurationMS: 0,
		FPS:        0,
	},
	{
		ID:         "snappy",
		OSDCode:    1,
		Title:      "1. Snappy Hyprland / Niri (32:9)",
		ShortLabel: "Snappy",
		Enabled:    true,
		Style:      "ease-out-expo",
		DurationMS: 200,
		FPS:        120,
	},
	{
		ID:         "lgug2z",
		OSDCode:    2,
		Title:      "2. Official LGUG2Z (Smooth)",
		ShortLabel: "LGUG2Z",
		Enabled:    true,
		Style:      "ease-out-sine",
		DurationMS: 250,
		FPS:        120,
	},
	{
		ID:         "springy",
		OSDCode:    3,
		Title:      "3. Fun Springy (Overshoot)",
		ShortLabel: "Springy",
		Enabled:    true,
		Style:      "ease-out-back",
		DurationMS: 220,
		FPS:        120,
	},
}

// AllPresets returns the supported animation presets in display order.
func AllPresets() []Preset {
	out := make([]Preset, len(orderedPresets))
	copy(out, orderedPresets)
	return out
}

// Lookup finds a preset by ID (case-insensitive, trimmed).
func Lookup(id string) (Preset, bool) {
	norm := strings.ToLower(strings.TrimSpace(id))
	for _, p := range orderedPresets {
		if p.ID == norm {
			return p, true
		}
	}
	return Preset{}, false
}

// DefaultStatePath returns ~/.config/vibesetup/komorebi-animation-preset.json.
func DefaultStatePath() (string, error) {
	home, err := os.UserHomeDir()
	if err != nil {
		return "", fmt.Errorf("resolve user home directory: %w", err)
	}
	return filepath.Join(home, ".config", "vibesetup", "komorebi-animation-preset.json"), nil
}

// ApplyPreset sends live komorebic IPC commands for the selected preset.
// When enabling, fps, duration, and style are always applied before enabling animations.
func ApplyPreset(r Runner, p Preset) error {
	if r == nil {
		return fmt.Errorf("komorebic runner is nil")
	}
	if !p.Enabled {
		return r.Run("animation", "disable")
	}
	commands := [][]string{
		{"animation-fps", strconv.Itoa(p.FPS)},
		{"animation-duration", strconv.Itoa(p.DurationMS)},
		{"animation-style", "-s", p.Style},
		{"animation", "enable"},
	}
	for _, args := range commands {
		if err := r.Run(args...); err != nil {
			return err
		}
	}
	return nil
}

// SaveState writes the chosen preset ID atomically to disk.
func SaveState(path string, presetID string) error {
	if path == "" {
		return fmt.Errorf("state path is empty")
	}
	p, ok := Lookup(presetID)
	if !ok {
		return fmt.Errorf("unknown animation preset %q", presetID)
	}

	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return fmt.Errorf("create state directory: %w", err)
	}

	st := State{
		Preset:    p.ID,
		UpdatedAt: time.Now().UTC().Format(time.RFC3339),
	}
	payload, err := json.MarshalIndent(st, "", "  ")
	if err != nil {
		return fmt.Errorf("encode state json: %w", err)
	}
	payload = append(payload, '\n')

	tmp, err := os.CreateTemp(dir, "komorebi-anim-*.tmp")
	if err != nil {
		return fmt.Errorf("create temp state file: %w", err)
	}
	tmpPath := tmp.Name()
	cleanup := true
	defer func() {
		if cleanup {
			_ = os.Remove(tmpPath)
		}
	}()

	if _, err := tmp.Write(payload); err != nil {
		_ = tmp.Close()
		return fmt.Errorf("write temp state file: %w", err)
	}
	if err := tmp.Close(); err != nil {
		return fmt.Errorf("close temp state file: %w", err)
	}

	if err := os.Rename(tmpPath, path); err != nil {
		// Windows os.Rename can fail when replacing an existing file under contention.
		_ = os.Remove(path)
		if err2 := os.Rename(tmpPath, path); err2 != nil {
			if err3 := os.WriteFile(path, payload, 0o600); err3 != nil {
				return fmt.Errorf("replace state file: %w", err2)
			}
			return nil
		}
	}
	cleanup = false
	return nil
}

// LoadState reads a persisted preset selection. Returns found=false, nil when absent.
func LoadState(path string) (State, bool, error) {
	if path == "" {
		return State{}, false, nil
	}
	data, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return State{}, false, nil
		}
		return State{}, false, fmt.Errorf("read state file: %w", err)
	}
	var st State
	if err := json.Unmarshal(data, &st); err != nil {
		return State{}, false, fmt.Errorf("decode state json: %w", err)
	}
	st.Preset = strings.ToLower(strings.TrimSpace(st.Preset))
	if st.Preset == "" {
		return State{}, false, fmt.Errorf("state file has empty preset")
	}
	return st, true, nil
}

// ApplySaved reapplies the persisted preset if one exists. When no state file
// exists yet, it returns applied=false, nil without calling Runner.
func ApplySaved(r Runner, statePath string) (Preset, bool, error) {
	st, found, err := LoadState(statePath)
	if err != nil {
		return Preset{}, false, err
	}
	if !found {
		return Preset{}, false, nil
	}
	p, ok := Lookup(st.Preset)
	if !ok {
		return Preset{}, false, fmt.Errorf("unknown saved animation preset %q", st.Preset)
	}
	if err := ApplyPreset(r, p); err != nil {
		return Preset{}, false, err
	}
	return p, true, nil
}

// BuildStatusReport reads the persisted preset and formats a StatusReport.
// Defaults to the "none" preset with Persisted=false when no state file exists.
func BuildStatusReport(statePath string) (StatusReport, error) {
	st, found, err := LoadState(statePath)
	if err != nil {
		return StatusReport{}, err
	}
	p, _ := Lookup("none")
	if found {
		matched, ok := Lookup(st.Preset)
		if !ok {
			return StatusReport{}, fmt.Errorf("unknown saved animation preset %q", st.Preset)
		}
		p = matched
	}
	return StatusReport{
		Preset:     p.ID,
		Title:      p.Title,
		ShortLabel: p.ShortLabel,
		Enabled:    p.Enabled,
		Style:      p.Style,
		DurationMS: p.DurationMS,
		FPS:        p.FPS,
		Persisted:  found,
	}, nil
}
