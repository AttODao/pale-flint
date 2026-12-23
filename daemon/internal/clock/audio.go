// SPDX-License-Identifier: GPL-3.0-or-later
package clock

import (
	"context"
	"fmt"
	"math"
	"os/exec"
	"sync"
	"time"
)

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

// AudioPlayer manages active alarm/timer audio playback with immediate cancellation.
type AudioPlayer struct {
	mu     sync.Mutex
	cancel context.CancelFunc
	playFn PlayerFunc
}

// NewAudioPlayer creates an AudioPlayer using PipeWire (`pw-play`/`pw-cat`) or `pale-flint-notify-chime`.
func NewAudioPlayer(playFn PlayerFunc) *AudioPlayer {
	if playFn == nil {
		playFn = defaultPipeWirePlayer
	}
	return &AudioPlayer{playFn: playFn}
}

// Start begins playing soundID with fadeSec ramp, cancelling any prior playback.
func (p *AudioPlayer) Start(soundID string, fadeSec int) {
	p.Stop()
	ctx, cancel := context.WithCancel(context.Background())
	p.mu.Lock()
	p.cancel = cancel
	p.mu.Unlock()
	go func() {
		defer cancel()
		p.playFn(ctx, soundID, fadeSec)
	}()
}

// Stop cancels any active audio playback immediately.
func (p *AudioPlayer) Stop() {
	p.mu.Lock()
	c := p.cancel
	p.cancel = nil
	p.mu.Unlock()
	if c != nil {
		c()
	}
}

func defaultPipeWirePlayer(ctx context.Context, soundID string, fadeSec int) {
	if fadeSec < 0 {
		fadeSec = 0
	}
	total := time.Duration(fadeSec) * time.Second
	started := time.Now()

	// Prefer dedicated pale-flint-notify-chime helper if present, otherwise pw-play / pw-cat.
	chimeBin, chimeErr := exec.LookPath("pale-flint-notify-chime")
	pwPlayBin, pwPlayErr := exec.LookPath("pw-play")
	pwCatBin, pwCatErr := exec.LookPath("pw-cat")

	stepTicker := time.NewTicker(1500 * time.Millisecond)
	defer stepTicker.Stop()

	playOnce := func() {
		gain := LogFadeGain(time.Since(started), total)
		switch {
		case chimeErr == nil:
			cmd := exec.CommandContext(ctx, chimeBin, soundID)
			_ = cmd.Run()
		case pwPlayErr == nil:
			volArg := fmt.Sprintf("--volume=%.2f", gain)
			cmd := exec.CommandContext(ctx, pwPlayBin, volArg, "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga")
			_ = cmd.Run()
		case pwCatErr == nil:
			volArg := fmt.Sprintf("--volume=%.2f", gain)
			cmd := exec.CommandContext(ctx, pwCatBin, "--playback", volArg, "/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga")
			_ = cmd.Run()
		}
	}

	playOnce()
	for {
		select {
		case <-ctx.Done():
			return
		case <-stepTicker.C:
			playOnce()
		}
	}
}
