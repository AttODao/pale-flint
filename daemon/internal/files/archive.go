// SPDX-License-Identifier: GPL-3.0-or-later
package files

import (
	"archive/tar"
	"archive/zip"
	"bufio"
	"bytes"
	"compress/bzip2"
	"compress/flate"
	"compress/gzip"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/klauspost/compress/zstd"
)

const previewMaxEntryBytes = 32 * 1024 * 1024

var (
	drivePrefixRe = regexp.MustCompile(`^[A-Za-z]:`)
	junkNames     = map[string]struct{}{
		".DS_Store":   {},
		"Thumbs.db":   {},
		"__pycache__": {},
	}
)

// ArchiveSecurityError indicates a Zip-Slip or symlink/hardlink escape violation.
type ArchiveSecurityError struct {
	Reason string
}

func (e *ArchiveSecurityError) Error() string {
	return e.Reason
}

// ArchiveMember describes a single entry inside an archive.
type ArchiveMember struct {
	RawPath        string
	InnerPath      string
	IsDir          bool
	SizeBytes      int64
	PackedBytes    int64
	MtimeText      string
	Encrypted      bool
	SymlinkTarget  string
	HardlinkTarget string
}

func normalizeInnerPath(raw string) string {
	p := strings.TrimSpace(strings.ReplaceAll(raw, "\\", "/"))
	for strings.HasPrefix(p, "./") {
		p = p[2:]
	}
	return strings.Trim(p, "/")
}

// ValidateMemberPath ensures rawName cannot escape destReal (Zip-Slip protection).
func ValidateMemberPath(rawName, destReal string) (string, error) {
	if rawName == "" || strings.ContainsRune(rawName, 0) {
		return "", &ArchiveSecurityError{Reason: fmt.Sprintf("Invalid empty or NUL member path: %q", rawName)}
	}
	norm := strings.ReplaceAll(rawName, "\\", "/")
	if strings.HasPrefix(norm, "/") || drivePrefixRe.MatchString(norm) {
		return "", &ArchiveSecurityError{Reason: fmt.Sprintf("Absolute member path rejected: %q", rawName)}
	}
	rawParts := strings.Split(norm, "/")
	parts := make([]string, 0, len(rawParts))
	for _, seg := range rawParts {
		if seg == "" || seg == "." {
			continue
		}
		if seg == ".." {
			return "", &ArchiveSecurityError{Reason: fmt.Sprintf("Path traversal ('..') rejected: %q", rawName)}
		}
		parts = append(parts, seg)
	}
	if len(parts) == 0 {
		return destReal, nil
	}
	cand := filepath.Clean(filepath.Join(append([]string{destReal}, parts...)...))
	rel, err := filepath.Rel(destReal, cand)
	if err != nil || rel == ".." || strings.HasPrefix(rel, ".."+string(filepath.Separator)) || filepath.IsAbs(rel) {
		return "", &ArchiveSecurityError{Reason: fmt.Sprintf("Member path escapes destination: %q", rawName)}
	}
	return cand, nil
}

// ValidateLinkTarget ensures a symlink or hardlink target cannot escape destReal.
func ValidateLinkTarget(memberTarget, linkTarget, destReal string, isHardlink bool) error {
	if linkTarget == "" || strings.ContainsRune(linkTarget, 0) {
		return &ArchiveSecurityError{Reason: "Empty or NUL link target rejected"}
	}
	norm := strings.ReplaceAll(linkTarget, "\\", "/")
	if strings.HasPrefix(norm, "/") || drivePrefixRe.MatchString(norm) {
		return &ArchiveSecurityError{Reason: fmt.Sprintf("Absolute link target rejected: %q", linkTarget)}
	}
	var resolved string
	if isHardlink {
		resolved = filepath.Clean(filepath.Join(destReal, filepath.FromSlash(norm)))
	} else {
		resolved = filepath.Clean(filepath.Join(filepath.Dir(memberTarget), filepath.FromSlash(norm)))
	}
	rel, err := filepath.Rel(destReal, resolved)
	if err != nil || rel == ".." || strings.HasPrefix(rel, ".."+string(filepath.Separator)) || filepath.IsAbs(rel) {
		return &ArchiveSecurityError{Reason: fmt.Sprintf("Link target escapes destination: %q", linkTarget)}
	}
	return nil
}

func validateAllMembers(members []ArchiveMember, destReal string) error {
	for _, m := range members {
		target, err := ValidateMemberPath(m.RawPath, destReal)
		if err != nil {
			return err
		}
		if m.SymlinkTarget != "" {
			if err := ValidateLinkTarget(target, m.SymlinkTarget, destReal, false); err != nil {
				return err
			}
		}
		if m.HardlinkTarget != "" {
			if err := ValidateLinkTarget(target, m.HardlinkTarget, destReal, true); err != nil {
				return err
			}
		}
	}
	return nil
}

func sanitizeArchiveError(msg, password string) string {
	if password != "" && strings.Contains(msg, password) {
		return strings.ReplaceAll(msg, password, "***")
	}
	return msg
}

func computeRatioPercent(packed, unpacked int64) int {
	if unpacked <= 0 {
		return 0
	}
	ratio := int((float64(packed)/float64(unpacked))*100 + 0.5)
	if ratio < 0 {
		return 0
	}
	return ratio
}

func (s *Service) find7zz() string {
	if s.cfg.Bin7zz != "" {
		return s.cfg.Bin7zz
	}
	if env := os.Getenv("PALE_FLINT_FILES_7ZZ"); env != "" {
		return env
	}
	for _, cand := range []string{"7zz", "7z"} {
		if p, err := exec.LookPath(cand); err == nil {
			return p
		}
	}
	return ""
}

func (s *Service) findBsdtar() string {
	if s.cfg.BinBsdtar != "" {
		return s.cfg.BinBsdtar
	}
	if env := os.Getenv("PALE_FLINT_FILES_BSDTAR"); env != "" {
		return env
	}
	for _, cand := range []string{"bsdtar", "tar"} {
		if p, err := exec.LookPath(cand); err == nil {
			return p
		}
	}
	return ""
}

