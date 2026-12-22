package main

import "testing"

func TestAPNProfileAndCommands(t *testing.T) {
	profile, err := parseAPNProfile(
		"AT+CGDCONT?\r\n+CGDCONT: 1,\"IPV4V6\",\"cmnet\",\"0.0.0.0\",0,0,0,0\r\n+CGDCONT: 5,\"IPV4V6\",\"ims\"\r\nOK",
		"AT+QICSGP=1\r\n+QICSGP: 1,\"\",\"\",\"\",0,1\r\nOK",
	)
	if err != nil || profile.APN != "cmnet" || profile.Protocol != "IPV4V6" {
		t.Fatalf("profile = %+v, error = %v", profile, err)
	}
	updated := apnSettings{APN: "internet.example", Protocol: "IP", Auth: 3, Username: "fixture-user", Password: "fixture-password"}
	auth, pdp, err := configAPNCommands(updated, profile)
	if err != nil || auth != `AT+QICSGP=1,1,"internet.example","fixture-user","fixture-password",3,1` || pdp != `AT+CGDCONT=1,"IP","internet.example","",0,0,0,0` {
		t.Fatalf("auth = %q, pdp = %q, error = %v", auth, pdp, err)
	}
	updated.Password = "invalid\"\rAT+CFUN=1,1"
	if _, _, err := configAPNCommands(updated, profile); err == nil {
		t.Fatal("accepted a password that could change the AT command")
	}
}
