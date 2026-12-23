// SPDX-License-Identifier: GPL-3.0-or-later
package remote

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/pkg/sftp"
	"golang.org/x/crypto/ssh"
)

func TestBookmarksStripSecretsAndSecretStore(t *testing.T) {
	stateDir := t.TempDir()
	secFile := filepath.Join(stateDir, "secrets.json")
	sec := NewSecretStore(secFile, "")
	svc := New(nil, Config{StateDir: stateDir, SecretStore: sec})

	// Save bookmark with forbidden secret keys -> must be stripped from files-state.json
	rawParams, _ := json.Marshal(map[string]any{
		"id":       "bm1",
		"label":    "Work SFTP",
		"uri":      "sftp://alice@example.local/data",
		"password": "SUPER_SECRET_PASSWORD",
		"token":    "LEAKY_TOKEN",
	})
	res, err := svc.rpcBookmarksSave(context.Background(), 0, rawParams)
	if err != nil {
		t.Fatalf("bookmarks_save: %v", err)
	}
	if res.(map[string]any)["ok"] != true {
		t.Fatalf("expected ok: %v", res)
	}
	stateRaw, err := os.ReadFile(filepath.Join(stateDir, "files-state.json"))
	if err != nil {
		t.Fatalf("read files-state.json: %v", err)
	}
	if strings.Contains(string(stateRaw), "SUPER_SECRET_PASSWORD") || strings.Contains(string(stateRaw), "LEAKY_TOKEN") {
		t.Fatalf("secret leaked into files-state.json: %s", string(stateRaw))
	}

	// SecretStore round-trip
	if err := sec.Store("sftp", "alice@example.local", "pw123"); err != nil {
		t.Fatalf("secret store: %v", err)
	}
	got, ok, err := sec.Lookup("sftp", "alice@example.local")
	if err != nil || !ok || got != "pw123" {
		t.Fatalf("secret lookup mismatch: %q %v %v", got, ok, err)
	}
	if err := sec.Clear("sftp", "alice@example.local"); err != nil {
		t.Fatalf("secret clear: %v", err)
	}
	if _, ok, _ := sec.Lookup("sftp", "alice@example.local"); ok {
		t.Fatalf("expected secret cleared")
	}
}

