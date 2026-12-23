// SPDX-License-Identifier: GPL-3.0-or-later
package calendar

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/base64"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path"
	"regexp"
	"strings"
	"time"

	"git.attodao.cc/AttODao/pale-flint/daemon/internal/remote"
)

const (
	maxCalDAVResponseBytes = 4 * 1024 * 1024
)

var dangerousXMLRe = regexp.MustCompile(`(?i)<!\s*(?:DOCTYPE|ENTITY)\b`)

const caldavPropfindXML = `<?xml version="1.0" encoding="utf-8" ?>
<D:propfind xmlns:D="DAV:" xmlns:CS="http://calendarserver.org/ns/">
  <D:prop>
    <D:displayname/>
    <CS:getctag/>
    <D:sync-token/>
  </D:prop>
</D:propfind>`

const caldavCalendarQueryXML = `<?xml version="1.0" encoding="utf-8" ?>
<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">
  <D:prop>
    <D:getetag/>
    <C:calendar-data/>
  </D:prop>
  <C:filter>
    <C:comp-filter name="VCALENDAR">
      <C:comp-filter name="VEVENT"/>
    </C:comp-filter>
  </C:filter>
</C:calendar-query>`

func makeSyncCollectionXML(syncToken string) string {
	var buf bytes.Buffer
	buf.WriteString(`<?xml version="1.0" encoding="utf-8" ?>`)
	buf.WriteString(`<D:sync-collection xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">`)
	buf.WriteString(`<D:sync-token>`)
	_ = xml.EscapeText(&buf, []byte(syncToken))
	buf.WriteString(`</D:sync-token>`)
	buf.WriteString(`<D:sync-level>1</D:sync-level>`)
	buf.WriteString(`<D:prop><D:getetag/><C:calendar-data/></D:prop>`)
	buf.WriteString(`</D:sync-collection>`)
	return buf.String()
}

// CalDAVClient implements RFC 4791 two-way CalDAV sync and read-only webcal/.ics polling.
type CalDAVClient struct {
	secrets *remote.SecretStore
	http    *http.Client
}

// NewCalDAVClient constructs a CalDAVClient with safe TLS defaults and redirect protection.
func NewCalDAVClient(secrets *remote.SecretStore, httpClient *http.Client) *CalDAVClient {
	if secrets == nil {
		secrets = remote.NewSecretStore("", "")
	}
	if httpClient == nil {
		httpClient = &http.Client{
			Timeout: 30 * time.Second,
			Transport: &http.Transport{
				TLSClientConfig: &tls.Config{MinVersion: tls.VersionTLS12},
			},
			CheckRedirect: safeRedirectCheck,
		}
	}
	return &CalDAVClient{
		secrets: secrets,
		http:    httpClient,
	}
}

func safeRedirectCheck(req *http.Request, via []*http.Request) error {
	if len(via) >= 5 {
		return errors.New("stopped after 5 redirects")
	}
	if len(via) > 0 {
		prev := via[len(via)-1].URL
		if !sameOrigin(prev, req.URL) {
			req.Header.Del("Authorization")
		}
		// Never downgrade HTTPS -> HTTP across redirect.
		if strings.EqualFold(prev.Scheme, "https") && !strings.EqualFold(req.URL.Scheme, "https") {
			return errors.New("refusing insecure redirect downgrade from https to http")
		}
	}
	return nil
}

func sameOrigin(a, b *url.URL) bool {
	return strings.EqualFold(a.Scheme, b.Scheme) &&
		strings.EqualFold(a.Hostname(), b.Hostname()) &&
		effectivePort(a) == effectivePort(b)
}

func effectivePort(u *url.URL) string {
	if p := u.Port(); p != "" {
		return p
	}
	if strings.EqualFold(u.Scheme, "https") {
		return "443"
	}
	return "80"
}

func isLoopbackHost(host string) bool {
	h := strings.ToLower(strings.TrimSpace(host))
	return h == "localhost" || h == "127.0.0.1" || h == "::1"
}

