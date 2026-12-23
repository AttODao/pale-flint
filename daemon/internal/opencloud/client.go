// SPDX-License-Identifier: GPL-3.0-or-later
package opencloud

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"encoding/base64"
	"encoding/json"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/files"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

const ocPropfindBody = `<?xml version="1.0" encoding="utf-8" ?>
<d:propfind xmlns:d="DAV:" xmlns:oc="http://owncloud.org/ns">
  <d:prop>
    <d:displayname/>
    <d:getcontentlength/>
    <d:getlastmodified/>
    <d:getetag/>
    <d:resourcetype/>
    <oc:id/>
    <oc:fileid/>
    <oc:permissions/>
  </d:prop>
</d:propfind>
`

// Config configures the OpenCloud client and background sync manager.
type Config struct {
	StateDir          string
	ConfigDir         string
	CacheDir          string
	AllowInsecureHTTP bool
	SecretStore       *remote.SecretStore
	// Optional shared mutex protecting files-state.json (defaults to &remote.FilesStateMu).
	StateMu       *sync.Mutex
	IntervalSec   int
	CacheLimitMiB int
	// Optional hook to open OIDC browser URL (defaults to xdg-open; override in tests).
	OpenBrowser func(authURL string) error
}

// Service implements pure-Go OpenCloud OIDC/LibreGraph/WebDAV RPCs and background two-way sync.
type Service struct {
	srv     *server.Server
	cfg     Config
	secrets *remote.SecretStore
	client  *http.Client

	stateMu *sync.Mutex
	wakeCh  chan struct{}
	dpmsMu  sync.Mutex
	dpmsOff bool
}

// New creates an OpenCloud Service and registers files.opencloud.* RPCs on srv.
func New(srv *server.Server, cfg Config) *Service {
	sec := cfg.SecretStore
	if sec == nil {
		sec = remote.NewSecretStore("", "")
	}
	stateMu := cfg.StateMu
	if stateMu == nil {
		stateMu = &remote.FilesStateMu
	}
	s := &Service{
		srv:     srv,
		cfg:     cfg,
		secrets: sec,
		stateMu: stateMu,
		client: &http.Client{
			Timeout: 30 * time.Second,
			Transport: &http.Transport{
				TLSClientConfig: &tls.Config{MinVersion: tls.VersionTLS12},
			},
		},
		wakeCh: make(chan struct{}, 1),
	}
	if srv != nil {
		s.dpmsOff = srv.DpmsOff()
		srv.OnDpmsChange(func(off bool) {
			s.SetDpmsOff(off)
		})
		s.registerRPCs()
	}
	return s
}

// SetDpmsOff pauses periodic sync ticks when off is true, and wakes on resume.
func (s *Service) SetDpmsOff(off bool) {
	s.dpmsMu.Lock()
	prev := s.dpmsOff
	s.dpmsOff = off
	s.dpmsMu.Unlock()
	if prev && !off {
		s.Wake()
	}
}

// DpmsOff reports whether DPMS is currently off.
func (s *Service) DpmsOff() bool {
	s.dpmsMu.Lock()
	defer s.dpmsMu.Unlock()
	return s.dpmsOff
}

// Wake triggers an immediate sync pass.
func (s *Service) Wake() {
	select {
	case s.wakeCh <- struct{}{}:
	default:
	}
}

func (s *Service) registerRPCs() {
	s.srv.RegisterMethod("files.opencloud.status", s.rpcStatus)
	s.srv.RegisterMethod("files.opencloud.login", s.rpcLogin)
	s.srv.RegisterMethod("files.opencloud.login_token", s.rpcLoginToken)
	s.srv.RegisterMethod("files.opencloud.logout", s.rpcLogout)
	s.srv.RegisterMethod("files.opencloud.spaces", s.rpcSpaces)
	s.srv.RegisterMethod("files.opencloud.list", s.rpcList)
	s.srv.RegisterMethod("files.opencloud.download", s.rpcDownload)
	s.srv.RegisterMethod("files.opencloud.upload", s.rpcUpload)
	s.srv.RegisterMethod("files.opencloud.mkdir", s.rpcMkdir)
	s.srv.RegisterMethod("files.opencloud.move", s.rpcMove)
	s.srv.RegisterMethod("files.opencloud.delete", s.rpcDelete)
	s.srv.RegisterMethod("files.opencloud.share_list", s.rpcShareList)
	s.srv.RegisterMethod("files.opencloud.share_create", s.rpcShareCreate)
	s.srv.RegisterMethod("files.opencloud.share_delete", s.rpcShareDelete)
	s.srv.RegisterMethod("files.opencloud.pin", s.rpcPin)
	s.srv.RegisterMethod("files.opencloud.sync_now", s.rpcSyncNow)
}

func (s *Service) resolveStateDir() string {
	if s.cfg.StateDir != "" {
		return s.cfg.StateDir
	}
	if env := os.Getenv("PALE_FLINT_FILES_STATE_DIR"); env != "" {
		return env
	}
	if xdg := os.Getenv("XDG_STATE_HOME"); xdg != "" {
		return filepath.Join(xdg, "pale-flint")
	}
	home, _ := os.UserHomeDir()
	return filepath.Join(home, ".local", "state", "pale-flint")
}

func (s *Service) resolveConfigDir() string {
	if s.cfg.ConfigDir != "" {
		return s.cfg.ConfigDir
	}
	if env := os.Getenv("PALE_FLINT_FILES_CONFIG_DIR"); env != "" {
		return env
	}
	if xdg := os.Getenv("XDG_CONFIG_HOME"); xdg != "" {
		return filepath.Join(xdg, "pale-flint")
	}
	home, _ := os.UserHomeDir()
	return filepath.Join(home, ".config", "pale-flint")
}