func TestLoopbackWebDAV(t *testing.T) {
	var mu sync.Mutex
	store := map[string][]byte{
		"/docs/readme.txt": []byte("hello webdav"),
	}
	dirs := map[string]bool{"/": true, "/docs": true}

	ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		p := r.URL.Path
		switch r.Method {
		case "PROPFIND":
			w.Header().Set("Content-Type", "application/xml; charset=utf-8")
			w.WriteHeader(207)
			if r.Header.Get("Depth") == "0" {
				_, _ = io.WriteString(w, fmt.Sprintf(`<?xml version="1.0"?><d:multistatus xmlns:d="DAV:"><d:response><d:href>%s</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>`, p))
				return
			}
			var sb strings.Builder
			sb.WriteString(`<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">`)
			sb.WriteString(fmt.Sprintf(`<d:response><d:href>%s</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>`, p))
			for k, v := range store {
				if strings.HasPrefix(k, strings.TrimRight(p, "/")+"/") {
					sb.WriteString(fmt.Sprintf(`<d:response><d:href>%s</d:href><d:propstat><d:prop><d:getcontentlength>%d</d:getcontentlength><d:getetag>"e1"</d:getetag><d:resourcetype/></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>`, k, len(v)))
				}
			}
			sb.WriteString(`</d:multistatus>`)
			_, _ = io.WriteString(w, sb.String())
		case "GET":
			if data, ok := store[p]; ok {
				w.WriteHeader(200)
				_, _ = w.Write(data)
				return
			}
			w.WriteHeader(404)
		case "PUT":
			b, _ := io.ReadAll(r.Body)
			store[p] = b
			w.WriteHeader(201)
		case "MKCOL":
			dirs[p] = true
			w.WriteHeader(201)
		case "MOVE":
			dst := r.Header.Get("Destination")
			idx := strings.Index(dst, "/docs")
			if idx >= 0 {
				dstPath := dst[idx:]
				store[dstPath] = store[p]
				delete(store, p)
				w.WriteHeader(204)
				return
			}
			w.WriteHeader(400)
		case "DELETE":
			delete(store, p)
			w.WriteHeader(204)
		default:
			w.WriteHeader(405)
		}
	}))
	defer ts.Close()

	stateDir := t.TempDir()
	svc := New(nil, Config{
		StateDir:          stateDir,
		AllowInsecureHTTP: true,
		SecretStore:       NewSecretStore(filepath.Join(stateDir, "sec.json"), ""),
	})
	davBase := strings.Replace(ts.URL, "http://", "dav://", 1) + "/docs"

	ctx := context.Background()
	call := func(fn func(context.Context, uint64, json.RawMessage) (any, error), p map[string]any) map[string]any {
		b, _ := json.Marshal(p)
		res, err := fn(ctx, 0, b)
		if err != nil {
			t.Fatalf("rpc err: %v", err)
		}
		return res.(map[string]any)
	}

	if res := call(svc.rpcTest, map[string]any{"uri": davBase}); res["ok"] != true {
		t.Fatalf("webdav test failed: %v", res)
	}
	listRes := call(svc.rpcList, map[string]any{"uri": davBase})
	if listRes["ok"] != true || len(listRes["entries"].([]map[string]any)) != 1 {
		t.Fatalf("webdav list failed: %v", listRes)
	}

	dlPath := filepath.Join(t.TempDir(), "readme.txt")
	if res := call(svc.rpcDownload, map[string]any{"uri": davBase + "/readme.txt", "dest": dlPath}); res["ok"] != true {
		t.Fatalf("webdav download failed: %v", res)
	}
	got, _ := os.ReadFile(dlPath)
	if string(got) != "hello webdav" {
		t.Fatalf("unexpected downloaded content: %q", string(got))
	}

	upSrc := filepath.Join(t.TempDir(), "up.txt")
	_ = os.WriteFile(upSrc, []byte("uploaded"), 0o644)
	if res := call(svc.rpcUpload, map[string]any{"src": upSrc, "uri": davBase + "/up.txt"}); res["ok"] != true {
		t.Fatalf("webdav upload failed: %v", res)
	}
	if res := call(svc.rpcRename, map[string]any{"uri": davBase + "/up.txt", "name": "moved.txt"}); res["ok"] != true {
		t.Fatalf("webdav rename failed: %v", res)
	}
	if res := call(svc.rpcDelete, map[string]any{"uri": davBase + "/moved.txt"}); res["ok"] != true {
		t.Fatalf("webdav delete failed: %v", res)
	}
}

