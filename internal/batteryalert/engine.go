package batteryalert

import (
	"fmt"
	"strconv"
	"strings"
	"time"
)

// ActionKind identifies the notification response from Evaluate.
type ActionKind string

const (
	ActionNone             ActionKind = ""
	ActionStage1           ActionKind = "stage1"
	ActionStage2           ActionKind = "stage2"
	ActionStage3           ActionKind = "stage3"
	ActionPluggedInConfirm ActionKind = "plugged_in_confirm"

	defaultIconMouse = "\U000F037D" // 󰍽
	iconCharging     = "\U000F140B" // 󱐋
)

// DeviceSnapshot describes a peripheral's current battery reading for alert evaluation.
type DeviceSnapshot struct {
	Key      string
	Name     string
	Kind     string
	Icon     string
	Percent  int
	Charging bool
	Stale    bool
}

// PillSpec describes the visual appearance, duration, and audio cue for the Win32 floating pill.
type PillSpec struct {
	Text          string `json:"text"`
	AccentHex     string `json:"accent_hex"`
	BackgroundHex string `json:"background_hex"`
	BorderWidth   int32  `json:"border_width"`
	FontSizePt    int32  `json:"font_size_pt"`
	Alpha         byte   `json:"alpha"`
	DurationMs    int    `json:"duration_ms"`
	PlayChime     bool   `json:"play_chime"`
}

// Action is the alert notification emitted by Evaluate.
type Action struct {
	Kind  ActionKind `json:"kind"`
	Stage int        `json:"stage"`
	Pill  PillSpec   `json:"pill"`
}

// Evaluate computes the next alert action and updated state for a peripheral reading.
func Evaluate(snap DeviceSnapshot, state DeviceAlertState, policy Policy, now time.Time) (Action, DeviceAlertState) {
	policy = policy.Normalize()
	icon := snap.Icon
	if icon == "" {
		icon = defaultIconMouse
	}
	name := snap.Name
	if name == "" {
		name = "Peripheral"
	}

	// Do not alert or lose active alert history while the device is asleep or unreadable.
	if snap.Stale || snap.Percent < 0 {
		return Action{Kind: ActionNone}, state
	}

	if snap.Charging {
		wasActive := state.Active
		reset := DeviceAlertState{}
		if wasActive && policy.ConfirmPlugIn {
			return Action{
				Kind:  ActionPluggedInConfirm,
				Stage: 0,
				Pill: PillSpec{
					Text:          fmt.Sprintf("%s %s · Charging (%d%% %s)", icon, name, snap.Percent, iconCharging),
					AccentHex:     "#a6e3a1",
					BackgroundHex: "#181825",
					BorderWidth:   1,
					FontSizePt:    10,
					Alpha:         225,
					DurationMs:    2000,
					PlayChime:     false,
				},
			}, reset
		}
		return Action{Kind: ActionNone}, reset
	}

	if snap.Percent > policy.WarnPercent {
		if state.Active && snap.Percent >= policy.WarnPercent+policy.ResetHysteresis {
			return Action{Kind: ActionNone}, DeviceAlertState{}
		}
		return Action{Kind: ActionNone}, state
	}

	if !state.Active {
		state.Active = true
		state.FirstLowAt = now
		state.LastStage = 0
		state.LastAlertAt = time.Time{}
	} else if state.FirstLowAt.IsZero() {
		state.FirstLowAt = now
	}

	elapsed := now.Sub(state.FirstLowAt)
	if elapsed < 0 {
		elapsed = 0
	}

	stage := 1
	if snap.Percent <= policy.LowPercent || elapsed >= time.Duration(policy.EscalateToStage2Minutes)*time.Minute {
		stage = 2
	}
	if snap.Percent <= policy.CriticalPercent || elapsed >= time.Duration(policy.EscalateToStage3Minutes)*time.Minute {
		stage = 3
	}
	if stage < state.LastStage {
		stage = state.LastStage
	}

	cooldown := cooldownForStage(stage, policy)
	shouldFire := stage > state.LastStage || state.LastAlertAt.IsZero() || now.Sub(state.LastAlertAt) >= cooldown
	state.LastPercent = snap.Percent
	if !shouldFire {
		return Action{Kind: ActionNone}, state
	}

	state.LastAlertAt = now
	state.LastStage = stage

	return buildStageAction(stage, icon, name, snap.Percent, policy.SoundOnCritical), state
}

