package main

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"
)

func TestCellularPolicyReturnsEmptyServicesOnFreshInstall(t *testing.T) {
	instance := app{networkPolicyPath: filepath.Join(t.TempDir(), "network-policy.json")}
	response := httptest.NewRecorder()
	instance.getCellularPolicy(response, httptest.NewRequest(http.MethodGet, "/api/network/cellular-policy", nil))

	var state cellularPolicyStatus
	if err := json.Unmarshal(response.Body.Bytes(), &state); err != nil {
		t.Fatal(err)
	}
	if response.Code != http.StatusOK || state.ForceOff || state.Services == nil || len(state.Services) != 0 {
		t.Fatalf("unexpected default policy: HTTP %d, %s", response.Code, response.Body.String())
	}
}