func (s *Service) parse7zzList(ctx context.Context, archive, password string) ([]ArchiveMember, bool, error) {
	bin := s.find7zz()
	if bin == "" {
		return nil, false, errors.New("7zz binary not found in PATH")
	}
	args := []string{"l", "-slt", "-ba"}
	var stdin io.Reader
	if password != "" {
		// Pass password via stdin prompt (never in argv).
		stdin = strings.NewReader(password + "\n")
	} else {
		args = append(args, "-p")
		stdin = bytes.NewReader(nil)
	}
	args = append(args, "--", archive)
	cmd := exec.CommandContext(ctx, bin, args...)
	cmd.Stdin = stdin
	out, err := cmd.CombinedOutput()
	if err != nil {
		return nil, false, errors.New(sanitizeArchiveError(strings.TrimSpace(string(out)), password))
	}

	var members []ArchiveMember
	anyEnc := false
	cur := make(map[string]string)
	flush := func() {
		rawPath, ok := cur["Path"]
		if !ok || rawPath == "" {
			cur = make(map[string]string)
			return
		}
		attrs := cur["Attributes"]
		folderVal := cur["Folder"]
		isDir := folderVal == "+" || strings.HasPrefix(attrs, "D")
		size, _ := strconv.ParseInt(cur["Size"], 10, 64)
		packed, _ := strconv.ParseInt(cur["Packed Size"], 10, 64)
		enc := cur["Encrypted"] == "+"
		if enc {
			anyEnc = true
		}
		mtime := cur["Modified"]
		if len(mtime) > 16 {
			mtime = mtime[:16]
		}
		members = append(members, ArchiveMember{
			RawPath:       rawPath,
			InnerPath:     normalizeInnerPath(rawPath),
			IsDir:         isDir,
			SizeBytes:     size,
			PackedBytes:   packed,
			MtimeText:     mtime,
			Encrypted:     enc,
			SymlinkTarget: cur["Symbolic Link"],
		})
		cur = make(map[string]string)
	}

	sc := bufio.NewScanner(bytes.NewReader(out))
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" {
			flush()
			continue
		}
		if k, v, ok := strings.Cut(line, " = "); ok {
			cur[strings.TrimSpace(k)] = strings.TrimSpace(v)
		}
	}
	flush()
	return members, anyEnc, nil
}

func (s *Service) readTarStream(r io.Reader) ([]ArchiveMember, error) {
	tr := tar.NewReader(r)
	var members []ArchiveMember
	for {
		hdr, err := tr.Next()
		if errors.Is(err, io.EOF) {
			break
		}
		if err != nil {
			return nil, err
		}
		isDir := hdr.Typeflag == tar.TypeDir
		size := hdr.Size
		if isDir {
			size = 0
		}
		var sym, hard string
		if hdr.Typeflag == tar.TypeSymlink {
			sym = hdr.Linkname
		} else if hdr.Typeflag == tar.TypeLink {
			hard = hdr.Linkname
		}
		members = append(members, ArchiveMember{
			RawPath:        hdr.Name,
			InnerPath:      normalizeInnerPath(hdr.Name),
			IsDir:          isDir,
			SizeBytes:      size,
			PackedBytes:    size,
			MtimeText:      FormatMtime(hdr.ModTime),
			SymlinkTarget:  sym,
			HardlinkTarget: hard,
		})
	}
	return members, nil
}

func (s *Service) readArchiveMembers(ctx context.Context, archive, format, password string) ([]ArchiveMember, bool, error) {
	switch format {
	case "zip", "cbz":
		zr, err := zip.OpenReader(archive)
		if err != nil {
			return nil, false, err
		}
		defer zr.Close()
		members := make([]ArchiveMember, 0, len(zr.File))
		anyEnc := false
		for _, f := range zr.File {
			isEnc := (f.Flags & 0x1) != 0
			if isEnc {
				anyEnc = true
			}
			mode := f.Mode()
			isDir := f.FileInfo().IsDir() || strings.HasSuffix(f.Name, "/")
			isSym := mode&os.ModeSymlink != 0
			symTarget := ""
			if isSym && !isEnc {
				if rc, err := f.Open(); err == nil {
					if b, err := io.ReadAll(io.LimitReader(rc, 4096)); err == nil {
						symTarget = string(b)
					}
					_ = rc.Close()
				}
			}
			var sizeB, packedB int64
			if !isDir {
				sizeB = int64(f.UncompressedSize64)
				packedB = int64(f.CompressedSize64)
			}
			members = append(members, ArchiveMember{
				RawPath:       f.Name,
				InnerPath:     normalizeInnerPath(f.Name),
				IsDir:         isDir,
				SizeBytes:     sizeB,
				PackedBytes:   packedB,
				MtimeText:     FormatMtime(f.Modified),
				Encrypted:     isEnc,
				SymlinkTarget: symTarget,
			})
		}
		return members, anyEnc, nil

	case "tar":
		f, err := os.Open(archive)
		if err != nil {
			return nil, false, err
		}
		defer f.Close()
		m, err := s.readTarStream(f)
		return m, false, err

	case "tar.gz":
		f, err := os.Open(archive)
		if err != nil {
			return nil, false, err
		}
		defer f.Close()
		gz, err := gzip.NewReader(f)
		if err != nil {
			return nil, false, err
		}
		defer gz.Close()
		m, err := s.readTarStream(gz)
		return m, false, err

	case "tar.bz2":
		f, err := os.Open(archive)
		if err != nil {
			return nil, false, err
		}
		defer f.Close()
		m, err := s.readTarStream(bzip2.NewReader(f))
		return m, false, err

	case "tar.zst":
		f, err := os.Open(archive)
		if err != nil {
			return nil, false, err
		}
		defer f.Close()
		dec, err := zstd.NewReader(f)
		if err != nil {
			return nil, false, err
		}
		defer dec.Close()
		m, err := s.readTarStream(dec)
		return m, false, err

	case "tar.xz":
		// Delegate tar.xz decompression to xz/bsdtar/7zz for pure-Go simplicity.
		if xzBin, err := exec.LookPath("xz"); err == nil {
			cmd := exec.CommandContext(ctx, xzBin, "-dc", archive)
			stdout, err := cmd.StdoutPipe()
			if err != nil {
				return nil, false, err
			}
			if err := cmd.Start(); err != nil {
				return nil, false, err
			}
			m, rerr := s.readTarStream(stdout)
			_ = stdout.Close()
			werr := cmd.Wait()
			if rerr != nil {
				return nil, false, rerr
			}
			if werr != nil {
				return nil, false, werr
			}
			return m, false, nil
		}
		return s.parse7zzList(ctx, archive, password)

	case "7z", "rar":
		return s.parse7zzList(ctx, archive, password)

	default:
		return nil, false, fmt.Errorf("Unsupported archive format: %s", format)
	}
}

