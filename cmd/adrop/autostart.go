package main

// autostartCommand is the command line stored under the Windows Run key.
// It must be a Windows command line, not a Go literal: the path goes in
// double quotes unchanged (Windows paths cannot contain '"').
func autostartCommand(exe string) string {
	return `"` + exe + `" daemon`
}
