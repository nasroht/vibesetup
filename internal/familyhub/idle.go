package familyhub

import (
	"context"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"time"
)

// IdleStatus describes whether miniwin's RTX 5080 is available for family offload.
type IdleStatus struct {
	Idle            bool     `json:"idle"`
	Reason          string   `json:"reason"`
	GPUUtilPct      int      `json:"gpu_util_pct"`
	FreeVRAMMB      int      `json:"free_vram_mb"`
	MaintenanceMode bool     `json:"maintenance_mode"`
	LeaseActive     bool     `json:"lease_active"`
	BusyProcesses   []string `json:"busy_processes,omitempty"`
	CheckedAt       string   `json:"checked_at"`
}

// SystemProbe abstracts OS/GPU inspection for unit tests.
type SystemProbe interface {
	FileExists(path string) bool
	GPUStats(ctx context.Context) (utilPct int, freeVRAMMB int, err error)
	RunningProcesses(ctx context.Context) ([]string, error)
}

// IdleDetector checks if miniwin is idle and safe for family offload.
type IdleDetector struct {
	Probe           SystemProbe
	MaintenanceFile string
	LeaseFile       string
	MaxGPUUtilPct   int
	MinFreeVRAMMB   int
}

// DefaultGamingProcesses lists common game executables, engines, and VR/gaming clients.
// We intentionally do NOT flag idle launchers (steam.exe, Battle.net.exe, EpicGamesLauncher.exe).
var defaultGamingProcessNames = map[string]bool{
	"cs2.exe":                       true,
	"valorant.exe":                  true,
	"valorant-win64-shipping.exe":   true,
	"fortniteclient-win64-shipping.exe": true,
	"cyberpunk2077.exe":             true,
	"eldenring.exe":                 true,
	"bg3.exe":                       true,
	"bg3_dx11.exe":                  true,
	"starfield.exe":                 true,
	"helldivers2.exe":               true,
	"doomthe darkages.exe":          true,
	"doometernalx64vk.exe":          true,
	"r5apex.exe":                    true,
	"overwatch.exe":                 true,
	"dota2.exe":                     true,
	"league of legends.exe":         true,
	"rocketleague.exe":              true,
	"minecraft.windows.exe":         true,
	"javaw.exe":                     true,
	"robloxplayerbeta.exe":          true,
	"wow.exe":                       true,
	"witcher3.exe":                  true,
	"rdr2.exe":                      true,
	"gtav.exe":                      true,
	"gta5_enhanced.exe":             true,
	"bf2042.exe":                    true,
	"cod.exe":                       true,
	"flightsimulator.exe":           true,
	"flightsimulator2024.exe":       true,
	"pathofexile.exe":               true,
	"pathofexile2.exe":              true,
	"diablo iv.exe":                 true,
	"hades2.exe":                    true,
	"silksong.exe":                  true,
	"stalker2-win64-shipping.exe":   true,
	"monsterhunterwilds.exe":        true,
	"civilizationvii.exe":           true,
	"factorio.exe":                  true,
}

var defaultGamingSubstrings = []string{
	"-win64-shipping.exe",
	"unrealgame",
	"unitycrashhandler",
}

// NewIdleDetector creates an IdleDetector with miniwin production defaults.
func NewIdleDetector() *IdleDetector {
	return &IdleDetector{
		Probe:           RealSystemProbe{},
		MaintenanceFile: `C:\Scripts\vibe-image.maintenance`,
		LeaseFile:       `C:\Scripts\vibe-image.active.json`,
		MaxGPUUtilPct:   35,
		MinFreeVRAMMB:   0, // LLM may occupy VRAM and be gracefully preempted only during media run.
	}
}