func summarizeMembers(archive, format string, members []ArchiveMember, encrypted bool) map[string]any {
	var packedFileBytes int64
	if fi, err := os.Stat(archive); err == nil {
		packedFileBytes = fi.Size()
	}
	var unpacked int64
	fileCount := 0
	topSet := make(map[string]struct{})
	anyEnc := encrypted
	for _, m := range members {
		if m.InnerPath == "" {
			continue
		}
		top := m.InnerPath
		if idx := strings.IndexByte(top, '/'); idx >= 0 {
			top = top[:idx]
		}
		topSet[top] = struct{}{}
		if m.Encrypted {
			anyEnc = true
		}
		if !m.IsDir {
			fileCount++
			unpacked += m.SizeBytes
		}
	}
	topSorted := make([]string, 0, len(topSet))
	for k := range topSet {
		topSorted = append(topSorted, k)
	}
	sort.Strings(topSorted)
	return map[string]any{
		"ok":            true,
		"archive":       archive,
		"format":        format,
		"packedBytes":   packedFileBytes,
		"unpackedBytes": unpacked,
		"ratioPercent":  computeRatioPercent(packedFileBytes, unpacked),
		"entryCount":    fileCount,
		"encrypted":     anyEnc,
		"multiRoot":     len(topSorted) > 1,
		"topLevelNames": topSorted,
	}
}

func (s *Service) rpcArchiveInspect(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Archive  string `json:"archive"`
		Password string `json:"password"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid archive inspect params: %w", err)
	}
	archive := expandHome(p.Archive, s.resolveHome())
	format := DetectArchiveFormat(archive)
	if fi, err := os.Stat(archive); err != nil || fi.IsDir() {
		return map[string]any{"ok": false, "error": "Archive not found: " + archive, "archive": archive}, nil
	}
	if format == "" {
		return map[string]any{"ok": false, "error": "Unsupported archive format: " + archive, "archive": archive}, nil
	}
	members, enc, err := s.readArchiveMembers(ctx, archive, format, p.Password)
	if err != nil {
		return map[string]any{"ok": false, "error": sanitizeArchiveError(err.Error(), p.Password), "archive": archive, "format": format}, nil
	}
	return summarizeMembers(archive, format, members, enc), nil
}

func (s *Service) rpcArchiveList(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Archive  string `json:"archive"`
		Inner    string `json:"inner"`
		Password string `json:"password"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid archive list params: %w", err)
	}
	archive := expandHome(p.Archive, s.resolveHome())
	format := DetectArchiveFormat(archive)
	inner := normalizeInnerPath(p.Inner)
	if fi, err := os.Stat(archive); err != nil || fi.IsDir() {
		return map[string]any{"ok": false, "error": "Archive not found: " + archive, "archive": archive}, nil
	}
	if format == "" {
		return map[string]any{"ok": false, "error": "Unsupported archive format: " + archive, "archive": archive}, nil
	}
	members, enc, err := s.readArchiveMembers(ctx, archive, format, p.Password)
	if err != nil {
		return map[string]any{"ok": false, "error": sanitizeArchiveError(err.Error(), p.Password), "archive": archive, "format": format}, nil
	}

	summary := summarizeMembers(archive, format, members, enc)
	prefix := ""
	if inner != "" {
		prefix = inner + "/"
	}
	children := make(map[string]map[string]any)
	for _, m := range members {
		mp := m.InnerPath
		if mp == "" {
			continue
		}
		rest := mp
		if prefix != "" {
			if !strings.HasPrefix(mp, prefix) {
				continue
			}
			rest = mp[len(prefix):]
		}
		if rest == "" {
			continue
		}
		if idx := strings.IndexByte(rest, '/'); idx >= 0 {
			seg := rest[:idx]
			childInner := prefix + seg
			entry, exists := children[seg]
			if !exists {
				entry = map[string]any{
					"id":           childInner,
					"name":         seg,
					"innerPath":    childInner,
					"kind":         "folder",
					"ext":          "",
					"sizeBytes":    int64(0),
					"packedBytes":  int64(0),
					"ratioPercent": 0,
					"mtimeText":    m.MtimeText,
					"encrypted":    m.Encrypted,
					"isDir":        true,
				}
				children[seg] = entry
			}
			if !m.IsDir {
				entry["sizeBytes"] = entry["sizeBytes"].(int64) + m.SizeBytes
				entry["packedBytes"] = entry["packedBytes"].(int64) + m.PackedBytes
				if m.Encrypted {
					entry["encrypted"] = true
				}
			}
		} else {
			seg := rest
			childInner := prefix + seg
			if m.IsDir {
				if _, exists := children[seg]; !exists {
					children[seg] = map[string]any{
						"id":           childInner,
						"name":         seg,
						"innerPath":    childInner,
						"kind":         "folder",
						"ext":          "",
						"sizeBytes":    int64(0),
						"packedBytes":  int64(0),
						"ratioPercent": 0,
						"mtimeText":    m.MtimeText,
						"encrypted":    m.Encrypted,
						"isDir":        true,
					}
				}
			} else {
				kind, ext, _ := ClassifyEntry(seg, false)
				children[seg] = map[string]any{
					"id":           childInner,
					"name":         seg,
					"innerPath":    childInner,
					"kind":         kind,
					"ext":          ext,
					"sizeBytes":    m.SizeBytes,
					"packedBytes":  m.PackedBytes,
					"ratioPercent": computeRatioPercent(m.PackedBytes, m.SizeBytes),
					"mtimeText":    m.MtimeText,
					"encrypted":    m.Encrypted,
					"isDir":        false,
				}
			}
		}
	}

	entries := make([]map[string]any, 0, len(children))
	for _, c := range children {
		if isD, _ := c["isDir"].(bool); isD {
			c["ratioPercent"] = computeRatioPercent(c["packedBytes"].(int64), c["sizeBytes"].(int64))
		}
		entries = append(entries, c)
	}
	sort.Slice(entries, func(i, j int) bool {
		di, _ := entries[i]["isDir"].(bool)
		dj, _ := entries[j]["isDir"].(bool)
		if di != dj {
			return di
		}
		ni, _ := entries[i]["name"].(string)
		nj, _ := entries[j]["name"].(string)
		return strings.ToLower(ni) < strings.ToLower(nj)
	})

	summary["inner"] = inner
	summary["entries"] = entries
	return summary, nil
}

