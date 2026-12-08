//go:build windows

package komorebianim

import (
	"fmt"
	"os"
	"os/exec"
	"strings"
	"syscall"
)

const (
	defaultKomorebicWindowsPath = `C:\Program Files\komorebi\bin\komorebic.exe`
	createNoWindow              = 0x08000000
)

// ExecRunner invokes komorebic.exe without spawning a visible console window.
type ExecRunner struct {
	ExePath string
}

// DefaultKomorebicPath returns the standard komorebic.exe install path if present,
// or falls back to PATH resolution.
func DefaultKomorebicPath() string {
	if info, err := os.Stat(defaultKomorebicWindowsPath); err == nil && !info.IsDir() {
		return defaultKomorebicWindowsPath
	}
	return "komorebic.exe"
}

// Run executes komorebic with the given arguments.
func (r *ExecRunner) Run(args ...string) error {
	exe := strings.TrimSpace(r.ExePath)
	if exe == "" {
		exe = DefaultKomorebicPath()
	}
	cmd := exec.Command(exe, args...)
	cmd.SysProcAttr = &syscall.SysProcAttr{
		HideWindow:    true,
		CreationFlags: createNoWindow,
	}
	out, err := cmd.CombinedOutput()
	if err != nil {
		msg := strings.TrimSpace(string(out))
		if msg != "" {
			return fmt.Errorf("komorebic %s: %w (%s)", strings.Join(args, " "), err, msg)
		}
		return fmt.Errorf("komorebic %s: %w", strings.Join(args, " "), err)
	}
	return nil
}
