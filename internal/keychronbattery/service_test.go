package keychronbattery

import (
	"encoding/binary"
	"errors"
	"path/filepath"
	"testing"
	"time"
)

type mockTransport struct {
	devices    []HIDDevice
	enumErr    error
	wiredResp  map[string]func(req [WindowsReportLength]byte) ([WindowsReportLength]byte, error)
	dongleResp map[string]func() ([WindowsReportLength]byte, error)
}

func (m *mockTransport) EnumerateKeychron() ([]HIDDevice, error) {
	if m.enumErr != nil {
		return nil, m.enumErr
	}
	return m.devices, nil
}

func (m *mockTransport) QueryWired(path string, req [WindowsReportLength]byte, _ time.Duration) ([WindowsReportLength]byte, error) {
	return m.wiredResp[path](req)
}

func (m *mockTransport) ListenDongle(path string, _ time.Duration) ([WindowsReportLength]byte, error) {
	return m.dongleResp[path]()
}

func makeBatteryPacket(pct uint8, mv uint16, chg ChargingState, tr TransportCode, modelID uint8) [WindowsReportLength]byte {
	var buf [WindowsReportLength]byte
	buf[0] = 0x00
	buf[1] = CmdGetBattery
	buf[2] = pct
	binary.LittleEndian.PutUint16(buf[3:5], mv)
	buf[5] = byte(chg)
	buf[6] = byte(tr)
	buf[7] = modelID
	return buf
}

func TestReaderPrefersWiredOverDongleAndCaches(t *testing.T) {
	cachePath := filepath.Join(t.TempDir(), "kb-cache.json")
	now := time.Date(2026, 11, 23, 23, 30, 0, 0, time.UTC)

	tr := &mockTransport{
		devices: []HIDDevice{
			{Path: "dongle", VID: KeychronVendorID, PID: PIDKeychronLink, UsagePage: RawHIDUsagePage, Usage: RawHIDUsage, InputReportLength: WindowsReportLength},
			{Path: "wired", VID: KeychronVendorID, PID: PIDK2HEISO, UsagePage: RawHIDUsagePage, Usage: RawHIDUsage, InputReportLength: WindowsReportLength},
			{Path: "wrong-usage", VID: KeychronVendorID, PID: PIDK2HEISO, UsagePage: 0x0001, Usage: 0x0006, InputReportLength: 9},
		},
		wiredResp: map[string]func([WindowsReportLength]byte) ([WindowsReportLength]byte, error){
			"wired": func(req [WindowsReportLength]byte) ([WindowsReportLength]byte, error) {
				if req[1] != CmdGetBattery {
					t.Fatalf("unexpected request byte 0x%02X", req[1])
				}
				return makeBatteryPacket(84, 4120, ChargingActive, TransportUSB, 3), nil
			},
		},
		dongleResp: map[string]func() ([WindowsReportLength]byte, error){
			"dongle": func() ([WindowsReportLength]byte, error) {
				t.Fatal("dongle should not be probed when wired succeeds")
				return [WindowsReportLength]byte{}, nil
			},
		},
	}

	reader := &Reader{Transport: tr, CachePath: cachePath, Now: func() time.Time { return now }}
	got, present, err := reader.Read()
	if err != nil || !present {
		t.Fatalf("Read failed: present=%v err=%v", present, err)
	}
	if got.Device != "Keychron K2 HE" || got.Status != "charging" || got.Mode != ModeWired || got.Percent != 84 || got.VoltageMV != 4120 || !got.Charging {
		t.Fatalf("unexpected reading: %+v", got)
	}
	if got.Text != "84% "+iconCharging || got.Detail != "84% · Charging (Wired · 4.12V)" {
		t.Fatalf("unexpected text/detail: text=%q detail=%q", got.Text, got.Detail)
	}

	cached, err := LoadCache(cachePath)
	if err != nil || cached == nil || cached.Percent != 84 || cached.Mode != ModeWired {
		t.Fatalf("unexpected cache: %+v err=%v", cached, err)
	}
}