func (s *Service) readSingleEntryBytes(ctx context.Context, archive, format, entryPath, password string, limit int64) ([]byte, int64, error) {
	want := normalizeInnerPath(entryPath)
	if want == "" {
		return nil, 0, errors.New("empty entry path")
	}

	switch format {
	case "zip", "cbz":
		zr, err := zip.OpenReader(archive)
		if err != nil {
			return nil, 0, err
		}
		defer zr.Close()
		for _, f := range zr.File {
			if normalizeInnerPath(f.Name) == want {
				if (f.Flags & 0x1) != 0 {
					// Encrypted zip -> fallback to 7zz
					break
				}
				if int64(f.UncompressedSize64) > previewMaxEntryBytes {
					return nil, 0, errors.New("entry exceeds preview size limit")
				}
				rc, err := f.Open()
				if err != nil {
					return nil, 0, err
				}
				defer rc.Close()
				data, err := io.ReadAll(io.LimitReader(rc, limit))
				return data, int64(f.UncompressedSize64), err
			}
		}
		// Fallback to 7zz if encrypted
		if password != "" {
			return s.extractSingleEntry7zz(ctx, archive, want, password, limit)
		}
		return nil, 0, fmt.Errorf("Entry not found: %s", entryPath)

	case "tar", "tar.gz", "tar.bz2", "tar.zst":
		f, err := os.Open(archive)
		if err != nil {
			return nil, 0, err
		}
		defer f.Close()
		var r io.Reader = f
		var closers []io.Closer
		defer func() {
			for _, c := range closers {
				_ = c.Close()
			}
		}()
		switch format {
		case "tar.gz":
			gz, err := gzip.NewReader(f)
			if err != nil {
				return nil, 0, err
			}
			closers = append(closers, gz)
			r = gz
		case "tar.bz2":
			r = bzip2.NewReader(f)
		case "tar.zst":
			dec, err := zstd.NewReader(f)
			if err != nil {
				return nil, 0, err
			}
			defer dec.Close()
			r = dec
		}
		tr := tar.NewReader(r)
		for {
			hdr, err := tr.Next()
			if errors.Is(err, io.EOF) {
				break
			}
			if err != nil {
				return nil, 0, err
			}
			if normalizeInnerPath(hdr.Name) == want {
				if hdr.Size > previewMaxEntryBytes {
					return nil, 0, errors.New("entry exceeds preview size limit")
				}
				data, err := io.ReadAll(io.LimitReader(tr, limit))
				return data, hdr.Size, err
			}
		}
		return nil, 0, fmt.Errorf("Entry not found: %s", entryPath)

	default:
		return s.extractSingleEntry7zz(ctx, archive, want, password, limit)
	}
}

func (s *Service) extractSingleEntry7zz(ctx context.Context, archive, want, password string, limit int64) ([]byte, int64, error) {
	bin := s.find7zz()
	if bin == "" {
		return nil, 0, errors.New("7zz binary not found in PATH")
	}
	tmpDir, err := os.MkdirTemp("", "pf-arc-prev-*")
	if err != nil {
		return nil, 0, err
	}
	defer os.RemoveAll(tmpDir)
	_ = os.Chmod(tmpDir, 0o700)

	target, err := ValidateMemberPath(want, tmpDir)
	if err != nil {
		return nil, 0, err
	}
	args := []string{"x", "-y", "-o" + tmpDir}
	var stdin io.Reader
	if password != "" {
		stdin = strings.NewReader(password + "\n")
	} else {
		args = append(args, "-p")
		stdin = bytes.NewReader(nil)
	}
	args = append(args, archive, "--", want)
	cmd := exec.CommandContext(ctx, bin, args...)
	cmd.Stdin = stdin
	out, err := cmd.CombinedOutput()
	if err != nil {
		return nil, 0, errors.New(sanitizeArchiveError(strings.TrimSpace(string(out)), password))
	}
	fi, err := os.Stat(target)
	if err != nil {
		return nil, 0, err
	}
	f, err := os.Open(target)
	if err != nil {
		return nil, 0, err
	}
	defer f.Close()
	data, err := io.ReadAll(io.LimitReader(f, limit))
	return data, fi.Size(), err
}

