// SPDX-License-Identifier: GPL-3.0-or-later
package remote

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"sync"

	"github.com/godbus/dbus/v5"
)

// SecretStore manages credentials via Secret Service (D-Bus org.freedesktop.secrets),
// with secret-tool CLI fallback and an optional hermetic test file override
// (PALE_FLINT_FILES_SECRET_STORE_FILE). Zero secrets ever touch files-state.json.
type SecretStore struct {
	mu        sync.Mutex
	StoreFile string
	SecretCmd string
}

// NewSecretStore creates a SecretStore respecting environment overrides.
func NewSecretStore(storeFile, secretCmd string) *SecretStore {
	if storeFile == "" {
		storeFile = os.Getenv("PALE_FLINT_FILES_SECRET_STORE_FILE")
	}
	if secretCmd == "" {
		secretCmd = os.Getenv("PALE_FLINT_FILES_SECRET_CMD")
	}
	if secretCmd == "" {
		secretCmd = "secret-tool"
	}
	return &SecretStore{
		StoreFile: storeFile,
		SecretCmd: secretCmd,
	}
}

func validateNoControl(val, label string) error {
	if strings.ContainsAny(val, "\x00\r\n") {
		return fmt.Errorf("invalid control character in %s", label)
	}
	return nil
}

func (s *SecretStore) fileKey(kind, account string) string {
	return kind + "::" + account
}

func (s *SecretStore) loadFileMap() map[string]string {
	res := make(map[string]string)
	data, err := os.ReadFile(s.StoreFile)
	if err != nil {
		return res
	}
	_ = json.Unmarshal(data, &res)
	return res
}

// AtomicWriteJSON writes JSON atomically with mode 0600.
func AtomicWriteJSON(path string, v any) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return err
	}
	b, err := json.MarshalIndent(v, "", "  ")
	if err != nil {
		return err
	}
	b = append(b, '\n')
	tmp, err := os.CreateTemp(dir, ".tmp-*.json")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	cleanup := func() {
		_ = tmp.Close()
		_ = os.Remove(tmpName)
	}
	if err := tmp.Chmod(0o600); err != nil {
		cleanup()
		return err
	}
	if _, err := tmp.Write(b); err != nil {
		cleanup()
		return err
	}
	if err := tmp.Sync(); err != nil {
		cleanup()
		return err
	}
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpName)
		return err
	}
	if err := os.Rename(tmpName, path); err != nil {
		_ = os.Remove(tmpName)
		return err
	}
	return os.Chmod(path, 0o600)
}

type dbusSecret struct {
	Session     dbus.ObjectPath
	Parameters  []byte
	Value       []byte
	ContentType string
}

func dbusOpenSession(conn *dbus.Conn) (dbus.ObjectPath, error) {
	svc := conn.Object("org.freedesktop.secrets", "/org/freedesktop/secrets")
	var out dbus.Variant
	var session dbus.ObjectPath
	err := svc.Call("org.freedesktop.Secret.Service.OpenSession", 0, "plain", dbus.MakeVariant("")).Store(&out, &session)
	return session, err
}

func dbusStoreSecret(kind, account, secret string) error {
	conn, err := dbus.ConnectSessionBus()
	if err != nil {
		return err
	}
	defer conn.Close()

	session, err := dbusOpenSession(conn)
	if err != nil {
		return err
	}
	defer func() {
		_ = conn.Object("org.freedesktop.secrets", session).Call("org.freedesktop.Secret.Session.Close", 0).Err
	}()

	collPath := dbus.ObjectPath("/org/freedesktop/secrets/aliases/default")
	coll := conn.Object("org.freedesktop.secrets", collPath)
	props := map[string]dbus.Variant{
		"org.freedesktop.Secret.Item.Label": dbus.MakeVariant(fmt.Sprintf("pale-flint-files (%s: %s)", kind, account)),
		"org.freedesktop.Secret.Item.Attributes": dbus.MakeVariant(map[string]string{
			"application": "pale-flint-files",
			"kind":        kind,
			"account":     account,
		}),
	}
	sec := dbusSecret{
		Session:     session,
		Parameters:  []byte{},
		Value:       []byte(secret),
		ContentType: "text/plain",
	}
	var itemPath, promptPath dbus.ObjectPath
	if err := coll.Call("org.freedesktop.Secret.Collection.CreateItem", 0, props, sec, true).Store(&itemPath, &promptPath); err != nil {
		return err
	}
	if promptPath != "" && promptPath != "/" {
		return errors.New("secret service requires interactive unlock")
	}
	return nil
}