func (s *Service) resolveCacheDir() string {
	if s.cfg.CacheDir != "" {
		return s.cfg.CacheDir
	}
	if env := os.Getenv("PALE_FLINT_FILES_CACHE_DIR"); env != "" {
		return env
	}
	if xdg := os.Getenv("XDG_DATA_HOME"); xdg != "" {
		return filepath.Join(xdg, "pale-flint-files", "opencloud")
	}
	home, _ := os.UserHomeDir()
	return filepath.Join(home, ".local", "share", "pale-flint-files", "opencloud")
}

func (s *Service) allowInsecureHTTP() bool {
	return s.cfg.AllowInsecureHTTP || os.Getenv("PALE_FLINT_FILES_ALLOW_INSECURE_HTTP") == "1"
}

func normalizeRelPath(rel string) (string, error) {
	if strings.ContainsAny(rel, "\x00\r\n") {
		return "", errors.New("invalid control character in relPath")
	}
	cleaned := strings.TrimLeft(strings.TrimSpace(rel), "/")
	if cleaned == "" {
		return "", nil
	}
	var parts []string
	for _, seg := range strings.Split(cleaned, "/") {
		if seg == "" || seg == "." {
			continue
		}
		if seg == ".." {
			return "", errors.New("path traversal '..' is forbidden in relPath")
		}
		parts = append(parts, seg)
	}
	return strings.Join(parts, "/"), nil
}

func (s *Service) loadFilesState() map[string]any {
	p := filepath.Join(s.resolveStateDir(), "files-state.json")
	out := make(map[string]any)
	if data, err := os.ReadFile(p); err == nil {
		_ = json.Unmarshal(data, &out)
	}
	return out
}

func (s *Service) saveFilesState(state map[string]any) error {
	p := filepath.Join(s.resolveStateDir(), "files-state.json")
	return remote.AtomicWriteJSON(p, state)
}

func (s *Service) loadSyncState() map[string]any {
	p := filepath.Join(s.resolveStateDir(), "files-sync-state.json")
	out := make(map[string]any)
	if data, err := os.ReadFile(p); err == nil {
		_ = json.Unmarshal(data, &out)
	}
	return out
}

func (s *Service) getAccount() (map[string]any, error) {
	s.stateMu.Lock()
	state := s.loadFilesState()
	s.stateMu.Unlock()
	acct, ok := state["opencloud"].(map[string]any)
	if !ok || strField(acct, "serverUrl") == "" {
		return nil, errors.New("OpenCloud account is not configured")
	}
	return acct, nil
}

func strField(m map[string]any, key string) string {
	if m == nil {
		return ""
	}
	v, _ := m[key].(string)
	return v
}

func (s *Service) doHTTP(ctx context.Context, method, rawURL string, headers map[string]string, body []byte) (int, http.Header, []byte, error) {
	u, err := url.Parse(rawURL)
	if err != nil {
		return 0, nil, nil, err
	}
	if u.Scheme == "http" && !s.allowInsecureHTTP() {
		return 0, nil, nil, errors.New("refusing insecure http:// OpenCloud request")
	}
	var reader io.Reader
	if body != nil {
		reader = bytes.NewReader(body)
	}
	req, err := http.NewRequestWithContext(ctx, method, rawURL, reader)
	if err != nil {
		return 0, nil, nil, err
	}
	req.Header.Set("User-Agent", "pale-flint-files/1.0")
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	resp, err := s.client.Do(req)
	if err != nil {
		return 0, nil, nil, err
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 32*1024*1024))
	return resp.StatusCode, resp.Header, data, err
}

func (s *Service) getAuthHeader(ctx context.Context, acct map[string]any) (string, error) {
	accKey := strField(acct, "accountKey")
	if accKey == "" {
		accKey = strField(acct, "serverUrl")
	}
	raw, ok, err := s.secrets.Lookup("opencloud", accKey)
	if err != nil || !ok || raw == "" {
		return "", errors.New("OpenCloud token missing in secret store")
	}
	var bundle map[string]any
	if err := json.Unmarshal([]byte(raw), &bundle); err != nil {
		return "", fmt.Errorf("invalid OpenCloud token bundle: %w", err)
	}
	authType := strField(bundle, "authType")
	if authType == "" {
		authType = strField(acct, "authType")
	}
	if authType == "basic" {
		user := strField(bundle, "username")
		if user == "" {
			user = strField(acct, "user")
		}
		tok := strField(bundle, "app_token")
		enc := base64.StdEncoding.EncodeToString([]byte(user + ":" + tok))
		return "Basic " + enc, nil
	}

	accessTok := strField(bundle, "access_token")
	refreshTok := strField(bundle, "refresh_token")
	var expiresAt float64
	if v, ok := bundle["expires_at"].(float64); ok {
		expiresAt = v
	}
	now := float64(time.Now().Unix())
	if (accessTok == "" || (expiresAt > 0 && expiresAt-now < 60)) && refreshTok != "" {
		tokenEP := strField(acct, "tokenEndpoint")
		clientID := strField(acct, "clientId")
		if clientID == "" {
			clientID = "OpenCloudDesktop"
		}
		if tokenEP != "" {
			form := url.Values{
				"grant_type":    {"refresh_token"},
				"refresh_token": {refreshTok},
				"client_id":     {clientID},
			}
			st, _, data, err := s.doHTTP(ctx, "POST", tokenEP, map[string]string{
				"Content-Type": "application/x-www-form-urlencoded",
			}, []byte(form.Encode()))
			if err != nil {
				return "", err
			}
			if st != 200 {
				return "", fmt.Errorf("token refresh failed (HTTP %d)", st)
			}
			var ref map[string]any
			if err := json.Unmarshal(data, &ref); err == nil {
				if at := strField(ref, "access_token"); at != "" {
					accessTok = at
				}
				if rt := strField(ref, "refresh_token"); rt != "" {
					refreshTok = rt
				}
				expIn := 3600.0
				if ei, ok := ref["expires_in"].(float64); ok && ei > 0 {
					expIn = ei
				}
				bundle["authType"] = "oidc"
				bundle["access_token"] = accessTok
				bundle["refresh_token"] = refreshTok
				bundle["expires_at"] = time.Now().Unix() + int64(expIn)
				if b, err := json.Marshal(bundle); err == nil {
					_ = s.secrets.Store("opencloud", accKey, string(b))
				}
			}
		}
	}
	if accessTok == "" {
		return "", errors.New("empty OpenCloud access token")
	}
	return "Bearer " + accessTok, nil
}

