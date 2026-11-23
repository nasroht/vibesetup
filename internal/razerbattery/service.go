package razerbattery

import (
	"fmt"
	"sort"
	"time"
)

const (
	defaultMaxCacheAge = 12 * time.Hour
	defaultQueryWait   = 35 * time.Millisecond
	defaultMaxRetries  = 2

	iconMouse    = "\U000F037D" // 󰍽
	iconCharging = "\U000F140B" // 󱐋
	iconPlug     = "\U000F06A5" // 󰚥
	iconSleep    = "\U000F04B2" // 󰒲
)

// HIDDevice represents a candidate Razer HID interface enumerated by the OS.
type HIDDevice struct {
	Path                string
	VID                 uint16
	PID                 uint16
	FeatureReportLength uint16
}

// Transport abstracts OS-specific HID enumeration and feature report exchange.
type Transport interface {
	EnumerateRazer() ([]HIDDevice, error)
	Exchange(path string, req [WindowsReportLength]byte, wait time.Duration) ([WindowsReportLength]byte, error)
}

// Reading is the JSON payload emitted for YASB CustomWidget consumption.
type Reading struct {
	Device     string         `json:"device"`
	Status     string         `json:"status"`
	Mode       ConnectionMode `json:"mode"`
	Percent    int            `json:"percent"`
	RawBattery int            `json:"raw_battery"`
	Charging   bool           `json:"charging"`
	Stale      bool           `json:"stale"`
	Icon       string         `json:"icon"`
	Text       string         `json:"text"`
	Detail     string         `json:"detail"`
	UpdatedAt  string         `json:"updated_at"`
}

// Reader queries Razer HID endpoints, manages retries, and handles sleep cache fallback.
type Reader struct {
	Transport    Transport
	CachePath    string
	DisableCache bool
	MaxCacheAge  time.Duration
	QueryWait    time.Duration
	MaxRetries   int
	Now          func() time.Time
	DebugLog     func(string, ...any)
}

type matchedDevice struct {
	dev  HIDDevice
	spec DeviceSpec
}

// Read probes connected Razer Naga V2 Pro / Mouse Dock Pro HID devices and returns a Reading.
// devicePresent is true when at least one supported HID endpoint was enumerated.
func (r *Reader) Read() (Reading, bool, error) {
	if r.Transport == nil {
		return Reading{}, false, fmt.Errorf("HID transport is nil")
	}

	nowFn := r.Now
	if nowFn == nil {
		nowFn = time.Now
	}
	now := nowFn().UTC()

	queryWait := r.QueryWait
	if queryWait <= 0 {
		queryWait = defaultQueryWait
	}
	maxRetries := r.MaxRetries
	if maxRetries <= 0 {
		maxRetries = defaultMaxRetries
	}
	maxCacheAge := r.MaxCacheAge
	if maxCacheAge <= 0 {
		maxCacheAge = defaultMaxCacheAge
	}
	cachePath := r.CachePath
	if !r.DisableCache && cachePath == "" {
		cachePath = DefaultCachePath()
	}

	devices, err := r.Transport.EnumerateRazer()
	if err != nil {
		return Reading{}, false, err
	}

	var candidates []matchedDevice
	for _, d := range devices {
		if d.VID != RazerVendorID || d.FeatureReportLength != WindowsReportLength {
			continue
		}
		spec, ok := LookupDevice(d.PID)
		if !ok {
			continue
		}
		candidates = append(candidates, matchedDevice{dev: d, spec: spec})
	}

	if len(candidates) == 0 {
		r.debugf("no supported Razer HID feature endpoints found (%d total Razer HID entries)", len(devices))
		return Reading{
			Device:     "Razer Naga V2 Pro",
			Status:     "not_found",
			Mode:       ModeNone,
			Percent:    -1,
			RawBattery: -1,
			Icon:       iconMouse,
			Text:       "--",
			Detail:     "Not connected",
			UpdatedAt:  now.Format(time.RFC3339),
		}, false, nil
	}

	sort.SliceStable(candidates, func(i, j int) bool {
		return candidates[i].spec.Priority < candidates[j].spec.Priority
	})

	for _, c := range candidates {
		r.debugf("probing %s mode=%s pid=0x%04X path=%s", c.spec.Name, c.spec.Mode, c.spec.PID, c.dev.Path)
		batStatus, rawBat, txUsed, err := r.queryCommand(c.dev.Path, c.spec.TransactionID, CmdClassPower, CmdGetBattery, PowerDataSize, queryWait, maxRetries, true)
		if err != nil {
			r.debugf("battery query error on pid=0x%04X: %v", c.spec.PID, err)
			continue
		}
		if batStatus != StatusSuccess {
			r.debugf("battery query non-success on pid=0x%04X: status=0x%02X", c.spec.PID, batStatus)
			continue
		}

		charging := false
		chgStatus, rawChg, _, chgErr := r.queryCommand(c.dev.Path, txUsed, CmdClassPower, CmdGetCharging, PowerDataSize, queryWait, maxRetries, false)
		if chgErr != nil {
			r.debugf("charging query error on pid=0x%04X: %v", c.spec.PID, chgErr)
		} else if chgStatus == StatusSuccess {
			charging = rawChg != 0
		} else {
			r.debugf("charging query non-success on pid=0x%04X: status=0x%02X", c.spec.PID, chgStatus)
		}

		// Wireless receivers can answer StatusSuccess with 0x00 when the mouse is asleep.
		if rawBat == 0 && !charging {
			r.debugf("pid=0x%04X returned raw_battery=0 and charging=false; treating as asleep", c.spec.PID)
			continue
		}

		percent := RawBatteryToPercent(rawBat)
		reading := formatLiveReading(c.spec, percent, int(rawBat), charging, now)

		if !r.DisableCache && cachePath != "" {
			entry := CacheEntry{
				Device:     c.spec.Name,
				Mode:       c.spec.Mode,
				Percent:    percent,
				RawBattery: int(rawBat),
				Charging:   charging,
				UpdatedAt:  now,
			}
			if saveErr := SaveCache(cachePath, entry); saveErr != nil {
				r.debugf("failed to save cache %s: %v", cachePath, saveErr)
			}
		}

		return reading, true, nil
	}

	// All present candidates were asleep or unreachable. Consult cache if allowed.
	primary := candidates[0].spec
	if !r.DisableCache && cachePath != "" {
		entry, loadErr := LoadCache(cachePath)
		if loadErr != nil {
			r.debugf("failed to load cache %s: %v", cachePath, loadErr)
		} else if entry != nil && !entry.UpdatedAt.IsZero() {
			age := now.Sub(entry.UpdatedAt.UTC())
			if age < 0 {
				age = 0
			}
			if age <= maxCacheAge {
				deviceName := entry.Device
				if deviceName == "" {
					deviceName = primary.Name
				}
				return Reading{
					Device:     deviceName,
					Status:     "sleep",
					Mode:       primary.Mode,
					Percent:    entry.Percent,
					RawBattery: entry.RawBattery,
					Charging:   false,
					Stale:      true,
					Icon:       iconMouse,
					Text:       fmt.Sprintf("%d%% %s", entry.Percent, iconSleep),
					Detail:     fmt.Sprintf("%d%% · Sleep (%s ago)", entry.Percent, formatDurationShort(age)),
					UpdatedAt:  entry.UpdatedAt.UTC().Format(time.RFC3339),
				}, true, nil
			}
		}
	}

	return Reading{
		Device:     primary.Name,
		Status:     "offline",
		Mode:       primary.Mode,
		Percent:    -1,
		RawBattery: -1,
		Charging:   false,
		Stale:      false,
		Icon:       iconMouse,
		Text:       "--",
		Detail:     "Asleep / Offline",
		UpdatedAt:  now.Format(time.RFC3339),
	}, true, nil
}