func dbusLookupSecret(kind, account string) (string, bool, error) {
	conn, err := dbus.ConnectSessionBus()
	if err != nil {
		return "", false, err
	}
	defer conn.Close()

	session, err := dbusOpenSession(conn)
	if err != nil {
		return "", false, err
	}
	defer func() {
		_ = conn.Object("org.freedesktop.secrets", session).Call("org.freedesktop.Secret.Session.Close", 0).Err
	}()

	svc := conn.Object("org.freedesktop.secrets", "/org/freedesktop/secrets")
	attrs := map[string]string{
		"application": "pale-flint-files",
		"kind":        kind,
		"account":     account,
	}
	var unlocked, locked []dbus.ObjectPath
	if err := svc.Call("org.freedesktop.Secret.Service.SearchItems", 0, attrs).Store(&unlocked, &locked); err != nil {
		return "", false, err
	}
	if len(unlocked) == 0 {
		return "", false, nil
	}
	item := conn.Object("org.freedesktop.secrets", unlocked[0])
	var sec dbusSecret
	if err := item.Call("org.freedesktop.Secret.Item.GetSecret", 0, session).Store(&sec); err != nil {
		return "", false, err
	}
	return string(sec.Value), true, nil
}

func dbusClearSecret(kind, account string) error {
	conn, err := dbus.ConnectSessionBus()
	if err != nil {
		return err
	}
	defer conn.Close()

	svc := conn.Object("org.freedesktop.secrets", "/org/freedesktop/secrets")
	attrs := map[string]string{
		"application": "pale-flint-files",
		"kind":        kind,
		"account":     account,
	}
	var unlocked, locked []dbus.ObjectPath
	if err := svc.Call("org.freedesktop.Secret.Service.SearchItems", 0, attrs).Store(&unlocked, &locked); err != nil {
		return err
	}
	for _, p := range unlocked {
		var prompt dbus.ObjectPath
		_ = conn.Object("org.freedesktop.secrets", p).Call("org.freedesktop.Secret.Item.Delete", 0).Store(&prompt)
	}
	return nil
}

// Store saves a secret under (kind, account).
func (s *SecretStore) Store(kind, account, secret string) error {
	if err := validateNoControl(kind, "kind"); err != nil {
		return err
	}
	if err := validateNoControl(account, "account"); err != nil {
		return err
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	if s.StoreFile != "" {
		m := s.loadFileMap()
		m[s.fileKey(kind, account)] = secret
		return AtomicWriteJSON(s.StoreFile, m)
	}
	if s.SecretCmd == "secret-tool" && os.Getenv("PALE_FLINT_FILES_SECRET_CMD") == "" {
		if err := dbusStoreSecret(kind, account, secret); err == nil {
			return nil
		}
	}
	cmd := exec.Command(
		s.SecretCmd, "store",
		fmt.Sprintf("--label=pale-flint-files (%s: %s)", kind, account),
		"application", "pale-flint-files",
		"kind", kind,
		"account", account,
	)
	cmd.Stdin = strings.NewReader(secret)
	out, err := cmd.CombinedOutput()
	if err != nil {
		return fmt.Errorf("secret-tool store failed: %s", strings.TrimSpace(string(out)))
	}
	return nil
}

// Lookup retrieves a secret for (kind, account). Returns ("", false, nil) if not found.
func (s *SecretStore) Lookup(kind, account string) (string, bool, error) {
	if err := validateNoControl(kind, "kind"); err != nil {
		return "", false, err
	}
	if err := validateNoControl(account, "account"); err != nil {
		return "", false, err
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	if s.StoreFile != "" {
		m := s.loadFileMap()
		v, ok := m[s.fileKey(kind, account)]
		return v, ok, nil
	}
	if s.SecretCmd == "secret-tool" && os.Getenv("PALE_FLINT_FILES_SECRET_CMD") == "" {
		if v, ok, err := dbusLookupSecret(kind, account); err == nil {
			return v, ok, nil
		}
	}
	cmd := exec.Command(
		s.SecretCmd, "lookup",
		"application", "pale-flint-files",
		"kind", kind,
		"account", account,
	)
	var stdout, stderr bytes.Buffer
	cmd.Stdout = &stdout
	cmd.Stderr = &stderr
	if err := cmd.Run(); err != nil {
		return "", false, nil
	}
	val := strings.TrimRight(stdout.String(), "\r\n")
	if val == "" {
		return "", false, nil
	}
	return val, true, nil
}

// Clear removes a secret for (kind, account).
func (s *SecretStore) Clear(kind, account string) error {
	if err := validateNoControl(kind, "kind"); err != nil {
		return err
	}
	if err := validateNoControl(account, "account"); err != nil {
		return err
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	if s.StoreFile != "" {
		m := s.loadFileMap()
		delete(m, s.fileKey(kind, account))
		return AtomicWriteJSON(s.StoreFile, m)
	}
	if s.SecretCmd == "secret-tool" && os.Getenv("PALE_FLINT_FILES_SECRET_CMD") == "" {
		if err := dbusClearSecret(kind, account); err == nil {
			return nil
		}
	}
	cmd := exec.Command(
		s.SecretCmd, "clear",
		"application", "pale-flint-files",
		"kind", kind,
		"account", account,
	)
	_ = cmd.Run()
	return nil
}
