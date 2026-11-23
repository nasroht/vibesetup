package razerbattery

import "testing"

func TestBuildReportAndCalculateCRC(t *testing.T) {
	batReq := BuildReport(DefaultTransactionID, CmdClassPower, CmdGetBattery, PowerDataSize)
	if len(batReq) != WindowsReportLength {
		t.Fatalf("expected length %d, got %d", WindowsReportLength, len(batReq))
	}
	if batReq[0] != 0x00 || batReq[1] != StatusNewCmd || batReq[2] != DefaultTransactionID {
		t.Fatalf("unexpected header bytes: %#x %#x %#x", batReq[0], batReq[1], batReq[2])
	}
	if batReq[6] != PowerDataSize || batReq[7] != CmdClassPower || batReq[8] != CmdGetBattery {
		t.Fatalf("unexpected command bytes: size=%#x class=%#x id=%#x", batReq[6], batReq[7], batReq[8])
	}
	if got := batReq[89]; got != 0x85 {
		t.Fatalf("battery report CRC = 0x%02X, want 0x85", got)
	}

	chgReq := BuildReport(DefaultTransactionID, CmdClassPower, CmdGetCharging, PowerDataSize)
	if got := chgReq[89]; got != 0x81 {
		t.Fatalf("charging report CRC = 0x%02X, want 0x81", got)
	}

	if got := CalculateCRC([]byte{1, 2, 3}); got != 0 {
		t.Fatalf("short payload CRC = 0x%02X, want 0", got)
	}
}

func TestParseResponse(t *testing.T) {
	resp := BuildReport(DefaultTransactionID, CmdClassPower, CmdGetBattery, PowerDataSize)
	resp[1] = StatusSuccess
	resp[10] = 0xC8
	// Put a test byte in args[1] (index 10) and recompute CRC over payload[2:88] = resp[3:89].
	resp[89] = CalculateCRC(resp[1:WindowsReportLength])

	status, arg1, err := ParseResponse(resp[:], CmdClassPower, CmdGetBattery)
	if err != nil {
		t.Fatalf("ParseResponse unexpected error: %v", err)
	}
	if status != StatusSuccess || arg1 != 0xC8 {
		t.Fatalf("got status=0x%02X arg1=0x%02X, want 0x02 / 0xC8", status, arg1)
	}

	// Bad CRC.
	badCRC := resp
	badCRC[89] ^= 0xFF
	if _, _, err := ParseResponse(badCRC[:], CmdClassPower, CmdGetBattery); err == nil {
		t.Fatal("expected CRC error, got nil")
	}

	// Command mismatch.
	if _, _, err := ParseResponse(resp[:], CmdClassPower, CmdGetCharging); err == nil {
		t.Fatal("expected command mismatch error, got nil")
	}

	// Short buffer.
	if _, _, err := ParseResponse(resp[:40], CmdClassPower, CmdGetBattery); err == nil {
		t.Fatal("expected short buffer error, got nil")
	}
}

func TestRawBatteryToPercent(t *testing.T) {
	cases := []struct {
		raw  byte
		want int
	}{
		{0x00, 0},
		{0x80, 50},
		{0xFF, 100},
	}
	for _, tc := range cases {
		if got := RawBatteryToPercent(tc.raw); got != tc.want {
			t.Errorf("RawBatteryToPercent(0x%02X) = %d, want %d", tc.raw, got, tc.want)
		}
	}
}

func TestLookupDevice(t *testing.T) {
	wired, ok := LookupDevice(PIDNagaV2ProWired)
	if !ok || wired.Mode != ModeWired {
		t.Fatalf("unexpected wired lookup: %+v ok=%v", wired, ok)
	}
	dongle, ok := LookupDevice(PIDNagaV2ProWireless)
	if !ok || dongle.Mode != ModeDongle || wired.Priority >= dongle.Priority {
		t.Fatalf("unexpected dongle lookup: %+v ok=%v", dongle, ok)
	}
	dock, ok := LookupDevice(PIDMouseDockPro)
	if !ok || dock.Mode != ModeDock {
		t.Fatalf("unexpected dock lookup: %+v ok=%v", dock, ok)
	}
	if _, ok := LookupDevice(0x9999); ok {
		t.Fatal("expected unknown PID lookup to return false")
	}
}