func (s *Service) rpcArchivePreviewEntry(ctx context.Context, _ uint64, params json.RawMessage) (any, error) {
	var p struct {
		Archive  string `json:"archive"`
		Entry    string `json:"entry"`
		MaxBytes int    `json:"maxBytes"`
		Password string `json:"password"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid preview_entry params: %w", err)
	}
	archive := expandHome(p.Archive, s.resolveHome())
	format := DetectArchiveFormat(archive)
	maxBytes := p.MaxBytes
	if maxBytes <= 0 {
		maxBytes = 65536
	}
	if maxBytes < 256 {
		maxBytes = 256
	}
	if maxBytes > 262144 {
		maxBytes = 262144
	}
	limit := int64(maxBytes + 1)
	if limit < 65536 {
		limit = 65536
	}
	raw, sizeBytes, err := s.readSingleEntryBytes(ctx, archive, format, p.Entry, p.Password, limit)
	if err != nil {
		return map[string]any{
			"ok":      false,
			"error":   sanitizeArchiveError(err.Error(), p.Password),
			"archive": archive,
			"entry":   p.Entry,
		}, nil
	}
	kind, text, truncated, lineCount, imgW, imgH, imgFmt := PreviewBytes(raw, maxBytes)
	res := map[string]any{
		"ok":          true,
		"archive":     archive,
		"entry":       normalizeInnerPath(p.Entry),
		"sizeBytes":   sizeBytes,
		"previewKind": kind,
		"text":        text,
		"truncated":   truncated,
		"lineCount":   lineCount,
		"imageWidth":  nil,
		"imageHeight": nil,
		"imageFormat": imgFmt,
		"tempPath":    "",
	}
	if imgW != nil {
		res["imageWidth"] = *imgW
	}
	if imgH != nil {
		res["imageHeight"] = *imgH
	}
	return res, nil
}

func entryMatchesSelection(inner string, selected []string) bool {
	if len(selected) == 0 {
		return true
	}
	for _, sel := range selected {
		n := normalizeInnerPath(sel)
		if inner == n || strings.HasPrefix(inner, n+"/") {
			return true
		}
	}
	return false
}

func resolveConflictTarget(target string, isDirEntry bool, conflict string) (dest string, skip bool, err error) {
	if _, statErr := os.Lstat(target); statErr != nil {
		return target, false, nil
	}
	switch conflict {
	case "skip":
		return target, true, nil
	case "overwrite":
		if !isDirEntry {
			_ = os.RemoveAll(target)
		}
		return target, false, nil
	case "rename":
		return uniqueRenamePath(filepath.Dir(target), filepath.Base(target), isDirEntry), false, nil
	default: // "ask"
		return "", false, fmt.Errorf("File already exists: %s", target)
	}
}

// ExtractArchive safely extracts archive into destDir enforcing Zip-Slip and symlink escape protection.
func (s *Service) ExtractArchive(ctx context.Context, archive, destDir string, selected []string, smartFolder bool, conflict, password string, onProgress func(done, total int64, pct int)) (string, error) {
	format := DetectArchiveFormat(archive)
	if format == "" {
		return "", fmt.Errorf("Unsupported archive format: %s", archive)
	}
	if conflict == "" {
		conflict = "ask"
	}
	members, anyEnc, err := s.readArchiveMembers(ctx, archive, format, password)
	if err != nil {
		return "", err
	}
	summary := summarizeMembers(archive, format, members, anyEnc)
	outRoot := destDir
	if smartFolder {
		if mr, _ := summary["multiRoot"].(bool); mr {
			outRoot = filepath.Join(destDir, StripArchiveSuffix(filepath.Base(archive)))
		}
	}
	if err := os.MkdirAll(outRoot, 0o755); err != nil {
		return "", err
	}
	destReal, err := filepath.EvalSymlinks(outRoot)
	if err != nil {
		destReal = filepath.Clean(outRoot)
	}

	// Pre-validate EVERY member BEFORE writing ANY file (zero files written on security violation).
	filtered := make([]ArchiveMember, 0, len(members))
	var totalBytes int64
	for _, m := range members {
		if !entryMatchesSelection(m.InnerPath, selected) {
			continue
		}
		filtered = append(filtered, m)
		if !m.IsDir {
			totalBytes += m.SizeBytes
		}
	}
	if err := validateAllMembers(filtered, destReal); err != nil {
		return "", err
	}

	var doneBytes int64
	report := func(n int64) {
		doneBytes += n
		if onProgress != nil {
			pct := 100
			if totalBytes > 0 {
				pct = int((doneBytes * 100) / totalBytes)
				if pct > 100 {
					pct = 100
				}
			}
			onProgress(doneBytes, totalBytes, pct)
		}
	}

	// Native Go fast path for unencrypted zip, tar, tar.gz, tar.bz2, tar.zst
	if (format == "zip" || format == "cbz") && !anyEnc {
		zr, err := zip.OpenReader(archive)
		if err != nil {
			return "", err
		}
		defer zr.Close()
		for _, f := range zr.File {
			if ctx.Err() != nil {
				return "", ctx.Err()
			}
			inner := normalizeInnerPath(f.Name)
			if !entryMatchesSelection(inner, selected) {
				continue
			}
			target, err := ValidateMemberPath(f.Name, destReal)
			if err != nil {
				return "", err
			}
			isDirEntry := f.FileInfo().IsDir() || strings.HasSuffix(f.Name, "/")
			if isDirEntry {
				if err := os.MkdirAll(target, 0o755); err != nil {
					return "", err
				}
				continue
			}
			if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
				return "", err
			}
			if f.Mode()&os.ModeSymlink != 0 {
				rc, err := f.Open()
				if err != nil {
					return "", err
				}
				linkBytes, _ := io.ReadAll(io.LimitReader(rc, 4096))
				_ = rc.Close()
				linkTarget := string(linkBytes)
				if err := ValidateLinkTarget(target, linkTarget, destReal, false); err != nil {
					return "", err
				}
				finalTarget, skip, err := resolveConflictTarget(target, false, conflict)
				if err != nil {
					return "", err
				}
				if skip {
					continue
				}
				if err := os.Symlink(linkTarget, finalTarget); err != nil {
					return "", err
				}
				continue
			}
			finalTarget, skip, err := resolveConflictTarget(target, false, conflict)
			if err != nil {
				return "", err
			}
			if skip {
				continue
			}
			rc, err := f.Open()
			if err != nil {
				return "", err
			}
			mode := f.Mode().Perm()
			if mode == 0 {
				mode = 0o644
			}
			out, err := os.OpenFile(finalTarget, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, mode)
			if err != nil {
				_ = rc.Close()
				return "", err
			}
			n, cerr := io.Copy(out, rc)
			_ = rc.Close()
			if werr := out.Close(); cerr == nil {
				cerr = werr
			}
			if cerr != nil {
				return "", cerr
			}
			report(n)
		}
		return destReal, nil
	}

	if format == "tar" || format == "tar.gz" || format == "tar.bz2" || format == "tar.zst" {
		f, err := os.Open(archive)
		if err != nil {
			return "", err
		}
		defer f.Close()
		var r io.Reader = f
		switch format {
		case "tar.gz":
			gz, err := gzip.NewReader(f)
			if err != nil {
				return "", err
			}
			defer gz.Close()
			r = gz
		case "tar.bz2":
			r = bzip2.NewReader(f)
		case "tar.zst":
			dec, err := zstd.NewReader(f)
			if err != nil {
				return "", err
			}
			defer dec.Close()
			r = dec
		}
		tr := tar.NewReader(r)
		for {
			if ctx.Err() != nil {
				return "", ctx.Err()
			}
			hdr, err := tr.Next()
			if errors.Is(err, io.EOF) {
				break
			}
			if err != nil {
				return "", err
			}
			inner := normalizeInnerPath(hdr.Name)
			if !entryMatchesSelection(inner, selected) {
				continue
			}
			target, err := ValidateMemberPath(hdr.Name, destReal)
			if err != nil {
				return "", err
			}
			switch hdr.Typeflag {
			case tar.TypeDir:
				if err := os.MkdirAll(target, 0o755); err != nil {
					return "", err
				}
			case tar.TypeSymlink:
				if err := ValidateLinkTarget(target, hdr.Linkname, destReal, false); err != nil {
					return "", err
				}
				if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
					return "", err
				}
				finalTarget, skip, err := resolveConflictTarget(target, false, conflict)
				if err != nil {
					return "", err
				}
				if !skip {
					if err := os.Symlink(hdr.Linkname, finalTarget); err != nil {
						return "", err
					}
				}
			case tar.TypeLink:
				if err := ValidateLinkTarget(target, hdr.Linkname, destReal, true); err != nil {
					return "", err
				}
				linkSrc := filepath.Clean(filepath.Join(destReal, filepath.FromSlash(hdr.Linkname)))
				if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
					return "", err
				}
				finalTarget, skip, err := resolveConflictTarget(target, false, conflict)
				if err != nil {
					return "", err
				}
				if !skip {
					if err := os.Link(linkSrc, finalTarget); err != nil {
						return "", err
					}
				}
			case tar.TypeReg, tar.TypeRegA:
				if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
					return "", err
				}
				finalTarget, skip, err := resolveConflictTarget(target, false, conflict)
				if err != nil {
					return "", err
				}
				if skip {
					continue
				}
				mode := os.FileMode(hdr.Mode).Perm()
				if mode == 0 {
					mode = 0o644
				}
				out, err := os.OpenFile(finalTarget, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, mode)
				if err != nil {
					return "", err
				}
				n, cerr := io.Copy(out, tr)
				if werr := out.Close(); cerr == nil {
					cerr = werr
				}
				if cerr != nil {
					return "", cerr
				}
				report(n)
			}
		}
		return destReal, nil
	}

	// Fallback to 7zz for 7z, rar, tar.xz, and encrypted zip (into a staging dir then merge with conflict policy).
	bin := s.find7zz()
	if bin == "" {
		return "", errors.New("7zz binary not found in PATH")
	}
	stageDir, err := os.MkdirTemp("", "pf-arc-stage-*")
	if err != nil {
		return "", err
	}
	defer os.RemoveAll(stageDir)

	args := []string{"x", "-y", "-o" + stageDir}
	var stdin io.Reader
	if password != "" {
		stdin = strings.NewReader(password + "\n")
	} else {
		args = append(args, "-p")
		stdin = bytes.NewReader(nil)
	}
	args = append(args, archive)
	if len(selected) > 0 {
		args = append(args, "--")
		for _, sel := range selected {
			args = append(args, normalizeInnerPath(sel))
		}
	}
	cmd := exec.CommandContext(ctx, bin, args...)
	cmd.Stdin = stdin
	out, err := cmd.CombinedOutput()
	if err != nil {
		return "", errors.New(sanitizeArchiveError(strings.TrimSpace(string(out)), password))
	}

	// Move staged files into destReal obeying conflict policy.
	err = filepath.WalkDir(stageDir, func(p string, d os.DirEntry, werr error) error {
		if werr != nil || p == stageDir {
			return werr
		}
		rel, err := filepath.Rel(stageDir, p)
		if err != nil {
			return err
		}
		target, err := ValidateMemberPath(rel, destReal)
		if err != nil {
			return err
		}
		if d.IsDir() {
			return os.MkdirAll(target, 0o755)
		}
		if err := os.MkdirAll(filepath.Dir(target), 0o755); err != nil {
			return err
		}
		finalTarget, skip, err := resolveConflictTarget(target, false, conflict)
		if err != nil {
			return err
		}
		if skip {
			return nil
		}
		if err := movePath(p, finalTarget); err != nil {
			return err
		}
		if fi, err := os.Stat(finalTarget); err == nil {
			report(fi.Size())
		}
		return nil
	})
	return destReal, err
}

func isJunkName(name string) bool {
	if _, ok := junkNames[name]; ok {
		return true
	}
	lower := strings.ToLower(name)
	return strings.HasSuffix(lower, ".tmp") || strings.HasSuffix(lower, ".pyc")
}

// CreateArchive creates an archive in format (zip, tar.zst, tar.gz, tar.xz, 7z) with level and optional AES-256 password.
func (s *Service) CreateArchive(ctx context.Context, output, format, level string, excludeJunk bool, password string, sources []string, onProgress func(done, total int64, pct int)) error {
	if len(sources) == 0 {
		return errors.New("no source paths provided")
	}
	if format == "" {
		format = DetectArchiveFormat(output)
	}
	if format == "" {
		format = "zip"
	}
	if err := os.MkdirAll(filepath.Dir(output), 0o755); err != nil {
		return err
	}

	// Collect files to archive.
	type srcItem struct {
		absPath string
		arcName string
		info    os.FileInfo
	}
	var items []srcItem
	var totalBytes int64
	for _, raw := range sources {
		abs, err := filepath.Abs(raw)
		if err != nil {
			return err
		}
		base := filepath.Base(abs)
		lst, err := os.Lstat(abs)
		if err != nil {
			return err
		}
		if !lst.IsDir() {
			if excludeJunk && isJunkName(base) {
				continue
			}
			items = append(items, srcItem{absPath: abs, arcName: base, info: lst})
			totalBytes += lst.Size()
			continue
		}
		err = filepath.WalkDir(abs, func(p string, d os.DirEntry, werr error) error {
			if werr != nil {
				return werr
			}
			name := d.Name()
			if excludeJunk && isJunkName(name) {
				if d.IsDir() {
					return filepath.SkipDir
				}
				return nil
			}
			rel, err := filepath.Rel(filepath.Dir(abs), p)
			if err != nil {
				return err
			}
			fi, err := os.Lstat(p)
			if err != nil {
				return err
			}
			items = append(items, srcItem{absPath: p, arcName: filepath.ToSlash(rel), info: fi})
			if !fi.IsDir() {
				totalBytes += fi.Size()
			}
			return nil
		})
		if err != nil {
			return err
		}
	}

	var doneBytes int64
	report := func(n int64) {
		doneBytes += n
		if onProgress != nil {
			pct := 100
			if totalBytes > 0 {
				pct = int((doneBytes * 100) / totalBytes)
				if pct > 100 {
					pct = 100
				}
			}
			onProgress(doneBytes, totalBytes, pct)
		}
	}

	// Encrypted zip or 7z -> 7zz with AES-256 and password via stdin (never in argv!).
	if format == "7z" || (format == "zip" && password != "") {
		bin := s.find7zz()
		if bin == "" {
			return errors.New("7zz binary not found in PATH")
		}
		_ = os.Remove(output)
		lvlNum := "5"
		switch level {
		case "store":
			lvlNum = "0"
		case "fast":
			lvlNum = "1"
		case "max":
			lvlNum = "9"
		}
		args := []string{"a", "-y", "-mx=" + lvlNum}
		if format == "zip" {
			args = append(args, "-tzip")
			if password != "" {
				args = append(args, "-mem=AES256")
			}
		} else {
			args = append(args, "-t7z")
			if password != "" {
				args = append(args, "-mhe=on")
			}
		}
		var stdin io.Reader
		if password != "" {
			args = append(args, "-p")
			// 7zz prompts twice for password when -p has no inline value.
			stdin = strings.NewReader(password + "\n" + password + "\n")
		} else {
			stdin = bytes.NewReader(nil)
		}
		if excludeJunk {
			args = append(args, "-xr!.DS_Store", "-xr!Thumbs.db", "-xr!__pycache__", "-xr!*.tmp", "-xr!*.pyc")
		}
		args = append(args, "--", output)
		args = append(args, sources...)
		cmd := exec.CommandContext(ctx, bin, args...)
		cmd.Stdin = stdin
		out, err := cmd.CombinedOutput()
		if err != nil {
			return errors.New(sanitizeArchiveError(strings.TrimSpace(string(out)), password))
		}
		report(totalBytes)
		return nil
	}

	// Pure-Go unencrypted zip
	if format == "zip" {
		outF, err := os.Create(output)
		if err != nil {
			return err
		}
		defer outF.Close()
		zw := zip.NewWriter(outF)
		flateLvl := flate.DefaultCompression
		switch level {
		case "store":
			flateLvl = flate.NoCompression
		case "fast":
			flateLvl = flate.BestSpeed
		case "max":
			flateLvl = flate.BestCompression
		}
		zw.RegisterCompressor(zip.Deflate, func(w io.Writer) (io.WriteCloser, error) {
			return flate.NewWriter(w, flateLvl)
		})
		for _, it := range items {
			if ctx.Err() != nil {
				_ = zw.Close()
				return ctx.Err()
			}
			hdr, err := zip.FileInfoHeader(it.info)
			if err != nil {
				_ = zw.Close()
				return err
			}
			hdr.Name = it.arcName
			if it.info.IsDir() {
				hdr.Name += "/"
				hdr.Method = zip.Store
				if _, err := zw.CreateHeader(hdr); err != nil {
					_ = zw.Close()
					return err
				}
				continue
			}
			if level == "store" {
				hdr.Method = zip.Store
			} else {
				hdr.Method = zip.Deflate
			}
			w, err := zw.CreateHeader(hdr)
			if err != nil {
				_ = zw.Close()
				return err
			}
			if it.info.Mode()&os.ModeSymlink != 0 {
				target, _ := os.Readlink(it.absPath)
				_, _ = io.WriteString(w, target)
				continue
			}
			in, err := os.Open(it.absPath)
			if err != nil {
				_ = zw.Close()
				return err
			}
			n, cerr := io.Copy(w, in)
			_ = in.Close()
			if cerr != nil {
				_ = zw.Close()
				return cerr
			}
			report(n)
		}
		return zw.Close()
	}

	// Pure-Go tar / tar.gz / tar.zst (plus tar.xz via xz pipe)
	if format == "tar" || format == "tar.gz" || format == "tar.zst" || format == "tar.xz" {
		outF, err := os.Create(output)
		if err != nil {
			return err
		}
		defer outF.Close()

		var w io.Writer = outF
		var finishFn func() error

		switch format {
		case "tar.gz":
			gzLvl := gzip.DefaultCompression
			switch level {
			case "store":
				gzLvl = gzip.NoCompression
			case "fast":
				gzLvl = gzip.BestSpeed
			case "max":
				gzLvl = gzip.BestCompression
			}
			gz, err := gzip.NewWriterLevel(outF, gzLvl)
			if err != nil {
				return err
			}
			w = gz
			finishFn = gz.Close
		case "tar.zst":
			encLvl := zstd.SpeedDefault
			switch level {
			case "store", "fast":
				encLvl = zstd.SpeedFastest
			case "max":
				encLvl = zstd.SpeedBestCompression
			}
			enc, err := zstd.NewWriter(outF, zstd.WithEncoderLevel(encLvl))
			if err != nil {
				return err
			}
			w = enc
			finishFn = enc.Close
		case "tar.xz":
			xzBin, err := exec.LookPath("xz")
			if err != nil {
				return errors.New("xz binary not found in PATH")
			}
			cmd := exec.CommandContext(ctx, xzBin, "-c")
			cmd.Stdout = outF
			stdinPipe, err := cmd.StdinPipe()
			if err != nil {
				return err
			}
			if err := cmd.Start(); err != nil {
				return err
			}
			w = stdinPipe
			finishFn = func() error {
				_ = stdinPipe.Close()
				return cmd.Wait()
			}
		}

		tw := tar.NewWriter(w)
		for _, it := range items {
			if ctx.Err() != nil {
				_ = tw.Close()
				return ctx.Err()
			}
			linkTarget := ""
			if it.info.Mode()&os.ModeSymlink != 0 {
				linkTarget, _ = os.Readlink(it.absPath)
			}
			hdr, err := tar.FileInfoHeader(it.info, linkTarget)
			if err != nil {
				_ = tw.Close()
				return err
			}
			hdr.Name = it.arcName
			if err := tw.WriteHeader(hdr); err != nil {
				_ = tw.Close()
				return err
			}
			if it.info.IsDir() || it.info.Mode()&os.ModeSymlink != 0 {
				continue
			}
			in, err := os.Open(it.absPath)
			if err != nil {
				_ = tw.Close()
				return err
			}
			n, cerr := io.Copy(tw, in)
			_ = in.Close()
			if cerr != nil {
				_ = tw.Close()
				return cerr
			}
			report(n)
		}
		if err := tw.Close(); err != nil {
			return err
		}
		if finishFn != nil {
			return finishFn()
		}
		return nil
	}

	return fmt.Errorf("Unsupported create format: %s", format)
}

func (s *Service) rpcArchiveExtract(ctx context.Context, clientID uint64, params json.RawMessage) (any, error) {
	var p struct {
		JobID       string   `json:"jobId"`
		Archive     string   `json:"archive"`
		Dest        string   `json:"dest"`
		Entries     []string `json:"entries"`
		SmartFolder bool     `json:"smartFolder"`
		Conflict    string   `json:"conflict"`
		Password    string   `json:"password"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid archive extract params: %w", err)
	}
	home := s.resolveHome()
	archive := expandHome(p.Archive, home)
	dest := expandHome(p.Dest, home)

	jobID, jobCtx, cleanup := s.startJob(ctx, p.JobID)
	go func() {
		defer cleanup()
		s.emitJobEvent(clientID, jobID, "extract", "start", map[string]any{
			"archive": archive,
			"dest":    dest,
		})
		outDir, err := s.ExtractArchive(jobCtx, archive, dest, p.Entries, p.SmartFolder, p.Conflict, p.Password, func(done, total int64, pct int) {
			s.emitJobEvent(clientID, jobID, "extract", "progress", map[string]any{
				"bytesDone":  done,
				"bytesTotal": total,
				"percent":    pct,
			})
		})
		if err != nil {
			s.emitJobEvent(clientID, jobID, "extract", "error", map[string]any{
				"error": sanitizeArchiveError(err.Error(), p.Password),
			})
			return
		}
		s.emitJobEvent(clientID, jobID, "extract", "done", map[string]any{
			"ok":      true,
			"dest":    outDir,
			"percent": 100,
		})
	}()
	return map[string]any{"ok": true, "jobId": jobID}, nil
}

