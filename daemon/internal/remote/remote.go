// SPDX-License-Identifier: GPL-3.0-or-later
package remote

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/base64"
	"encoding/json"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"path"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/hirochachacha/go-smb2"
	"github.com/pkg/sftp"
	"golang.org/x/crypto/ssh"
	"golang.org/x/crypto/ssh/agent"
	"golang.org/x/crypto/ssh/knownhosts"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/files"
	"git.attodao.cc/AttODao/pale-flint/daemon/internal/server"
)

var forbiddenSecretKeys = map[string]struct{}{
	"password": {}, "passwd": {}, "secret": {}, "token": {},
	"access_token": {}, "refresh_token": {}, "app_token": {},
}

const propfindBody = `<?xml version="1.0" encoding="utf-8" ?>
<d:propfind xmlns:d="DAV:">
  <d:prop>
    <d:displayname/>
    <d:getcontentlength/>
    <d:getlastmodified/>
    <d:getetag/>
    <d:resourcetype/>
  </d:prop>
</d:propfind>
`

// FilesStateMu serializes all read-modify-write operations on files-state.json
// shared across remote and opencloud services when no custom StateMu is supplied.
var FilesStateMu sync.Mutex

// Config configures the remote shares service.
type Config struct {
	StateDir          string
	KnownHostsPath    string
	AllowInsecureHTTP bool
	SecretStore       *SecretStore
	// Optional shared mutex protecting files-state.json (defaults to &FilesStateMu).
	StateMu *sync.Mutex
	// Optional custom host key callback for loopback SFTP tests.
	SSHHostKeyCallback ssh.HostKeyCallback
}

// Service implements pure-Go SFTP, SMB2, WebDAV, and Secret Service RPCs.
type Service struct {
	srv     *server.Server
	cfg     Config
	secrets *SecretStore
	client  *http.Client
	stateMu *sync.Mutex
}

// New creates a remote Service and registers files.remote.* RPCs on srv.
func New(srv *server.Server, cfg Config) *Service {
	sec := cfg.SecretStore
	if sec == nil {
		sec = NewSecretStore("", "")
	}
	stateMu := cfg.StateMu
	if stateMu == nil {
		stateMu = &FilesStateMu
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
	}
	s.registerRPCs()
	return s
}