// ValidateCalDAVURL enforces HTTPS for non-loopback hosts unless allowInsecure is true.
// Maps webcal:// -> https:// and webcals:// -> https://.
func ValidateCalDAVURL(raw string, allowInsecure bool) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "", errors.New("calendar source URL is empty")
	}
	lower := strings.ToLower(trimmed)
	if strings.HasPrefix(lower, "webcals://") {
		trimmed = "https://" + trimmed[len("webcals://"):]
	} else if strings.HasPrefix(lower, "webcal://") {
		rest := trimmed[len("webcal://"):]
		uTest, _ := url.Parse("http://" + rest)
		if uTest != nil && (allowInsecure || isLoopbackHost(uTest.Hostname())) {
			trimmed = "http://" + rest
		} else {
			trimmed = "https://" + rest
		}
	}
	u, err := url.Parse(trimmed)
	if err != nil {
		return "", err
	}
	host := u.Hostname()
	if host == "" {
		return "", errors.New("calendar source URL must include a hostname")
	}
	scheme := strings.ToLower(u.Scheme)
	if scheme == "https" {
		return u.String(), nil
	}
	if scheme == "http" && (allowInsecure || isLoopbackHost(host)) {
		return u.String(), nil
	}
	return "", fmt.Errorf("refusing insecure calendar URL scheme %q (set allowInsecure: true or use https://)", scheme)
}

func (c *CalDAVClient) resolveSecret(src Source) (string, error) {
	ref := strings.TrimSpace(src.SecretRef)
	if ref == "" {
		return "", nil
	}
	switch {
	case strings.HasPrefix(ref, "path:"):
		p := expandHome(strings.TrimPrefix(ref, "path:"))
		b, err := os.ReadFile(p)
		if err != nil {
			return "", fmt.Errorf("read passwordFile: %w", err)
		}
		return strings.TrimSpace(string(b)), nil
	case strings.HasPrefix(ref, "keyring:"):
		key := strings.TrimPrefix(ref, "keyring:")
		kind := "caldav"
		account := key
		if idx := strings.IndexByte(key, ':'); idx > 0 {
			kind = key[:idx]
			account = key[idx+1:]
		}
		secret, ok, err := c.secrets.Lookup(kind, account)
		if err != nil {
			return "", err
		}
		if !ok {
			return "", nil
		}
		return secret, nil
	default:
		// Never treat SecretRef as a plaintext secret!
		return "", fmt.Errorf("unsupported secretRef prefix (expected path: or keyring:)")
	}
}

func (c *CalDAVClient) doRequest(ctx context.Context, src Source, method, targetURL string, headers map[string]string, body io.Reader) (*http.Response, error) {
	validURL, err := ValidateCalDAVURL(targetURL, src.AllowInsecure)
	if err != nil {
		return nil, err
	}
	req, err := http.NewRequestWithContext(ctx, method, validURL, body)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "pale-flint-calendar/1.0")
	for k, v := range headers {
		req.Header.Set(k, v)
	}
	if src.Username != "" || src.SecretRef != "" {
		pwd, err := c.resolveSecret(src)
		if err != nil {
			return nil, err
		}
		if pwd != "" {
			tok := base64.StdEncoding.EncodeToString([]byte(src.Username + ":" + pwd))
			req.Header.Set("Authorization", "Basic "+tok)
		}
	}
	return c.http.Do(req)
}

func readBounded(r io.Reader) ([]byte, error) {
	limited := io.LimitReader(r, maxCalDAVResponseBytes+1)
	b, err := io.ReadAll(limited)
	if err != nil {
		return nil, err
	}
	if len(b) > maxCalDAVResponseBytes {
		return nil, fmt.Errorf("CalDAV response exceeded %d bytes", maxCalDAVResponseBytes)
	}
	return b, nil
}

type davMultistatus struct {
	Responses []davResponse `xml:"response"`
	SyncToken string        `xml:"sync-token"`
}

type davResponse struct {
	Href      string        `xml:"href"`
	Status    string        `xml:"status"`
	Propstats []davPropstat `xml:"propstat"`
}

type davPropstat struct {
	Status string  `xml:"status"`
	Prop   davProp `xml:"prop"`
}

type davProp struct {
	DisplayName  string `xml:"displayname"`
	ETag         string `xml:"getetag"`
	CTag         string `xml:"getctag"`
	SyncToken    string `xml:"sync-token"`
	CalendarData string `xml:"calendar-data"`
}

func parseMultistatus(data []byte) (davMultistatus, error) {
	if dangerousXMLRe.Match(data) {
		return davMultistatus{}, errors.New("refusing XML payload with DOCTYPE/ENTITY declaration")
	}
	var ms davMultistatus
	if err := xml.Unmarshal(data, &ms); err != nil {
		return davMultistatus{}, err
	}
	return ms, nil
}

func cleanETag(raw string) string {
	return strings.TrimSpace(raw)
}

