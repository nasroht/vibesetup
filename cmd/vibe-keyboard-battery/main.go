// CLI utility that reads a connected Keychron K2 HE (wired USB Raw HID pull
// or 2.4 GHz Keychron Link Raw HID push) and emits a single JSON line for YASB CustomWidget.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"time"

	"vibesetup/internal/batteryalert"
	"vibesetup/internal/keychronbattery"
)

func main() {
	hideWhenAbsent := flag.Bool("hide-when-absent", false, "Emit empty stdout and exit 0 when no supported Keychron Raw HID endpoint is connected")
	noCache := flag.Bool("no-cache", false, "Disable reading or writing the last-known battery sleep cache")
	wait := flag.Duration("wait", 15*time.Second, "Maximum time to wait for a 2.4 GHz dongle battery push")
	debug := flag.Bool("debug", false, "Write HID enumeration and protocol diagnostics to stderr")
	alertFlags := batteryalert.RegisterCLIFlags(flag.CommandLine)
	flag.Parse()

	handled, err := batteryalert.MaybeRunInternalOrTest(alertFlags, "Keychron K2 HE", "\U000F030C")
	if handled {
		if err != nil {
			fmt.Fprintf(os.Stderr, "vibe-keyboard-battery: %v\n", err)
			os.Exit(1)
		}
		return
	}

	transport, err := keychronbattery.NewPlatformTransport()
	if err != nil {
		fmt.Fprintf(os.Stderr, "vibe-keyboard-battery: %v\n", err)
		os.Exit(1)
	}

	var debugFn func(string, ...any)
	if *debug {
		debugFn = func(format string, args ...any) {
			fmt.Fprintf(os.Stderr, "[debug] "+format+"\n", args...)
		}
	}

	reader := &keychronbattery.Reader{
		Transport:    transport,
		DisableCache: *noCache,
		DongleWait:   *wait,
		DebugLog:     debugFn,
	}

	reading, present, err := reader.Read()
	if err != nil {
		fmt.Fprintf(os.Stderr, "vibe-keyboard-battery: %v\n", err)
		os.Exit(1)
	}

	if *hideWhenAbsent && !present {
		return
	}

	if present {
		snap := batteryalert.DeviceSnapshot{
			Key:      "keyboard",
			Name:     reading.Device,
			Kind:     "keyboard",
			Icon:     reading.Icon,
			Percent:  reading.Percent,
			Charging: reading.Charging,
			Stale:    reading.Stale,
		}
		_, alertState, policy, alertErr := batteryalert.Process(alertFlags, snap, debugFn)
		if alertErr != nil {
			fmt.Fprintf(os.Stderr, "vibe-keyboard-battery: alert dispatch warning: %v\n", alertErr)
		}
		reading.AlertStage = alertState.LastStage
		reading.Text = batteryalert.FormatWarningText(reading.Percent, alertState, policy, reading.Charging, reading.Stale, reading.Text)
	}

	enc := json.NewEncoder(os.Stdout)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(reading); err != nil {
		fmt.Fprintf(os.Stderr, "vibe-keyboard-battery: encode json: %v\n", err)
		os.Exit(1)
	}
}
