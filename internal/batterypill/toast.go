package batterypill

import (
	"fmt"
	"strings"
	"time"
)

// AlertPolicy controls when low-battery Windows toast notifications fire and reset.
type AlertPolicy struct {
	Threshold        int
	ResetHysteresis  int
	ReminderCooldown time.Duration
}

// DefaultAlertPolicy returns the 15% threshold policy with 5% hysteresis and 30m reminder cooldown.
func DefaultAlertPolicy() AlertPolicy {
	return AlertPolicy{
		Threshold:        15,
		ResetHysteresis:  5,
		ReminderCooldown: 30 * time.Minute,
	}
}

type deviceAlertState struct {
	alerted  bool
	lastSent time.Time
}

// AlertTracker tracks per-device low-battery toast notifications with hysteresis and cooldowns.
type AlertTracker struct {
	Policy  AlertPolicy
	devices map[string]*deviceAlertState
}

// NewAlertTracker constructs an AlertTracker with normalized policy defaults.
func NewAlertTracker(policy AlertPolicy) *AlertTracker {
	if policy.Threshold <= 0 {
		policy.Threshold = 15
	}
	if policy.ResetHysteresis < 0 {
		policy.ResetHysteresis = 0
	}
	if policy.ReminderCooldown <= 0 {
		policy.ReminderCooldown = 30 * time.Minute
	}
	return &AlertTracker{
		Policy:  policy,
		devices: make(map[string]*deviceAlertState),
	}
}

// Evaluate inspects a device reading and reports whether a low-battery toast should fire now.
func (t *AlertTracker) Evaluate(now time.Time, r DeviceReading) (bool, string, string) {
	if !r.Present || r.Stale {
		return false, "", ""
	}
	key := strings.ToLower(strings.TrimSpace(r.Key))
	if key == "" {
		key = "device"
	}
	st, ok := t.devices[key]
	if !ok {
		st = &deviceAlertState{}
		t.devices[key] = st
	}

	if r.Charging || r.Percent > t.Policy.Threshold+t.Policy.ResetHysteresis {
		st.alerted = false
		return false, "", ""
	}

	if r.Percent <= t.Policy.Threshold {
		if !st.alerted || st.lastSent.IsZero() || now.Sub(st.lastSent) >= t.Policy.ReminderCooldown {
			st.alerted = true
			st.lastSent = now
			label := deviceLabel(key)
			name := strings.TrimSpace(r.Name)
			if name == "" {
				name = label
			}
			title := fmt.Sprintf("Low %s Battery (%d%%)", label, r.Percent)
			body := fmt.Sprintf("%s is at %d%%. Plug in soon to avoid a disconnect.", name, r.Percent)
			return true, title, body
		}
	}

	return false, "", ""
}

func deviceLabel(key string) string {
	switch key {
	case "keyboard":
		return "Keyboard"
	case "mouse":
		return "Mouse"
	default:
		return "Peripheral"
	}
}
