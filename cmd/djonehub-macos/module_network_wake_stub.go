//go:build !darwin || !cgo

package main

func enableModuleNetworkWake() error             { return nil }
func disableModuleNetworkWake() error            { return nil }
func saveModuleMobileUSBProfile() error          { return nil }
func moduleMobileUSBProfileSaved() (bool, error) { return false, nil }