func TestReaderDongleStates(t *testing.T) {
	cases := []struct {
		name       string
		pct        uint8
		mv         uint16
		chg        ChargingState
		wantStatus string
		wantPct    int
		wantText   string
		wantDetail string
	}{
		{
			name:       "normal",
			pct:        72,
			mv:         3960,
			chg:        ChargingOff,
			wantStatus: "ok",
			wantPct:    72,
			wantText:   "72%",
			wantDetail: "72% · Dongle (3.96V)",
		},
		{
			name:       "low",
			pct:        15,
			mv:         3580,
			chg:        ChargingOff,
			wantStatus: "ok",
			wantPct:    15,
			wantText:   "15%!",
			wantDetail: "15% · Low (Dongle · 3.58V)",
		},
		{
			name:       "charging",
			pct:        64,
			mv:         4080,
			chg:        ChargingActive,
			wantStatus: "charging",
			wantPct:    64,
			wantText:   "64% " + iconCharging,
			wantDetail: "64% · Charging (Dongle · 4.08V)",
		},
		{
			name:       "full",
			pct:        98,
			mv:         4200,
			chg:        ChargingFull,
			wantStatus: "full",
			wantPct:    100,
			wantText:   "100% " + iconPlug,
			wantDetail: "100% · Full (Dongle · 4.20V)",
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			tr := &mockTransport{
				devices: []HIDDevice{
					{Path: "dongle", VID: KeychronVendorID, PID: PIDKeychronLink, UsagePage: RawHIDUsagePage, Usage: RawHIDUsage, InputReportLength: WindowsReportLength},
				},
				dongleResp: map[string]func() ([WindowsReportLength]byte, error){
					"dongle": func() ([WindowsReportLength]byte, error) {
						return makeBatteryPacket(tc.pct, tc.mv, tc.chg, TransportP24G, 3), nil
					},
				},
			}
			reader := &Reader{Transport: tr, DisableCache: true}
			got, present, err := reader.Read()
			if err != nil || !present {
				t.Fatalf("Read failed: present=%v err=%v", present, err)
			}
			if got.Status != tc.wantStatus || got.Percent != tc.wantPct || got.Text != tc.wantText || got.Detail != tc.wantDetail {
				t.Fatalf("got %+v", got)
			}
		})
	}
}

func TestReaderSingleSpikeSuppressionAndTwoSampleConfirmation(t *testing.T) {
	cachePath := filepath.Join(t.TempDir(), "kb-cache.json")
	base := time.Date(2026, 11, 23, 23, 0, 0, 0, time.UTC)

	if err := SaveCache(cachePath, CacheEntry{
		Device:         "Keychron K2 HE",
		Mode:           ModeDongle,
		Percent:        70,
		RawPercent:     70,
		VoltageMV:      3920,
		Charging:       ChargingOff,
		PendingPercent: -1,
		UpdatedAt:      base,
	}); err != nil {
		t.Fatalf("SaveCache failed: %v", err)
	}

	nextPct := uint8(87)
	nextMV := uint16(4009)
	tr := &mockTransport{
		devices: []HIDDevice{
			{Path: "dongle", VID: KeychronVendorID, PID: PIDKeychronLink, UsagePage: RawHIDUsagePage, Usage: RawHIDUsage, InputReportLength: WindowsReportLength},
		},
		dongleResp: map[string]func() ([WindowsReportLength]byte, error){
			"dongle": func() ([WindowsReportLength]byte, error) {
				return makeBatteryPacket(nextPct, nextMV, ChargingOff, TransportP24G, 3), nil
			},
		},
	}

	// Sample 1: lone spike from 70% -> 87% is suppressed and held at 70% with pending=87.
	r1 := &Reader{Transport: tr, CachePath: cachePath, Now: func() time.Time { return base.Add(1 * time.Minute) }}
	got1, _, err := r1.Read()
	if err != nil {
		t.Fatalf("read 1 failed: %v", err)
	}
	if got1.Percent != 70 {
		t.Fatalf("expected spike to hold 70%%, got %d%%", got1.Percent)
	}

	// Sample 2: reverts to 69% (within normal step) -> accepted cleanly, pending cleared.
	nextPct = 69
	nextMV = 3915
	r2 := &Reader{Transport: tr, CachePath: cachePath, Now: func() time.Time { return base.Add(2 * time.Minute) }}
	got2, _, err := r2.Read()
	if err != nil {
		t.Fatalf("read 2 failed: %v", err)
	}
	if got2.Percent != 69 {
		t.Fatalf("expected 69%% after normal return, got %d%%", got2.Percent)
	}

	// Now test two consecutive jumps (69% -> 85% held, then 86% within +/-3 confirms 86%).
	nextPct = 85
	nextMV = 4000
	r3 := &Reader{Transport: tr, CachePath: cachePath, Now: func() time.Time { return base.Add(3 * time.Minute) }}
	got3, _, _ := r3.Read()
	if got3.Percent != 69 {
		t.Fatalf("expected first jump to hold 69%%, got %d%%", got3.Percent)
	}

	nextPct = 86
	nextMV = 4004
	r4 := &Reader{Transport: tr, CachePath: cachePath, Now: func() time.Time { return base.Add(4 * time.Minute) }}
	got4, _, _ := r4.Read()
	if got4.Percent != 86 {
		t.Fatalf("expected second consecutive sample to confirm 86%%, got %d%%", got4.Percent)
	}
}

