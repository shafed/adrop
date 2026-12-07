package notify

import (
	"context"
	"os"
	"os/exec"
	"syscall"
)

// Send shows a Windows toast through PowerShell (see toastScript). The text
// reaches the script only through the environment, never as script source.
func Send(ctx context.Context, summary, body string) error {
	cmd := exec.CommandContext(ctx, "powershell", "-NoProfile", "-NonInteractive", "-Command", toastScript)
	cmd.Env = append(os.Environ(), toastEnv(summary, body))
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true}
	return cmd.Run()
}