func resolveHrefURL(baseURL, href string) string {
	base, err := url.Parse(baseURL)
	if err != nil {
		return href
	}
	ref, err := url.Parse(href)
	if err != nil {
		return href
	}
	return base.ResolveReference(ref).String()
}

func defaultEventHref(collectionURL, uid string) string {
	safe := strings.Map(func(r rune) rune {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' || r == '.' || r == '@' {
			return r
		}
		return '-'
	}, uid)
	if safe == "" {
		safe = "event"
	}
	return strings.TrimRight(collectionURL, "/") + "/" + safe + ".ics"
}

// SyncSource runs a full two-way CalDAV sync or read-only webcal/.ics poll for src.
func (c *CalDAVClient) SyncSource(ctx context.Context, store *Store, src Source) SyncStatus {
	status := SyncStatus{
		SourceID: src.ID,
		State:    "syncing",
	}
	if src.Kind == "local" || src.Kind == "builtin_holidays" {
		status.State = "ok"
		status.LastSyncUtc = time.Now().UTC().Unix()
		return status
	}
	if src.Kind == "webcal" {
		return c.syncWebcal(ctx, store, src)
	}

	baseURL, err := ValidateCalDAVURL(src.URL, src.AllowInsecure)
	if err != nil {
		return c.failSource(store, src, err)
	}

	// Step 1: Flush local dirty mutations (upsert / delete) with optimistic If-Match concurrency.
	for _, ev := range store.EventsForSource(src.ID) {
		switch ev.DirtyState {
		case "upsert":
			if err := c.pushUpsert(ctx, store, src, baseURL, ev, &status); err != nil {
				return c.failSource(store, src, err)
			}
		case "delete":
			if err := c.pushDelete(ctx, store, src, baseURL, ev, &status); err != nil {
				return c.failSource(store, src, err)
			}
		}
	}

	// Step 2: PROPFIND to fetch latest ctag/sync-token metadata.
	var newCTag, newSyncToken string
	if resp, err := c.doRequest(ctx, src, "PROPFIND", baseURL, map[string]string{
		"Depth":        "0",
		"Content-Type": "application/xml; charset=utf-8",
	}, strings.NewReader(caldavPropfindXML)); err == nil {
		body, rErr := readBounded(resp.Body)
		_ = resp.Body.Close()
		if rErr == nil && (resp.StatusCode == http.StatusOK || resp.StatusCode == http.StatusMultiStatus) {
			if ms, pErr := parseMultistatus(body); pErr == nil {
				for _, r := range ms.Responses {
					for _, ps := range r.Propstats {
						if strings.Contains(ps.Status, "200") {
							if ps.Prop.CTag != "" {
								newCTag = ps.Prop.CTag
							}
							if ps.Prop.SyncToken != "" {
								newSyncToken = ps.Prop.SyncToken
							}
						}
					}
				}
			}
		}
	}

	// Step 3: Pull remote changes via sync-collection (if we have a token) or calendar-query fallback.
	var ms davMultistatus
	usedSyncCollection := false
	if src.SyncToken != "" {
		resp, err := c.doRequest(ctx, src, "REPORT", baseURL, map[string]string{
			"Depth":        "1",
			"Content-Type": "application/xml; charset=utf-8",
		}, strings.NewReader(makeSyncCollectionXML(src.SyncToken)))
		if err == nil {
			body, rErr := readBounded(resp.Body)
			_ = resp.Body.Close()
			if rErr == nil && (resp.StatusCode == http.StatusMultiStatus || resp.StatusCode == http.StatusOK) {
				if parsed, pErr := parseMultistatus(body); pErr == nil {
					ms = parsed
					usedSyncCollection = true
					if parsed.SyncToken != "" {
						newSyncToken = parsed.SyncToken
					}
				}
			}
		}
	}

	if !usedSyncCollection {
		resp, err := c.doRequest(ctx, src, "REPORT", baseURL, map[string]string{
			"Depth":        "1",
			"Content-Type": "application/xml; charset=utf-8",
		}, strings.NewReader(caldavCalendarQueryXML))
		if err != nil {
			return c.failSource(store, src, err)
		}
		body, rErr := readBounded(resp.Body)
		_ = resp.Body.Close()
		if rErr != nil {
			return c.failSource(store, src, rErr)
		}
		if resp.StatusCode != http.StatusMultiStatus && resp.StatusCode != http.StatusOK {
			return c.failSource(store, src, fmt.Errorf("CalDAV REPORT returned HTTP %d", resp.StatusCode))
		}
		parsed, pErr := parseMultistatus(body)
		if pErr != nil {
			return c.failSource(store, src, pErr)
		}
		ms = parsed
		if parsed.SyncToken != "" {
			newSyncToken = parsed.SyncToken
		}
	}

	// Apply remote entries, preserving local dirty/conflict records without silent overwrite.
	seenHrefs := make(map[string]bool)
	existingByHref := make(map[string]Event)
	for _, ev := range store.EventsForSource(src.ID) {
		if ev.Href != "" {
			existingByHref[ev.Href] = ev
		}
	}

	for _, r := range ms.Responses {
		fullHref := resolveHrefURL(baseURL, r.Href)
		if strings.Contains(r.Status, "404") || strings.Contains(r.Status, "410") {
			if ev, ok := existingByHref[fullHref]; ok && ev.DirtyState == "clean" {
				_ = store.RemoveEventDirect(src.ID, ev.UID, ev.RecurrenceID)
				status.DeletedCount++
			}
			continue
		}
		if path.Clean(strings.TrimSuffix(r.Href, "/")) == path.Clean(strings.TrimSuffix(extractPath(baseURL), "/")) {
			continue
		}
		var prop davProp
		found200 := false
		for _, ps := range r.Propstats {
			if strings.Contains(ps.Status, "200") {
				prop = ps.Prop
				found200 = true
				break
			}
		}
		if !found200 {
			continue
		}
		seenHrefs[fullHref] = true
		icsText := prop.CalendarData
		etag := cleanETag(prop.ETag)
		if strings.TrimSpace(icsText) == "" && strings.HasSuffix(strings.ToLower(fullHref), ".ics") {
			fetched, fetchedETag, err := c.fetchResource(ctx, src, fullHref)
			if err != nil {
				continue
			}
			icsText = fetched
			if fetchedETag != "" {
				etag = fetchedETag
			}
		}
		if strings.TrimSpace(icsText) == "" {
			continue
		}
		parsedEvents, err := ParseICSEvents(icsText, src.ID)
		if err != nil {
			continue
		}
		for _, pev := range parsedEvents {
			pev.Href = fullHref
			pev.ETag = etag
			pev.DirtyState = "clean"
			if local, exists := store.GetEvent(src.ID, pev.UID, pev.RecurrenceID); exists {
				if local.DirtyState == "upsert" || local.DirtyState == "conflict" {
					if local.ETag != etag {
						local.DirtyState = "conflict"
						local.ConflictRemoteICS = pev.ICS
						_ = store.PutEventDirect(local)
						status.ConflictCount++
					}
					continue
				}
				if local.DirtyState == "delete" {
					continue
				}
			}
			_ = store.PutEventDirect(pev)
			status.UpdatedCount++
		}
	}

	// For full calendar-query snapshot, remove clean local events that vanished on server.
	if !usedSyncCollection {
		for href, ev := range existingByHref {
			if ev.DirtyState == "clean" && !seenHrefs[href] {
				_ = store.RemoveEventDirect(src.ID, ev.UID, ev.RecurrenceID)
				status.DeletedCount++
			}
		}
	}

	nowUtc := time.Now().UTC().Unix()
	src.CTag = newCTag
	if newSyncToken != "" {
		src.SyncToken = newSyncToken
	}
	src.LastSyncUtc = nowUtc
	src.LastError = ""
	_, _ = store.UpsertSource(src)

	pending, conflicts := store.SourceSyncCounts(src.ID)
	status.PendingCount = pending
	status.ConflictCount = conflicts
	status.LastSyncUtc = nowUtc
	if conflicts > 0 {
		status.State = "conflict"
	} else {
		status.State = "ok"
	}
	return status
}