func randomURLSafe(nBytes int) string {
	buf := make([]byte, nBytes)
	_, _ = rand.Read(buf)
	return base64.RawURLEncoding.EncodeToString(buf)
}

func generateStrongPassword(length int) string {
	const (
		lower   = "abcdefghijklmnopqrstuvwxyz"
		upper   = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
		digits  = "0123456789"
		special = "!@#$%^&*-_"
		all     = lower + upper + digits + special
	)
	if length < 12 {
		length = 16
	}
	pick := func(set string) byte {
		n, _ := rand.Int(rand.Reader, big.NewInt(int64(len(set))))
		return set[n.Int64()]
	}
	for {
		out := make([]byte, length)
		var hasL, hasU, hasD, hasS bool
		for i := 0; i < length; i++ {
			ch := pick(all)
			out[i] = ch
			switch {
			case strings.IndexByte(lower, ch) >= 0:
				hasL = true
			case strings.IndexByte(upper, ch) >= 0:
				hasU = true
			case strings.IndexByte(digits, ch) >= 0:
				hasD = true
			case strings.IndexByte(special, ch) >= 0:
				hasS = true
			}
		}
		if hasL && hasU && hasD && hasS {
			return string(out)
		}
	}
}

func (s *Service) rpcStatus(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	s.stateMu.Lock()
	state := s.loadFilesState()
	syncState := s.loadSyncState()
	s.stateMu.Unlock()
	acct, _ := state["opencloud"].(map[string]any)
	configured := acct != nil && strField(acct, "serverUrl") != ""
	return map[string]any{
		"ok":         true,
		"configured": configured,
		"account":    acct,
		"syncState":  syncState,
	}, nil
}

