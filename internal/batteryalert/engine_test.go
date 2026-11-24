package batteryalert

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestDefaultAndLoadPolicyForDevice(t *testing.T) {
	def := DefaultPolicy()
	if def.WarnPercent != 25 || def.LowPercent != 15 || def.CriticalPercent != 8 || !def.SoundOnCritical || !def.ConfirmPlugIn {
		t.Fatalf("unexpected default policy: %+v", def)
	}

	missingPath := filepath.Join(t.TempDir(), "missing.json")
	gotMissing, err := LoadPolicy(missingPath)
	if err != nil || gotMissing.WarnPercent != 25 || !gotMissing.SoundOnCritical {
		t.Fatalf("unexpected result for missing config: %+v err=%v", gotMissing, err)
	}

	cfgPath := filepath.Join(t.TempDir(), "peripheral-battery.json")
	rawJSON := `{
		"warn_percent": 30,
		"low_percent": 20,
		"critical_percent": 25,
		"sound_on_critical": false,
		"confirm_plug_in": false,
		"devices": {
			"keyboard": {
				"warn_percent": 20,
				"low_percent": 12,
				"critical_percent": 5,
				"sound_on_critical": true
			}
		}
	}`
	if err := os.WriteFile(cfgPath, []byte(rawJSON), 0o600); err != nil {
		t.Fatalf("WriteFile failed: %v", err)
	}

	gotMouse, err := LoadPolicyForDevice(cfgPath, "mouse")
	if err != nil {
		t.Fatalf("LoadPolicyForDevice(mouse) failed: %v", err)
	}
	if gotMouse.WarnPercent != 30 || gotMouse.LowPercent != 20 || gotMouse.CriticalPercent != 20 {
		t.Fatalf("expected critical clamped to low (30/20/20), got %d/%d/%d", gotMouse.WarnPercent, gotMouse.LowPercent, gotMouse.CriticalPercent)
	}
	if gotMouse.SoundOnCritical || gotMouse.ConfirmPlugIn {
		t.Fatalf("boolean overrides not preserved on mouse: %+v", gotMouse)
	}

	gotKbd, err := LoadPolicyForDevice(cfgPath, "keyboard")
	if err != nil {
		t.Fatalf("LoadPolicyForDevice(keyboard) failed: %v", err)
	}
	if gotKbd.WarnPercent != 20 || gotKbd.LowPercent != 12 || gotKbd.CriticalPercent != 5 || !gotKbd.SoundOnCritical || gotKbd.ConfirmPlugIn {
		t.Fatalf("unexpected keyboard per-device override policy: %+v", gotKbd)
	}
}

func TestHexColorAndColorRef(t *testing.T) {
	cases := []struct {
		hex     string
		wantRef uint32
	}{
		{"#fab387", 0x0087B3FA},
		{"#f38ba8", 0x00A88BF3},
		{"181825", 0x00251818},
	}
	for _, tc := range cases {
		r, g, b, ok := ParseHexColorRGB(tc.hex)
		if !ok {
			t.Fatalf("ParseHexColorRGB(%q) failed", tc.hex)
		}
		if got := RGBToColorRef(r, g, b); got != tc.wantRef {
			t.Fatalf("RGBToColorRef(%q) = 0x%08X, want 0x%08X", tc.hex, got, tc.wantRef)
		}
	}
	if _, _, _, ok := ParseHexColorRGB("bad"); ok {
		t.Fatal("expected invalid hex color to fail")
	}
}