func (s *Service) rpcArchiveCreate(ctx context.Context, clientID uint64, params json.RawMessage) (any, error) {
	var p struct {
		JobID       string   `json:"jobId"`
		Output      string   `json:"output"`
		Format      string   `json:"format"`
		Level       string   `json:"level"`
		ExcludeJunk bool     `json:"excludeJunk"`
		Password    string   `json:"password"`
		Sources     []string `json:"sources"`
	}
	if err := json.Unmarshal(params, &p); err != nil {
		return nil, fmt.Errorf("invalid archive create params: %w", err)
	}
	home := s.resolveHome()
	output := expandHome(p.Output, home)
	sources := make([]string, len(p.Sources))
	for i, src := range p.Sources {
		sources[i] = expandHome(src, home)
	}

	jobID, jobCtx, cleanup := s.startJob(ctx, p.JobID)
	go func() {
		defer cleanup()
		s.emitJobEvent(clientID, jobID, "compress", "start", map[string]any{
			"output": output,
			"format": p.Format,
		})
		err := s.CreateArchive(jobCtx, output, p.Format, p.Level, p.ExcludeJunk, p.Password, sources, func(done, total int64, pct int) {
			s.emitJobEvent(clientID, jobID, "compress", "progress", map[string]any{
				"bytesDone":  done,
				"bytesTotal": total,
				"percent":    pct,
			})
		})
		if err != nil {
			s.emitJobEvent(clientID, jobID, "compress", "error", map[string]any{
				"error": sanitizeArchiveError(err.Error(), p.Password),
			})
			return
		}
		s.emitJobEvent(clientID, jobID, "compress", "done", map[string]any{
			"ok":      true,
			"output":  output,
			"percent": 100,
		})
	}()
	return map[string]any{"ok": true, "jobId": jobID}, nil
}

// Keep unused time import check clean if needed.
var _ = time.Now
