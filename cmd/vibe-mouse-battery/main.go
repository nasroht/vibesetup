// CLI utility that queries a connected Razer Naga V2 Pro (wired or 2.4GHz dongle)
// over USB HID feature reports and emits a single JSON line for YASB CustomWidget.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"

	"vibesetup/internal/batteryalert"
	"vibesetup/internal/razerbattery"
)

func main() {
	hideWhenAbsent := flag.Bool("hide-when-absent", false, "Emit empty stdout and exit 0 when no supported Razer mouse/dongle is connected")
	noCache := flag.Bool("no-cache", false, "Disable reading or writing the last-known battery sleep cache")
	debug := flag.Bool("debug", false, "Write HID enumeration and protocol diagnostics to stderr")
	alertFlags := batteryalert.RegisterCLIFlags(flag.CommandLine)
	flag.Parse()

	handled, err := batteryalert.MaybeRunInternalOrTest(alertFlags, "Razer Naga V2 Pro", "\U000F037D")
	if handled {
		if err != nil {
			fmt.Fprintf(os.Stderr, "vibe-mouse-battery: %v\n", err)
			os.Exit(1)
		}
		return
	}

	transport, err := razerbattery.NewPlatformTransport()
	if err != nil {
		fmt.Fprintf(os.Stderr, "vibe-mouse-battery: %v\n", err)
		os.Exit(1)
	}

	var debugFn func(string, ...any)
	if *debug {
		debugFn = func(format string, args ...any) {
			fmt.Fprintf(os.Stderr, "[debug] "+format+"\n", args...)
		}
	}

	reader := &razerbattery.Reader{
		Transport:    transport,
		DisableCache: *noCache,
		DebugLog:     debugFn,
	}

	reading, present, err := reader.Read()
	if err != nil {
		fmt.Fprintf(os.Stderr, "vibe-mouse-battery: %v\n", err)
		os.Exit(1)
	}

	if *hideWhenAbsent && !present {
		return
	}

	if present {
		snap := batteryalert.DeviceSnapshot{
			Key:      "mouse",
			Name:     reading.Device,
			Kind:     "mouse",
			Icon:     reading.Icon,
			Percent:  reading.Percent,
			Charging: reading.Charging,
			Stale:    reading.Stale,
		}
		_, alertState, policy, alertErr := batteryalert.Process(alertFlags, snap, debugFn)
		if alertErr != nil {
			fmt.Fprintf(os.Stderr, "vibe-mouse-battery: alert dispatch warning: %v\n", alertErr)
		}
		reading.AlertStage = alertState.LastStage
		reading.Text = batteryalert.FormatWarningText(reading.Percent, alertState, policy, reading.Charging, reading.Stale, reading.Text)
	}

	enc := json.NewEncoder(os.Stdout)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(reading); err != nil {
		fmt.Fprintf(os.Stderr, "vibe-mouse-battery: encode json: %v\n", err)
		os.Exit(1)
	}
}
