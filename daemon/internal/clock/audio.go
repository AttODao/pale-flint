// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"context"
	"fmt"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

// DefaultMaxRingDuration caps unbounded alarm/timer ringing before auto-stopping.
const DefaultMaxRingDuration = 10 * time.Minute

// PlayerFunc plays a chime/alarm until ctx is cancelled, applying logarithmic fadeSec ramp.
type PlayerFunc func(ctx context.Context, soundID string, fadeSec int)

// LogFadeGain returns a logarithmic volume gain in [0.05, 1.0] for elapsed out of total.
func LogFadeGain(elapsed, total time.Duration) float64 {
	if total <= 0 {
		return 1.0
	}
	if elapsed <= 0 {
		return 0.05
	}
	if elapsed >= total {
		return 1.0
	}
	frac := float64(elapsed) / float64(total)
	// Logarithmic perceptual curve: 0.05 * 20^frac maps 0->0.05, 0.5->~0.22, 1->1.0.
	return 0.05 * math.Pow(20.0, frac)
}

func isRegularFile(path string) bool {
	if path == "" {
		return false
	}
	info, err := os.Stat(path)
	return err == nil && !info.IsDir()
}

func sanitizeSoundID(soundID string) string {
	s := strings.TrimSpace(soundID)
	s = strings.TrimSuffix(s, ".wav")
	if s == "" || strings.Contains(s, "..") || strings.ContainsAny(s, `/\`) {
		return ""
	}
	for i := 0; i < len(s); i++ {
		if s[i] < 0x20 || s[i] == 0x7f {
			return ""
		}
	}
	return s
}

// ResolveSoundFile maps soundID to a real packaged WAV tone file.
// Falls back to mineral-pulse.wav, parent notify-chime.wav, or freedesktop alarm-clock-elapsed.oga.
func ResolveSoundFile(soundDir, soundID string) string {
	dir := strings.TrimSpace(soundDir)
	if dir == "" {
		dir = strings.TrimSpace(os.Getenv("PALE_FLINT_SOUND_DIR"))
	}
	cleanID := sanitizeSoundID(soundID)

	var candidates []string
	appendFromDir := func(d string) {
		if d == "" {
			return
		}
		if cleanID != "" {
			candidates = append(candidates, filepath.Join(d, cleanID+".wav"))
		}
		candidates = append(candidates, filepath.Join(d, "mineral-pulse.wav"))
		candidates = append(candidates, filepath.Join(filepath.Dir(d), "notify-chime.wav"))
	}

	if dir != "" {
		appendFromDir(dir)
	}
	if exe, err := os.Executable(); err == nil && exe != "" {
		exeDir := filepath.Dir(exe)
		appendFromDir(filepath.Join(exeDir, "..", "share", "pale-flint", "sounds"))
	}
	candidates = append(candidates, "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga")

	for _, c := range candidates {
		if isRegularFile(c) {
			return c
		}
	}
	return ""
}

func buildPWPlayArgs(isPWCat bool, soundFile string, gain float64) []string {
	if gain < 0.05 {
		gain = 0.05
	}
	if gain > 1.0 {
		gain = 1.0
	}
	volArg := fmt.Sprintf("--volume=%.2f", gain)
	if isPWCat {
		return []string{"--playback", volArg, "--media-role=Alarm", soundFile}
	}
	return []string{volArg, "--media-role=Alarm", soundFile}
}

type audioStream struct {
	cancel context.CancelFunc
	gen    uint64
}

// AudioPlayer manages concurrent alarm/timer audio streams keyed by streamKey
// (e.g. "alarm:<id>", "timer:<id>") so stopping one never cancels another.
type AudioPlayer struct {
	mu       sync.Mutex
	streams  map[string]*audioStream
	nextGen  uint64
	soundDir string
	playFn   PlayerFunc
}

// NewAudioPlayer creates an AudioPlayer using direct PipeWire (`pw-play`/`pw-cat`) playback.
func NewAudioPlayer(playFn PlayerFunc) *AudioPlayer {
	return NewAudioPlayerWithDir("", playFn)
}

// NewAudioPlayerWithDir creates an AudioPlayer resolving packaged WAV tones from soundDir.
func NewAudioPlayerWithDir(soundDir string, playFn PlayerFunc) *AudioPlayer {
	return &AudioPlayer{
		streams:  make(map[string]*audioStream),
		soundDir: strings.TrimSpace(soundDir),
		playFn:   playFn,
	}
}

// Start begins playing soundID on the default stream, cancelling any prior default stream.
func (p *AudioPlayer) Start(soundID string, fadeSec int) {
	p.StartStream("default", soundID, fadeSec)
}

// StartStream begins playing soundID under streamKey, cancelling only a prior stream with the same key.
func (p *AudioPlayer) StartStream(streamKey, soundID string, fadeSec int) {
	if strings.TrimSpace(streamKey) == "" {
		streamKey = "default"
	}
	ctx, cancel := context.WithCancel(context.Background())

	p.mu.Lock()
	if p.streams == nil {
		p.streams = make(map[string]*audioStream)
	}
	var prevCancel context.CancelFunc
	if prev, ok := p.streams[streamKey]; ok {
		prevCancel = prev.cancel
	}
	p.nextGen++
	gen := p.nextGen
	p.streams[streamKey] = &audioStream{cancel: cancel, gen: gen}
	playFn := p.playFn
	soundDir := p.soundDir
	p.mu.Unlock()

	if prevCancel != nil {
		prevCancel()
	}

	go func() {
		defer func() {
			cancel()
			p.mu.Lock()
			if cur, ok := p.streams[streamKey]; ok && cur.gen == gen {
				delete(p.streams, streamKey)
			}
			p.mu.Unlock()
		}()
		if playFn != nil {
			playFn(ctx, soundID, fadeSec)
		} else {
			defaultPipeWirePlayerWithDir(ctx, soundDir, soundID, fadeSec)
		}
	}()
}

// StopStream cancels only the audio stream identified by streamKey.
func (p *AudioPlayer) StopStream(streamKey string) {
	if strings.TrimSpace(streamKey) == "" {
		streamKey = "default"
	}
	p.mu.Lock()
	st, ok := p.streams[streamKey]
	if ok {
		delete(p.streams, streamKey)
	}
	p.mu.Unlock()
	if ok && st.cancel != nil {
		st.cancel()
	}
}

// Stop cancels all active audio streams immediately.
func (p *AudioPlayer) Stop() {
	p.mu.Lock()
	cancels := make([]context.CancelFunc, 0, len(p.streams))
	for k, st := range p.streams {
		cancels = append(cancels, st.cancel)
		delete(p.streams, k)
	}
	p.mu.Unlock()
	for _, c := range cancels {
		if c != nil {
			c()
		}
	}
}

// ActiveStreams returns the sorted keys of currently active audio streams.
func (p *AudioPlayer) ActiveStreams() []string {
	p.mu.Lock()
	out := make([]string, 0, len(p.streams))
	for k := range p.streams {
		out = append(out, k)
	}
	p.mu.Unlock()
	sort.Strings(out)
	return out
}

func defaultPipeWirePlayerWithDir(ctx context.Context, soundDir, soundID string, fadeSec int) {
	if fadeSec < 0 {
		fadeSec = 0
	}
	soundFile := ResolveSoundFile(soundDir, soundID)
	if soundFile == "" {
		return
	}

	pwPlayBin, pwPlayErr := exec.LookPath("pw-play")
	pwCatBin, pwCatErr := exec.LookPath("pw-cat")
	var bin string
	var isPWCat bool
	switch {
	case pwPlayErr == nil:
		bin = pwPlayBin
	case pwCatErr == nil:
		bin = pwCatBin
		isPWCat = true
	default:
		return
	}

	total := time.Duration(fadeSec) * time.Second
	started := time.Now()

	for {
		if ctx.Err() != nil {
			return
		}
		gain := LogFadeGain(time.Since(started), total)
		args := buildPWPlayArgs(isPWCat, soundFile, gain)
		runStart := time.Now()
		cmd := exec.CommandContext(ctx, bin, args...)
		_ = cmd.Run()
		if ctx.Err() != nil {
			return
		}
		// Prevent tight busy-looping if pw-play exits immediately on error or very short sound.
		if time.Since(runStart) < 200*time.Millisecond {
			timer := time.NewTimer(500 * time.Millisecond)
			select {
			case <-ctx.Done():
				timer.Stop()
				return
			case <-timer.C:
			}
		}
	}
}
