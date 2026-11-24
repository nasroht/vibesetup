package keychronbattery

import (
	"errors"
	"fmt"
	"sort"
	"time"

	"vibesetup/internal/batterycache"
)

const (
	defaultMaxCacheAge  = 12 * time.Hour
	defaultWiredTimeout = 1 * time.Second
	defaultDongleWait   = 15 * time.Second
	spikeFilterWindow   = 15 * time.Minute
	maxNormalDrop       = 10
	confirmTolerance    = 3

	iconKeyboard = "\U000F030C" // 󰌌
	iconCharging = "\U000F140B" // 󱐋
	iconPlug     = "\U000F06A5" // 󰚥
	iconSleep    = "\U000F04B2" // 󰒲
)

// HIDDevice represents a candidate Keychron HID interface enumerated by the OS.
type HIDDevice struct {
	Path               string
	VID                uint16
	PID                uint16
	UsagePage          uint16
	Usage              uint16
	InputReportLength  uint16
	OutputReportLength uint16
}

// Transport abstracts OS-specific Keychron HID enumeration, wired query, and dongle listening.
type Transport interface {
	EnumerateKeychron() ([]HIDDevice, error)
	QueryWired(path string, req [WindowsReportLength]byte, timeout time.Duration) ([WindowsReportLength]byte, error)
	ListenDongle(path string, timeout time.Duration) ([WindowsReportLength]byte, error)
}

// Reading is the JSON payload emitted for YASB CustomWidget consumption.
type Reading struct {
	Device     string         `json:"device"`
	Status     string         `json:"status"`
	Mode       ConnectionMode `json:"mode"`
	Percent    int            `json:"percent"`
	VoltageMV  uint16         `json:"voltage_mv"`
	Charging   bool           `json:"charging"`
	Stale      bool           `json:"stale"`
	AlertStage int            `json:"alert_stage,omitempty"`
	Icon       string         `json:"icon"`
	Text       string         `json:"text"`
	Detail     string         `json:"detail"`
	UpdatedAt  string         `json:"updated_at"`
}

// Reader probes Keychron Raw HID endpoints, filters ADC spikes, and manages sleep caching.
type Reader struct {
	Transport    Transport
	CachePath    string
	DisableCache bool
	MaxCacheAge  time.Duration
	WiredTimeout time.Duration
	DongleWait   time.Duration
	Now          func() time.Time
	DebugLog     func(string, ...any)
}

type matchedDevice struct {
	dev  HIDDevice
	spec DeviceSpec
}

