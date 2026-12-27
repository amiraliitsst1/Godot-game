#!/usr/bin/env python3
"""Builds the Dena Plus Baloochi exhaust samples from the original MP3.

Every sample is cut, pitch-scaled or gated from the user's recording
"Sedaaye Manba Egzoz Beloochi _ 8 _ 128.mp3". The original file is never
changed. Output: 24 kHz mono 16-bit WAV files in assets/audio/exhaust/.

Run from the project root with ffmpeg installed:
    python3 tools/build_exhaust_samples.py
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SOURCE_MP3 = "Sedaaye Manba Egzoz Beloochi _ 8 _ 128.mp3"
OUT_DIR = os.path.join("assets", "audio", "exhaust")
SR_OUT = 24000

# Steady-RPM windows found in the source recording (seconds).
# Each tuple is (start, loop_length, crossfade_length, pitch_factor).
LAYERS = {
    # Low / idle layer: steady 172 Hz window pitched down by 0.25 -> ~43 Hz
    # firing frequency (~1290 rpm at pitch_scale 1.0). Long 4 s loop.
    "dena_exhaust_idle.wav": (2.89, 1.00, 0.12, 0.25),
    # Mid layer: the same steady window at natural pitch (~5170 rpm).
    "dena_exhaust_mid.wav": (2.89, 1.00, 0.12, 1.0),
    # Mid-high layer: steady ~205 Hz window (~6160 rpm).
    "dena_exhaust_midhigh.wav": (13.09, 1.00, 0.12, 1.0),
    # High layer: loudest steady ~239 Hz window (~7180 rpm).
    "dena_exhaust_high.wav": (24.94, 1.00, 0.12, 1.0),
}

LIMITER_SOURCE = 24.94        # high-RPM window
LIMITER_REF_RPM = 6800.0      # pitch reference of the limiter loop
LIMITER_HZ = 11.0             # pulse rate (limiter bounces per second)
LIMITER_CYCLES = 10           # pulses in one seamless limiter loop
LIMITER_ON_FRACTION = 0.46    # engine reconnects for 46 % of each cycle
LIMITER_OFF_LEVEL = 0.025     # engine is nearly cut during the off phase


def load_source(path):
    tmp = tempfile.NamedTemporaryFile(suffix=".wav", delete=False)
    tmp.close()
    try:
        subprocess.run(
            ["ffmpeg", "-v", "error", "-y", "-i", path, "-ac", "2", "-ar", str(SR_OUT), tmp.name],
            check=True,
        )
        with wave.open(tmp.name, "rb") as w:
            sr = w.getframerate()
            channels = w.getnchannels()
            frames = w.getnframes()
            raw = w.readframes(frames)
        data = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    finally:
        os.unlink(tmp.name)
    if channels == 2:
        data = data.reshape(-1, 2).mean(axis=1)
    return data, sr


def crossfade_loop(sig, sr, start, length, xfade):
    """Returns `length` seconds of sig[start:] with a seamless equal-power loop."""
    n = int(round(length * sr))
    nx = int(round(xfade * sr))
    seg = sig[int(round(start * sr)): int(round(start * sr)) + n + nx]
    if len(seg) < n + nx:
        raise ValueError("source window is out of range")
    out = seg[:n].copy()
    t = np.linspace(0.0, np.pi / 2.0, nx, endpoint=False)
    out[:nx] = seg[:nx] * np.sin(t) + seg[n:n + nx] * np.cos(t)
    return out


def resample(sig, factor):
    """Pitch/time scaling: factor < 1 slows down (lower pitch), output is longer."""
    n_out = int(round(len(sig) / factor))
    x = np.arange(n_out) * factor
    return np.interp(x, np.arange(len(sig)), sig)


def normalize(sig, rms_target=0.22, peak_limit=0.95):
    rms = np.sqrt(np.mean(sig ** 2))
    sig = sig * (rms_target / max(rms, 1e-9))
    peak = np.max(np.abs(sig))
    if peak > peak_limit:
        sig = sig * (peak_limit / peak)
    return sig


def remove_dc(sig):
    return sig - np.mean(sig)


def write_wav(path, sig):
    pcm = np.clip(np.round(sig * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR_OUT)
        w.writeframes(pcm.tobytes())
    return len(pcm)


def build_limiter(mono):
    # Resample the high-RPM window so its firing frequency matches LIMITER_REF_RPM.
    src_rpm = 239.3 * 30.0
    factor = LIMITER_REF_RPM / src_rpm
    n_cycle_src = (1.0 / LIMITER_HZ) / factor
    # Continuous high-RPM audio, long enough for all pulses.
    start = int(round(LIMITER_SOURCE * SR_OUT))
    src_len = int(round(LIMITER_CYCLES * n_cycle_src * SR_OUT)) + 8
    seg = resample(mono[start:start + src_len], factor)
    n_cycle = SR_OUT / LIMITER_HZ
    total = int(round(LIMITER_CYCLES * n_cycle))
    out = np.zeros(total)
    attack = max(1, int(0.004 * SR_OUT))
    release = max(1, int(0.007 * SR_OUT))
    on_len = int(round(n_cycle * LIMITER_ON_FRACTION))
    for c in range(LIMITER_CYCLES):
        base = int(round(c * n_cycle))
        # Reconnect: short attack, slight decay over the on phase.
        env = np.empty(on_len)
        env[:attack] = np.linspace(0.0, 1.15, attack)
        decay = np.linspace(1.15, 0.85, on_len - attack)
        env[attack:] = decay
        out[base:base + on_len] = env
    # Off phases: small residual, with click-free ramps at on/off edges.
    gate = np.full(total, LIMITER_OFF_LEVEL)
    for c in range(LIMITER_CYCLES):
        base = int(round(c * n_cycle))
        # on phase envelope
        env = np.ones(on_len)
        env[:attack] = np.linspace(LIMITER_OFF_LEVEL, 1.15, attack)
        env[-release:] = np.linspace(env[-release], LIMITER_OFF_LEVEL, release)
        decay = np.linspace(1.15, 1.0, max(1, on_len - attack))
        env[attack:on_len] = decay[:on_len - attack] * np.linspace(1.0, 0.82, on_len - attack)
        gate[base:base + on_len] = env
    out = seg[:total] * gate
    return normalize(out, rms_target=0.20, peak_limit=0.95)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    os.chdir(root)
    if not os.path.isfile(SOURCE_MP3):
        sys.exit("source MP3 not found: " + SOURCE_MP3)
    mono, sr = load_source(SOURCE_MP3)
    if sr != SR_OUT:
        sys.exit("unexpected sample rate: %d" % sr)
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, (start, length, xfade, factor) in LAYERS.items():
        loop = remove_dc(crossfade_loop(mono, sr, start, length, xfade))
        if abs(factor - 1.0) > 1e-6:
            loop = resample(loop, factor)
        loop = normalize(loop)
        frames = write_wav(os.path.join(OUT_DIR, name), loop)
        print("%-28s %6.3f s  %6d frames  rms %.3f  peak %.3f" % (
            name, frames / SR_OUT, frames, np.sqrt(np.mean(loop ** 2)), np.max(np.abs(loop))))
    limiter = build_limiter(mono)
    frames = write_wav(os.path.join(OUT_DIR, "dena_exhaust_limiter.wav"), limiter)
    print("%-28s %6.3f s  %6d frames  rms %.3f  peak %.3f" % (
        "dena_exhaust_limiter.wav", frames / SR_OUT, frames,
        np.sqrt(np.mean(limiter ** 2)), np.max(np.abs(limiter))))


if __name__ == "__main__":
    main()