func TestEvaluateStage1CooldownAndTimeEscalation(t *testing.T) {
	policy := DefaultPolicy()
	base := time.Date(2026, 11, 24, 12, 0, 0, 0, time.UTC)
	snap := DeviceSnapshot{
		Key:     "mouse",
		Name:    "Razer Naga V2 Pro",
		Kind:    "mouse",
		Percent: 25,
	}

	act, st := Evaluate(snap, DeviceAlertState{}, policy, base)
	if act.Kind != ActionStage1 || act.Stage != 1 || act.Pill.PlayChime {
		t.Fatalf("expected Stage 1 silent alert, got %+v", act)
	}
	if !st.Active || st.LastStage != 1 {
		t.Fatalf("unexpected state after Stage 1: %+v", st)
	}

	snap.Percent = 24
	act, st = Evaluate(snap, st, policy, base.Add(5*time.Minute))
	if act.Kind != ActionNone {
		t.Fatalf("expected cooldown ActionNone, got %+v", act)
	}

	act, st = Evaluate(snap, st, policy, base.Add(15*time.Minute))
	if act.Kind != ActionStage1 || act.Stage != 1 {
		t.Fatalf("expected repeated Stage 1 after 15m cooldown, got %+v", act)
	}

	snap.Percent = 22
	act, st = Evaluate(snap, st, policy, base.Add(20*time.Minute))
	if act.Kind != ActionStage2 || act.Stage != 2 || act.Pill.PlayChime {
		t.Fatalf("expected time-based escalation to Stage 2, got %+v", act)
	}

	snap.Percent = 20
	act, st = Evaluate(snap, st, policy, base.Add(45*time.Minute))
	if act.Kind != ActionStage3 || act.Stage != 3 || !act.Pill.PlayChime {
		t.Fatalf("expected time-based escalation to Stage 3 with chime, got %+v", act)
	}
}

func TestEvaluateDropEscalationMonotonicAndHysteresis(t *testing.T) {
	policy := DefaultPolicy()
	base := time.Date(2026, 11, 24, 12, 0, 0, 0, time.UTC)
	snap := DeviceSnapshot{Key: "mouse", Name: "Razer Naga V2 Pro", Kind: "mouse", Percent: 24}

	act, st := Evaluate(snap, DeviceAlertState{}, policy, base)
	if act.Kind != ActionStage1 {
		t.Fatalf("expected Stage 1, got %+v", act)
	}

	snap.Percent = 14
	act, st = Evaluate(snap, st, policy, base.Add(2*time.Minute))
	if act.Kind != ActionStage2 || act.Stage != 2 {
		t.Fatalf("expected immediate Stage 2 at 14%%, got %+v", act)
	}

	snap.Percent = 19
	act, st = Evaluate(snap, st, policy, base.Add(4*time.Minute))
	if act.Kind != ActionNone || st.LastStage != 2 {
		t.Fatalf("expected monotonic Stage 2 preserved, got act=%+v st=%+v", act, st)
	}

	snap.Percent = 7
	act, st = Evaluate(snap, st, policy, base.Add(6*time.Minute))
	if act.Kind != ActionStage3 || act.Stage != 3 || !act.Pill.PlayChime {
		t.Fatalf("expected immediate Stage 3 with chime at 7%%, got %+v", act)
	}

	staleSnap := DeviceSnapshot{Key: "mouse", Name: "Razer Naga V2 Pro", Kind: "mouse", Percent: 7, Stale: true}
	act, st = Evaluate(staleSnap, st, policy, base.Add(20*time.Minute))
	if act.Kind != ActionNone || !st.Active || st.LastStage != 3 {
		t.Fatalf("expected stale reading to preserve state without alerting, got act=%+v st=%+v", act, st)
	}

	snap.Percent = 27
	act, st = Evaluate(snap, st, policy, base.Add(21*time.Minute))
	if act.Kind != ActionNone || !st.Active {
		t.Fatalf("expected hysteresis band 27%% to keep active state, got act=%+v st=%+v", act, st)
	}

	snap.Percent = 30
	act, st = Evaluate(snap, st, policy, base.Add(22*time.Minute))
	if act.Kind != ActionNone || st.Active {
		t.Fatalf("expected 30%% to reset state, got act=%+v st=%+v", act, st)
	}
}

