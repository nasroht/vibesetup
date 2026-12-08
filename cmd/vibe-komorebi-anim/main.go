// CLI utility to switch Komorebi movement animation presets via komorebic IPC,
// persist the selection outside git-tracked komorebi.json, and trigger AHK OSDs.
package main

import (
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"strings"

	"vibesetup/internal/komorebianim"
)

func reorderFlagsFirst(args []string, valueFlags map[string]bool) []string {
	var flags, pos []string
	for i := 0; i < len(args); i++ {
		arg := args[i]
		if arg == "--" {
			pos = append(pos, args[i+1:]...)
			break
		}
		if strings.HasPrefix(arg, "-") && len(arg) > 1 {
			flags = append(flags, arg)
			name := strings.TrimLeft(arg, "-")
			if !strings.Contains(name, "=") && valueFlags[name] && i+1 < len(args) {
				i++
				flags = append(flags, args[i])
			}
			continue
		}
		pos = append(pos, arg)
	}
	return append(flags, pos...)
}

func resolveStatePath(override string) (string, error) {
	if override != "" {
		return override, nil
	}
	return komorebianim.DefaultStatePath()
}

func runSet(args []string) error {
	fs := flag.NewFlagSet("set", flag.ContinueOnError)
	statePathFlag := fs.String("state-path", "", "Override path to persisted preset JSON")
	komorebicFlag := fs.String("komorebic", "", "Override path to komorebic executable")
	noOSD := fs.Bool("no-osd", false, "Do not send OSD notification to komorebi.ahk")
	ordered := reorderFlagsFirst(args, map[string]bool{
		"state-path": true,
		"komorebic":  true,
	})
	if err := fs.Parse(ordered); err != nil {
		return err
	}
	if fs.NArg() != 1 {
		return fmt.Errorf("usage: vibe-komorebi-anim set [--state-path PATH] [--komorebic PATH] [--no-osd] <none|snappy|lgug2z|springy>")
	}

	presetID := fs.Arg(0)
	preset, ok := komorebianim.Lookup(presetID)
	if !ok {
		return fmt.Errorf("unknown preset %q (expected one of: none, snappy, lgug2z, springy)", presetID)
	}

	statePath, err := resolveStatePath(*statePathFlag)
	if err != nil {
		return err
	}

	runner := &komorebianim.ExecRunner{ExePath: *komorebicFlag}
	if err := komorebianim.ApplyPreset(runner, preset); err != nil {
		return err
	}
	if err := komorebianim.SaveState(statePath, preset.ID); err != nil {
		return err
	}
	if !*noOSD {
		komorebianim.NotifyAHK(preset.OSDCode)
	}
	return nil
}

func runApply(args []string) error {
	fs := flag.NewFlagSet("apply", flag.ContinueOnError)
	statePathFlag := fs.String("state-path", "", "Override path to persisted preset JSON")
	komorebicFlag := fs.String("komorebic", "", "Override path to komorebic executable")
	if err := fs.Parse(args); err != nil {
		return err
	}

	statePath, err := resolveStatePath(*statePathFlag)
	if err != nil {
		return err
	}

	runner := &komorebianim.ExecRunner{ExePath: *komorebicFlag}
	_, _, err = komorebianim.ApplySaved(runner, statePath)
	return err
}

func runStatus(args []string) error {
	fs := flag.NewFlagSet("status", flag.ContinueOnError)
	statePathFlag := fs.String("state-path", "", "Override path to persisted preset JSON")
	if err := fs.Parse(args); err != nil {
		return err
	}

	statePath, err := resolveStatePath(*statePathFlag)
	if err != nil {
		return err
	}

	report, err := komorebianim.BuildStatusReport(statePath)
	if err != nil {
		return err
	}

	enc := json.NewEncoder(os.Stdout)
	enc.SetEscapeHTML(false)
	return enc.Encode(report)
}

func runList() {
	for _, p := range komorebianim.AllPresets() {
		if !p.Enabled {
			fmt.Printf("%-8s  %-34s  (disabled / instant)\n", p.ID, p.Title)
		} else {
			fmt.Printf("%-8s  %-34s  (%s, %dms @ %d fps)\n", p.ID, p.Title, p.Style, p.DurationMS, p.FPS)
		}
	}
}

func usage() {
	fmt.Fprintln(os.Stderr, "Usage: vibe-komorebi-anim <set|apply|status|list> [options]")
}

func main() {
	if len(os.Args) < 2 {
		usage()
		os.Exit(2)
	}

	var err error
	switch os.Args[1] {
	case "set":
		err = runSet(os.Args[2:])
	case "apply":
		err = runApply(os.Args[2:])
	case "status":
		err = runStatus(os.Args[2:])
	case "list":
		runList()
	case "-h", "--help", "help":
		usage()
	default:
		err = fmt.Errorf("unknown subcommand %q", os.Args[1])
	}

	if err != nil {
		fmt.Fprintf(os.Stderr, "vibe-komorebi-anim: %v\n", err)
		os.Exit(1)
	}
}