func (s *Service) registerRPCs() {
	if s.srv == nil {
		return
	}
	s.srv.RegisterMethod("files.remote.bookmarks_list", s.rpcBookmarksList)
	s.srv.RegisterMethod("files.remote.bookmarks_save", s.rpcBookmarksSave)
	s.srv.RegisterMethod("files.remote.bookmarks_remove", s.rpcBookmarksRemove)
	s.srv.RegisterMethod("files.remote.credential_store", s.rpcCredentialStore)
	s.srv.RegisterMethod("files.remote.credential_delete", s.rpcCredentialDelete)
	s.srv.RegisterMethod("files.remote.test", s.rpcTest)
	s.srv.RegisterMethod("files.remote.list", s.rpcList)
	s.srv.RegisterMethod("files.remote.download", s.rpcDownload)
	s.srv.RegisterMethod("files.remote.upload", s.rpcUpload)
	s.srv.RegisterMethod("files.remote.mkdir", s.rpcMkdir)
	s.srv.RegisterMethod("files.remote.rename", s.rpcRename)
	s.srv.RegisterMethod("files.remote.delete", s.rpcDelete)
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

func (s *Service) allowInsecureHTTP() bool {
	return s.cfg.AllowInsecureHTTP || os.Getenv("PALE_FLINT_FILES_ALLOW_INSECURE_HTTP") == "1"
}

func (s *Service) loadFilesState() map[string]any {
	p := filepath.Join(s.resolveStateDir(), "files-state.json")
	out := make(map[string]any)
	if data, err := os.ReadFile(p); err == nil {
		_ = json.Unmarshal(data, &out)
	}
	if _, ok := out["bookmarks"]; !ok {
		out["bookmarks"] = []any{}
	}
	return out
}

func (s *Service) saveFilesState(state map[string]any) error {
	p := filepath.Join(s.resolveStateDir(), "files-state.json")
	return AtomicWriteJSON(p, state)
}

func sanitizeBookmark(bm map[string]any) map[string]any {
	clean := make(map[string]any, len(bm))
	for k, v := range bm {
		if _, bad := forbiddenSecretKeys[strings.ToLower(k)]; bad {
			continue
		}
		clean[k] = v
	}
	return clean
}

func (s *Service) rpcBookmarksList(_ context.Context, _ uint64, _ json.RawMessage) (any, error) {
	s.stateMu.Lock()
	state := s.loadFilesState()
	s.stateMu.Unlock()
	bms, _ := state["bookmarks"].([]any)
	if bms == nil {
		bms = []any{}
	}
	return map[string]any{"ok": true, "bookmarks": bms}, nil
}

func (s *Service) rpcBookmarksSave(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var raw map[string]any
	if err := json.Unmarshal(params, &raw); err != nil {
		return nil, fmt.Errorf("invalid bookmark params: %w", err)
	}
	bm := sanitizeBookmark(raw)
	uri, _ := bm["uri"].(string)
	if strings.TrimSpace(uri) == "" {
		return map[string]any{"ok": false, "error": "uri is required"}, nil
	}
	id, _ := bm["id"].(string)
	if strings.TrimSpace(id) == "" {
		id = fmt.Sprintf("bm_%d", time.Now().UnixNano())
		bm["id"] = id
	}

	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	state := s.loadFilesState()
	rawList, _ := state["bookmarks"].([]any)
	updated := make([]any, 0, len(rawList)+1)
	replaced := false
	for _, item := range rawList {
		m, ok := item.(map[string]any)
		if !ok {
			continue
		}
		if m["id"] == id || m["uri"] == uri {
			updated = append(updated, bm)
			replaced = true
		} else {
			updated = append(updated, sanitizeBookmark(m))
		}
	}
	if !replaced {
		updated = append(updated, bm)
	}
	state["bookmarks"] = updated
	if err := s.saveFilesState(state); err != nil {
		return nil, err
	}
	return map[string]any{"ok": true, "bookmark": bm, "bookmarks": updated}, nil
}

func (s *Service) rpcBookmarksRemove(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		ID string `json:"id"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid remove params: %w", err)
	}
	s.stateMu.Lock()
	defer s.stateMu.Unlock()
	state := s.loadFilesState()
	rawList, _ := state["bookmarks"].([]any)
	updated := make([]any, 0, len(rawList))
	for _, item := range rawList {
		m, ok := item.(map[string]any)
		if !ok {
			continue
		}
		if m["id"] == p.ID {
			continue
		}
		updated = append(updated, m)
	}
	state["bookmarks"] = updated
	if err := s.saveFilesState(state); err != nil {
		return nil, err
	}
	return map[string]any{"ok": true, "bookmarks": updated}, nil
}

func (s *Service) rpcCredentialStore(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Kind    string `json:"kind"`
		Account string `json:"account"`
		Secret  string `json:"secret"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid credential_store params: %w", err)
	}
	if strings.TrimSpace(p.Secret) == "" {
		return map[string]any{"ok": false, "error": "Empty secret"}, nil
	}
	if err := s.secrets.Store(p.Kind, p.Account, p.Secret); err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	return map[string]any{"ok": true, "kind": p.Kind, "account": p.Account}, nil
}