func (s *Service) rpcLoginToken(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Server   string `json:"server"`
		Username string `json:"username"`
		Secret   string `json:"secret"`
		SyncMode string `json:"syncMode"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid login_token params: %w", err)
	}
	serverURL := strings.TrimRight(strings.TrimSpace(p.Server), "/")
	if serverURL == "" || strings.TrimSpace(p.Secret) == "" {
		return map[string]any{"ok": false, "error": "server and secret are required"}, nil
	}
	user := strings.TrimSpace(p.Username)
	if user == "" {
		user = "opencloud"
	}
	syncMode := "virtual"
	if p.SyncMode == "selective" {
		syncMode = "selective"
	}

	// Verify credentials against /graph/v1.0/me/drives.
	enc := base64.StdEncoding.EncodeToString([]byte(user + ":" + p.Secret))
	st, _, _, err := s.doHTTP(ctx, "GET", serverURL+"/graph/v1.0/me/drives", map[string]string{
		"Authorization": "Basic " + enc,
		"Accept":        "application/json",
	}, nil)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("OpenCloud auth failed with HTTP %d", st)}, nil
	}

	bundle, _ := json.Marshal(map[string]any{
		"authType":  "basic",
		"username":  user,
		"app_token": p.Secret,
	})
	if err := s.secrets.Store("opencloud", serverURL, string(bundle)); err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}

	s.stateMu.Lock()
	state := s.loadFilesState()
	state["opencloud"] = map[string]any{
		"serverUrl":  serverURL,
		"accountKey": serverURL,
		"user":       user,
		"authType":   "basic",
		"syncMode":   syncMode,
	}
	err = s.saveFilesState(state)
	s.stateMu.Unlock()
	if err != nil {
		return nil, err
	}
	s.Wake()
	return map[string]any{"ok": true, "serverUrl": serverURL, "user": user, "syncMode": syncMode}, nil
}

// LoginOIDC performs OIDC PKCE S256 loopback authentication against serverURL.
func (s *Service) LoginOIDC(ctx context.Context, serverURL, clientID, syncMode string) (map[string]any, error) {
	serverURL = strings.TrimRight(strings.TrimSpace(serverURL), "/")
	if serverURL == "" {
		return nil, errors.New("server URL is required")
	}
	if clientID == "" {
		clientID = "OpenCloudDesktop"
	}
	if syncMode != "selective" {
		syncMode = "virtual"
	}

	st, _, data, err := s.doHTTP(ctx, "GET", serverURL+"/.well-known/openid-configuration", map[string]string{
		"Accept": "application/json",
	}, nil)
	if err != nil {
		return nil, err
	}
	if st != 200 {
		return nil, fmt.Errorf("OIDC discovery failed with HTTP %d", st)
	}
	var disc struct {
		AuthEndpoint  string `json:"authorization_endpoint"`
		TokenEndpoint string `json:"token_endpoint"`
	}
	if err := json.Unmarshal(data, &disc); err != nil || disc.AuthEndpoint == "" || disc.TokenEndpoint == "" {
		return nil, errors.New("invalid OIDC discovery document")
	}

	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		return nil, err
	}
	defer ln.Close()
	port := ln.Addr().(*net.TCPAddr).Port
	// Trailing-slash-free loopback redirect_uri matching OpenCloudDesktop client config.
	redirectURI := fmt.Sprintf("http://127.0.0.1:%d", port)

	verifier := randomURLSafe(48)
	sum := sha256.Sum256([]byte(verifier))
	challenge := base64.RawURLEncoding.EncodeToString(sum[:])
	stateNonce := randomURLSafe(24)

	codeCh := make(chan string, 1)
	errCh := make(chan error, 1)

	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		q := r.URL.Query()
		if q.Get("state") != stateNonce {
			http.Error(w, "Invalid OAuth state", http.StatusBadRequest)
			return
		}
		if errStr := q.Get("error"); errStr != "" {
			http.Error(w, "Auth error: "+errStr, http.StatusBadRequest)
			select {
			case errCh <- errors.New(errStr):
			default:
			}
			return
		}
		code := q.Get("code")
		if code == "" {
			http.Error(w, "Missing authorization code", http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		_, _ = io.WriteString(w, "<html><body><h2>pale-flint OpenCloud login complete. You may close this tab.</h2></body></html>")
		select {
		case codeCh <- code:
		default:
		}
	})
	srv := &http.Server{Handler: mux}
	go func() { _ = srv.Serve(ln) }()
	defer func() {
		shutCtx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		defer cancel()
		_ = srv.Shutdown(shutCtx)
	}()

	authU, err := url.Parse(disc.AuthEndpoint)
	if err != nil {
		return nil, err
	}
	q := authU.Query()
	q.Set("response_type", "code")
	q.Set("client_id", clientID)
	q.Set("redirect_uri", redirectURI)
	q.Set("scope", "openid offline_access profile email")
	q.Set("state", stateNonce)
	q.Set("code_challenge", challenge)
	q.Set("code_challenge_method", "S256")
	authU.RawQuery = q.Encode()

	if s.cfg.OpenBrowser != nil {
		if err := s.cfg.OpenBrowser(authU.String()); err != nil {
			return nil, err
		}
	} else {
		cmd := exec.Command("xdg-open", authU.String())
		if err := cmd.Start(); err == nil {
			go func() {
				_ = cmd.Wait()
			}()
		}
	}

	var code string
	select {
	case code = <-codeCh:
	case err := <-errCh:
		return nil, err
	case <-ctx.Done():
		return nil, ctx.Err()
	case <-time.After(180 * time.Second):
		return nil, errors.New("OIDC login timed out waiting for browser callback")
	}

	form := url.Values{
		"grant_type":    {"authorization_code"},
		"code":          {code},
		"redirect_uri":  {redirectURI},
		"client_id":     {clientID},
		"code_verifier": {verifier},
	}
	st, _, tokData, err := s.doHTTP(ctx, "POST", disc.TokenEndpoint, map[string]string{
		"Content-Type": "application/x-www-form-urlencoded",
	}, []byte(form.Encode()))
	if err != nil {
		return nil, err
	}
	if st != 200 {
		return nil, fmt.Errorf("OIDC token exchange failed with HTTP %d", st)
	}
	var tokResp map[string]any
	if err := json.Unmarshal(tokData, &tokResp); err != nil {
		return nil, err
	}
	accessTok := strField(tokResp, "access_token")
	refreshTok := strField(tokResp, "refresh_token")
	expIn := 3600.0
	if ei, ok := tokResp["expires_in"].(float64); ok && ei > 0 {
		expIn = ei
	}
	if accessTok == "" {
		return nil, errors.New("empty access_token in OIDC response")
	}

	bundle, _ := json.Marshal(map[string]any{
		"authType":      "oidc",
		"access_token":  accessTok,
		"refresh_token": refreshTok,
		"expires_at":    time.Now().Unix() + int64(expIn),
	})
	if err := s.secrets.Store("opencloud", serverURL, string(bundle)); err != nil {
		return nil, err
	}

	s.stateMu.Lock()
	state := s.loadFilesState()
	state["opencloud"] = map[string]any{
		"serverUrl":     serverURL,
		"accountKey":    serverURL,
		"clientId":      clientID,
		"tokenEndpoint": disc.TokenEndpoint,
		"authType":      "oidc",
		"syncMode":      syncMode,
	}
	err = s.saveFilesState(state)
	s.stateMu.Unlock()
	if err != nil {
		return nil, err
	}
	s.Wake()
	return map[string]any{"ok": true, "serverUrl": serverURL, "syncMode": syncMode}, nil
}

func (s *Service) rpcLogin(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Server   string `json:"server"`
		ClientID string `json:"clientId"`
		SyncMode string `json:"syncMode"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid login params: %w", err)
	}
	res, err := s.LoginOIDC(ctx, p.Server, p.ClientID, p.SyncMode)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	return res, nil
}

func (s *Service) rpcLogout(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	s.stateMu.Lock()
	state := s.loadFilesState()
	if acct, ok := state["opencloud"].(map[string]any); ok {
		accKey := strField(acct, "accountKey")
		if accKey == "" {
			accKey = strField(acct, "serverUrl")
		}
		if accKey != "" {
			_ = s.secrets.Clear("opencloud", accKey)
		}
	}
	delete(state, "opencloud")
	delete(state, "opencloudDrives")
	_ = s.saveFilesState(state)
	s.stateMu.Unlock()
	return map[string]any{"ok": true}, nil
}

func classifySpaceCategory(driveType string) string {
	switch strings.ToLower(driveType) {
	case "personal":
		return "personal"
	case "project":
		return "projects"
	case "mountpoint", "virtual":
		return "shared"
	default:
		return "projects"
	}
}

