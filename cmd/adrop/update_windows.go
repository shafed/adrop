package main

import (
	"errors"
	"os/exec"
	"syscall"

	"golang.org/x/sys/windows"
)

// startInstaller runs the downloaded NSIS installer silently (/S) and lets it
// start the daemon and the window again when it is done (/relaunch). It is
// detached from this console and outlives this process: it replaces
// adrop.exe too.
var startInstaller = func(path string) error {
	cmd := exec.Command(path, "/S", "/relaunch")
	cmd.SysProcAttr = &syscall.SysProcAttr{
		CreationFlags: windows.DETACHED_PROCESS | windows.CREATE_NEW_PROCESS_GROUP,
		HideWindow:    true,
	}
	if err := cmd.Start(); err != nil {
		return err
	}
	return cmd.Process.Release()
}

// installPackage: the Arch package is installed on Linux only (updateInstall
// never asks for it here).
var installPackage = func(string, string) error {
	return errors.New("the Arch package installs on Linux only")
}