func (c *CalDAVClient) pushUpsert(ctx context.Context, store *Store, src Source, baseURL string, ev Event, status *SyncStatus) error {
	targetHref := ev.Href
	if targetHref == "" {
		targetHref = defaultEventHref(baseURL, ev.UID)
	}
	icsPayload := ev.ICS
	if strings.TrimSpace(icsPayload) == "" {
		icsPayload = SerializeEvent(ev)
	}
	headers := map[string]string{
		"Content-Type": "text/calendar; charset=utf-8",
	}
	if ev.ETag != "" {
		headers["If-Match"] = ev.ETag
	}
	resp, err := c.doRequest(ctx, src, http.MethodPut, targetHref, headers, strings.NewReader(icsPayload))
	if err != nil {
		return err
	}
	_, _ = io.Copy(io.Discard, resp.Body)
	_ = resp.Body.Close()

	switch resp.StatusCode {
	case http.StatusOK, http.StatusCreated, http.StatusNoContent:
		ev.Href = targetHref
		if newETag := cleanETag(resp.Header.Get("ETag")); newETag != "" {
			ev.ETag = newETag
		}
		ev.DirtyState = "clean"
		ev.ConflictRemoteICS = ""
		status.UpdatedCount++
		return store.PutEventDirect(ev)

	case http.StatusPreconditionFailed:
		// ETag conflict! Fetch remote ICS and preserve BOTH versions — never overwrite silently.
		remoteICS, _, fErr := c.fetchResource(ctx, src, targetHref)
		if fErr == nil {
			ev.ConflictRemoteICS = remoteICS
		}
		ev.Href = targetHref
		ev.DirtyState = "conflict"
		status.ConflictCount++
		return store.PutEventDirect(ev)

	default:
		return fmt.Errorf("CalDAV PUT failed with HTTP %d", resp.StatusCode)
	}
}