func (s *Service) fetchDrives(ctx context.Context, acct map[string]any, auth string) ([]map[string]any, int64, int64, error) {
	serverURL := strField(acct, "serverUrl")
	st, _, data, err := s.doHTTP(ctx, "GET", serverURL+"/graph/v1.0/me/drives", map[string]string{
		"Authorization": auth,
		"Accept":        "application/json",
	}, nil)
	if err != nil {
		return nil, 0, 0, err
	}
	if st != 200 {
		return nil, 0, 0, fmt.Errorf("/graph/v1.0/me/drives returned HTTP %d", st)
	}
	var payload struct {
		Value []map[string]any `json:"value"`
	}
	if err := json.Unmarshal(data, &payload); err != nil {
		return nil, 0, 0, err
	}
	spaces := make([]map[string]any, 0, len(payload.Value))
	var quotaUsed, quotaTotal int64
	for _, d := range payload.Value {
		id := strField(d, "id")
		name := strField(d, "name")
		dtype := strField(d, "driveType")
		root, _ := d["root"].(map[string]any)
		wurl := strField(root, "webDavUrl")
		if wurl == "" {
			wurl = strField(d, "webDavUrl")
		}
		if wurl == "" {
			wurl = serverURL + "/dav/spaces/" + strings.ReplaceAll(url.PathEscape(id), "%21", "!")
		}
		wurl = strings.TrimRight(wurl, "/")
		quota, _ := d["quota"].(map[string]any)
		var qUsed, qTotal int64
		if quota != nil {
			if v, ok := quota["used"].(float64); ok {
				qUsed = int64(v)
			}
			if v, ok := quota["total"].(float64); ok {
				qTotal = int64(v)
			}
		}
		if dtype == "personal" || quotaTotal == 0 {
			quotaUsed = qUsed
			quotaTotal = qTotal
		}
		spaces = append(spaces, map[string]any{
			"id":              id,
			"name":            name,
			"driveType":       dtype,
			"category":        classifySpaceCategory(dtype),
			"webDavUrl":       wurl,
			"quotaUsedBytes":  qUsed,
			"quotaTotalBytes": qTotal,
		})
	}
	s.stateMu.Lock()
	state := s.loadFilesState()
	state["opencloudDrives"] = spaces
	_ = s.saveFilesState(state)
	s.stateMu.Unlock()
	return spaces, quotaUsed, quotaTotal, nil
}

func matchDriveAlias(drives []map[string]any, requested string) map[string]any {
	req := strings.TrimSpace(requested)
	reqLower := strings.ToLower(req)
	for _, d := range drives {
		if strField(d, "id") == req {
			return d
		}
	}
	for _, d := range drives {
		if strings.ToLower(strField(d, "category")) == reqLower || strings.ToLower(strField(d, "driveType")) == reqLower {
			return d
		}
	}
	if len(drives) > 0 {
		return drives[0]
	}
	return nil
}

func (s *Service) resolveDrive(ctx context.Context, acct map[string]any, auth, driveID string) (map[string]any, error) {
	drives, _, _, err := s.fetchDrives(ctx, acct, auth)
	if err != nil {
		return nil, err
	}
	hit := matchDriveAlias(drives, driveID)
	if hit == nil {
		return nil, fmt.Errorf("OpenCloud drive not found: %s", driveID)
	}
	return hit, nil
}

func (s *Service) rpcSpaces(ctx context.Context, _ uint64, _ json.RawMessage) (any, error) {
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "configured": false, "error": err.Error(), "spaces": []any{}}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "configured": true, "error": err.Error(), "spaces": []any{}}, nil
	}
	spaces, qUsed, qTotal, err := s.fetchDrives(ctx, acct, auth)
	if err != nil {
		return map[string]any{"ok": false, "configured": true, "error": err.Error(), "spaces": []any{}}, nil
	}
	return map[string]any{
		"ok":              true,
		"configured":      true,
		"serverUrl":       strField(acct, "serverUrl"),
		"user":            strField(acct, "user"),
		"quotaUsedBytes":  qUsed,
		"quotaTotalBytes": qTotal,
		"drives":          spaces,
		"spaces":          spaces,
	}, nil
}

func buildWebDAVItemURL(baseWebDAV, relPath string) string {
	base := strings.TrimRight(baseWebDAV, "/")
	if relPath == "" {
		return base + "/"
	}
	segs := strings.Split(relPath, "/")
	for i, seg := range segs {
		segs[i] = url.PathEscape(seg)
	}
	return base + "/" + strings.Join(segs, "/")
}

type ocMultistatus struct {
	Responses []ocResponse `xml:"response"`
}

type ocResponse struct {
	Href      string       `xml:"href"`
	Propstats []ocPropstat `xml:"propstat"`
}

type ocPropstat struct {
	Status string `xml:"status"`
	Prop   ocProp `xml:"prop"`
}

type ocProp struct {
	DisplayName   string `xml:"displayname"`
	ContentLength int64  `xml:"getcontentlength"`
	LastModified  string `xml:"getlastmodified"`
	ETag          string `xml:"getetag"`
	OCID          string `xml:"id"`
	FileID        string `xml:"fileid"`
	ResourceType  struct {
		Collection *struct{} `xml:"collection"`
	} `xml:"resourcetype"`
}

