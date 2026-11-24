package batteryalert

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strings"
)

// Policy configures battery alert thresholds, cooldowns, escalation timings, and cues.
type Policy struct {
	WarnPercent             int  `json:"warn_percent"`
	LowPercent              int  `json:"low_percent"`
	CriticalPercent         int  `json:"critical_percent"`
	ResetHysteresis         int  `json:"reset_hysteresis"`
	Stage1CooldownMinutes   int  `json:"stage1_cooldown_minutes"`
	Stage2CooldownMinutes   int  `json:"stage2_cooldown_minutes"`
	Stage3CooldownMinutes   int  `json:"stage3_cooldown_minutes"`
	EscalateToStage2Minutes int  `json:"escalate_to_stage2_minutes"`
	EscalateToStage3Minutes int  `json:"escalate_to_stage3_minutes"`
	SoundOnCritical         bool `json:"sound_on_critical"`
	ConfirmPlugIn           bool `json:"confirm_plug_in"`
}

// DefaultPolicy returns the recommended 25% / 15% / 8% escalating alert defaults.
func DefaultPolicy() Policy {
	return Policy{
		WarnPercent:             25,
		LowPercent:              15,
		CriticalPercent:         8,
		ResetHysteresis:         5,
		Stage1CooldownMinutes:   15,
		Stage2CooldownMinutes:   10,
		Stage3CooldownMinutes:   5,
		EscalateToStage2Minutes: 20,
		EscalateToStage3Minutes: 45,
		SoundOnCritical:         true,
		ConfirmPlugIn:           true,
	}
}

// DefaultConfigPath returns ~/.config/vibesetup/peripheral-battery.json when available.
func DefaultConfigPath() string {
	home, err := os.UserHomeDir()
	if err != nil || home == "" {
		return ""
	}
	return filepath.Join(home, ".config", "vibesetup", "peripheral-battery.json")
}

// Normalize clamps and orders thresholds so Critical <= Low <= Warn and cooldowns remain valid.
func (p Policy) Normalize() Policy {
	def := DefaultPolicy()

	p.WarnPercent = clampInt(p.WarnPercent, 1, 99)
	p.LowPercent = clampInt(p.LowPercent, 1, 99)
	p.CriticalPercent = clampInt(p.CriticalPercent, 1, 99)

	if p.LowPercent > p.WarnPercent {
		p.LowPercent = p.WarnPercent
	}
	if p.CriticalPercent > p.LowPercent {
		p.CriticalPercent = p.LowPercent
	}
	if p.ResetHysteresis < 0 {
		p.ResetHysteresis = 0
	}
	if p.Stage1CooldownMinutes <= 0 {
		p.Stage1CooldownMinutes = def.Stage1CooldownMinutes
	}
	if p.Stage2CooldownMinutes <= 0 {
		p.Stage2CooldownMinutes = def.Stage2CooldownMinutes
	}
	if p.Stage3CooldownMinutes <= 0 {
		p.Stage3CooldownMinutes = def.Stage3CooldownMinutes
	}
	if p.EscalateToStage2Minutes <= 0 {
		p.EscalateToStage2Minutes = def.EscalateToStage2Minutes
	}
	if p.EscalateToStage3Minutes <= 0 {
		p.EscalateToStage3Minutes = def.EscalateToStage3Minutes
	}
	if p.EscalateToStage3Minutes < p.EscalateToStage2Minutes {
		p.EscalateToStage3Minutes = p.EscalateToStage2Minutes
	}
	return p
}

type rawPolicy struct {
	WarnPercent             *int  `json:"warn_percent"`
	LowPercent              *int  `json:"low_percent"`
	CriticalPercent         *int  `json:"critical_percent"`
	ResetHysteresis         *int  `json:"reset_hysteresis"`
	Stage1CooldownMinutes   *int  `json:"stage1_cooldown_minutes"`
	Stage2CooldownMinutes   *int  `json:"stage2_cooldown_minutes"`
	Stage3CooldownMinutes   *int  `json:"stage3_cooldown_minutes"`
	EscalateToStage2Minutes *int  `json:"escalate_to_stage2_minutes"`
	EscalateToStage3Minutes *int  `json:"escalate_to_stage3_minutes"`
	SoundOnCritical         *bool `json:"sound_on_critical"`
	ConfirmPlugIn           *bool `json:"confirm_plug_in"`
}

type rawPolicyFile struct {
	rawPolicy
	Devices map[string]rawPolicy `json:"devices"`
}

// LoadPolicy loads global JSON overrides on top of DefaultPolicy. Missing files return DefaultPolicy.
func LoadPolicy(path string) (Policy, error) {
	return LoadPolicyForDevice(path, "")
}

// LoadPolicyForDevice loads global JSON overrides plus optional per-device overrides from "devices.<key>".
func LoadPolicyForDevice(path, deviceKey string) (Policy, error) {
	policy := DefaultPolicy()
	if path == "" {
		return policy.Normalize(), nil
	}
	data, err := os.ReadFile(path)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return policy.Normalize(), nil
		}
		return policy.Normalize(), err
	}

	var raw rawPolicyFile
	if err := json.Unmarshal(data, &raw); err != nil {
		return policy.Normalize(), err
	}

	policy = applyRawPolicy(policy, raw.rawPolicy)
	if deviceKey != "" && len(raw.Devices) > 0 {
		if devRaw, ok := raw.Devices[deviceKey]; ok {
			policy = applyRawPolicy(policy, devRaw)
		} else {
			lowerKey := strings.ToLower(deviceKey)
			for k, devRaw := range raw.Devices {
				if strings.ToLower(k) == lowerKey {
					policy = applyRawPolicy(policy, devRaw)
					break
				}
			}
		}
	}

	return policy.Normalize(), nil
}

func applyRawPolicy(policy Policy, raw rawPolicy) Policy {
	if raw.WarnPercent != nil {
		policy.WarnPercent = *raw.WarnPercent
	}
	if raw.LowPercent != nil {
		policy.LowPercent = *raw.LowPercent
	}
	if raw.CriticalPercent != nil {
		policy.CriticalPercent = *raw.CriticalPercent
	}
	if raw.ResetHysteresis != nil {
		policy.ResetHysteresis = *raw.ResetHysteresis
	}
	if raw.Stage1CooldownMinutes != nil {
		policy.Stage1CooldownMinutes = *raw.Stage1CooldownMinutes
	}
	if raw.Stage2CooldownMinutes != nil {
		policy.Stage2CooldownMinutes = *raw.Stage2CooldownMinutes
	}
	if raw.Stage3CooldownMinutes != nil {
		policy.Stage3CooldownMinutes = *raw.Stage3CooldownMinutes
	}
	if raw.EscalateToStage2Minutes != nil {
		policy.EscalateToStage2Minutes = *raw.EscalateToStage2Minutes
	}
	if raw.EscalateToStage3Minutes != nil {
		policy.EscalateToStage3Minutes = *raw.EscalateToStage3Minutes
	}
	if raw.SoundOnCritical != nil {
		policy.SoundOnCritical = *raw.SoundOnCritical
	}
	if raw.ConfirmPlugIn != nil {
		policy.ConfirmPlugIn = *raw.ConfirmPlugIn
	}
	return policy
}

func clampInt(v, minVal, maxVal int) int {
	if v < minVal {
		return minVal
	}
	if v > maxVal {
		return maxVal
	}
	return v
}