func TestReaderSleepCacheFallbackStockFirmwareAndAbsent(t *testing.T) {
	cachePath := filepath.Join(t.TempDir(), "kb-cache.json")
	savedAt := time.Date(2026, 11, 23, 22, 0, 0, 0, time.UTC)

	if err := SaveCache(cachePath, CacheEntry{
		Device:         "Keychron K2 HE",
		Mode:           ModeDongle,
		Percent:        63,
		RawPercent:     63,
		VoltageMV:      3890,
		Charging:       ChargingOff,
		PendingPercent: -1,
		UpdatedAt:      savedAt,
	}); err != nil {
		t.Fatalf("SaveCache failed: %v", err)
	}

	// Dongle timeout with fresh cache -> sleep fallback.
	trTimeout := &mockTransport{
		devices: []HIDDevice{
			{Path: "dongle", VID: KeychronVendorID, PID: PIDKeychronLink, UsagePage: RawHIDUsagePage, Usage: RawHIDUsage, InputReportLength: WindowsReportLength},
		},
		dongleResp: map[string]func() ([WindowsReportLength]byte, error){
			"dongle": func() ([WindowsReportLength]byte, error) {
				return [WindowsReportLength]byte{}, errors.New("timeout")
			},
		},
	}
	gotSleep, present, err := (&Reader{
		Transport:   trTimeout,
		CachePath:   cachePath,
		MaxCacheAge: 12 * time.Hour,
		Now:         func() time.Time { return savedAt.Add(90 * time.Minute) },
	}).Read()
	if err != nil || !present || gotSleep.Status != "sleep" || !gotSleep.Stale || gotSleep.Percent != 63 || gotSleep.Text != "63% "+iconSleep || gotSleep.Detail != "63% · Sleep (1h30m ago)" {
		t.Fatalf("unexpected sleep fallback: present=%v err=%v reading=%+v", present, err, gotSleep)
	}

	// Expired cache -> offline.
	gotOffline, present, err := (&Reader{
		Transport:   trTimeout,
		CachePath:   cachePath,
		MaxCacheAge: 12 * time.Hour,
		Now:         func() time.Time { return savedAt.Add(13 * time.Hour) },
	}).Read()
	if err != nil || !present || gotOffline.Status != "offline" || gotOffline.Text != "--" {
		t.Fatalf("unexpected offline fallback: present=%v err=%v reading=%+v", present, err, gotOffline)
	}

	// Stock firmware wired 0xFF reply reports stock firmware detail instead of stale sleep cache.
	trStock := &mockTransport{
		devices: []HIDDevice{
			{Path: "wired", VID: KeychronVendorID, PID: PIDK2HEISO, UsagePage: RawHIDUsagePage, Usage: RawHIDUsage, InputReportLength: WindowsReportLength},
		},
		wiredResp: map[string]func([WindowsReportLength]byte) ([WindowsReportLength]byte, error){
			"wired": func(_ [WindowsReportLength]byte) ([WindowsReportLength]byte, error) {
				var resp [WindowsReportLength]byte
				resp[0] = 0x00
				resp[1] = CmdUnsupported
				return resp, nil
			},
		},
	}
	gotStock, present, err := (&Reader{
		Transport: trStock,
		CachePath: cachePath,
		Now:       func() time.Time { return savedAt.Add(5 * time.Minute) },
	}).Read()
	if err != nil || !present || gotStock.Status != "offline" || gotStock.Detail != "Stock firmware (no 0xA4)" {
		t.Fatalf("unexpected stock firmware result: present=%v err=%v reading=%+v", present, err, gotStock)
	}

	// Not found when no matching device exists.
	gotAbsent, present, err := (&Reader{Transport: &mockTransport{}, DisableCache: true}).Read()
	if err != nil || present || gotAbsent.Status != "not_found" || gotAbsent.Mode != ModeNone {
		t.Fatalf("unexpected not_found result: present=%v err=%v reading=%+v", present, err, gotAbsent)
	}
}