func (s *Service) rpcList(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID    string `json:"driveId"`
		RelPath    string `json:"relPath"`
		ShowHidden bool   `json:"showHidden"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid opencloud list params: %w", err)
	}
	if strings.ToLower(strings.TrimSpace(p.DriveID)) == "offline" {
		return s.listOfflinePinned(), nil
	}

	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	driveID := strField(drive, "id")
	baseWebDAV := strField(drive, "webDavUrl")
	rel, err := normalizeRelPath(p.RelPath)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	itemURL := buildWebDAVItemURL(baseWebDAV, rel)
	st, _, body, err := s.doHTTP(ctx, "PROPFIND", itemURL, map[string]string{
		"Authorization": auth,
		"Depth":         "1",
		"Content-Type":  "application/xml; charset=utf-8",
	}, []byte(ocPropfindBody))
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 && st != 207 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("OpenCloud PROPFIND failed with HTTP %d", st)}, nil
	}

	var ms ocMultistatus
	if err := xml.Unmarshal(body, &ms); err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}

	baseU, _ := url.Parse(baseWebDAV)
	basePrefix := strings.TrimRight(baseU.Path, "/")
	reqClean := path.Clean("/" + strings.TrimPrefix(path.Join(basePrefix, rel), "/"))

	s.stateMu.Lock()
	state := s.loadFilesState()
	syncState := s.loadSyncState()
	s.stateMu.Unlock()
	pinnedMap, _ := state["pinned"].(map[string]any)
	pinnedStatus, _ := syncState["pinnedItems"].(map[string]any)

	serverHost := strings.TrimRight(strings.TrimPrefix(strings.TrimPrefix(strField(acct, "serverUrl"), "https://"), "http://"), "/")
	entries := make([]map[string]any, 0, len(ms.Responses))

	for _, r := range ms.Responses {
		hrefPath := r.Href
		if u, err := url.Parse(r.Href); err == nil && u.Path != "" {
			hrefPath = u.Path
		}
		if unesc, err := url.PathUnescape(hrefPath); err == nil {
			hrefPath = unesc
		}
		cleanHref := path.Clean("/" + strings.TrimPrefix(hrefPath, "/"))
		if cleanHref == reqClean {
			continue
		}
		childRel := strings.TrimPrefix(cleanHref, basePrefix)
		childRel = strings.TrimLeft(childRel, "/")
		name := path.Base(childRel)
		if name == "" || name == "." || name == "/" {
			continue
		}
		if !p.ShowHidden && strings.HasPrefix(name, ".") {
			continue
		}
		var prop ocProp
		for _, ps := range r.Propstats {
			if strings.Contains(ps.Status, "200") || prop.OCID == "" {
				prop = ps.Prop
				if strings.Contains(ps.Status, "200") {
					break
				}
			}
		}
		isDir := prop.ResourceType.Collection != nil || strings.HasSuffix(r.Href, "/")
		kind, ext, arcFmt := files.ClassifyEntry(name, isDir)
		var mtimeEpoch float64
		mtimeText := ""
		if prop.LastModified != "" {
			if t, err := http.ParseTime(prop.LastModified); err == nil {
				mtimeEpoch = float64(t.Unix())
				mtimeText = files.FormatMtime(t)
			}
		}
		key := driveID + ":" + childRel
		_, isPinned := pinnedMap[key]
		syncBadge := "cloud"
		if stObj, ok := pinnedStatus[key].(map[string]any); ok {
			if sb := strField(stObj, "sync"); sb != "" {
				syncBadge = sb
			}
		} else if isPinned {
			syncBadge = "pending"
		}
		itemID := prop.OCID
		if itemID == "" {
			itemID = prop.FileID
		}
		uri := fmt.Sprintf("opencloud://%s/%s/%s", serverHost, driveID, childRel)
		sizeB := prop.ContentLength
		if isDir {
			sizeB = 0
		}
		entries = append(entries, map[string]any{
			"id":            uri,
			"name":          name,
			"path":          childRel,
			"relPath":       childRel,
			"driveId":       driveID,
			"itemId":        itemID,
			"uri":           uri,
			"kind":          kind,
			"ext":           ext,
			"mime":          files.GuessMime(name, isDir),
			"sizeBytes":     sizeB,
			"mtimeEpoch":    mtimeEpoch,
			"mtimeText":     mtimeText,
			"isHidden":      strings.HasPrefix(name, "."),
			"isArchive":     arcFmt != "",
			"archiveFormat": arcFmt,
			"isDir":         isDir,
			"etag":          strings.Trim(prop.ETag, `"`),
			"pinned":        isPinned,
			"sync":          syncBadge,
		})
	}
	return map[string]any{
		"ok":      true,
		"driveId": driveID,
		"relPath": rel,
		"entries": entries,
	}, nil
}

func (s *Service) listOfflinePinned() map[string]any {
	s.stateMu.Lock()
	state := s.loadFilesState()
	syncState := s.loadSyncState()
	s.stateMu.Unlock()
	pinnedMap, _ := state["pinned"].(map[string]any)
	pinnedStatus, _ := syncState["pinnedItems"].(map[string]any)
	acct, _ := state["opencloud"].(map[string]any)
	serverHost := strings.TrimRight(strings.TrimPrefix(strings.TrimPrefix(strField(acct, "serverUrl"), "https://"), "http://"), "/")
	if serverHost == "" {
		serverHost = "cloud.attodao.cc"
	}

	entries := make([]map[string]any, 0, len(pinnedMap))
	for key, raw := range pinnedMap {
		item, ok := raw.(map[string]any)
		if !ok {
			continue
		}
		did := strField(item, "driveId")
		rel := strField(item, "relPath")
		isDir, _ := item["isDir"].(bool)
		name := path.Base(rel)
		if name == "" || name == "." {
			name = did
		}
		kind, ext, arcFmt := files.ClassifyEntry(name, isDir)
		syncBadge := "pending"
		var sizeB int64
		if stObj, ok := pinnedStatus[key].(map[string]any); ok {
			if sb := strField(stObj, "sync"); sb != "" {
				syncBadge = sb
			}
			if sz, ok := stObj["sizeBytes"].(float64); ok {
				sizeB = int64(sz)
			}
		}
		uri := fmt.Sprintf("opencloud://%s/%s/%s", serverHost, did, rel)
		entries = append(entries, map[string]any{
			"id":            uri,
			"name":          name,
			"path":          rel,
			"relPath":       rel,
			"driveId":       did,
			"uri":           uri,
			"kind":          kind,
			"ext":           ext,
			"mime":          files.GuessMime(name, isDir),
			"sizeBytes":     sizeB,
			"isDir":         isDir,
			"isArchive":     arcFmt != "",
			"archiveFormat": arcFmt,
			"pinned":        true,
			"sync":          syncBadge,
		})
	}
	return map[string]any{"ok": true, "driveId": "offline", "relPath": "", "entries": entries}
}

func (s *Service) rpcDownload(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID string `json:"driveId"`
		RelPath string `json:"relPath"`
		Dest    string `json:"dest"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid opencloud download params: %w", err)
	}
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	rel, err := normalizeRelPath(p.RelPath)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	itemURL := buildWebDAVItemURL(strField(drive, "webDavUrl"), rel)
	st, hdrs, data, err := s.doHTTP(ctx, "GET", itemURL, map[string]string{"Authorization": auth}, nil)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 && st != 206 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("OpenCloud GET failed with HTTP %d", st)}, nil
	}
	if err := os.MkdirAll(filepath.Dir(p.Dest), 0o755); err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if err := os.WriteFile(p.Dest, data, 0o644); err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	return map[string]any{
		"ok":      true,
		"driveId": strField(drive, "id"),
		"relPath": rel,
		"dest":    p.Dest,
		"bytes":   len(data),
		"etag":    strings.Trim(hdrs.Get("ETag"), `"`),
	}, nil
}

