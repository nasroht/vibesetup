package batterycache

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

type sampleEntry struct {
	Device  string    `json:"device"`
	Percent int       `json:"percent"`
	Updated time.Time `json:"updated"`
}

func TestLoadMissingAndRoundTrip(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "nested", "cache.json")

	got, err := Load[sampleEntry](path)
	if err != nil {
		t.Fatalf("Load missing returned error: %v", err)
	}
	if got != nil {
		t.Fatalf("expected nil for missing file, got %+v", got)
	}

	want := sampleEntry{
		Device:  "Test Device",
		Percent: 83,
		Updated: time.Date(2026, 11, 23, 23, 0, 0, 0, time.UTC),
	}
	if err := Save(path, want); err != nil {
		t.Fatalf("Save failed: %v", err)
	}

	loaded, err := Load[sampleEntry](path)
	if err != nil {
		t.Fatalf("Load failed: %v", err)
	}
	if loaded == nil || loaded.Device != want.Device || loaded.Percent != want.Percent || !loaded.Updated.Equal(want.Updated) {
		t.Fatalf("round-trip mismatch: got %+v, want %+v", loaded, want)
	}
}

func TestLoadInvalidJSON(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "bad.json")
	if err := os.WriteFile(path, []byte("{bad json"), 0o600); err != nil {
		t.Fatalf("WriteFile failed: %v", err)
	}
	if _, err := Load[sampleEntry](path); err == nil {
		t.Fatal("expected JSON error, got nil")
	}
}

func TestFormatDurationShort(t *testing.T) {
	cases := []struct {
		d    time.Duration
		want string
	}{
		{0, "<1m"},
		{45 * time.Second, "<1m"},
		{12 * time.Minute, "12m"},
		{2 * time.Hour, "2h"},
		{90 * time.Minute, "1h30m"},
	}
	for _, tc := range cases {
		if got := FormatDurationShort(tc.d); got != tc.want {
			t.Errorf("FormatDurationShort(%v) = %q, want %q", tc.d, got, tc.want)
		}
	}
}
