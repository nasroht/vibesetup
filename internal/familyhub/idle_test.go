package familyhub

import (
	"context"
	"errors"
	"testing"
)

type mockProbe struct {
	files map[string]bool
	util  int
	free  int
	err   error
	procs []string
}

func (m mockProbe) FileExists(p string) bool                    { return m.files[p] }
func (m mockProbe) GPUStats(context.Context) (int, int, error)  { return m.util, m.free, m.err }
func (m mockProbe) RunningProcesses(context.Context) ([]string, error) { return m.procs, nil }

func TestIdleDetector(t *testing.T) {
	cases := []struct {
		name     string
		probe    mockProbe
		wantIdle bool
	}{
		{
			name:     "idle when quiet",
			probe:    mockProbe{util: 4, free: 14000, procs: []string{"explorer.exe", "steam.exe", "chrome.exe"}},
			wantIdle: true,
		},
		{
			name:     "busy on maintenance file",
			probe:    mockProbe{files: map[string]bool{"maint": true}, util: 1, free: 15000},
			wantIdle: false,
		},
		{
			name:     "busy on active lease file",
			probe:    mockProbe{files: map[string]bool{"lease": true}, util: 1, free: 15000},
			wantIdle: false,
		},
		{
			name:     "busy when game executable running",
			probe:    mockProbe{util: 10, free: 12000, procs: []string{"explorer.exe", "Cyberpunk2077.exe"}},
			wantIdle: false,
		},
		{
			name:     "busy when unreal shipping binary running",
			probe:    mockProbe{util: 10, free: 12000, procs: []string{"CoolGame-Win64-Shipping.exe"}},
			wantIdle: false,
		},
		{
			name:     "busy when gpu util high",
			probe:    mockProbe{util: 72, free: 12000, procs: []string{"explorer.exe"}},
			wantIdle: false,
		},
		{
			name:     "fail closed when nvidia-smi errors",
			probe:    mockProbe{err: errors.New("boom")},
			wantIdle: false,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			d := &IdleDetector{
				Probe:           tc.probe,
				MaintenanceFile: "maint",
				LeaseFile:       "lease",
				MaxGPUUtilPct:   35,
			}
			got := d.Check(context.Background())
			if got.Idle != tc.wantIdle {
				t.Errorf("Idle = %v (reason=%q), want %v", got.Idle, got.Reason, tc.wantIdle)
			}
		})
	}
}
