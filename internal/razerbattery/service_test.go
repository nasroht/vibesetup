package razerbattery

import (
	"path/filepath"
	"testing"
	"time"
)

type mockExchangeCall struct {
	path string
	req  [WindowsReportLength]byte
}

type mockHandler func(path string, req [WindowsReportLength]byte, callNum int) ([WindowsReportLength]byte, error)

type mockTransport struct {
	devices  []HIDDevice
	enumErr  error
	handlers map[string]mockHandler
	calls    []mockExchangeCall
}

func (m *mockTransport) EnumerateRazer() ([]HIDDevice, error) {
	if m.enumErr != nil {
		return nil, m.enumErr
	}
	return m.devices, nil
}

func (m *mockTransport) Exchange(path string, req [WindowsReportLength]byte, _ time.Duration) ([WindowsReportLength]byte, error) {
	m.calls = append(m.calls, mockExchangeCall{path: path, req: req})
	h := m.handlers[path]
	return h(path, req, len(m.calls))
}

func makeResponse(txID, status, cmdClass, cmdID, arg1 byte) [WindowsReportLength]byte {
	resp := BuildReport(txID, cmdClass, cmdID, PowerDataSize)
	resp[1] = status
	resp[10] = arg1
	resp[89] = CalculateCRC(resp[1:WindowsReportLength])
	return resp
}

func TestReaderWiredAndIdleDonglePrefersWiredAndCaches(t *testing.T) {
	tmpDir := t.TempDir()
	cachePath := filepath.Join(tmpDir, "cache.json")
	now := time.Date(2026, 11, 23, 23, 0, 0, 0, time.UTC)

	tr := &mockTransport{
		devices: []HIDDevice{
			{Path: "dongle", VID: RazerVendorID, PID: PIDNagaV2ProWireless, FeatureReportLength: WindowsReportLength},
			{Path: "wired", VID: RazerVendorID, PID: PIDNagaV2ProWired, FeatureReportLength: WindowsReportLength},
			{Path: "ignored-len", VID: RazerVendorID, PID: PIDNagaV2ProWired, FeatureReportLength: 0},
		},
		handlers: map[string]mockHandler{
			"wired": func(_ string, req [WindowsReportLength]byte, _ int) ([WindowsReportLength]byte, error) {
				if req[8] == CmdGetBattery {
					return makeResponse(req[2], StatusSuccess, CmdClassPower, CmdGetBattery, 0xFF), nil
				}
				return makeResponse(req[2], StatusSuccess, CmdClassPower, CmdGetCharging, 0x01), nil
			},
			"dongle": func(_ string, req [WindowsReportLength]byte, _ int) ([WindowsReportLength]byte, error) {
				t.Fatalf("dongle should not be probed when wired succeeds")
				return [WindowsReportLength]byte{}, nil
			},
		},
	}

	reader := &Reader{
		Transport: tr,
		CachePath: cachePath,
		QueryWait: time.Millisecond,
		Now:       func() time.Time { return now },
	}
	got, present, err := reader.Read()
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if !present {
		t.Fatal("expected present=true")
	}
	if got.Status != "charging" || got.Mode != ModeWired || got.Percent != 100 || !got.Charging || got.Stale {
		t.Fatalf("unexpected reading: %+v", got)
	}
	if got.Text != "100% "+iconCharging {
		t.Fatalf("unexpected text: %q", got.Text)
	}

	cached, err := LoadCache(cachePath)
	if err != nil || cached == nil || cached.Percent != 100 || cached.Mode != ModeWired {
		t.Fatalf("unexpected cache entry: %+v err=%v", cached, err)
	}
}

func TestReaderDongleDischargingChargingAndLow(t *testing.T) {
	cases := []struct {
		name       string
		rawBat     byte
		rawChg     byte
		wantStatus string
		wantText   string
		wantPct    int
	}{
		{name: "discharging", rawBat: 0xC0, rawChg: 0x00, wantStatus: "ok", wantText: "75%", wantPct: 75},
		{name: "charging_on_dock_or_cable_via_dongle", rawBat: 0x80, rawChg: 0x01, wantStatus: "charging", wantText: "50% " + iconCharging, wantPct: 50},
		{name: "low_battery", rawBat: 0x29, rawChg: 0x00, wantStatus: "ok", wantText: "16%!", wantPct: 16},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			tr := &mockTransport{
				devices: []HIDDevice{
					{Path: "dongle", VID: RazerVendorID, PID: PIDNagaV2ProWireless, FeatureReportLength: WindowsReportLength},
				},
				handlers: map[string]mockHandler{
					"dongle": func(_ string, req [WindowsReportLength]byte, _ int) ([WindowsReportLength]byte, error) {
						if req[8] == CmdGetBattery {
							return makeResponse(req[2], StatusSuccess, CmdClassPower, CmdGetBattery, tc.rawBat), nil
						}
						return makeResponse(req[2], StatusSuccess, CmdClassPower, CmdGetCharging, tc.rawChg), nil
					},
				},
			}
			reader := &Reader{
				Transport:    tr,
				DisableCache: true,
				QueryWait:    time.Millisecond,
			}
			got, present, err := reader.Read()
			if err != nil || !present {
				t.Fatalf("Read failed: present=%v err=%v", present, err)
			}
			if got.Status != tc.wantStatus || got.Mode != ModeDongle || got.Percent != tc.wantPct || got.Text != tc.wantText {
				t.Fatalf("got %+v, want status=%s pct=%d text=%q", got, tc.wantStatus, tc.wantPct, tc.wantText)
			}
		})
	}
}

