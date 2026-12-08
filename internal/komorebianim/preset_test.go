package komorebianim

import (
	"path/filepath"
	"reflect"
	"testing"
)

type mockRunner struct {
	calls [][]string
	err   error
}

func (m *mockRunner) Run(args ...string) error {
	cp := make([]string, len(args))
	copy(cp, args)
	m.calls = append(m.calls, cp)
	return m.err
}

func TestLookup(t *testing.T) {
	cases := []struct {
		input string
		id    string
		code  uint32
		ok    bool
	}{
		{"none", "none", 0, true},
		{"  SNAPPY ", "snappy", 1, true},
		{"lgug2z", "lgug2z", 2, true},
		{"Springy", "springy", 3, true},
		{"unknown", "", 0, false},
		{"", "", 0, false},
	}

	for _, tc := range cases {
		p, ok := Lookup(tc.input)
		if ok != tc.ok {
			t.Fatalf("Lookup(%q) ok = %v, want %v", tc.input, ok, tc.ok)
		}
		if ok && (p.ID != tc.id || p.OSDCode != tc.code) {
			t.Fatalf("Lookup(%q) = %+v, want ID=%q OSDCode=%d", tc.input, p, tc.id, tc.code)
		}
	}
}

func TestApplyPresetCommands(t *testing.T) {
	tests := []struct {
		presetID string
		want     [][]string
	}{
		{
			presetID: "none",
			want: [][]string{
				{"animation", "disable"},
			},
		},
		{
			presetID: "snappy",
			want: [][]string{
				{"animation-fps", "120"},
				{"animation-duration", "200"},
				{"animation-style", "-s", "ease-out-expo"},
				{"animation", "enable"},
			},
		},
		{
			presetID: "lgug2z",
			want: [][]string{
				{"animation-fps", "120"},
				{"animation-duration", "250"},
				{"animation-style", "-s", "ease-out-sine"},
				{"animation", "enable"},
			},
		},
		{
			presetID: "springy",
			want: [][]string{
				{"animation-fps", "120"},
				{"animation-duration", "220"},
				{"animation-style", "-s", "ease-out-back"},
				{"animation", "enable"},
			},
		},
	}

	for _, tc := range tests {
		p, ok := Lookup(tc.presetID)
		if !ok {
			t.Fatalf("Lookup(%q) failed", tc.presetID)
		}
		r := &mockRunner{}
		if err := ApplyPreset(r, p); err != nil {
			t.Fatalf("ApplyPreset(%q) error = %v", tc.presetID, err)
		}
		if !reflect.DeepEqual(r.calls, tc.want) {
			t.Fatalf("ApplyPreset(%q) calls = %#v, want %#v", tc.presetID, r.calls, tc.want)
		}
	}
}

func TestSaveLoadAndApplySaved(t *testing.T) {
	dir := t.TempDir()
	statePath := filepath.Join(dir, "vibesetup", "komorebi-animation-preset.json")

	r := &mockRunner{}
	p, applied, err := ApplySaved(r, statePath)
	if err != nil {
		t.Fatalf("ApplySaved(missing) error = %v", err)
	}
	if applied || len(r.calls) != 0 || p.ID != "" {
		t.Fatalf("ApplySaved(missing) = (%+v, %v, calls=%d), want no-op", p, applied, len(r.calls))
	}

	report, err := BuildStatusReport(statePath)
	if err != nil {
		t.Fatalf("BuildStatusReport(missing) error = %v", err)
	}
	if report.Preset != "none" || report.Persisted || report.Enabled {
		t.Fatalf("BuildStatusReport(missing) = %+v, want none/persisted=false", report)
	}

	if err := SaveState(statePath, "snappy"); err != nil {
		t.Fatalf("SaveState(snappy) error = %v", err)
	}

	st, found, err := LoadState(statePath)
	if err != nil || !found || st.Preset != "snappy" || st.UpdatedAt == "" {
		t.Fatalf("LoadState = (%+v, %v, %v), want preset=snappy", st, found, err)
	}

	r2 := &mockRunner{}
	appliedPreset, applied, err := ApplySaved(r2, statePath)
	if err != nil {
		t.Fatalf("ApplySaved(snappy) error = %v", err)
	}
	if !applied || appliedPreset.ID != "snappy" {
		t.Fatalf("ApplySaved(snappy) = (%+v, %v), want snappy/true", appliedPreset, applied)
	}
	wantCalls := [][]string{
		{"animation-fps", "120"},
		{"animation-duration", "200"},
		{"animation-style", "-s", "ease-out-expo"},
		{"animation", "enable"},
	}
	if !reflect.DeepEqual(r2.calls, wantCalls) {
		t.Fatalf("ApplySaved calls = %#v, want %#v", r2.calls, wantCalls)
	}

	report2, err := BuildStatusReport(statePath)
	if err != nil {
		t.Fatalf("BuildStatusReport(snappy) error = %v", err)
	}
	if report2.Preset != "snappy" || !report2.Persisted || !report2.Enabled || report2.Style != "ease-out-expo" || report2.DurationMS != 200 || report2.FPS != 120 {
		t.Fatalf("BuildStatusReport(snappy) = %+v", report2)
	}
}