func (c *CalDAVClient) pushDelete(ctx context.Context, store *Store, src Source, baseURL string, ev Event, status *SyncStatus) error {
	targetHref := ev.Href
	if targetHref == "" {
		_ = store.RemoveEventDirect(src.ID, ev.UID, ev.RecurrenceID)
		return nil
	}
	headers := map[string]string{}
	if ev.ETag != "" {
		headers["If-Match"] = ev.ETag
	}
	resp, err := c.doRequest(ctx, src, http.MethodDelete, targetHref, headers, nil)
	if err != nil {
		return err
	}
	_, _ = io.Copy(io.Discard, resp.Body)
	_ = resp.Body.Close()

	switch resp.StatusCode {
	case http.StatusOK, http.StatusNoContent, http.StatusNotFound, http.StatusGone:
		status.DeletedCount++
		return store.RemoveEventDirect(src.ID, ev.UID, ev.RecurrenceID)
	case http.StatusPreconditionFailed:
		remoteICS, _, fErr := c.fetchResource(ctx, src, targetHref)
		if fErr == nil {
			ev.ConflictRemoteICS = remoteICS
		}
		ev.DirtyState = "conflict"
		status.ConflictCount++
		return store.PutEventDirect(ev)
	default:
		return fmt.Errorf("CalDAV DELETE failed with HTTP %d", resp.StatusCode)
	}
}

func (c *CalDAVClient) fetchResource(ctx context.Context, src Source, targetURL string) (string, string, error) {
	resp, err := c.doRequest(ctx, src, http.MethodGet, targetURL, nil, nil)
	if err != nil {
		return "", "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return "", "", fmt.Errorf("GET %s returned HTTP %d", targetURL, resp.StatusCode)
	}
	b, err := readBounded(resp.Body)
	if err != nil {
		return "", "", err
	}
	return string(b), cleanETag(resp.Header.Get("ETag")), nil
}