func (s *Service) rpcUpload(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID string `json:"driveId"`
		RelPath string `json:"relPath"`
		Src     string `json:"src"`
		IfMatch string `json:"ifMatch"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid opencloud upload params: %w", err)
	}
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	rel, err := normalizeRelPath(p.RelPath)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	payload, err := os.ReadFile(p.Src)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	hdrs := map[string]string{
		"Authorization": auth,
		"Content-Type":  "application/octet-stream",
	}
	if p.IfMatch != "" {
		hdrs["If-Match"] = `"` + strings.Trim(p.IfMatch, `"`) + `"`
	}
	itemURL := buildWebDAVItemURL(strField(drive, "webDavUrl"), rel)
	st, respHdrs, _, err := s.doHTTP(ctx, "PUT", itemURL, hdrs, payload)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 && st != 201 && st != 204 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("OpenCloud PUT failed with HTTP %d", st), "status": st}, nil
	}
	return map[string]any{
		"ok":      true,
		"driveId": strField(drive, "id"),
		"relPath": rel,
		"src":     p.Src,
		"bytes":   len(payload),
		"etag":    strings.Trim(respHdrs.Get("ETag"), `"`),
	}, nil
}

func (s *Service) rpcMkdir(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID string `json:"driveId"`
		RelPath string `json:"relPath"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, err
	}
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	rel, err := normalizeRelPath(p.RelPath)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	itemURL := buildWebDAVItemURL(strField(drive, "webDavUrl"), rel)
	st, _, _, err := s.doHTTP(ctx, "MKCOL", itemURL, map[string]string{"Authorization": auth}, nil)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 && st != 201 && st != 204 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("OpenCloud MKCOL failed with HTTP %d", st)}, nil
	}
	return map[string]any{"ok": true, "driveId": strField(drive, "id"), "relPath": rel}, nil
}

func (s *Service) rpcMove(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID    string `json:"driveId"`
		SrcRelPath string `json:"srcRelPath"`
		DstRelPath string `json:"dstRelPath"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, err
	}
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	srcRel, err := normalizeRelPath(p.SrcRelPath)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	dstRel, err := normalizeRelPath(p.DstRelPath)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	baseWebDAV := strField(drive, "webDavUrl")
	st, _, _, err := s.doHTTP(ctx, "MOVE", buildWebDAVItemURL(baseWebDAV, srcRel), map[string]string{
		"Authorization": auth,
		"Destination":   buildWebDAVItemURL(baseWebDAV, dstRel),
		"Overwrite":     "T",
	}, nil)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 && st != 201 && st != 204 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("OpenCloud MOVE failed with HTTP %d", st)}, nil
	}
	return map[string]any{"ok": true, "driveId": strField(drive, "id"), "srcRelPath": srcRel, "dstRelPath": dstRel}, nil
}

func (s *Service) rpcDelete(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID string `json:"driveId"`
		RelPath string `json:"relPath"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, err
	}
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	rel, err := normalizeRelPath(p.RelPath)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	st, _, _, err := s.doHTTP(ctx, "DELETE", buildWebDAVItemURL(strField(drive, "webDavUrl"), rel), map[string]string{"Authorization": auth}, nil)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 && st != 202 && st != 204 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("OpenCloud DELETE failed with HTTP %d", st)}, nil
	}
	return map[string]any{"ok": true, "driveId": strField(drive, "id"), "relPath": rel}, nil
}

func (s *Service) libregraphRequest(ctx context.Context, acct map[string]any, auth, relSuffix, method string, jsonBody any) (int, []byte, error) {
	var body []byte
	hdrs := map[string]string{
		"Authorization": auth,
		"Accept":        "application/json",
	}
	if jsonBody != nil {
		var err error
		body, err = json.Marshal(jsonBody)
		if err != nil {
			return 0, nil, err
		}
		hdrs["Content-Type"] = "application/json"
	}
	serverURL := strField(acct, "serverUrl")
	suffix := strings.TrimLeft(relSuffix, "/")
	st, _, data, err := s.doHTTP(ctx, method, serverURL+"/graph/v1beta1/"+suffix, hdrs, body)
	if err != nil {
		return 0, nil, err
	}
	if st == 404 {
		st, _, data, err = s.doHTTP(ctx, method, serverURL+"/graph/v1.0/"+suffix, hdrs, body)
		return st, data, err
	}
	return st, data, nil
}

func escapeDriveItem(v string) string {
	return strings.ReplaceAll(url.PathEscape(v), "%21", "!")
}

func (s *Service) rpcShareList(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID string `json:"driveId"`
		ItemID  string `json:"itemId"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, err
	}
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	did := strField(drive, "id")
	suffix := fmt.Sprintf("drives/%s/items/%s/permissions", escapeDriveItem(did), escapeDriveItem(p.ItemID))
	st, data, err := s.libregraphRequest(ctx, acct, auth, suffix, "GET", nil)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("LibreGraph permissions list failed with HTTP %d", st)}, nil
	}
	var payload map[string]any
	_ = json.Unmarshal(data, &payload)
	perms, _ := payload["value"].([]any)
	if perms == nil {
		perms = []any{}
	}
	return map[string]any{"ok": true, "driveId": did, "itemId": p.ItemID, "permissions": perms}, nil
}