func (s *Service) rpcCredentialDelete(_ context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Kind    string `json:"kind"`
		Account string `json:"account"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid credential_delete params: %w", err)
	}
	_ = s.secrets.Clear(p.Kind, p.Account)
	return map[string]any{"ok": true, "kind": p.Kind, "account": p.Account}, nil
}

type remoteTarget struct {
	Protocol   string // "sftp" | "smb" | "webdav"
	Scheme     string
	Host       string
	Port       int
	User       string
	Domain     string
	Path       string
	AccountKey string
	RawURI     string
}

func parseRemoteURI(raw string) (*remoteTarget, error) {
	if err := validateNoControl(raw, "uri"); err != nil {
		return nil, err
	}
	u, err := url.Parse(strings.TrimSpace(raw))
	if err != nil {
		return nil, err
	}
	scheme := strings.ToLower(u.Scheme)
	var proto string
	var defPort int
	switch scheme {
	case "sftp":
		proto = "sftp"
		defPort = 22
	case "smb":
		proto = "smb"
		defPort = 445
	case "dav", "http":
		proto = "webdav"
		defPort = 80
	case "davs", "https":
		proto = "webdav"
		defPort = 443
	default:
		return nil, fmt.Errorf("unsupported remote scheme: %s", scheme)
	}
	host := u.Hostname()
	if host == "" {
		return nil, errors.New("missing host in remote URI")
	}
	port := defPort
	if ps := u.Port(); ps != "" {
		if n, err := strconv.Atoi(ps); err == nil && n > 0 {
			port = n
		}
	}
	userStr := ""
	domainStr := ""
	if u.User != nil {
		rawUser := u.User.Username()
		if proto == "smb" && strings.Contains(rawUser, ";") {
			parts := strings.SplitN(rawUser, ";", 2)
			domainStr = parts[0]
			userStr = parts[1]
		} else {
			userStr = rawUser
		}
	}
	p := u.Path
	if p == "" {
		p = "/"
	}
	accKey := host
	if userStr != "" {
		accKey = userStr + "@" + host
	}
	return &remoteTarget{
		Protocol:   proto,
		Scheme:     scheme,
		Host:       host,
		Port:       port,
		User:       userStr,
		Domain:     domainStr,
		Path:       p,
		AccountKey: accKey,
		RawURI:     raw,
	}, nil
}

// ==================== SFTP (Pure Go: x/crypto/ssh + pkg/sftp) ====================

func (s *Service) dialSFTP(ctx context.Context, tgt *remoteTarget) (*sftp.Client, *ssh.Client, string, error) {
	var auths []ssh.AuthMethod
	authMethod := "none"

	if sock := os.Getenv("SSH_AUTH_SOCK"); sock != "" {
		if agentConn, err := net.Dial("unix", sock); err == nil {
			defer agentConn.Close()
			ag := agent.NewClient(agentConn)
			auths = append(auths, ssh.PublicKeysCallback(ag.Signers))
			authMethod = "ssh-agent"
		}
	}
	if pwd, ok, _ := s.secrets.Lookup("sftp", tgt.AccountKey); ok && pwd != "" {
		auths = append(auths, ssh.Password(pwd))
		if authMethod == "none" {
			authMethod = "secret-tool"
		}
	}

	var hostKeyCB ssh.HostKeyCallback
	if s.cfg.SSHHostKeyCallback != nil {
		hostKeyCB = s.cfg.SSHHostKeyCallback
	} else {
		khPath := s.cfg.KnownHostsPath
		if khPath == "" {
			home, _ := os.UserHomeDir()
			khPath = filepath.Join(home, ".ssh", "known_hosts")
		}
		cb, err := knownhosts.New(khPath)
		if err != nil {
			return nil, nil, authMethod, fmt.Errorf("known_hosts verification unavailable (%s): %w", khPath, err)
		}
		hostKeyCB = cb
	}

	userName := tgt.User
	if userName == "" {
		userName = os.Getenv("USER")
	}
	sshCfg := &ssh.ClientConfig{
		User:            userName,
		Auth:            auths,
		HostKeyCallback: hostKeyCB,
		Timeout:         15 * time.Second,
	}

	addr := net.JoinHostPort(tgt.Host, strconv.Itoa(tgt.Port))
	var d net.Dialer
	rawConn, err := d.DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, nil, authMethod, err
	}
	c, chans, reqs, err := ssh.NewClientConn(rawConn, addr, sshCfg)
	if err != nil {
		_ = rawConn.Close()
		return nil, nil, authMethod, err
	}
	sshClient := ssh.NewClient(c, chans, reqs)
	sftpClient, err := sftp.NewClient(sshClient)
	if err != nil {
		_ = sshClient.Close()
		return nil, nil, authMethod, err
	}
	return sftpClient, sshClient, authMethod, nil
}

// ==================== SMB2 (Pure Go: hirochachacha/go-smb2) ====================

func splitSMBPath(p string) (share, rel string) {
	trimmed := strings.TrimPrefix(p, "/")
	if trimmed == "" {
		return "", ""
	}
	parts := strings.SplitN(trimmed, "/", 2)
	share = parts[0]
	if len(parts) == 2 {
		rel = strings.Trim(parts[1], "/")
	}
	return share, rel
}

func (s *Service) dialSMB(ctx context.Context, tgt *remoteTarget) (*smb2.Session, *smb2.Share, net.Conn, string, error) {
	shareName, _ := splitSMBPath(tgt.Path)
	if shareName == "" {
		return nil, nil, nil, "secret-tool", errors.New("SMB URI must include share name (smb://host/share/...)")
	}
	pwd, ok, _ := s.secrets.Lookup("smb", tgt.AccountKey)
	authMethod := "none"
	if ok && pwd != "" {
		authMethod = "secret-tool"
	}
	addr := net.JoinHostPort(tgt.Host, strconv.Itoa(tgt.Port))
	var d net.Dialer
	conn, err := d.DialContext(ctx, "tcp", addr)
	if err != nil {
		return nil, nil, nil, authMethod, err
	}
	dialer := &smb2.Dialer{
		Initiator: &smb2.NTLMInitiator{
			User:     tgt.User,
			Password: pwd,
			Domain:   tgt.Domain,
		},
	}
	sess, err := dialer.Dial(conn)
	if err != nil {
		_ = conn.Close()
		return nil, nil, nil, authMethod, err
	}
	fs, err := sess.Mount(shareName)
	if err != nil {
		_ = sess.Logoff()
		_ = conn.Close()
		return nil, nil, nil, authMethod, err
	}
	return sess, fs, conn, authMethod, nil
}

// ==================== WebDAV (Pure Go: net/http + encoding/xml) ====================

func (s *Service) webdavHTTPURL(tgt *remoteTarget, overridePath string) (string, error) {
	scheme := "https"
	if tgt.Scheme == "dav" || tgt.Scheme == "http" {
		if !s.allowInsecureHTTP() {
			return "", errors.New("refusing insecure http/dav connection without allowInsecureHTTP")
		}
		scheme = "http"
	}
	p := overridePath
	if p == "" {
		p = tgt.Path
	}
	if !strings.HasPrefix(p, "/") {
		p = "/" + p
	}
	u := &url.URL{
		Scheme: scheme,
		Host:   net.JoinHostPort(tgt.Host, strconv.Itoa(tgt.Port)),
		Path:   p,
	}
	return u.String(), nil
}

func (s *Service) webdavRequest(ctx context.Context, tgt *remoteTarget, method, overridePath string, headers map[string]string, body io.Reader) (*http.Response, string, error) {
	rawURL, err := s.webdavHTTPURL(tgt, overridePath)
	if err != nil {
		return nil, "none", err
	}
	req, err := http.NewRequestWithContext(ctx, method, rawURL, body)
	if err != nil {
		return nil, "none", err
	}
	req.Header.Set("User-Agent", "pale-flint-files/1.0")
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	authMethod := "none"
	if pwd, ok, _ := s.secrets.Lookup("webdav", tgt.AccountKey); ok && pwd != "" {
		token := base64.StdEncoding.EncodeToString([]byte(tgt.User + ":" + pwd))
		req.Header.Set("Authorization", "Basic "+token)
		authMethod = "secret-tool"
	}
	resp, err := s.client.Do(req)
	return resp, authMethod, err
}

type davMultistatus struct {
	Responses []davResponse `xml:"response"`
}

type davResponse struct {
	Href      string        `xml:"href"`
	Propstats []davPropstat `xml:"propstat"`
}

type davPropstat struct {
	Status string   `xml:"status"`
	Prop   davProp  `xml:"prop"`
}

type davProp struct {
	DisplayName   string          `xml:"displayname"`
	ContentLength int64           `xml:"getcontentlength"`
	LastModified  string          `xml:"getlastmodified"`
	ETag          string          `xml:"getetag"`
	ResourceType  davResourceType `xml:"resourcetype"`
}

type davResourceType struct {
	Collection *struct{} `xml:"collection"`
}

func parseWebDAVPropfind(body []byte, tgt *remoteTarget, showHidden bool) ([]map[string]any, error) {
	var ms davMultistatus
	if err := xml.Unmarshal(body, &ms); err != nil {
		return nil, err
	}
	reqPath := path.Clean("/" + strings.TrimPrefix(tgt.Path, "/"))
	entries := make([]map[string]any, 0, len(ms.Responses))
	for _, r := range ms.Responses {
		decodedHref := r.Href
		if u, err := url.Parse(r.Href); err == nil && u.Path != "" {
			decodedHref = u.Path
		}
		if unesc, err := url.PathUnescape(decodedHref); err == nil {
			decodedHref = unesc
		}
		cleanHref := path.Clean("/" + strings.TrimPrefix(decodedHref, "/"))
		if cleanHref == reqPath {
			continue
		}
		name := path.Base(cleanHref)
		if name == "" || name == "." || name == "/" {
			continue
		}
		if !showHidden && strings.HasPrefix(name, ".") {
			continue
		}
		var prop davProp
		for _, ps := range r.Propstats {
			if strings.Contains(ps.Status, "200") || prop.LastModified == "" {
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
		entryURI := strings.TrimRight(tgt.RawURI, "/") + "/" + url.PathEscape(name)
		sizeB := prop.ContentLength
		if isDir {
			sizeB = 0
		}
		entries = append(entries, map[string]any{
			"id":            entryURI,
			"name":          name,
			"path":          cleanHref,
			"uri":           entryURI,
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
		})
	}
	return entries, nil
}

// ==================== RPC Handlers ====================

func (s *Service) rpcTest(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		URI string `json:"uri"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid test params: %w", err)
	}
	tgt, err := parseRemoteURI(p.URI)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	t0 := time.Now()

	switch tgt.Protocol {
	case "sftp":
		sc, sshc, authMethod, err := s.dialSFTP(ctx, tgt)
		lat := time.Since(t0).Milliseconds()
		if err != nil {
			return map[string]any{"ok": false, "protocol": "sftp", "host": tgt.Host, "latencyMs": lat, "authMethod": authMethod, "error": err.Error()}, nil
		}
		defer sc.Close()
		defer sshc.Close()
		if _, err := sc.Getwd(); err != nil {
			return map[string]any{"ok": false, "protocol": "sftp", "host": tgt.Host, "latencyMs": lat, "authMethod": authMethod, "error": err.Error()}, nil
		}
		return map[string]any{"ok": true, "protocol": "sftp", "host": tgt.Host, "latencyMs": lat, "authMethod": authMethod, "error": ""}, nil

	case "smb":
		sess, fs, conn, authMethod, err := s.dialSMB(ctx, tgt)
		lat := time.Since(t0).Milliseconds()
		if err != nil {
			return map[string]any{"ok": false, "protocol": "smb", "host": tgt.Host, "latencyMs": lat, "authMethod": authMethod, "error": err.Error()}, nil
		}
		defer conn.Close()
		defer sess.Logoff()
		defer fs.Umount()
		if _, err := fs.ReadDir("."); err != nil {
			return map[string]any{"ok": false, "protocol": "smb", "host": tgt.Host, "latencyMs": lat, "authMethod": authMethod, "error": err.Error()}, nil
		}
		return map[string]any{"ok": true, "protocol": "smb", "host": tgt.Host, "latencyMs": lat, "authMethod": authMethod, "error": ""}, nil

	default: // webdav
		resp, authMethod, err := s.webdavRequest(ctx, tgt, "PROPFIND", "", map[string]string{
			"Depth":        "0",
			"Content-Type": "application/xml; charset=utf-8",
		}, strings.NewReader(propfindBody))
		lat := time.Since(t0).Milliseconds()
		if err != nil {
			return map[string]any{"ok": false, "protocol": "webdav", "host": tgt.Host, "latencyMs": lat, "authMethod": authMethod, "error": err.Error()}, nil
		}
		defer resp.Body.Close()
		_, _ = io.Copy(io.Discard, resp.Body)
		if resp.StatusCode != 200 && resp.StatusCode != 207 {
			return map[string]any{
				"ok":         false,
				"protocol":   "webdav",
				"host":       tgt.Host,
				"latencyMs":  lat,
				"authMethod": authMethod,
				"error":      fmt.Sprintf("WebDAV PROPFIND failed with HTTP %d", resp.StatusCode),
			}, nil
		}
		return map[string]any{"ok": true, "protocol": "webdav", "host": tgt.Host, "latencyMs": lat, "authMethod": authMethod, "error": ""}, nil
	}
}