// ResolveConflict resolves an ETag conflict safely: "keepLocal", "acceptRemote", or "duplicateLocal".
func (c *CalDAVClient) ResolveConflict(ctx context.Context, store *Store, sourceID, uid, recurrenceID, resolution string) (Event, error) {
	ev, ok := store.GetEvent(sourceID, uid, recurrenceID)
	if !ok {
		return Event{}, fmt.Errorf("event not found: %s/%s", sourceID, uid)
	}
	src, _ := store.GetSource(sourceID)

	switch resolution {
	case "acceptRemote":
		if strings.TrimSpace(ev.ConflictRemoteICS) == "" {
			return Event{}, errors.New("no remote conflict payload stored")
		}
		parsed, err := ParseICSEvents(ev.ConflictRemoteICS, sourceID)
		if err != nil || len(parsed) == 0 {
			return Event{}, fmt.Errorf("failed to parse remote conflict ICS: %w", err)
		}
		next := parsed[0]
		next.Href = ev.Href
		next.ETag = ev.ETag
		next.DirtyState = "clean"
		next.ConflictRemoteICS = ""
		// Refresh remote ETag if reachable.
		if src.Kind == "caldav" && ev.Href != "" {
			if _, etag, fErr := c.fetchResource(ctx, src, ev.Href); fErr == nil && etag != "" {
				next.ETag = etag
			}
		}
		if err := store.PutEventDirect(next); err != nil {
			return Event{}, err
		}
		return next, nil

	case "keepLocal":
		remoteETag := ""
		if src.Kind == "caldav" && ev.Href != "" {
			if _, etag, fErr := c.fetchResource(ctx, src, ev.Href); fErr == nil {
				remoteETag = etag
			}
		}
		ev.ETag = remoteETag
		ev.ConflictRemoteICS = ""
		ev.DirtyState = "upsert"
		ev.UpdatedUtc = time.Now().UTC().Unix()
		ev.ICS = SerializeEvent(ev)
		if err := store.PutEventDirect(ev); err != nil {
			return Event{}, err
		}
		if src.Kind == "caldav" && src.URL != "" {
			baseURL, err := ValidateCalDAVURL(src.URL, src.AllowInsecure)
			if err == nil {
				var st SyncStatus
				if err := c.pushUpsert(ctx, store, src, baseURL, ev, &st); err == nil {
					if updated, ok := store.GetEvent(sourceID, uid, recurrenceID); ok {
						return updated, nil
					}
				}
			}
		}
		return ev, nil

	case "duplicateLocal":
		// Keep local copy as a brand-new event UID, accept remote into the original UID.
		dup := ev
		dup.UID = newUID()
		dup.RecurrenceID = ""
		dup.Href = ""
		dup.ETag = ""
		dup.ConflictRemoteICS = ""
		dup.Summary = strings.TrimSpace(dup.Summary + " (Local Copy)")
		if src.Kind == "caldav" {
			dup.DirtyState = "upsert"
		} else {
			dup.DirtyState = "clean"
		}
		dup.UpdatedUtc = time.Now().UTC().Unix()
		dup.ICS = SerializeEvent(dup)
		if err := store.PutEventDirect(dup); err != nil {
			return Event{}, err
		}
		if strings.TrimSpace(ev.ConflictRemoteICS) != "" {
			parsed, err := ParseICSEvents(ev.ConflictRemoteICS, sourceID)
			if err == nil && len(parsed) > 0 {
				rem := parsed[0]
				rem.Href = ev.Href
				rem.ETag = ev.ETag
				rem.DirtyState = "clean"
				rem.ConflictRemoteICS = ""
				if err := store.PutEventDirect(rem); err != nil {
					return Event{}, err
				}
			}
		}
		return dup, nil

	default:
		return Event{}, fmt.Errorf("unknown conflict resolution: %s", resolution)
	}
}

func (c *CalDAVClient) syncWebcal(ctx context.Context, store *Store, src Source) SyncStatus {
	headers := map[string]string{}
	if src.CTag != "" {
		headers["If-None-Match"] = src.CTag
	}
	resp, err := c.doRequest(ctx, src, http.MethodGet, src.URL, headers, nil)
	if err != nil {
		return c.failSource(store, src, err)
	}
	defer resp.Body.Close()

	nowUtc := time.Now().UTC().Unix()
	if resp.StatusCode == http.StatusNotModified {
		src.LastSyncUtc = nowUtc
		src.LastError = ""
		_, _ = store.UpsertSource(src)
		return SyncStatus{SourceID: src.ID, State: "ok", LastSyncUtc: nowUtc}
	}
	if resp.StatusCode != http.StatusOK {
		return c.failSource(store, src, fmt.Errorf("webcal GET returned HTTP %d", resp.StatusCode))
	}
	b, err := readBounded(resp.Body)
	if err != nil {
		return c.failSource(store, src, err)
	}
	events, err := ParseICSEvents(string(b), src.ID)
	if err != nil {
		return c.failSource(store, src, err)
	}
	for _, ev := range events {
		ev.DirtyState = "clean"
		_ = store.PutEventDirect(ev)
	}
	src.CTag = cleanETag(resp.Header.Get("ETag"))
	src.LastSyncUtc = nowUtc
	src.LastError = ""
	_, _ = store.UpsertSource(src)
	return SyncStatus{
		SourceID:     src.ID,
		State:        "ok",
		LastSyncUtc:  nowUtc,
		UpdatedCount: len(events),
	}
}

func (c *CalDAVClient) failSource(store *Store, src Source, err error) SyncStatus {
	msg := err.Error()
	src.LastError = msg
	_, _ = store.UpsertSource(src)
	pending, conflicts := store.SourceSyncCounts(src.ID)
	return SyncStatus{
		SourceID:      src.ID,
		State:         "error",
		LastSyncUtc:   src.LastSyncUtc,
		LastError:     msg,
		PendingCount:  pending,
		ConflictCount: conflicts,
	}
}

func extractPath(rawURL string) string {
	u, err := url.Parse(rawURL)
	if err != nil {
		return ""
	}
	return u.Path
}
