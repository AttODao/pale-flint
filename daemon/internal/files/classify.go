// SPDX-License-Identifier: GPL-3.0-or-later
package files

import (
	"bytes"
	"encoding/binary"
	"mime"
	"os"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf8"
)

type archiveSuffix struct {
	suffix string
	format string
}

var archiveSuffixes = []archiveSuffix{
	{".tar.zst", "tar.zst"},
	{".tzst", "tar.zst"},
	{".tar.gz", "tar.gz"},
	{".tgz", "tar.gz"},
	{".tar.xz", "tar.xz"},
	{".txz", "tar.xz"},
	{".tar.bz2", "tar.bz2"},
	{".tbz2", "tar.bz2"},
	{".tar", "tar"},
	{".zip", "zip"},
	{".cbz", "cbz"},
	{".7z", "7z"},
	{".rar", "rar"},
}

var imageExts = map[string]struct{}{
	"png": {}, "jpg": {}, "jpeg": {}, "webp": {}, "gif": {}, "bmp": {},
	"svg": {}, "ico": {}, "avif": {}, "tiff": {}, "tif": {}, "heic": {},
}

var videoExts = map[string]struct{}{
	"mp4": {}, "mkv": {}, "webm": {}, "mov": {}, "avi": {}, "flv": {},
	"wmv": {}, "m4v": {}, "ts": {},
}

var audioExts = map[string]struct{}{
	"mp3": {}, "flac": {}, "ogg": {}, "opus": {}, "wav": {}, "m4a": {},
	"aac": {}, "wma": {},
}

var codeExts = map[string]struct{}{
	"py": {}, "js": {}, "ts": {}, "jsx": {}, "tsx": {}, "qml": {}, "nix": {},
	"rs": {}, "go": {}, "c": {}, "h": {}, "cpp": {}, "hpp": {}, "cc": {},
	"java": {}, "kt": {}, "swift": {}, "rb": {}, "sh": {}, "bash": {}, "zsh": {},
	"fish": {}, "lua": {}, "json": {}, "yaml": {}, "yml": {}, "toml": {}, "xml": {},
	"html": {}, "htm": {}, "css": {}, "scss": {}, "sql": {}, "ini": {}, "conf": {},
	"cfg": {}, "makefile": {}, "cmake": {}, "dockerfile": {},
}

var docExts = map[string]struct{}{
	"md": {}, "txt": {}, "rst": {}, "pdf": {}, "doc": {}, "docx": {}, "odt": {},
	"rtf": {}, "xls": {}, "xlsx": {}, "ods": {}, "csv": {}, "ppt": {}, "pptx": {},
	"odp": {}, "epub": {}, "org": {}, "tex": {}, "log": {},
}

var archiveMimes = map[string]string{
	"zip":     "application/zip",
	"cbz":     "application/vnd.comicbook+zip",
	"7z":      "application/x-7z-compressed",
	"rar":     "application/vnd.rar",
	"tar":     "application/x-tar",
	"tar.zst": "application/zstd",
	"tar.gz":  "application/gzip",
	"tar.xz":  "application/x-xz",
	"tar.bz2": "application/x-bzip2",
}

// DetectArchiveFormat returns the canonical archive format string for a filename, or "".
func DetectArchiveFormat(name string) string {
	lower := strings.ToLower(filepath.Base(name))
	for _, s := range archiveSuffixes {
		if strings.HasSuffix(lower, s.suffix) {
			return s.format
		}
	}
	return ""
}

// StripArchiveSuffix strips a known archive suffix from name, or falls back to removing extension.
func StripArchiveSuffix(name string) string {
	lower := strings.ToLower(name)
	for _, s := range archiveSuffixes {
		if strings.HasSuffix(lower, s.suffix) && len(name) > len(s.suffix) {
			return name[:len(name)-len(s.suffix)]
		}
	}
	ext := filepath.Ext(name)
	if ext != "" && len(name) > len(ext) {
		return name[:len(name)-len(ext)]
	}
	return name
}

// ClassifyEntry classifies a filename into (kind, ext, archiveFormat).
func ClassifyEntry(name string, isDir bool) (kind, ext, archiveFmt string) {
	if isDir {
		return "folder", "", ""
	}
	arch := DetectArchiveFormat(name)
	if idx := strings.LastIndexByte(name, '.'); idx > 0 && idx < len(name)-1 {
		ext = strings.ToLower(name[idx+1:])
	} else if strings.HasPrefix(name, ".") {
		rest := name[1:]
		if idx := strings.LastIndexByte(rest, '.'); idx > 0 && idx < len(rest)-1 {
			ext = strings.ToLower(rest[idx+1:])
		}
	}
	if arch != "" {
		return "archive", ext, arch
	}
	if _, ok := imageExts[ext]; ok {
		return "image", ext, ""
	}
	if _, ok := videoExts[ext]; ok {
		return "video", ext, ""
	}
	if _, ok := audioExts[ext]; ok {
		return "audio", ext, ""
	}
	if _, ok := codeExts[ext]; ok {
		return "code", ext, ""
	}
	if _, ok := docExts[ext]; ok {
		return "doc", ext, ""
	}
	return "file", ext, ""
}

// GuessMime returns a MIME type string matching helpers/files-fs.
func GuessMime(name string, isDir bool) string {
	if isDir {
		return "inode/directory"
	}
	if fmtName := DetectArchiveFormat(name); fmtName != "" {
		if m, ok := archiveMimes[fmtName]; ok {
			return m
		}
	}
	if ext := filepath.Ext(name); ext != "" {
		if m := mime.TypeByExtension(strings.ToLower(ext)); m != "" {
			if idx := strings.IndexByte(m, ';'); idx >= 0 {
				return strings.TrimSpace(m[:idx])
			}
			return m
		}
	}
	return "application/octet-stream"
}