// Read probes connected Keychron K2 HE / Keychron Link Raw HID devices and returns a Reading.
// devicePresent is true when at least one supported Keychron Raw HID endpoint was enumerated.
func (r *Reader) Read() (Reading, bool, error) {
	if r.Transport == nil {
		return Reading{}, false, fmt.Errorf("HID transport is nil")
	}

	nowFn := r.Now
	if nowFn == nil {
		nowFn = time.Now
	}
	now := nowFn().UTC()

	wiredTimeout := r.WiredTimeout
	if wiredTimeout <= 0 {
		wiredTimeout = defaultWiredTimeout
	}
	dongleWait := r.DongleWait
	if dongleWait <= 0 {
		dongleWait = defaultDongleWait
	}
	maxCacheAge := r.MaxCacheAge
	if maxCacheAge <= 0 {
		maxCacheAge = defaultMaxCacheAge
	}
	cachePath := r.CachePath
	if !r.DisableCache && cachePath == "" {
		cachePath = DefaultCachePath()
	}

	devices, err := r.Transport.EnumerateKeychron()
	if err != nil {
		return Reading{}, false, err
	}

	var candidates []matchedDevice
	for _, d := range devices {
		if d.VID != KeychronVendorID || d.UsagePage != RawHIDUsagePage || d.Usage != RawHIDUsage || d.InputReportLength != WindowsReportLength {
			continue
		}
		spec, ok := LookupDevice(d.PID)
		if !ok {
			continue
		}
		candidates = append(candidates, matchedDevice{dev: d, spec: spec})
	}

	if len(candidates) == 0 {
		r.debugf("no supported Keychron Raw HID endpoints found (%d total Keychron HID entries)", len(devices))
		return Reading{
			Device:    "Keychron K2 HE",
			Status:    "not_found",
			Mode:      ModeNone,
			Percent:   -1,
			Icon:      iconKeyboard,
			Text:      "--",
			Detail:    "Not connected",
			UpdatedAt: now.Format(time.RFC3339),
		}, false, nil
	}

	sort.SliceStable(candidates, func(i, j int) bool {
		return candidates[i].spec.Priority < candidates[j].spec.Priority
	})

	var prevCache *CacheEntry
	if !r.DisableCache && cachePath != "" {
		loaded, loadErr := LoadCache(cachePath)
		if loadErr != nil {
			r.debugf("failed to load cache %s: %v", cachePath, loadErr)
		} else {
			prevCache = loaded
		}
	}

	stockFirmware := false
	req := BuildBatteryRequest()

	for _, c := range candidates {
		r.debugf("probing %s mode=%s pid=0x%04X path=%s", c.spec.Name, c.spec.Mode, c.spec.PID, c.dev.Path)

		var raw [WindowsReportLength]byte
		var ioErr error
		if c.spec.Mode == ModeWired {
			raw, ioErr = r.Transport.QueryWired(c.dev.Path, req, wiredTimeout)
		} else {
			raw, ioErr = r.Transport.ListenDongle(c.dev.Path, dongleWait)
		}
		if ioErr != nil {
			r.debugf("hid i/o failed on pid=0x%04X (%s): %v", c.spec.PID, c.spec.Mode, ioErr)
			continue
		}

		rep, parseErr := ParseBatteryReport(raw[:])
		if parseErr != nil {
			if errors.Is(parseErr, ErrUnsupportedFirmware) {
				stockFirmware = true
			}
			r.debugf("report parse error on pid=0x%04X: %v", c.spec.PID, parseErr)
			continue
		}

		r.debugf("pid=0x%04X parsed pct=%d%% voltage=%dmV charging=%d transport=0x%02X model=%d",
			c.spec.PID, rep.Percent, rep.VoltageMV, rep.Charging, rep.Transport, rep.ModelID)

		deviceName := ModelName(rep.ModelID, c.spec.Name)
		displayPct, pendingPct := smoothBatteryReading(rep, prevCache, now)
		reading := formatLiveReading(deviceName, c.spec.Mode, displayPct, rep, now)

		if !r.DisableCache && cachePath != "" {
			entry := CacheEntry{
				Device:         deviceName,
				Mode:           c.spec.Mode,
				Percent:        displayPct,
				RawPercent:     rep.Percent,
				VoltageMV:      rep.VoltageMV,
				Charging:       rep.Charging,
				PendingPercent: pendingPct,
				UpdatedAt:      now,
			}
			if saveErr := SaveCache(cachePath, entry); saveErr != nil {
				r.debugf("failed to save cache %s: %v", cachePath, saveErr)
			}
		}

		return reading, true, nil
	}

	primary := candidates[0].spec
	if prevCache != nil && !prevCache.UpdatedAt.IsZero() && !stockFirmware {
		age := now.Sub(prevCache.UpdatedAt.UTC())
		if age < 0 {
			age = 0
		}
		if age <= maxCacheAge {
			deviceName := prevCache.Device
			if deviceName == "" {
				deviceName = primary.Name
			}
			return Reading{
				Device:    deviceName,
				Status:    "sleep",
				Mode:      primary.Mode,
				Percent:   prevCache.Percent,
				VoltageMV: prevCache.VoltageMV,
				Charging:  false,
				Stale:     true,
				Icon:      iconKeyboard,
				Text:      fmt.Sprintf("%d%% %s", prevCache.Percent, iconSleep),
				Detail:    fmt.Sprintf("%d%% · Sleep (%s ago)", prevCache.Percent, batterycache.FormatDurationShort(age)),
				UpdatedAt: prevCache.UpdatedAt.UTC().Format(time.RFC3339),
			}, true, nil
		}
	}

	offlineDetail := "Asleep / Stock firmware"
	if stockFirmware {
		offlineDetail = "Stock firmware (no 0xA4)"
	}

	return Reading{
		Device:    primary.Name,
		Status:    "offline",
		Mode:      primary.Mode,
		Percent:   -1,
		Charging:  false,
		Stale:     false,
		Icon:      iconKeyboard,
		Text:      "--",
		Detail:    offlineDetail,
		UpdatedAt: now.Format(time.RFC3339),
	}, true, nil
}