func TestPerDeviceStateFilesProcessAndFormatWarningText(t *testing.T) {
	dir := t.TempDir()
	mousePath := filepath.Join(dir, "battery-alert-mouse.json")
	kbdPath := filepath.Join(dir, "battery-alert-keyboard.json")
	now := time.Date(2026, 11, 24, 13, 0, 0, 0, time.UTC)

	var spawned []PillSpec
	spawnFn := func(spec PillSpec) error {
		spawned = append(spawned, spec)
		return nil
	}

	// Mouse triggers Stage 1 at 24%.
	actMouse, stMouse, polMouse, err := processWithDeps(nil, mousePath, DeviceSnapshot{
		Key:     "mouse",
		Name:    "Razer Naga V2 Pro",
		Kind:    "mouse",
		Percent: 24,
	}, now, spawnFn, nil)
	if err != nil || actMouse.Kind != ActionStage1 || stMouse.LastStage != 1 {
		t.Fatalf("unexpected mouse process result: act=%+v st=%+v err=%v", actMouse, stMouse, err)
	}
	if txt := FormatWarningText(24, stMouse, polMouse, false, false, "24%"); txt != "24% !" {
		t.Fatalf("FormatWarningText stage 1 = %q, want %q", txt, "24% !")
	}

	// Keyboard triggers Stage 3 independently in its own file at 6%.
	actKbd, stKbd, polKbd, err := processWithDeps(nil, kbdPath, DeviceSnapshot{
		Key:     "keyboard",
		Name:    "Keychron K2 HE",
		Kind:    "keyboard",
		Icon:    "\U000F030C",
		Percent: 6,
	}, now, spawnFn, nil)
	if err != nil || actKbd.Kind != ActionStage3 || !actKbd.Pill.PlayChime || stKbd.LastStage != 3 {
		t.Fatalf("unexpected keyboard process result: act=%+v st=%+v err=%v", actKbd, stKbd, err)
	}
	if txt := FormatWarningText(6, stKbd, polKbd, false, false, "6%!"); txt != "6% !!" {
		t.Fatalf("FormatWarningText stage 3 = %q, want %q", txt, "6% !!")
	}
	if len(spawned) != 2 {
		t.Fatalf("expected 2 spawned pills, got %d", len(spawned))
	}

	reloadedMouse, err := LoadDeviceState(mousePath)
	if err != nil || reloadedMouse.LastStage != 1 || !reloadedMouse.Active {
		t.Fatalf("mouse state reload mismatch: %+v err=%v", reloadedMouse, err)
	}
	reloadedKbd, err := LoadDeviceState(kbdPath)
	if err != nil || reloadedKbd.LastStage != 3 || !reloadedKbd.Active {
		t.Fatalf("keyboard state reload mismatch: %+v err=%v", reloadedKbd, err)
	}

	// Plug-in confirmation on mouse resets mouse state cleanly without touching keyboard state.
	actPlug, stPlug, _, err := processWithDeps(nil, mousePath, DeviceSnapshot{
		Key:      "mouse",
		Name:     "Razer Naga V2 Pro",
		Kind:     "mouse",
		Percent:  24,
		Charging: true,
	}, now.Add(time.Minute), spawnFn, nil)
	if err != nil || actPlug.Kind != ActionPluggedInConfirm || stPlug.Active {
		t.Fatalf("expected plugged-in confirmation and reset, got act=%+v st=%+v err=%v", actPlug, stPlug, err)
	}
	stillKbd, _ := LoadDeviceState(kbdPath)
	if stillKbd.LastStage != 3 {
		t.Fatalf("keyboard state should stay unaffected at Stage 3, got %+v", stillKbd)
	}
}

func TestBuildTestAction(t *testing.T) {
	for _, tc := range []struct {
		mode      string
		wantKind  ActionKind
		wantChime bool
	}{
		{"1", ActionStage1, false},
		{"2", ActionStage2, false},
		{"3", ActionStage3, true},
		{"plugged", ActionPluggedInConfirm, false},
	} {
		act, err := BuildTestAction(tc.mode, "Keychron K2 HE", "\U000F030C", true)
		if err != nil || act.Kind != tc.wantKind || act.Pill.PlayChime != tc.wantChime {
			t.Fatalf("BuildTestAction(%q) = %+v err=%v", tc.mode, act, err)
		}
	}
	if _, err := BuildTestAction("invalid", "", "", true); err == nil {
		t.Fatal("expected error for invalid test alert mode")
	}
}