// Check evaluates whether the RTX 5080 is currently idle enough for family offload.
func (d *IdleDetector) Check(ctx context.Context) IdleStatus {
	st := IdleStatus{
		Idle:      true,
		Reason:    "RTX 5080 is idle and ready.",
		CheckedAt: time.Now().UTC().Format(time.RFC3339),
	}

	if d.MaintenanceFile != "" && d.Probe.FileExists(d.MaintenanceFile) {
		st.Idle = false
		st.MaintenanceMode = true
		st.Reason = "Dad's RTX 5080 is paused for maintenance."
		return st
	}
	if d.LeaseFile != "" && d.Probe.FileExists(d.LeaseFile) {
		st.Idle = false
		st.LeaseActive = true
		st.Reason = "Dad's RTX 5080 is busy rendering right now."
		return st
	}

	procs, err := d.Probe.RunningProcesses(ctx)
	if err == nil {
		busy := findGamingProcesses(procs)
		if len(busy) > 0 {
			st.Idle = false
			st.BusyProcesses = busy
			st.Reason = "Dad is gaming right now — using your 3080 Ti instead!"
			return st
		}
	}

	utilPct, freeVRAM, err := d.Probe.GPUStats(ctx)
	st.GPUUtilPct = utilPct
	st.FreeVRAMMB = freeVRAM
	if err != nil {
		st.Idle = false
		st.Reason = "Could not check Dad's RTX 5080 status."
		return st
	}
	if d.MaxGPUUtilPct > 0 && utilPct >= d.MaxGPUUtilPct {
		st.Idle = false
		st.Reason = "Dad's RTX 5080 is busy right now — using your 3080 Ti instead!"
		return st
	}
	if d.MinFreeVRAMMB > 0 && freeVRAM < d.MinFreeVRAMMB {
		st.Idle = false
		st.Reason = "Dad's RTX 5080 memory is busy right now."
		return st
	}

	return st
}

func findGamingProcesses(procs []string) []string {
	seen := make(map[string]bool)
	var hits []string
	for _, p := range procs {
		low := strings.ToLower(strings.TrimSpace(p))
		if low == "" || seen[low] {
			continue
		}
		if defaultGamingProcessNames[low] {
			seen[low] = true
			hits = append(hits, p)
			continue
		}
		for _, sub := range defaultGamingSubstrings {
			if strings.Contains(low, sub) {
				seen[low] = true
				hits = append(hits, p)
				break
			}
		}
	}
	return hits
}

// RealSystemProbe implements SystemProbe on Windows using os.Stat, nvidia-smi, and tasklist.
type RealSystemProbe struct{}

func (RealSystemProbe) FileExists(path string) bool {
	_, err := os.Stat(path)
	return err == nil
}

func (RealSystemProbe) GPUStats(ctx context.Context) (int, int, error) {
	c, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	out, err := exec.CommandContext(c, "nvidia-smi",
		"--query-gpu=utilization.gpu,memory.free",
		"--format=csv,noheader,nounits").Output()
	if err != nil {
		return 0, 0, err
	}
	line := strings.TrimSpace(strings.Split(string(out), "\n")[0])
	parts := strings.Split(line, ",")
	if len(parts) < 2 {
		return 0, 0, errUnexpectedGPUOutput(line)
	}
	util, err := strconv.Atoi(strings.TrimSpace(parts[0]))
	if err != nil {
		return 0, 0, err
	}
	freeMB, err := strconv.Atoi(strings.TrimSpace(parts[1]))
	if err != nil {
		return 0, 0, err
	}
	return util, freeMB, nil
}

type errUnexpectedGPUOutput string

func (e errUnexpectedGPUOutput) Error() string { return "unexpected nvidia-smi output: " + string(e) }

func (RealSystemProbe) RunningProcesses(ctx context.Context) ([]string, error) {
	c, cancel := context.WithTimeout(ctx, 5*time.Second)
	defer cancel()
	out, err := exec.CommandContext(c, "tasklist", "/FO", "CSV", "/NH").Output()
	if err != nil {
		return nil, err
	}
	lines := strings.Split(string(out), "\n")
	names := make([]string, 0, len(lines))
	for _, line := range lines {
		line = strings.TrimSpace(line)
		if !strings.HasPrefix(line, `"`) {
			continue
		}
		end := strings.Index(line[1:], `"`)
		if end <= 0 {
			continue
		}
		names = append(names, line[1:1+end])
	}
	return names, nil
}