// BuildTestAction constructs a preview Action for "--test-alert" modes ("1", "2", "3", "plugged").
func BuildTestAction(mode, deviceName, icon string, soundOnCritical bool) (Action, error) {
	if deviceName == "" {
		deviceName = "Razer Naga V2 Pro"
	}
	if icon == "" {
		icon = defaultIconMouse
	}
	switch strings.ToLower(strings.TrimSpace(mode)) {
	case "1", "stage1":
		return buildStageAction(1, icon, deviceName, 22, soundOnCritical), nil
	case "2", "stage2":
		return buildStageAction(2, icon, deviceName, 14, soundOnCritical), nil
	case "3", "stage3":
		return buildStageAction(3, icon, deviceName, 6, soundOnCritical), nil
	case "plugged", "confirm":
		return Action{
			Kind:  ActionPluggedInConfirm,
			Stage: 0,
			Pill: PillSpec{
				Text:          fmt.Sprintf("%s %s · Charging (14%% %s)", icon, deviceName, iconCharging),
				AccentHex:     "#a6e3a1",
				BackgroundHex: "#181825",
				BorderWidth:   1,
				FontSizePt:    10,
				Alpha:         225,
				DurationMs:    2000,
				PlayChime:     false,
			},
		}, nil
	default:
		return Action{}, fmt.Errorf("unknown test alert mode %q (want 1, 2, 3, or plugged)", mode)
	}
}

// ParseHexColorRGB parses a "#RRGGBB" or "RRGGBB" color string into RGB bytes.
func ParseHexColorRGB(hex string) (r, g, b byte, ok bool) {
	s := strings.TrimPrefix(strings.TrimSpace(hex), "#")
	if len(s) != 6 {
		return 0, 0, 0, false
	}
	rv, err1 := strconv.ParseUint(s[0:2], 16, 8)
	gv, err2 := strconv.ParseUint(s[2:4], 16, 8)
	bv, err3 := strconv.ParseUint(s[4:6], 16, 8)
	if err1 != nil || err2 != nil || err3 != nil {
		return 0, 0, 0, false
	}
	return byte(rv), byte(gv), byte(bv), true
}

// RGBToColorRef converts RGB bytes into a Win32 COLORREF (0x00BBGGRR).
func RGBToColorRef(r, g, b byte) uint32 {
	return uint32(r) | (uint32(g) << 8) | (uint32(b) << 16)
}

func cooldownForStage(stage int, policy Policy) time.Duration {
	switch stage {
	case 3:
		return time.Duration(policy.Stage3CooldownMinutes) * time.Minute
	case 2:
		return time.Duration(policy.Stage2CooldownMinutes) * time.Minute
	default:
		return time.Duration(policy.Stage1CooldownMinutes) * time.Minute
	}
}

func buildStageAction(stage int, icon, name string, percent int, soundOnCritical bool) Action {
	switch stage {
	case 3:
		return Action{
			Kind:  ActionStage3,
			Stage: 3,
			Pill: PillSpec{
				Text:          fmt.Sprintf("%s %s · %d%% CRITICAL — Plug in now!", icon, name, percent),
				AccentHex:     "#f38ba8",
				BackgroundHex: "#24171f",
				BorderWidth:   2,
				FontSizePt:    12,
				Alpha:         245,
				DurationMs:    8500,
				PlayChime:     soundOnCritical,
			},
		}
	case 2:
		return Action{
			Kind:  ActionStage2,
			Stage: 2,
			Pill: PillSpec{
				Text:          fmt.Sprintf("%s %s · %d%% — Plug in to charge", icon, name, percent),
				AccentHex:     "#fab387",
				BackgroundHex: "#181825",
				BorderWidth:   2,
				FontSizePt:    11,
				Alpha:         230,
				DurationMs:    5000,
				PlayChime:     false,
			},
		}
	default:
		return Action{
			Kind:  ActionStage1,
			Stage: 1,
			Pill: PillSpec{
				Text:          fmt.Sprintf("%s %s · %d%% — plug in soon", icon, name, percent),
				AccentHex:     "#e5c890",
				BackgroundHex: "#181825",
				BorderWidth:   1,
				FontSizePt:    10,
				Alpha:         205,
				DurationMs:    3000,
				PlayChime:     false,
			},
		}
	}
}