func TestReaderSleepCacheFallbackAndExpiry(t *testing.T) {
	tmpDir := t.TempDir()
	cachePath := filepath.Join(tmpDir, "cache.json")
	savedAt := time.Date(2026, 11, 23, 21, 0, 0, 0, time.UTC)

	if err := SaveCache(cachePath, CacheEntry{
		Device:     "Razer Naga V2 Pro",
		Mode:       ModeDongle,
		Percent:    68,
		RawBattery: 173,
		Charging:   false,
		UpdatedAt:  savedAt,
	}); err != nil {
		t.Fatalf("SaveCache failed: %v", err)
	}

	for _, tc := range []struct {
		name       string
		statusByte byte
		rawBat     byte
	}{
		{name: "no_response", statusByte: StatusNoResponse, rawBat: 0},
		{name: "zero_while_asleep", statusByte: StatusSuccess, rawBat: 0},
	} {
		t.Run("fresh_"+tc.name, func(t *testing.T) {
			tr := &mockTransport{
				devices: []HIDDevice{
					{Path: "dongle", VID: RazerVendorID, PID: PIDNagaV2ProWireless, FeatureReportLength: WindowsReportLength},
				},
				handlers: map[string]mockHandler{
					"dongle": func(_ string, req [WindowsReportLength]byte, _ int) ([WindowsReportLength]byte, error) {
						if req[8] == CmdGetBattery {
							return makeResponse(req[2], tc.statusByte, CmdClassPower, CmdGetBattery, tc.rawBat), nil
						}
						return makeResponse(req[2], tc.statusByte, CmdClassPower, CmdGetCharging, 0), nil
					},
				},
			}
			reader := &Reader{
				Transport:   tr,
				CachePath:   cachePath,
				MaxCacheAge: 12 * time.Hour,
				QueryWait:   time.Millisecond,
				Now:         func() time.Time { return savedAt.Add(90 * time.Minute) },
			}
			got, present, err := reader.Read()
			if err != nil || !present {
				t.Fatalf("Read failed: present=%v err=%v", present, err)
			}
			if got.Status != "sleep" || !got.Stale || got.Percent != 68 || got.Text != "68% "+iconSleep {
				t.Fatalf("unexpected sleep reading: %+v", got)
			}
			if got.Detail != "68% · Sleep (1h30m ago)" {
				t.Fatalf("unexpected sleep detail: %q", got.Detail)
			}
		})
	}

	// Expired cache (> 12h) falls back to offline.
	tr := &mockTransport{
		devices: []HIDDevice{
			{Path: "dongle", VID: RazerVendorID, PID: PIDNagaV2ProWireless, FeatureReportLength: WindowsReportLength},
		},
		handlers: map[string]mockHandler{
			"dongle": func(_ string, req [WindowsReportLength]byte, _ int) ([WindowsReportLength]byte, error) {
				return makeResponse(req[2], StatusNoResponse, CmdClassPower, CmdGetBattery, 0), nil
			},
		},
	}
	reader := &Reader{
		Transport:   tr,
		CachePath:   cachePath,
		MaxCacheAge: 12 * time.Hour,
		QueryWait:   time.Millisecond,
		Now:         func() time.Time { return savedAt.Add(13 * time.Hour) },
	}
	got, present, err := reader.Read()
	if err != nil || !present {
		t.Fatalf("Read failed: present=%v err=%v", present, err)
	}
	if got.Status != "offline" || got.Percent != -1 || got.Text != "--" {
		t.Fatalf("unexpected offline reading: %+v", got)
	}
}

func TestReaderBusyRetryAndNotFound(t *testing.T) {
	attempts := 0
	tr := &mockTransport{
		devices: []HIDDevice{
			{Path: "dongle", VID: RazerVendorID, PID: PIDNagaV2ProWireless, FeatureReportLength: WindowsReportLength},
		},
		handlers: map[string]mockHandler{
			"dongle": func(_ string, req [WindowsReportLength]byte, _ int) ([WindowsReportLength]byte, error) {
				if req[8] == CmdGetBattery {
					attempts++
					if attempts == 1 {
						return makeResponse(req[2], StatusBusy, CmdClassPower, CmdGetBattery, 0), nil
					}
					return makeResponse(req[2], StatusSuccess, CmdClassPower, CmdGetBattery, 0xCC), nil
				}
				return makeResponse(req[2], StatusSuccess, CmdClassPower, CmdGetCharging, 0x00), nil
			},
		},
	}

	reader := &Reader{
		Transport:    tr,
		DisableCache: true,
		QueryWait:    time.Millisecond,
		MaxRetries:   2,
	}
	got, present, err := reader.Read()
	if err != nil || !present {
		t.Fatalf("unexpected error: present=%v err=%v", present, err)
	}
	if attempts != 2 || got.Percent != 80 || got.Status != "ok" {
		t.Fatalf("expected retry success with 80%%, got attempts=%d reading=%+v", attempts, got)
	}

	// Not found when no matching Razer device exists.
	trEmpty := &mockTransport{}
	readerEmpty := &Reader{Transport: trEmpty, DisableCache: true}
	gotEmpty, presentEmpty, errEmpty := readerEmpty.Read()
	if errEmpty != nil {
		t.Fatalf("unexpected error on empty device list: %v", errEmpty)
	}
	if presentEmpty || gotEmpty.Status != "not_found" || gotEmpty.Mode != ModeNone {
		t.Fatalf("unexpected not_found result: present=%v reading=%+v", presentEmpty, gotEmpty)
	}
}