func (s *Service) rpcList(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		URI        string `json:"uri"`
		ShowHidden bool   `json:"showHidden"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid remote list params: %w", err)
	}
	tgt, err := parseRemoteURI(p.URI)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}

	switch tgt.Protocol {
	case "sftp":
		sc, sshc, _, err := s.dialSFTP(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer sc.Close()
		defer sshc.Close()
		infos, err := sc.ReadDir(tgt.Path)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		entries := make([]map[string]any, 0, len(infos))
		for _, fi := range infos {
			name := fi.Name()
			if !p.ShowHidden && strings.HasPrefix(name, ".") {
				continue
			}
			isDir := fi.IsDir()
			kind, ext, arcFmt := files.ClassifyEntry(name, isDir)
			entryPath := path.Join(tgt.Path, name)
			entryURI := strings.TrimRight(tgt.RawURI, "/") + "/" + url.PathEscape(name)
			var sizeB int64
			if !isDir {
				sizeB = fi.Size()
			}
			entries = append(entries, map[string]any{
				"id":            entryURI,
				"name":          name,
				"path":          entryPath,
				"uri":           entryURI,
				"kind":          kind,
				"ext":           ext,
				"mime":          files.GuessMime(name, isDir),
				"sizeBytes":     sizeB,
				"mtimeEpoch":    float64(fi.ModTime().Unix()),
				"mtimeText":     files.FormatMtime(fi.ModTime()),
				"perms":         files.FormatPerms(fi.Mode()),
				"isHidden":      strings.HasPrefix(name, "."),
				"isArchive":     arcFmt != "",
				"archiveFormat": arcFmt,
				"isDir":         isDir,
			})
		}
		return map[string]any{"ok": true, "uri": p.URI, "protocol": "sftp", "path": tgt.Path, "entries": entries}, nil

	case "smb":
		sess, fs, conn, _, err := s.dialSMB(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer conn.Close()
		defer sess.Logoff()
		defer fs.Umount()
		_, rel := splitSMBPath(tgt.Path)
		dirTarget := rel
		if dirTarget == "" {
			dirTarget = "."
		}
		infos, err := fs.ReadDir(dirTarget)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		entries := make([]map[string]any, 0, len(infos))
		for _, fi := range infos {
			name := fi.Name()
			if name == "." || name == ".." {
				continue
			}
			if !p.ShowHidden && strings.HasPrefix(name, ".") {
				continue
			}
			isDir := fi.IsDir()
			kind, ext, arcFmt := files.ClassifyEntry(name, isDir)
			entryURI := strings.TrimRight(tgt.RawURI, "/") + "/" + url.PathEscape(name)
			var sizeB int64
			if !isDir {
				sizeB = fi.Size()
			}
			entries = append(entries, map[string]any{
				"id":            entryURI,
				"name":          name,
				"path":          path.Join(tgt.Path, name),
				"uri":           entryURI,
				"kind":          kind,
				"ext":           ext,
				"mime":          files.GuessMime(name, isDir),
				"sizeBytes":     sizeB,
				"mtimeEpoch":    float64(fi.ModTime().Unix()),
				"mtimeText":     files.FormatMtime(fi.ModTime()),
				"isHidden":      strings.HasPrefix(name, "."),
				"isArchive":     arcFmt != "",
				"archiveFormat": arcFmt,
				"isDir":         isDir,
			})
		}
		return map[string]any{"ok": true, "uri": p.URI, "protocol": "smb", "path": tgt.Path, "entries": entries}, nil

	default: // webdav
		resp, _, err := s.webdavRequest(ctx, tgt, "PROPFIND", "", map[string]string{
			"Depth":        "1",
			"Content-Type": "application/xml; charset=utf-8",
		}, strings.NewReader(propfindBody))
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer resp.Body.Close()
		body, err := io.ReadAll(io.LimitReader(resp.Body, 16*1024*1024))
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		if resp.StatusCode != 200 && resp.StatusCode != 207 {
			return map[string]any{"ok": false, "error": fmt.Sprintf("WebDAV PROPFIND failed with HTTP %d", resp.StatusCode)}, nil
		}
		entries, err := parseWebDAVPropfind(body, tgt, p.ShowHidden)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		return map[string]any{"ok": true, "uri": p.URI, "protocol": "webdav", "path": tgt.Path, "entries": entries}, nil
	}
}

func (s *Service) rpcDownload(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		URI  string `json:"uri"`
		Dest string `json:"dest"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid download params: %w", err)
	}
	tgt, err := parseRemoteURI(p.URI)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	if err := os.MkdirAll(filepath.Dir(p.Dest), 0o755); err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	out, err := os.Create(p.Dest)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	defer out.Close()

	var written int64
	switch tgt.Protocol {
	case "sftp":
		sc, sshc, _, err := s.dialSFTP(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer sc.Close()
		defer sshc.Close()
		in, err := sc.Open(tgt.Path)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer in.Close()
		written, err = io.Copy(out, in)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	case "smb":
		sess, fs, conn, _, err := s.dialSMB(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer conn.Close()
		defer sess.Logoff()
		defer fs.Umount()
		_, rel := splitSMBPath(tgt.Path)
		in, err := fs.Open(rel)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer in.Close()
		written, err = io.Copy(out, in)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	default:
		resp, _, err := s.webdavRequest(ctx, tgt, "GET", "", nil, nil)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer resp.Body.Close()
		if resp.StatusCode != 200 && resp.StatusCode != 206 {
			return map[string]any{"ok": false, "error": fmt.Sprintf("WebDAV GET failed with HTTP %d", resp.StatusCode)}, nil
		}
		written, err = io.Copy(out, resp.Body)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	}
	return map[string]any{"ok": true, "uri": p.URI, "dest": p.Dest, "bytes": written}, nil
}

func (s *Service) rpcUpload(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Src string `json:"src"`
		URI string `json:"uri"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid upload params: %w", err)
	}
	tgt, err := parseRemoteURI(p.URI)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	data, err := os.ReadFile(p.Src)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}

	switch tgt.Protocol {
	case "sftp":
		sc, sshc, _, err := s.dialSFTP(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer sc.Close()
		defer sshc.Close()
		out, err := sc.Create(tgt.Path)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		_, werr := out.Write(data)
		cerr := out.Close()
		if werr != nil {
			return map[string]any{"ok": false, "error": werr.Error()}, nil
		}
		if cerr != nil {
			return map[string]any{"ok": false, "error": cerr.Error()}, nil
		}
	case "smb":
		sess, fs, conn, _, err := s.dialSMB(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer conn.Close()
		defer sess.Logoff()
		defer fs.Umount()
		_, rel := splitSMBPath(tgt.Path)
		if err := fs.WriteFile(rel, data, 0o644); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	default:
		resp, _, err := s.webdavRequest(ctx, tgt, "PUT", "", map[string]string{
			"Content-Type": "application/octet-stream",
		}, bytes.NewReader(data))
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer resp.Body.Close()
		_, _ = io.Copy(io.Discard, resp.Body)
		if resp.StatusCode != 200 && resp.StatusCode != 201 && resp.StatusCode != 204 {
			return map[string]any{"ok": false, "error": fmt.Sprintf("WebDAV PUT failed with HTTP %d", resp.StatusCode)}, nil
		}
	}
	return map[string]any{"ok": true, "uri": p.URI, "src": p.Src, "bytes": len(data)}, nil
}

func (s *Service) rpcMkdir(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		URI string `json:"uri"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid remote mkdir params: %w", err)
	}
	tgt, err := parseRemoteURI(p.URI)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	switch tgt.Protocol {
	case "sftp":
		sc, sshc, _, err := s.dialSFTP(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer sc.Close()
		defer sshc.Close()
		if err := sc.MkdirAll(tgt.Path); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	case "smb":
		sess, fs, conn, _, err := s.dialSMB(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer conn.Close()
		defer sess.Logoff()
		defer fs.Umount()
		_, rel := splitSMBPath(tgt.Path)
		if err := fs.MkdirAll(rel, 0o755); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	default:
		resp, _, err := s.webdavRequest(ctx, tgt, "MKCOL", "", nil, nil)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer resp.Body.Close()
		if resp.StatusCode != 200 && resp.StatusCode != 201 && resp.StatusCode != 204 {
			return map[string]any{"ok": false, "error": fmt.Sprintf("WebDAV MKCOL failed with HTTP %d", resp.StatusCode)}, nil
		}
	}
	return map[string]any{"ok": true, "uri": p.URI}, nil
}

func (s *Service) rpcRename(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		URI  string `json:"uri"`
		Name string `json:"name"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid remote rename params: %w", err)
	}
	if err := validateNoControl(p.Name, "name"); err != nil || p.Name == "" || p.Name == "." || p.Name == ".." || strings.ContainsAny(p.Name, `/\`) {
		return map[string]any{"ok": false, "error": fmt.Sprintf("invalid filename: %q", p.Name)}, nil
	}
	tgt, err := parseRemoteURI(p.URI)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	dstPath := path.Join(path.Dir(strings.TrimRight(tgt.Path, "/")), p.Name)
	switch tgt.Protocol {
	case "sftp":
		sc, sshc, _, err := s.dialSFTP(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer sc.Close()
		defer sshc.Close()
		if err := sc.Rename(tgt.Path, dstPath); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	case "smb":
		sess, fs, conn, _, err := s.dialSMB(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer conn.Close()
		defer sess.Logoff()
		defer fs.Umount()
		_, srcRel := splitSMBPath(tgt.Path)
		_, dstRel := splitSMBPath(dstPath)
		if err := fs.Rename(srcRel, dstRel); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	default:
		dstURL, err := s.webdavHTTPURL(tgt, dstPath)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		resp, _, err := s.webdavRequest(ctx, tgt, "MOVE", "", map[string]string{
			"Destination": dstURL,
			"Overwrite":   "T",
		}, nil)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer resp.Body.Close()
		if resp.StatusCode != 200 && resp.StatusCode != 201 && resp.StatusCode != 204 {
			return map[string]any{"ok": false, "error": fmt.Sprintf("WebDAV MOVE failed with HTTP %d", resp.StatusCode)}, nil
		}
	}
	return map[string]any{"ok": true, "uri": p.URI, "dstPath": dstPath}, nil
}

func (s *Service) rpcDelete(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		URI string `json:"uri"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid remote delete params: %w", err)
	}
	tgt, err := parseRemoteURI(p.URI)
	if err != nil {
		return map[string]any{"ok": false, "error": err.Error()}, nil
	}
	switch tgt.Protocol {
	case "sftp":
		sc, sshc, _, err := s.dialSFTP(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer sc.Close()
		defer sshc.Close()
		if err := sc.Remove(tgt.Path); err != nil {
			if err2 := sc.RemoveDirectory(tgt.Path); err2 != nil {
				return map[string]any{"ok": false, "error": err.Error()}, nil
			}
		}
	case "smb":
		sess, fs, conn, _, err := s.dialSMB(ctx, tgt)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer conn.Close()
		defer sess.Logoff()
		defer fs.Umount()
		_, rel := splitSMBPath(tgt.Path)
		if err := fs.RemoveAll(rel); err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
	default:
		resp, _, err := s.webdavRequest(ctx, tgt, "DELETE", "", nil, nil)
		if err != nil {
			return map[string]any{"ok": false, "error": err.Error()}, nil
		}
		defer resp.Body.Close()
		if resp.StatusCode != 200 && resp.StatusCode != 202 && resp.StatusCode != 204 {
			return map[string]any{"ok": false, "error": fmt.Sprintf("WebDAV DELETE failed with HTTP %d", resp.StatusCode)}, nil
		}
	}
	return map[string]any{"ok": true, "uri": p.URI}, nil
}