func (s *Service) rpcShareCreate(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID          string `json:"driveId"`
		ItemID           string `json:"itemId"`
		Type             string `json:"type"`
		Password         string `json:"password"`
		GeneratePassword bool   `json:"generatePassword"`
		ExpiresDays      int    `json:"expiresDays"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, err
	}
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	did := strField(drive, "id")

	pwd := p.Password
	generatedPwd := ""
	if p.GeneratePassword || strings.TrimSpace(pwd) == "" {
		pwd = generateStrongPassword(16)
		generatedPwd = pwd
	}
	shareType := p.Type
	if shareType == "" {
		shareType = "view"
	}
	reqBody := map[string]any{
		"type":     shareType,
		"password": pwd,
	}
	if p.ExpiresDays > 0 {
		exp := time.Now().UTC().AddDate(0, 0, p.ExpiresDays).Format("2006-01-02T15:04:05Z")
		reqBody["expirationDateTime"] = exp
	}
	suffix := fmt.Sprintf("drives/%s/items/%s/createLink", escapeDriveItem(did), escapeDriveItem(p.ItemID))
	st, data, err := s.libregraphRequest(ctx, acct, auth, suffix, "POST", reqBody)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 && st != 201 {
		return map[string]any{
			"ok":     false,
			"error":  fmt.Sprintf("LibreGraph createLink failed with HTTP %d: %s", st, strings.TrimSpace(string(data))),
			"status": st,
		}, nil
	}
	var respObj map[string]any
	_ = json.Unmarshal(data, &respObj)
	link, _ := respObj["link"].(map[string]any)
	webURL := strField(link, "webUrl")
	if webURL == "" {
		webURL = strField(respObj, "webUrl")
	}
	linkType := strField(link, "type")
	if linkType == "" {
		linkType = shareType
	}
	expOut := strField(respObj, "expirationDateTime")
	if expOut == "" {
		expOut = strField(reqBody, "expirationDateTime")
	}
	out := map[string]any{
		"ok":                 true,
		"driveId":            did,
		"id":                 strField(respObj, "id"),
		"webUrl":             webURL,
		"type":               linkType,
		"hasPassword":        true,
		"expirationDateTime": expOut,
		"link":               map[string]any{"webUrl": webURL, "type": linkType},
	}
	if generatedPwd != "" {
		out["generatedPassword"] = generatedPwd
	}
	return out, nil
}

func (s *Service) rpcShareDelete(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID string `json:"driveId"`
		ItemID  string `json:"itemId"`
		PermID  string `json:"permId"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, err
	}
	acct, err := s.getAccount()
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	auth, err := s.getAuthHeader(ctx, acct)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	drive, err := s.resolveDrive(ctx, acct, auth, p.DriveID)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	did := strField(drive, "id")
	suffix := fmt.Sprintf("drives/%s/items/%s/permissions/%s", escapeDriveItem(did), escapeDriveItem(p.ItemID), escapeDriveItem(p.PermID))
	st, _, err := s.libregraphRequest(ctx, acct, auth, suffix, "DELETE", nil)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if st != 200 && st != 204 {
		return map[string]any{"ok": false, "error": fmt.Sprintf("LibreGraph permission delete failed with HTTP %d", st)}, nil
	}
	return map[string]any{"ok": true, "driveId": did, "itemId": p.ItemID, "permId": p.PermID}, nil
}

func (s *Service) rpcPin(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		DriveID string `json:"driveId"`
		RelPath string `json:"relPath"`
		Unpin   bool   `json:"unpin"`
		IsDir   bool   `json:"isDir"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, err
	}
	rel, err := normalizeRelPath(p.RelPath)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}

	resolvedDriveID := p.DriveID
	s.stateMu.Lock()
	state := s.loadFilesState()
	if rawDrives, ok := state["opencloudDrives"].([]any); ok {
		drives := make([]map[string]any, 0, len(rawDrives))
		for _, rd := range rawDrives {
			if m, ok := rd.(map[string]any); ok {
				drives = append(drives, m)
			}
		}
		if hit := matchDriveAlias(drives, p.DriveID); hit != nil && strField(hit, "id") != "" {
			resolvedDriveID = strField(hit, "id")
		}
	}
	pinned, ok := state["pinned"].(map[string]any)
	if !ok || pinned == nil {
		pinned = make(map[string]any)
	}
	key := resolvedDriveID + ":" + rel
	evictedLocal := false

	if p.Unpin {
		delete(pinned, key)
		state["pinned"] = pinned
		_ = s.saveFilesState(state)
		s.stateMu.Unlock()

		// Safely evict local cache file ONLY if clean against sync-index.json.
		idxPath := filepath.Join(s.resolveStateDir(), "sync-index.json")
		var syncIdx map[string]map[string]any
		if raw, err := os.ReadFile(idxPath); err == nil {
			_ = json.Unmarshal(raw, &syncIdx)
		}
		if baseEntry, ok := syncIdx[key]; ok {
			localPath := filepath.Join(s.resolveCacheDir(), resolvedDriveID, filepath.FromSlash(rel))
			if fi, err := os.Stat(localPath); err == nil && !fi.IsDir() {
				baseMtime, _ := baseEntry["localMtimeNs"].(float64)
				baseSize, _ := baseEntry["localSize"].(float64)
				if fi.ModTime().UnixNano() == int64(baseMtime) && fi.Size() == int64(baseSize) {
					if os.Remove(localPath) == nil {
						evictedLocal = true
					}
				}
			}
		}
		s.Wake()
		return map[string]any{
			"ok":             true,
			"driveId":        resolvedDriveID,
			"key":            key,
			"pinned":         false,
			"notifiedDaemon": true,
			"evictedLocal":   evictedLocal,
		}, nil
	}

	pinned[key] = map[string]any{
		"driveId":  resolvedDriveID,
		"relPath":  rel,
		"isDir":    p.IsDir,
		"pinnedAt": time.Now().Unix(),
	}
	state["pinned"] = pinned
	_ = s.saveFilesState(state)
	s.stateMu.Unlock()
	s.Wake()
	return map[string]any{
		"ok":             true,
		"driveId":        resolvedDriveID,
		"key":            key,
		"pinned":         true,
		"notifiedDaemon": true,
		"evictedLocal":   false,
	}, nil
}

func (s *Service) rpcSyncNow(ctx context.Context, _ uint64, _ json.RawMessage) (any, error) {
	out := s.RunSyncPass(ctx, true)
	return map[string]any{"ok": true, "syncState": out}, nil
}
