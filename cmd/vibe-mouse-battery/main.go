// CLI utility that queries a connected Razer Naga V2 Pro (wired or 2.4GHz dongle)
// over USB HID feature reports and emits a single JSON line for YASB CustomWidget.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"

	"vibesetup/internal/razerbattery"
)

func main() {
	hideWhenAbsent := flag.Bool("hide-when-absent", false, "Emit empty stdout and exit 0 when no supported Razer mouse/dongle is connected")
	noCache := flag.Bool("no-cache", false, "Disable reading or writing the last-known battery sleep cache")
	debug := flag.Bool("debug", false, "Write HID enumeration and protocol diagnostics to stderr")
	flag.Parse()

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

	enc := json.NewEncoder(os.Stdout)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(reading); err != nil {
		fmt.Fprintf(os.Stderr, "vibe-mouse-battery: encode json: %v\n", err)
		os.Exit(1)
	}
}