func smoothBatteryReading(rep Report, prev *CacheEntry, now time.Time) (displayPct int, pendingPct int) {
	if rep.Charging == ChargingFull {
		return 100, -1
	}
	if prev == nil || prev.UpdatedAt.IsZero() || prev.Charging != ChargingOff || rep.Charging != ChargingOff {
		return rep.Percent, -1
	}

	age := now.Sub(prev.UpdatedAt.UTC())
	if age < 0 || age >= spikeFilterWindow {
		return rep.Percent, -1
	}

	upwardJump := rep.Percent > prev.Percent
	largeDrop := prev.Percent-rep.Percent > maxNormalDrop
	if !upwardJump && !largeDrop {
		return rep.Percent, -1
	}

	if prev.PendingPercent >= 0 && absInt(rep.Percent-prev.PendingPercent) <= confirmTolerance {
		return rep.Percent, -1
	}

	return prev.Percent, rep.Percent
}

func formatLiveReading(deviceName string, mode ConnectionMode, percent int, rep Report, now time.Time) Reading {
	mLabel := modeDisplayLabel(mode)
	volts := fmt.Sprintf("%.2fV", float64(rep.VoltageMV)/1000.0)

	reading := Reading{
		Device:    deviceName,
		Mode:      mode,
		Percent:   percent,
		VoltageMV: rep.VoltageMV,
		Charging:  rep.Charging == ChargingActive,
		Stale:     false,
		Icon:      iconKeyboard,
		UpdatedAt: now.Format(time.RFC3339),
	}

	switch rep.Charging {
	case ChargingActive:
		reading.Status = "charging"
		reading.Text = fmt.Sprintf("%d%% %s", percent, iconCharging)
		reading.Detail = fmt.Sprintf("%d%% · Charging (%s · %s)", percent, mLabel, volts)
		return reading
	case ChargingFull:
		reading.Status = "full"
		reading.Percent = 100
		reading.Text = fmt.Sprintf("100%% %s", iconPlug)
		reading.Detail = fmt.Sprintf("100%% · Full (%s · %s)", mLabel, volts)
		return reading
	}

	reading.Status = "ok"
	switch {
	case mode == ModeWired:
		reading.Text = fmt.Sprintf("%d%% %s", percent, iconPlug)
		reading.Detail = fmt.Sprintf("%d%% · Wired (%s)", percent, volts)
	case percent <= 20:
		reading.Text = fmt.Sprintf("%d%%!", percent)
		reading.Detail = fmt.Sprintf("%d%% · Low (%s · %s)", percent, mLabel, volts)
	default:
		reading.Text = fmt.Sprintf("%d%%", percent)
		reading.Detail = fmt.Sprintf("%d%% · %s (%s)", percent, mLabel, volts)
	}
	return reading
}

func modeDisplayLabel(mode ConnectionMode) string {
	switch mode {
	case ModeWired:
		return "Wired"
	case ModeDongle:
		return "Dongle"
	case ModeBluetooth:
		return "Bluetooth"
	default:
		return "Unknown"
	}
}

func absInt(v int) int {
	if v < 0 {
		return -v
	}
	return v
}

func (r *Reader) debugf(format string, args ...any) {
	if r.DebugLog != nil {
		r.DebugLog(format, args...)
	}
}
