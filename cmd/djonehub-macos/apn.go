package main

import (
	"errors"
	"fmt"
	"net/http"
	"regexp"
	"strconv"
	"strings"
	"time"
)

type apnSettings struct {
	APN      string `json:"apn"`
	Protocol string `json:"protocol"`
	Username string `json:"username"`
	Password string `json:"password"`
	Auth     int    `json:"auth"`
}

var (
	apnNamePattern = regexp.MustCompile(`^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*$`)
	apnAuthPattern = regexp.MustCompile(`(?m)^\+QICSGP:\s*([123]),"([^"\r\n]*)","([^"\r\n]*)","([^"\r\n]*)",([0-3])(?:,([01]))?\r?$`)
	apnPDPPattern  = regexp.MustCompile(`(?m)^\+CGDCONT:\s*1,"(IP|IPV6|IPV4V6)","([^"\r\n]*)"([0-9A-Fa-f:., "]*?)\r?$`)
)

type apnProfile struct {
	apnSettings
	pdpOptions  string
	authAPNType string
	authCommand string
}

func (a *app) apnCommand(command string) (string, error) {
	reply, err := a.runATCommand(command, 5*time.Second)
	if err != nil || !strings.HasSuffix(strings.TrimSpace(reply), "\nOK") && strings.TrimSpace(reply) != "OK" {
		// A command echo can contain the username and password.
		return "", errors.New("模块未接受 APN 指令")
	}
	return reply, nil
}

func (a *app) readAPNProfile() (apnProfile, error) {
	pdp, err := a.apnCommand("AT+CGDCONT?")
	if err != nil {
		return apnProfile{}, err
	}
	auth, err := a.apnCommand("AT+QICSGP=1")
	if err != nil {
		return apnProfile{}, err
	}
	return parseAPNProfile(pdp, auth)
}

func parseAPNProfile(pdp, auth string) (apnProfile, error) {
	contextMatch := apnPDPPattern.FindStringSubmatch(pdp)
	authMatch := apnAuthPattern.FindStringSubmatch(auth)
	if contextMatch == nil || authMatch == nil {
		return apnProfile{}, errors.New("无法读取模块的主数据 APN 配置")
	}
	authType, _ := strconv.Atoi(authMatch[5])
	previousAuth := fmt.Sprintf("AT+QICSGP=1,%s,%q,%q,%q,%d", authMatch[1], authMatch[2], authMatch[3], authMatch[4], authType)
	if authMatch[6] != "" {
		previousAuth += "," + authMatch[6]
	}
	return apnProfile{
		apnSettings: apnSettings{APN: contextMatch[2], Protocol: contextMatch[1], Username: authMatch[3], Password: authMatch[4], Auth: authType},
		pdpOptions:  contextMatch[3],
		authAPNType: authMatch[6],
		authCommand: previousAuth,
	}, nil
}

func configAPNCommands(settings apnSettings, previous apnProfile) (string, string, error) {
	if len(settings.APN) > 100 || !apnNamePattern.MatchString(settings.APN) || settings.Auth < 0 || settings.Auth > 3 {
		return "", "", errors.New("请填写有效的 APN 和验证类型")
	}
	for _, field := range []string{settings.Username, settings.Password} {
		if len(field) > 127 || strings.ContainsAny(field, "\"\\") || strings.IndexFunc(field, func(r rune) bool { return r < 32 || r > 126 }) >= 0 {
			return "", "", errors.New("用户名或密码包含模块不支持的字符")
		}
	}
	protocol := map[string]int{"IP": 1, "IPV6": 2, "IPV4V6": 3}[settings.Protocol]
	if protocol == 0 {
		return "", "", errors.New("请选择有效的 APN 协议")
	}
	authCommand := fmt.Sprintf("AT+QICSGP=1,%d,%q,%q,%q,%d", protocol, settings.APN, settings.Username, settings.Password, settings.Auth)
	// Preserve the optional APN type if the firmware reports one.
	if previous.authAPNType != "" {
		authCommand += "," + previous.authAPNType
	}
	pdpOptions := previous.pdpOptions
	if settings.Protocol != previous.Protocol && strings.HasPrefix(pdpOptions, ",") {
		// Let the network assign a new address for the new IP family.
		_, remaining, hasOptions := strings.Cut(pdpOptions[1:], ",")
		pdpOptions = `,""`
		if hasOptions {
			pdpOptions += "," + remaining
		}
	}
	pdpCommand := fmt.Sprintf("AT+CGDCONT=1,%q,%q%s", settings.Protocol, settings.APN, pdpOptions)
	return authCommand, pdpCommand, nil
}

func (a *app) getAPN(w http.ResponseWriter, _ *http.Request) {
	a.apnMu.Lock()
	defer a.apnMu.Unlock()
	profile, err := a.readAPNProfile()
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, http.StatusOK, profile.apnSettings)
}

func (a *app) setAPN(w http.ResponseWriter, r *http.Request) {
	var settings apnSettings
	if !decodeJSON(w, r, &settings) {
		return
	}
	a.apnMu.Lock()
	defer a.apnMu.Unlock()
	previous, err := a.readAPNProfile()
	if err != nil {
		writeError(w, http.StatusBadGateway, err.Error())
		return
	}
	auth, pdp, err := configAPNCommands(settings, previous)
	if err != nil {
		writeError(w, http.StatusBadRequest, err.Error())
		return
	}
	if settings == previous.apnSettings {
		w.Header().Set("Cache-Control", "no-store")
		writeJSON(w, http.StatusOK, previous.apnSettings)
		return
	}
	if _, err := a.apnCommand(auth); err != nil {
		writeError(w, http.StatusBadGateway, "模块未接受 APN 验证配置")
		return
	}
	verified, readErr := a.readAPNProfile()
	if readErr == nil && verified.apnSettings == settings {
		w.Header().Set("Cache-Control", "no-store")
		writeJSON(w, http.StatusOK, verified.apnSettings)
		return
	}
	if _, err := a.apnCommand(pdp); err != nil {
		_, authErr := a.apnCommand(previous.authCommand)
		_, pdpErr := a.apnCommand(fmt.Sprintf("AT+CGDCONT=1,%q,%q%s", previous.Protocol, previous.APN, previous.pdpOptions))
		if authErr != nil || pdpErr != nil {
			writeError(w, http.StatusBadGateway, "APN 保存中断，未能确认旧配置已恢复。请重新读取模块设置")
		} else {
			writeError(w, http.StatusBadGateway, "模块未接受主数据 APN，已恢复原配置")
		}
		return
	}
	verified, err = a.readAPNProfile()
	if err != nil || verified.apnSettings != settings {
		writeError(w, http.StatusBadGateway, "未能确认 APN 保存结果。请重新读取模块设置")
		return
	}
	w.Header().Set("Cache-Control", "no-store")
	writeJSON(w, http.StatusOK, verified.apnSettings)
}
