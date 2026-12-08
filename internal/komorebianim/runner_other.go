//go:build !windows

package komorebianim

import (
	"fmt"
	"os/exec"
	"strings"
)

// ExecRunner invokes komorebic on non-Windows hosts.
type ExecRunner struct {
	ExePath string
}

// DefaultKomorebicPath returns the PATH-resolved komorebic binary name.
func DefaultKomorebicPath() string {
	return "komorebic"
}

// Run executes komorebic with the given arguments.
func (r *ExecRunner) Run(args ...string) error {
	exe := strings.TrimSpace(r.ExePath)
	if exe == "" {
		exe = DefaultKomorebicPath()
	}
	cmd := exec.Command(exe, args...)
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
