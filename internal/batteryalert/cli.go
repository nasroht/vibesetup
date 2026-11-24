package batteryalert

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"time"
)

// CLIFlags holds shared alert, threshold override, and detached-pill flags for peripheral CLIs.
type CLIFlags struct {
	ConfigPath      string
	NoAlert         bool
	WarnPercent     int
	LowPercent      int
	CriticalPercent int
	NoSound         bool
	TestAlert       string

	InternalPill bool
	PillText     string
	PillAccent   string
	PillBG       string
	PillBorder   int
	PillFont     int
	PillAlpha    int
	PillMS       int
	PillChime    bool
}

// RegisterCLIFlags registers shared alert and internal pill flags onto fs.
func RegisterCLIFlags(fs *flag.FlagSet) *CLIFlags {
	f := &CLIFlags{}
	fs.StringVar(&f.ConfigPath, "config", DefaultConfigPath(), "Path to peripheral battery alert JSON config")
	fs.BoolVar(&f.NoAlert, "no-alert", false, "Disable low-battery alert evaluation and floating pill notifications")
	fs.IntVar(&f.WarnPercent, "warn", 0, "Override Stage 1 warning battery threshold (%)")
	fs.IntVar(&f.LowPercent, "low", 0, "Override Stage 2 low battery threshold (%)")
	fs.IntVar(&f.CriticalPercent, "critical", 0, "Override Stage 3 critical battery threshold (%)")
	fs.BoolVar(&f.NoSound, "no-sound", false, "Disable Stage 3 critical chime")
	fs.StringVar(&f.TestAlert, "test-alert", "", "Preview an alert pill immediately (1, 2, 3, or plugged)")

	fs.BoolVar(&f.InternalPill, "internal-pill", false, "Internal detached pill window mode")
	fs.StringVar(&f.PillText, "pill-text", "", "Internal pill text")
	fs.StringVar(&f.PillAccent, "pill-accent", "#e5c890", "Internal pill accent hex")
	fs.StringVar(&f.PillBG, "pill-bg", "#181825", "Internal pill background hex")
	fs.IntVar(&f.PillBorder, "pill-border", 1, "Internal pill border width")
	fs.IntVar(&f.PillFont, "pill-font", 10, "Internal pill font size in points")
	fs.IntVar(&f.PillAlpha, "pill-alpha", 220, "Internal pill opacity (0..255)")
	fs.IntVar(&f.PillMS, "pill-ms", 3000, "Internal pill duration in milliseconds")
	fs.BoolVar(&f.PillChime, "pill-chime", false, "Play subtle chime when displaying internal pill")
	return f
}

// MaybeRunInternalOrTest handles --internal-pill (blocking Win32 window loop) or --test-alert
// (detached preview + JSON summary to stdout). Returns handled=true when the caller should exit.
func MaybeRunInternalOrTest(flags *CLIFlags, defaultDeviceName, defaultIcon string) (bool, error) {
	if flags == nil {
		return false, nil
	}
	if flags.InternalPill {
		alpha := clampInt(flags.PillAlpha, 1, 255)
		spec := PillSpec{
			Text:          flags.PillText,
			AccentHex:     flags.PillAccent,
			BackgroundHex: flags.PillBG,
			BorderWidth:   int32(flags.PillBorder),
			FontSizePt:    int32(flags.PillFont),
			Alpha:         byte(alpha),
			DurationMs:    flags.PillMS,
			PlayChime:     flags.PillChime,
		}
		return true, RunPillWindow(spec)
	}

	if flags.TestAlert != "" {
		policy, _ := LoadPolicy(flags.ConfigPath)
		if flags.NoSound {
			policy.SoundOnCritical = false
		}
		act, err := BuildTestAction(flags.TestAlert, defaultDeviceName, defaultIcon, policy.SoundOnCritical)
		if err != nil {
			return true, err
		}
		if err := SpawnDetachedPill("", act.Pill); err != nil {
			return true, err
		}
		enc := json.NewEncoder(os.Stdout)
		enc.SetEscapeHTML(false)
		return true, enc.Encode(act)
	}

	return false, nil
}

// Process evaluates a live peripheral reading against policy & per-device state, updates state
// atomically on disk, and spawns a detached floating pill when an alert fires.
func Process(flags *CLIFlags, snap DeviceSnapshot, debugFn func(string, ...any)) (Action, DeviceAlertState, Policy, error) {
	return processWithDeps(flags, "", snap, time.Now().UTC(), func(spec PillSpec) error {
		return SpawnDetachedPill("", spec)
	}, debugFn)
}

func processWithDeps(
	flags *CLIFlags,
	statePathOverride string,
	snap DeviceSnapshot,
	now time.Time,
	spawnFn func(PillSpec) error,
	debugFn func(string, ...any),
) (Action, DeviceAlertState, Policy, error) {
	cfgPath := ""
	if flags != nil {
		cfgPath = flags.ConfigPath
	}

	policy, cfgErr := LoadPolicyForDevice(cfgPath, snap.Key)
	if cfgErr != nil && debugFn != nil {
		debugFn("failed to load alert policy %s: %v (using defaults)", cfgPath, cfgErr)
	}
	if flags != nil {
		if flags.WarnPercent > 0 {
			policy.WarnPercent = flags.WarnPercent
		}
		if flags.LowPercent > 0 {
			policy.LowPercent = flags.LowPercent
		}
		if flags.CriticalPercent > 0 {
			policy.CriticalPercent = flags.CriticalPercent
		}
		if flags.NoSound {
			policy.SoundOnCritical = false
		}
	}
	policy = policy.Normalize()

	if flags != nil && flags.NoAlert {
		return Action{Kind: ActionNone}, DeviceAlertState{}, policy, nil
	}

	statePath := statePathOverride
	if statePath == "" {
		statePath = DefaultDeviceStatePath(snap.Key)
	}

	prevState, loadErr := LoadDeviceState(statePath)
	if loadErr != nil && debugFn != nil {
		debugFn("failed to load device alert state %s: %v", statePath, loadErr)
	}

	action, nextState := Evaluate(snap, prevState, policy, now)
	if saveErr := SaveDeviceState(statePath, nextState); saveErr != nil && debugFn != nil {
		debugFn("failed to save device alert state %s: %v", statePath, saveErr)
	}

	if action.Kind != ActionNone && spawnFn != nil {
		if err := spawnFn(action.Pill); err != nil {
			return action, nextState, policy, err
		}
	}
	return action, nextState, policy, nil
}

// FormatWarningText applies a consistent "!" / "!!" suffix to bar text while an alert is active.
func FormatWarningText(percent int, state DeviceAlertState, policy Policy, charging, stale bool, currentText string) string {
	policy = policy.Normalize()
	if state.Active && !charging && !stale && percent >= 0 && percent <= policy.WarnPercent {
		if state.LastStage >= 3 || percent <= policy.CriticalPercent {
			return fmt.Sprintf("%d%% !!", percent)
		}
		return fmt.Sprintf("%d%% !", percent)
	}
	return currentText
}