// FormatMtime formats a timestamp as "YYYY-MM-DD HH:MM".
func FormatMtime(t time.Time) string {
	if t.IsZero() {
		return ""
	}
	return t.Local().Format("2006-01-02 15:04")
}

// FormatPerms returns a standard 10-char Unix permission string (e.g. "-rw-r--r--").
func FormatPerms(mode os.FileMode) string {
	var buf [10]byte
	switch {
	case mode&os.ModeDir != 0:
		buf[0] = 'd'
	case mode&os.ModeSymlink != 0:
		buf[0] = 'l'
	case mode&os.ModeNamedPipe != 0:
		buf[0] = 'p'
	case mode&os.ModeSocket != 0:
		buf[0] = 's'
	case mode&os.ModeCharDevice != 0:
		buf[0] = 'c'
	case mode&os.ModeDevice != 0:
		buf[0] = 'b'
	default:
		buf[0] = '-'
	}
	const rwx = "rwxrwxrwx"
	perm := mode.Perm()
	for i := 0; i < 9; i++ {
		if perm&(1<<uint(8-i)) != 0 {
			buf[1+i] = rwx[i]
		} else {
			buf[1+i] = '-'
		}
	}
	if mode&os.ModeSetuid != 0 {
		if buf[3] == 'x' {
			buf[3] = 's'
		} else {
			buf[3] = 'S'
		}
	}
	if mode&os.ModeSetgid != 0 {
		if buf[6] == 'x' {
			buf[6] = 's'
		} else {
			buf[6] = 'S'
		}
	}
	if mode&os.ModeSticky != 0 {
		if buf[9] == 'x' {
			buf[9] = 't'
		} else {
			buf[9] = 'T'
		}
	}
	return string(buf[:])
}

// ParseImageDimensions inspects PNG, GIF, WEBP, or JPEG headers without external decoders.
func ParseImageDimensions(head []byte) (int, int, string, bool) {
	if len(head) >= 24 && bytes.Equal(head[:8], []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n'}) && bytes.Equal(head[12:16], []byte("IHDR")) {
		w := int(binary.BigEndian.Uint32(head[16:20]))
		h := int(binary.BigEndian.Uint32(head[20:24]))
		return w, h, "png", true
	}
	if len(head) >= 10 && (bytes.Equal(head[:6], []byte("GIF87a")) || bytes.Equal(head[:6], []byte("GIF89a"))) {
		w := int(binary.LittleEndian.Uint16(head[6:8]))
		h := int(binary.LittleEndian.Uint16(head[8:10]))
		return w, h, "gif", true
	}
	if len(head) >= 30 && bytes.Equal(head[:4], []byte("RIFF")) && bytes.Equal(head[8:12], []byte("WEBP")) {
		chunk := string(head[12:16])
		switch chunk {
		case "VP8X":
			w := 1 + (int(head[24]) | (int(head[25]) << 8) | (int(head[26]) << 16))
			h := 1 + (int(head[27]) | (int(head[28]) << 8) | (int(head[29]) << 16))
			return w, h, "webp", true
		case "VP8 ":
			w := int(binary.LittleEndian.Uint16(head[26:28]) & 0x3FFF)
			h := int(binary.LittleEndian.Uint16(head[28:30]) & 0x3FFF)
			return w, h, "webp", true
		case "VP8L":
			bits := binary.LittleEndian.Uint32(head[21:25])
			w := int(bits&0x3FFF) + 1
			h := int((bits>>14)&0x3FFF) + 1
			return w, h, "webp", true
		}
	}
	if len(head) >= 4 && head[0] == 0xFF && head[1] == 0xD8 {
		i := 2
		n := len(head)
		for i+3 < n {
			if head[i] != 0xFF {
				i++
				continue
			}
			for i < n && head[i] == 0xFF {
				i++
			}
			if i >= n {
				break
			}
			marker := head[i]
			i++
			if marker == 0xD8 || marker == 0xD9 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7) {
				continue
			}
			if i+2 > n {
				break
			}
			segLen := int(binary.BigEndian.Uint16(head[i : i+2]))
			if segLen < 2 {
				break
			}
			switch marker {
			case 0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF:
				if i+7 <= n {
					h := int(binary.BigEndian.Uint16(head[i+3 : i+5]))
					w := int(binary.BigEndian.Uint16(head[i+5 : i+7]))
					return w, h, "jpeg", true
				}
				return 0, 0, "", false
			}
			i += segLen
		}
	}
	return 0, 0, "", false
}

// PreviewBytes classifies raw file bytes into image, text, or binary preview metadata.
func PreviewBytes(raw []byte, maxBytes int) (kind, text string, truncated bool, lineCount int, imgW, imgH *int, imgFmt string) {
	if w, h, format, ok := ParseImageDimensions(raw); ok {
		return "image", "", false, 0, &w, &h, format
	}
	truncated = len(raw) > maxBytes
	chunk := raw
	if truncated {
		chunk = raw[:maxBytes]
	}
	if bytes.IndexByte(chunk, 0) >= 0 {
		return "binary", "", false, 0, nil, nil, ""
	}
	valid := false
	for trim := 0; trim < 4 && trim <= len(chunk); trim++ {
		sample := chunk[:len(chunk)-trim]
		if utf8.Valid(sample) {
			text = string(sample)
			valid = true
			break
		}
		if !truncated {
			break
		}
	}
	if !valid {
		return "binary", "", false, 0, nil, nil, ""
	}
	lineCount = strings.Count(text, "\n")
	if len(text) > 0 && !strings.HasSuffix(text, "\n") {
		lineCount++
	}
	return "text", text, truncated, lineCount, nil, nil, ""
}
