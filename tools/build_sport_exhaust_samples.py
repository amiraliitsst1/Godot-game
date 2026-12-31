#!/usr/bin/env python3
"""Builds the «منبع اسپرت» (sport exhaust) samples from the original video.

Source: the user's Pars exhaust video (23.4 s). Analysis of the recording
(0.3 s windows, autocorrelation f0 + RMS):
  - 0.0-1.2 s   idle, firing ~30 Hz (~900 rpm), quiet but clean
  - 1.2-7.3 s   throttle blips, 75-104 Hz, amplitude pulsing (no steady band)
  - 7.35-13.2 s steady high rev, firing ~230 Hz (~6900 rpm), loud, conf ~0.8
  - 13.3 s+     decel / distant revs, quiet
So idle and high are cut directly from the recording; the mid and mid-high
bands have no steady section, so they are derived by pitch-shifting the
steady high section down (same original timbre), like the factory set does
for its idle layer. The limiter is gated from the high section.

Output: 22050 Hz mono 16-bit WAV loops in assets/audio/exhaust/.
Run from the project root with ffmpeg installed:
    python3 tools/build_sport_exhaust_samples.py [source-video-or-audio]
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

DEFAULT_SOURCE = os.path.expanduser(
    "~/workspace/user/media_library/video/8b/"
    "8b250738334fafdae0001e99617c240959aaa1a98f37dccc15255acdf2b5983a.mp4")
OUT_DIR = os.path.join("assets", "audio", "exhaust")
SR_OUT = 22050

IDLE_START, IDLE_LEN, IDLE_XFADE = 0.05, 0.95, 0.12
HIGH_START, LOOP_LEN, LOOP_XFADE = 8.30, 1.20, 0.20
# Target reference rpm of the derived layers (pitch 1.0 in EngineAudio).
MID_REF_RPM = 4000.0
MIDHIGH_REF_RPM = 5400.0
LIMITER_REF_RPM = 6800.0
LIMITER_HZ = 11.0
LIMITER_CYCLES = 10


def load_source(path):
    tmp = tempfile.NamedTemporaryFile(suffix=".wav", delete=False)
    tmp.close()
    try:
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-i", path, "-vn", "-ac", "1",
             "-ar", str(SR_OUT), tmp.name], check=True)
        with wave.open(tmp.name, "rb") as w:
            sr, frames = w.getframerate(), w.getnframes()
            raw = w.readframes(frames)
    finally:
        os.unlink(tmp.name)
    return np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0, sr


def f0_hz(sig, sr):
    """Firing frequency by autocorrelation (18-320 Hz search)."""
    seg = sig - np.mean(sig)
    kernel = np.ones(4) / 4.0
    dec = np.convolve(seg, kernel, "valid")[::4]
    dsr = sr / 4.0
    ac = np.correlate(dec, dec, "full")[len(dec) - 1:]
    ac = ac / ac[0]
    lo, hi = int(dsr / 320), int(dsr / 18)
    lag = lo + int(np.argmax(ac[lo:hi]))
    if 0 < lag < len(ac) - 1:
        a, b, c = ac[lag - 1], ac[lag], ac[lag + 1]
        denom = a - 2 * b + c
        if denom != 0:
            lag = lag + 0.5 * (a - c) / denom
    return dsr / lag


def crossfade_loop(sig, sr, start, length, xfade):
    """`length` seconds of sig[start:] with a seamless equal-power loop."""
    n, nx = int(round(length * sr)), int(round(xfade * sr))
    base = int(round(start * sr))
    seg = sig[base:base + n + nx]
    if len(seg) < n + nx:
        raise ValueError("source window out of range")
    out = seg[:n].copy()
    t = np.linspace(0.0, np.pi / 2.0, nx, endpoint=False)
    out[:nx] = seg[:nx] * np.sin(t) + seg[n:n + nx] * np.cos(t)
    return out


def resample(sig, factor):
    """Pitch/time scaling: factor < 1 lowers the pitch, output is longer."""
    n_out = int(round(len(sig) / factor))
    return np.interp(np.arange(n_out) * factor, np.arange(len(sig)), sig)


def lowpass(sig, sr, cutoff):
    """FFT low-pass with a cosine taper (tames hiss on the quiet idle)."""
    spec = np.fft.rfft(sig)
    freqs = np.fft.rfftfreq(len(sig), 1.0 / sr)
    gain = np.ones_like(freqs)
    taper = (freqs > cutoff) & (freqs < cutoff * 1.6)
    gain[taper] = 0.5 * (1 + np.cos(np.pi * (freqs[taper] - cutoff) / (cutoff * 0.6)))
    gain[freqs >= cutoff * 1.6] = 0.0
    return np.fft.irfft(spec * gain, len(sig))


def normalize(sig, rms_target=0.22, peak_limit=0.95):
    sig = sig - np.mean(sig)
    sig = sig * (rms_target / max(np.sqrt(np.mean(sig ** 2)), 1e-9))
    peak = np.max(np.abs(sig))
    if peak > peak_limit:
        sig = sig * (peak_limit / peak)
    return sig


def write_wav(path, sig):
    pcm = np.clip(np.round(sig * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR_OUT)
        w.writeframes(pcm.tobytes())
    return pcm.astype(np.float64) / 32768.0


def build_limiter(mono, high_ref_rpm):
    """11 Hz cut/reconnect gate over the steady high section, at 6800 rpm."""
    factor = LIMITER_REF_RPM / high_ref_rpm
    cycle_src = (1.0 / LIMITER_HZ) / factor
    start = int(round(HIGH_START * SR_OUT))
    src_len = int(round(LIMITER_CYCLES * cycle_src * SR_OUT)) + 8
    seg = resample(mono[start:start + src_len], factor)
    n_cycle = SR_OUT / LIMITER_HZ
    total = int(round(LIMITER_CYCLES * n_cycle))
    gate = np.full(total, 0.025)
    attack = max(1, int(0.004 * SR_OUT))
    release = max(1, int(0.007 * SR_OUT))
    on_len = int(round(n_cycle * 0.46))
    for c in range(LIMITER_CYCLES):
        base = int(round(c * n_cycle))
        env = np.linspace(1.15, 0.94, on_len)
        env[:attack] = np.linspace(0.025, 1.15, attack)
        env[-release:] = np.linspace(env[-release], 0.025, release)
        gate[base:base + on_len] = env
    return normalize(seg[:total] * gate, rms_target=0.20)


def report(name, sig, ref_rpm):
    seam = abs(sig[0] - sig[-1])
    max_step = np.max(np.abs(np.diff(sig)))
    print("%-30s %5.2f s  f0 %6.1f Hz  ref %5.0f rpm  rms %.3f  peak %.3f  "
          "seam %.4f (max step %.3f)" % (
              name, len(sig) / SR_OUT, f0_hz(sig, SR_OUT), ref_rpm,
              np.sqrt(np.mean(sig ** 2)), np.max(np.abs(sig)), seam, max_step))
    assert seam <= max_step, name + ": loop seam would click"


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    os.chdir(root)
    source = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SOURCE
    if not os.path.isfile(source):
        sys.exit("source not found: " + source)
    mono, sr = load_source(source)
    if sr != SR_OUT:
        sys.exit("unexpected sample rate: %d" % sr)
    os.makedirs(OUT_DIR, exist_ok=True)

    high_window = mono[int(HIGH_START * sr):int((HIGH_START + 1.4) * sr)]
    high_ref = round(f0_hz(high_window, sr) * 30.0 / 10.0) * 10.0
    idle_window = mono[int(IDLE_START * sr):int((IDLE_START + IDLE_LEN) * sr)]
    idle_ref = round(f0_hz(idle_window, sr) * 30.0 / 10.0) * 10.0
    print("measured refs: idle %.0f rpm, high %.0f rpm" % (idle_ref, high_ref))

    loops = {}
    idle = crossfade_loop(mono, sr, IDLE_START, IDLE_LEN, IDLE_XFADE)
    loops["pars_sport_idle.wav"] = (normalize(lowpass(idle, sr, 3000.0)), idle_ref)
    loops["pars_sport_high.wav"] = (
        normalize(crossfade_loop(mono, sr, HIGH_START, LOOP_LEN, LOOP_XFADE)), high_ref)
    for name, target in [("pars_sport_mid.wav", MID_REF_RPM),
                         ("pars_sport_midhigh.wav", MIDHIGH_REF_RPM)]:
        factor = target / high_ref
        need = (LOOP_LEN + LOOP_XFADE) * factor  # seconds of source required
        base = int(round(HIGH_START * sr))
        shifted = resample(mono[base:base + int(round(need * sr)) + 8], factor)
        loops[name] = (normalize(crossfade_loop(shifted, sr, 0.0, LOOP_LEN, LOOP_XFADE)),
                       target)
    loops["pars_sport_limiter.wav"] = (build_limiter(mono, high_ref), LIMITER_REF_RPM)

    for name, (sig, ref) in loops.items():
        written = write_wav(os.path.join(OUT_DIR, name), sig)
        report(name, written, ref)


if __name__ == "__main__":
    main()
