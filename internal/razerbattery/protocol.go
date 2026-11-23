package razerbattery

import (
	"errors"
	"fmt"
	"math"
)

const (
	// RazerVendorID is the USB Vendor ID for Razer USA, Ltd.
	RazerVendorID uint16 = 0x1532

	// Supported Naga V2 Pro & Mouse Dock Pro USB Product IDs.
	PIDNagaV2ProWired    uint16 = 0x00A7
	PIDNagaV2ProWireless uint16 = 0x00A8
	PIDMouseDockPro      uint16 = 0x00A4

	// Razer HID feature report sizes. Windows prefixes a 1-byte Report ID (0x00).
	ReportLength        = 90
	WindowsReportLength = 91

	// Transaction IDs used by Razer USB/HyperSpeed firmware.
	DefaultTransactionID  byte = 0x1F
	FallbackTransactionID byte = 0x3F

	// Power management command class and command IDs.
	CmdClassPower  byte = 0x07
	CmdGetBattery  byte = 0x80
	CmdGetCharging byte = 0x84
	PowerDataSize  byte = 0x02

	// Razer feature report status bytes (payload index 0 / Windows index 1).
	StatusNewCmd       byte = 0x00
	StatusBusy         byte = 0x01
	StatusSuccess      byte = 0x02
	StatusFailure      byte = 0x03
	StatusNoResponse   byte = 0x04
	StatusNotSupported byte = 0x05
)

// ConnectionMode describes how the mouse is connected to the host.
type ConnectionMode string

const (
	ModeWired  ConnectionMode = "wired"
	ModeDongle ConnectionMode = "dongle"
	ModeDock   ConnectionMode = "dock"
	ModeNone   ConnectionMode = "none"
)

// DeviceSpec describes a supported Razer USB HID product ID.
type DeviceSpec struct {
	PID           uint16
	Name          string
	Mode          ConnectionMode
	Priority      int
	TransactionID byte
}

var supportedDevices = map[uint16]DeviceSpec{
	// Check wired before the dongle when physically plugged in so we do not wait
	// on an idle receiver timeout; when unplugged, 0x00A7 disappears from USB.
	PIDNagaV2ProWired: {
		PID:           PIDNagaV2ProWired,
		Name:          "Razer Naga V2 Pro",
		Mode:          ModeWired,
		Priority:      1,
		TransactionID: DefaultTransactionID,
	},
	PIDNagaV2ProWireless: {
		PID:           PIDNagaV2ProWireless,
		Name:          "Razer Naga V2 Pro",
		Mode:          ModeDongle,
		Priority:      2,
		TransactionID: DefaultTransactionID,
	},
	PIDMouseDockPro: {
		PID:           PIDMouseDockPro,
		Name:          "Razer Mouse Dock Pro",
		Mode:          ModeDock,
		Priority:      3,
		TransactionID: DefaultTransactionID,
	},
}

// LookupDevice returns the hardware metadata for a supported Razer PID.
func LookupDevice(pid uint16) (DeviceSpec, bool) {
	spec, ok := supportedDevices[pid]
	return spec, ok
}

// CalculateCRC returns the cumulative XOR checksum over payload bytes 2..87 inclusive.
func CalculateCRC(payload []byte) byte {
	if len(payload) < 88 {
		return 0
	}
	var crc byte
	for i := 2; i <= 87; i++ {
		crc ^= payload[i]
	}
	return crc
}

// BuildReport constructs a 91-byte Windows HID feature report (Report ID 0x00 + 90-byte Razer payload).
func BuildReport(txID, cmdClass, cmdID, dataSize byte) [WindowsReportLength]byte {
	var buf [WindowsReportLength]byte
	buf[0] = 0x00 // Windows Report ID
	buf[1] = StatusNewCmd
	buf[2] = txID
	buf[6] = dataSize
	buf[7] = cmdClass
	buf[8] = cmdID
	buf[89] = CalculateCRC(buf[1:WindowsReportLength])
	return buf
}

// ParseResponse validates a 91-byte Windows HID feature report and extracts status and arguments[1].
func ParseResponse(resp []byte, expectedClass, expectedID byte) (status byte, arg1 byte, err error) {
	if len(resp) < WindowsReportLength {
		return 0, 0, fmt.Errorf("short HID response: got %d bytes, want %d", len(resp), WindowsReportLength)
	}
	expectedCRC := CalculateCRC(resp[1:WindowsReportLength])
	if resp[89] != expectedCRC {
		return 0, 0, fmt.Errorf("HID response CRC mismatch: got 0x%02X, want 0x%02X", resp[89], expectedCRC)
	}
	if resp[7] != expectedClass || resp[8] != expectedID {
		return 0, 0, fmt.Errorf("HID response command mismatch: got 0x%02X/0x%02X, want 0x%02X/0x%02X", resp[7], resp[8], expectedClass, expectedID)
	}
	if resp[1] == StatusNewCmd {
		return resp[1], resp[10], errors.New("HID response status remained 0x00 (not processed)")
	}
	return resp[1], resp[10], nil
}

// RawBatteryToPercent scales Razer's 0..255 raw battery byte into 0..100%.
func RawBatteryToPercent(raw byte) int {
	pct := int(math.Round(float64(raw) * 100.0 / 255.0))
	if pct < 0 {
		return 0
	}
	if pct > 100 {
		return 100
	}
	return pct
}