func TestLoopbackSFTP(t *testing.T) {
	// Spin up an in-process loopback SSH + SFTP server using x/crypto/ssh + pkg/sftp.
	_, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatalf("keygen: %v", err)
	}
	hostSigner, err := ssh.NewSignerFromKey(priv)
	if err != nil {
		t.Fatalf("signer: %v", err)
	}

	sftpRoot := t.TempDir()
	_ = os.WriteFile(filepath.Join(sftpRoot, "hello.txt"), []byte("from-sftp"), 0o644)

	sshCfg := &ssh.ServerConfig{
		PasswordCallback: func(c ssh.ConnMetadata, pass []byte) (*ssh.Permissions, error) {
			if c.User() == "tester" && string(pass) == "sftp-pass" {
				return nil, nil
			}
			return nil, fmt.Errorf("bad creds")
		},
	}
	sshCfg.AddHostKey(hostSigner)

	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	defer ln.Close()

	go func() {
		for {
			nConn, err := ln.Accept()
			if err != nil {
				return
			}
			go func(c net.Conn) {
				defer c.Close()
				_, chans, reqs, err := ssh.NewServerConn(c, sshCfg)
				if err != nil {
					return
				}
				go ssh.DiscardRequests(reqs)
				for newChan := range chans {
					if newChan.ChannelType() != "session" {
						_ = newChan.Reject(ssh.UnknownChannelType, "unknown")
						continue
					}
					ch, requests, err := newChan.Accept()
					if err != nil {
						continue
					}
					go func(in <-chan *ssh.Request) {
						for req := range in {
							if req.Type == "subsystem" && len(req.Payload) >= 4 && string(req.Payload[4:]) == "sftp" {
								_ = req.Reply(true, nil)
							} else {
								_ = req.Reply(false, nil)
							}
						}
					}(requests)
					srv, err := sftp.NewServer(ch, sftp.WithServerWorkingDirectory(sftpRoot))
					if err == nil {
						_ = srv.Serve()
					}
					_ = ch.Close()
				}
			}(nConn)
		}
	}()

	stateDir := t.TempDir()
	sec := NewSecretStore(filepath.Join(stateDir, "sec.json"), "")
	_ = sec.Store("sftp", "tester@127.0.0.1", "sftp-pass")

	svc := New(nil, Config{
		StateDir:           stateDir,
		SecretStore:        sec,
		SSHHostKeyCallback: ssh.FixedHostKey(hostSigner.PublicKey()),
	})

	addr := ln.Addr().String()
	uriBase := fmt.Sprintf("sftp://tester@%s%s", addr, sftpRoot)
	ctx := context.Background()

	bTest, _ := json.Marshal(map[string]any{"uri": uriBase})
	testRes, err := svc.rpcTest(ctx, 0, bTest)
	if err != nil || testRes.(map[string]any)["ok"] != true {
		t.Fatalf("sftp test failed: %v %v", testRes, err)
	}

	bList, _ := json.Marshal(map[string]any{"uri": uriBase})
	listRes, err := svc.rpcList(ctx, 0, bList)
	if err != nil || listRes.(map[string]any)["ok"] != true {
		t.Fatalf("sftp list failed: %v %v", listRes, err)
	}
	entries := listRes.(map[string]any)["entries"].([]map[string]any)
	if len(entries) != 1 || entries[0]["name"] != "hello.txt" {
		t.Fatalf("unexpected sftp entries: %v", entries)
	}

	dlPath := filepath.Join(t.TempDir(), "hello.txt")
	bDl, _ := json.Marshal(map[string]any{"uri": uriBase + "/hello.txt", "dest": dlPath})
	dlRes, err := svc.rpcDownload(ctx, 0, bDl)
	if err != nil || dlRes.(map[string]any)["ok"] != true {
		t.Fatalf("sftp download failed: %v %v", dlRes, err)
	}
	got, _ := os.ReadFile(dlPath)
	if string(got) != "from-sftp" {
		t.Fatalf("sftp downloaded content mismatch: %q", string(got))
	}
}

func TestSMBPathParsing(t *testing.T) {
	tgt, err := parseRemoteURI("smb://WORKGROUP;alice@nas.local/Media/Photos")
	if err != nil {
		t.Fatalf("parseRemoteURI: %v", err)
	}
	if tgt.Protocol != "smb" || tgt.Domain != "WORKGROUP" || tgt.User != "alice" || tgt.Port != 445 {
		t.Fatalf("unexpected smb target: %+v", tgt)
	}
	share, rel := splitSMBPath(tgt.Path)
	if share != "Media" || rel != "Photos" {
		t.Fatalf("unexpected splitSMBPath: %q %q", share, rel)
	}
}

func TestDialSFTPClosesSSHAgentConn(t *testing.T) {
	dir := t.TempDir()
	agentSock := filepath.Join(dir, "ssh-agent.sock")
	ln, err := net.Listen("unix", agentSock)
	if err != nil {
		t.Fatalf("listen mock ssh-agent: %v", err)
	}
	defer ln.Close()

	closedCh := make(chan struct{}, 1)
	go func() {
		conn, err := ln.Accept()
		if err != nil {
			return
		}
		defer conn.Close()
		buf := make([]byte, 64)
		for {
			if _, rerr := conn.Read(buf); rerr != nil {
				closedCh <- struct{}{}
				return
			}
		}
	}()

	t.Setenv("SSH_AUTH_SOCK", agentSock)

	// Point at a guaranteed-failing known_hosts path so dialSFTP exits immediately after dialing agentConn.
	svc := New(nil, Config{
		StateDir:       dir,
		KnownHostsPath: filepath.Join(dir, "missing_known_hosts"),
	})
	tgt, err := parseRemoteURI("sftp://alice@127.0.0.1:22/tmp")
	if err != nil {
		t.Fatalf("parseRemoteURI: %v", err)
	}
	_, _, _, _ = svc.dialSFTP(context.Background(), tgt)

	select {
	case <-closedCh:
	case <-time.After(2 * time.Second):
		t.Fatalf("expected dialSFTP to close ssh-agent unix socket connection")
	}
}