func (r *Reader) queryCommand(
	path string,
	initialTxID byte,
	cmdClass, cmdID, dataSize byte,
	wait time.Duration,
	maxRetries int,
	allowTxFallback bool,
) (status byte, arg1 byte, txUsed byte, err error) {
	txCandidates := []byte{initialTxID}
	if allowTxFallback && initialTxID != FallbackTransactionID {
		txCandidates = append(txCandidates, FallbackTransactionID)
	}

	for _, txID := range txCandidates {
		for attempt := 0; attempt <= maxRetries; attempt++ {
			req := BuildReport(txID, cmdClass, cmdID, dataSize)
			resp, exErr := r.Transport.Exchange(path, req, wait)
			if exErr != nil {
				return 0, 0, txID, exErr
			}
			st, a1, parseErr := ParseResponse(resp[:], cmdClass, cmdID)
			if parseErr != nil {
				return 0, 0, txID, parseErr
			}
			r.debugf("tx=0x%02X cmd=0x%02X/0x%02X attempt=%d -> status=0x%02X arg1=0x%02X", txID, cmdClass, cmdID, attempt, st, a1)
			if st == StatusBusy {
				continue
			}
			if (st == StatusNotSupported || st == StatusFailure) && allowTxFallback && txID != FallbackTransactionID {
				break
			}
			return st, a1, txID, nil
		}
	}
	return StatusBusy, 0, initialTxID, nil
}

func (r *Reader) debugf(format string, args ...any) {
	if r.DebugLog != nil {
		r.DebugLog(format, args...)
	}
}

func formatLiveReading(spec DeviceSpec, percent, rawBat int, charging bool, now time.Time) Reading {
	mLabel := modeDisplayLabel(spec.Mode)
	reading := Reading{
		Device:     spec.Name,
		Mode:       spec.Mode,
		Percent:    percent,
		RawBattery: rawBat,
		Charging:   charging,
		Stale:      false,
		Icon:       iconMouse,
		UpdatedAt:  now.Format(time.RFC3339),
	}

	if charging {
		reading.Status = "charging"
		reading.Text = fmt.Sprintf("%d%% %s", percent, iconCharging)
		reading.Detail = fmt.Sprintf("%d%% · Charging (%s)", percent, mLabel)
		return reading
	}

	reading.Status = "ok"
	switch {
	case spec.Mode == ModeWired:
		reading.Text = fmt.Sprintf("%d%% %s", percent, iconPlug)
		reading.Detail = fmt.Sprintf("%d%% · Wired", percent)
	case percent <= 20:
		reading.Text = fmt.Sprintf("%d%%!", percent)
		reading.Detail = fmt.Sprintf("%d%% · Low (%s)", percent, mLabel)
	default:
		reading.Text = fmt.Sprintf("%d%%", percent)
		reading.Detail = fmt.Sprintf("%d%% · %s", percent, mLabel)
	}
	return reading
}

func modeDisplayLabel(mode ConnectionMode) string {
	switch mode {
	case ModeWired:
		return "Wired"
	case ModeDongle:
		return "Dongle"
	case ModeDock:
		return "Dock"
	default:
		return "Unknown"
	}
}

func formatDurationShort(d time.Duration) string {
	if d < time.Minute {
		return "<1m"
	}
	mins := int(d.Minutes())
	if mins < 60 {
		return fmt.Sprintf("%dm", mins)
	}
	hours := mins / 60
	rem := mins % 60
	if rem == 0 {
		return fmt.Sprintf("%dh", hours)
	}
	return fmt.Sprintf("%dh%dm", hours, rem)
}
