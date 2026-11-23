package keychronbattery

import (
	"errors"
	"testing"
)

func TestBuildBatteryRequest(t *testing.T) {
	req := BuildBatteryRequest()
	if len(req) != WindowsReportLength {
		t.Fatalf("expected length %d, got %d", WindowsReportLength, len(req))
	}
	if req[0] != 0x00 || req[1] != CmdGetBattery {
		t.Fatalf("unexpected header bytes: 0x%02X 0x%02X", req[0], req[1])
	}
	for i := 2; i < len(req); i++ {
		if req[i] != 0x00 {
			t.Fatalf("expected zero padding at index %d, got 0x%02X", i, req[i])
		}
	}
}

func TestParseBatteryReport(t *testing.T) {
	var buf [WindowsReportLength]byte
	buf[0] = 0x00
	buf[1] = CmdGetBattery
	buf[2] = 74   // 74%
	buf[3] = 0x9C // 3996 mV = 0x0F9C
	buf[4] = 0x0F
	buf[5] = byte(ChargingActive)
	buf[6] = byte(TransportP24G)
	buf[7] = 3 // K2 HE

	rep, err := ParseBatteryReport(buf[:])
	if err != nil {
		t.Fatalf("ParseBatteryReport unexpected error: %v", err)
	}
	if rep.Percent != 74 || rep.VoltageMV != 3996 || rep.Charging != ChargingActive || rep.Transport != TransportP24G || rep.ModelID != 3 {
		t.Fatalf("unexpected decoded report: %+v", rep)
	}

	// Stock firmware returns 0xFF.
	stock := buf
	stock[1] = CmdUnsupported
	if _, err := ParseBatteryReport(stock[:]); !errors.Is(err, ErrUnsupportedFirmware) {
		t.Fatalf("expected ErrUnsupportedFirmware, got %v", err)
	}

	// Unrelated raw HID frame.
	other := buf
	other[1] = 0xA1
	if _, err := ParseBatteryReport(other[:]); !errors.Is(err, ErrNotBatteryReport) {
		t.Fatalf("expected ErrNotBatteryReport, got %v", err)
	}

	// Unexpected report ID.
	badID := buf
	badID[0] = 0x01
	if _, err := ParseBatteryReport(badID[:]); !errors.Is(err, ErrNotBatteryReport) {
		t.Fatalf("expected ErrNotBatteryReport on report ID, got %v", err)
	}

	// Out-of-range percent.
	badPct := buf
	badPct[2] = 101
	if _, err := ParseBatteryReport(badPct[:]); !errors.Is(err, ErrInvalidReport) {
		t.Fatalf("expected ErrInvalidReport on pct>100, got %v", err)
	}

	// Short buffer.
	if _, err := ParseBatteryReport(buf[:16]); !errors.Is(err, ErrInvalidReport) {
		t.Fatalf("expected ErrInvalidReport on short buffer, got %v", err)
	}
}

func TestLookupDeviceAndModelName(t *testing.T) {
	iso, ok := LookupDevice(PIDK2HEISO)
	if !ok || iso.Mode != ModeWired {
		t.Fatalf("unexpected ISO lookup: %+v ok=%v", iso, ok)
	}
	ansi, ok := LookupDevice(PIDK2HEANSI)
	if !ok || ansi.Mode != ModeWired {
		t.Fatalf("unexpected ANSI lookup: %+v ok=%v", ansi, ok)
	}
	jis, ok := LookupDevice(PIDK2HEJIS)
	if !ok || jis.Mode != ModeWired {
		t.Fatalf("unexpected JIS lookup: %+v ok=%v", jis, ok)
	}
	dongle, ok := LookupDevice(PIDKeychronLink)
	if !ok || dongle.Mode != ModeDongle || iso.Priority >= dongle.Priority {
		t.Fatalf("unexpected dongle lookup: %+v ok=%v", dongle, ok)
	}
	if _, ok := LookupDevice(0x9999); ok {
		t.Fatal("expected unknown PID lookup to return false")
	}

	if got := ModelName(1, "fallback"); got != "Keychron K10 HE" {
		t.Fatalf("ModelName(1) = %q", got)
	}
	if got := ModelName(2, "fallback"); got != "Keychron Q1 HE" {
		t.Fatalf("ModelName(2) = %q", got)
	}
	if got := ModelName(3, "fallback"); got != "Keychron K2 HE" {
		t.Fatalf("ModelName(3) = %q", got)
	}
	if got := ModelName(0, "Custom Fallback"); got != "Custom Fallback" {
		t.Fatalf("ModelName(0) = %q", got)
	}
}
