#!/usr/bin/env python3
"""Builds the «منبع اسپرت» (sport exhaust) samples from the original video.

Every sample is cut directly from the user's Pars exhaust video; nothing is
synthesised and nothing is pitch-shifted. The only editing is loop
crossfades, slow level flattening (so a throttle blip can loop as a steady
layer), one gentle low-pass on the quiet idle, and loudness normalisation.

What the 23.3 s recording actually contains (harmonic-sum f0 tracking,
firing Hz * 30 = rpm for a 4-cylinder 4-stroke, plus envelope analysis):
  - 0.00-1.20 s  idle, f0 ~30 Hz (~900 rpm), very quiet
  - 1.20-7.40 s  throttle blips, f0 75-105 Hz (~2250-3150 rpm), close mic,
                 amplitude pulsing with each stab of the throttle
  - 7.50-13.20 s the rev limiter itself: rpm pinned at ~6885 (f0 ~229.5 Hz)
                 with the fuel cut cycling at ~8.1 Hz (envelope period
                 ~123 ms, ~9.5 dB deep, ~44 % duty). This is the real
                 «کات‌آف» of the car, held for almost six seconds.
  - 13.30-14.00 s lift-off, rpm falling 6150 -> 5750, car moving away
  - 14.00-15.00 s steady ~5650 rpm (f0 ~188 Hz), distant
  - 15.00-16.50 s rpm climbing again 5900 -> 6900, distant
  - 17.50-20.70 s another distant pull, ~4100 -> ~5500 rpm
  - 20.70 s+     fade-out / background

Layer cuts (all mono, 22050 Hz, seamless loops):
  - idle    0.05-1.25 s   direct cut, ref 900 rpm
  - mid     3.55-4.95 s   direct blip cut, f0 ~85 Hz, ref 2560 rpm,
                          slow envelope flattened so it loops steady
  - midhigh 14.02-15.22 s direct distant cut, f0 ~188 Hz, ref 5650 rpm
  - high    the "on" bursts of the limiter section (8.2-12.6 s) stitched
            together with the cut gaps removed, ref 6880 rpm. The video has
            no steady close-mic high-rpm section (it is all limiter), so
            this keeps the exact close-mic timbre of the limiter sample
            without its 8 Hz chopping; engaging the limiter in game then
            only adds the chopping, exactly like the real car.
  - limiter 10 whole cut cycles from ~8.34 s, direct cut, ref 6885 rpm,
            real ~8.1 Hz fuel-cut pattern, no artificial gating

Output: assets/audio/exhaust/pars_sport_*.wav plus the same PCM as base64
text (pars_sport_*.txt), because the tool that pushes this repository only
accepts UTF-8 files; EngineAudio decodes the .txt at runtime.

Run from anywhere with ffmpeg + numpy installed:
    python3 tools/build_sport_exhaust_samples.py [source-video-or-audio]
    python3 tools/build_sport_exhaust_samples.py --demo /path/demo.wav
        also renders a demo (idle, gears 1-3 with shift drops, limiter
        hold, lift-off) from the built samples, using the same rpm /
        crossfade / gain maths as scripts/audio/engine_audio.gd
"""
import base64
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

# Reference rpm of each layer at pitch_scale 1.0; keep in sync with
# REF_SPORT_* / the sport limiter ref in scripts/audio/engine_audio.gd.
REFS = {"idle": 900.0, "mid": 2560.0, "midhigh": 5650.0,
        "high": 6880.0, "limiter": 6885.0}
# RMS loudness targets: idle deliberately quieter, like the recording.
RMS_TARGETS = {"idle": 0.12, "mid": 0.19, "midhigh": 0.19,
               "high": 0.20, "limiter": 0.19}
PEAK_LIMIT = 0.92

# Direct cuts: name -> (start_s, loop_len_s, loop_xfade_s,
#                       flatten_smooth_s, flatten_max_db, lowpass_hz or None)
CUTS = {
    "idle": (0.05, 1.05, 0.15, 0.25, 5.0, 4500.0),
    "mid": (3.55, 1.20, 0.20, 0.09, 7.0, None),
    "midhigh": (14.02, 1.00, 0.20, 0.30, 4.0, None),
}
# Limiter section the high layer is stitched from / the limiter is cut from.
LIMITER_SECTION = (8.2, 12.6)
LIMITER_CYCLES = 10
HIGH_LOOP_LEN, HIGH_LOOP_XFADE = 1.25, 0.18
BURST_PRE_MS, BURST_POST_MS, BURST_XFADE_MS = 32.0, 44.0, 18.0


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


def rms(sig):
    return float(np.sqrt(np.mean(sig ** 2)))


def envelope(sig):
    """Amplitude envelope via the analytic signal (FFT Hilbert)."""
    spec = np.fft.fft(sig)
    h = np.zeros(len(sig))
    h[0] = 1.0
    h[1:(len(sig) + 1) // 2] = 2.0
    if len(sig) % 2 == 0:
        h[len(sig) // 2] = 1.0
    return np.abs(np.fft.ifft(spec * h))


def smooth(sig, seconds):
    k = max(1, int(round(seconds * SR_OUT)))
    kernel = np.hanning(k)
    kernel /= kernel.sum()
    return np.convolve(sig, kernel, "same")


def flatten_level(sig, smooth_s, max_db):
    """Removes slow level drift / blip pulsing, keeps timbre and pitch."""
    env = smooth(envelope(sig), smooth_s)
    target = np.median(env)
    limit = 10.0 ** (max_db / 20.0)
    gain = np.clip(target / np.maximum(env, 1e-6), 1.0 / limit, limit)
    return sig * smooth(gain, smooth_s)


def lowpass(sig, cutoff):
    """FFT low-pass with a cosine taper (tames hiss on the quiet idle)."""
    spec = np.fft.rfft(sig)
    freqs = np.fft.rfftfreq(len(sig), 1.0 / SR_OUT)
    gain = np.ones_like(freqs)
    taper = (freqs > cutoff) & (freqs < cutoff * 1.5)
    gain[taper] = 0.5 * (1 + np.cos(np.pi * (freqs[taper] - cutoff)
                                     / (cutoff * 0.5)))
    gain[freqs >= cutoff * 1.5] = 0.0
    return np.fft.irfft(spec * gain, len(sig))


def crossfade_loop(sig, start_s, length_s, xfade_s):
    """`length_s` of sig[start_s:] with a seamless equal-power loop."""
    n, nx = int(round(length_s * SR_OUT)), int(round(xfade_s * SR_OUT))
    base = int(round(start_s * SR_OUT))
    seg = sig[base:base + n + nx]
    if len(seg) < n + nx:
        raise ValueError("source window out of range")
    out = seg[:n].copy()
    t = np.linspace(0.0, np.pi / 2.0, nx, endpoint=False)
    out[:nx] = seg[:nx] * np.sin(t) + seg[n:n + nx] * np.cos(t)
    return out


def normalize(sig, rms_target):
    sig = sig - np.mean(sig)
    sig = sig * (rms_target / max(rms(sig), 1e-9))
    peak = np.max(np.abs(sig))
    if peak > PEAK_LIMIT:
        sig = sig * (PEAK_LIMIT / peak)
    return sig


def f0_hz(sig):
    """Firing frequency by harmonic-sum scoring (24-320 Hz candidates)."""
    seg = (sig - np.mean(sig)) * np.hanning(len(sig))
    size = 1 << 16
    spec = np.abs(np.fft.rfft(seg, size))
    freqs = np.fft.rfftfreq(size, 1.0 / SR_OUT)

    def mag(f):
        i = int(np.argmin(np.abs(freqs - f)))
        return spec[max(0, i - 1):i + 2].max()

    best_f, best_score = 0.0, -1.0
    for f0 in np.arange(24.0, 320.0, 0.5):
        score = sum(mag(f0 * k) / np.sqrt(k) for k in range(1, 9)
                    if f0 * k < 4000.0)
        if score > best_score:
            best_f, best_score = f0, score
    return best_f


def burst_peaks(mono, t0, t1):
    """Peaks of the limiter cut cycle inside mono[t0:t1] (sample indices)."""
    seg = mono[int(t0 * SR_OUT):int(t1 * SR_OUT)]
    env = smooth(envelope(seg), 0.006)
    ratio = env / np.maximum(smooth(env, 0.6), 1e-6)
    peaks = []
    min_dist = int(0.09 * SR_OUT)
    half = int(0.06 * SR_OUT)
    for i in range(1, len(ratio) - 1):
        if ratio[i] < 1.25 or ratio[i] < ratio[i - 1] or ratio[i] < ratio[i + 1]:
            continue
        window = ratio[max(0, i - half):i + half]
        if ratio[i] - window.min() < 0.25:
            continue
        if peaks and i - peaks[-1] < min_dist:
            if ratio[i] > ratio[peaks[-1]]:
                peaks[-1] = i
            continue
        peaks.append(i)
    return seg, peaks


def build_high(mono):
    """Steady high layer: limiter 'on' bursts stitched, cut gaps removed."""
    seg, peaks = burst_peaks(mono, *LIMITER_SECTION)
    xf = int(round(BURST_XFADE_MS / 1000.0 * SR_OUT))
    pieces = []
    for p in peaks:
        a = p - int(round(BURST_PRE_MS / 1000.0 * SR_OUT))
        b = p + int(round(BURST_POST_MS / 1000.0 * SR_OUT))
        if a < 0 or b > len(seg):
            continue
        piece = seg[a:b].copy()
        piece *= RMS_TARGETS["high"] / max(rms(piece), 1e-9)
        pieces.append(piece)
        total = sum(len(q) for q in pieces) - xf * len(pieces)
        if total > int((HIGH_LOOP_LEN + HIGH_LOOP_XFADE + 0.1) * SR_OUT):
            break
    out = pieces[0].copy()
    t = np.linspace(0.0, np.pi / 2.0, xf, endpoint=False)
    for piece in pieces[1:]:
        out[-xf:] = out[-xf:] * np.cos(t) + piece[:xf] * np.sin(t)
        out = np.concatenate([out, piece[xf:]])
    out = flatten_level(out, 0.07, 3.0)
    loop = crossfade_loop(out, 0.0, HIGH_LOOP_LEN, HIGH_LOOP_XFADE)
    note = "%d on-bursts stitched from %.1f-%.1f s" % (
        len(pieces), LIMITER_SECTION[0], LIMITER_SECTION[1])
    return normalize(loop, RMS_TARGETS["high"]), note


def build_limiter(mono):
    """Direct cut of whole limiter cycles, looped on the cycle boundary."""
    _, peaks = burst_peaks(mono, *LIMITER_SECTION)
    # First full burst after the section settles, then LIMITER_CYCLES cycles.
    first = next(i for i, p in enumerate(peaks)
                 if LIMITER_SECTION[0] + p / SR_OUT > 8.3)
    start = LIMITER_SECTION[0] + peaks[first] / SR_OUT - 0.018
    length = (peaks[first + LIMITER_CYCLES] - peaks[first]) / SR_OUT
    loop = crossfade_loop(mono, start, length, 0.03)
    note = "direct cut %.2f-%.2f s, %d cut cycles" % (
        start, start + length, LIMITER_CYCLES)
    return normalize(loop, RMS_TARGETS["limiter"]), note


def build_cut(mono, name):
    start, length, xfade, flat_s, flat_db, lp = CUTS[name]
    pad = 0.2
    a = max(0.0, start - pad)
    b = start + length + xfade + pad
    seg = flatten_level(mono[int(a * SR_OUT):int(b * SR_OUT)], flat_s, flat_db)
    if lp:
        seg = lowpass(seg, lp)
    loop = crossfade_loop(seg, start - a, length, xfade)
    note = "direct cut %.2f-%.2f s" % (start, start + length + xfade)
    return normalize(loop, RMS_TARGETS[name]), note


def write_sample(name, sig, note):
    pcm = np.clip(np.round(sig * 32767.0), -32768, 32767).astype("<i2")
    wav_path = os.path.join(OUT_DIR, "pars_sport_%s.wav" % name)
    with wave.open(wav_path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR_OUT)
        w.writeframes(pcm.tobytes())
    encoded = base64.b64encode(pcm.tobytes()).decode("ascii")
    txt_path = os.path.join(OUT_DIR, "pars_sport_%s.txt" % name)
    with open(txt_path, "w", encoding="utf-8") as f:
        f.write("# pars_sport_%s: mono 16-bit PCM, %d Hz, base64 "
                "(binary wav cannot be pushed; decoded by EngineAudio)\n"
                % (name, SR_OUT))
        f.write("# source: original exhaust video, %s; ref %.0f rpm\n"
                % (note, REFS[name]))
        for i in range(0, len(encoded), 100):
            f.write(encoded[i:i + 100] + "\n")
    return pcm.astype(np.float64) / 32768.0


def report(name, sig, note):
    f0 = f0_hz(sig)
    seam_step = abs(sig[0] - sig[-1])
    steps = np.abs(np.diff(sig))
    k = int(0.01 * SR_OUT)
    env10 = np.sqrt(np.mean(sig[:len(sig) // k * k].reshape(-1, k) ** 2,
                            axis=1))
    print("%-8s %5.2f s  f0 %6.1f Hz (%5.0f rpm, ref %.0f)  rms %.3f  "
          "peak %.3f  envLogStd %.2f  seamStep %.3f (p99 step %.3f)  %s"
          % (name, len(sig) / SR_OUT, f0, f0 * 30.0, REFS[name], rms(sig),
             np.max(np.abs(sig)), np.log(env10 + 1e-6).std(), seam_step,
             np.percentile(steps, 99), note))
    assert abs(f0 * 30.0 - REFS[name]) < 0.04 * REFS[name], \
        name + ": measured rpm far from reference"
    assert seam_step <= max(steps.max(), 0.05), name + ": loop seam clicks"


# --- Demo render (same maths as EngineAudio, sport exhaust) ----------------

DEMO_REFS = [REFS["idle"], REFS["mid"], REFS["midhigh"], REFS["high"]]
DEMO_TRIMS = [0.85, 1.0, 1.0, 1.05]
DEMO_LIMITER_TRIM = 1.05
DEMO_CROSSFADES = [(1300.0, 2200.0), (3300.0, 4600.0), (5800.0, 6500.0)]
GEAR_TOP_SPEED = [0.0, 19.5, 35.5, 51.5, 67.5, 84.0]
IDLE_RPM, REDLINE_RPM, LIMITER_RPM = 900.0, 7200.0, 6800.0


def _smoothstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def _weights(rpm):
    a = _smoothstep(*DEMO_CROSSFADES[0], rpm)
    b = _smoothstep(*DEMO_CROSSFADES[1], rpm)
    c = _smoothstep(*DEMO_CROSSFADES[2], rpm)
    return [1.0 - a, a * (1.0 - b), a * b * (1.0 - c), a * b * c]


def _rpm_after_upshift(gear, rpm):
    speed = (rpm - IDLE_RPM) / (REDLINE_RPM - IDLE_RPM) \
        * GEAR_TOP_SPEED[gear]
    return IDLE_RPM + speed / GEAR_TOP_SPEED[gear + 1] \
        * (REDLINE_RPM - IDLE_RPM)


def render_demo(samples, path):
    """Idle, launch through gears 1-3 (shift rpm drops), limiter, lift."""
    # (duration_s, rpm_start, rpm_end, throttle, limiter_on)
    shift1 = _rpm_after_upshift(1, 6650.0)
    shift2 = _rpm_after_upshift(2, 6650.0)
    script = [
        (1.2, IDLE_RPM, IDLE_RPM, 0.0, False),          # idle
        (0.7, IDLE_RPM, 2600.0, 1.0, False),            # launch
        (1.8, 2600.0, 6650.0, 1.0, False),              # gear 1
        (2.4, shift1, 6650.0, 1.0, False),              # gear 2
        (2.8, shift2, 6650.0, 1.0, False),              # gear 3
        (0.35, 6650.0, LIMITER_RPM, 1.0, False),        # manual hold
        (2.4, LIMITER_RPM, LIMITER_RPM, 1.0, True),     # limiter
        (2.6, LIMITER_RPM, IDLE_RPM, 0.0, False),       # lift off
        (0.8, IDLE_RPM, IDLE_RPM, 0.0, False),          # idle
    ]
    print("demo shift drops: 6650 -> %.0f (1->2), 6650 -> %.0f (2->3)"
          % (shift1, shift2))
    layers = [samples[n] for n in ("idle", "mid", "midhigh", "high")]
    limiter = samples["limiter"]
    phases = [0.0] * 4
    limiter_phase = 0.0
    engine_mix, limiter_mix = 1.0, 0.0
    shift_cut = 0.0
    prev_rpm = IDLE_RPM
    out = []
    master = 0.64  # AudioSettings default engine gain (80 % squared)
    for duration, rpm0, rpm1, throttle, limiter_on in script:
        if rpm0 < prev_rpm - 500.0 and throttle > 0.5:
            shift_cut = 1.0  # upshift torque cut, like EngineAudio
        n = int(duration * SR_OUT)
        for i in range(n):
            frac = i / max(n - 1, 1)
            # Ease rpm like the tachometer model (fast rise, slower fall).
            ease = frac ** 0.8 if rpm1 > rpm0 else 1.0 - (1.0 - frac) ** 1.6
            rpm = rpm0 + (rpm1 - rpm0) * ease
            engine_mix += ((0.0 if limiter_on else 1.0) - engine_mix) \
                * min(1.0, 1.0 / (0.025 * SR_OUT))
            limiter_mix += ((1.0 if limiter_on else 0.0) - limiter_mix) \
                * min(1.0, 1.0 / (0.015 * SR_OUT))
            shift_cut = max(shift_cut - 1.0 / (0.14 * SR_OUT), 0.0)
            load = (0.52 + 0.63 * throttle) * (1.0 - 0.5 * shift_cut ** 2)
            weights = _weights(rpm)
            value = 0.0
            for layer in range(4):
                pitch = min(max(rpm / DEMO_REFS[layer], 0.2), 3.0)
                phases[layer] = (phases[layer] + pitch) % len(layers[layer])
                idx = int(phases[layer])
                nxt = (idx + 1) % len(layers[layer])
                frac_idx = phases[layer] - idx
                sample = layers[layer][idx] * (1.0 - frac_idx) \
                    + layers[layer][nxt] * frac_idx
                value += sample * weights[layer] * DEMO_TRIMS[layer]
            value *= load * engine_mix
            pitch = min(max(rpm / REFS["limiter"], 0.85), 1.15)
            limiter_phase = (limiter_phase + pitch) % len(limiter)
            idx = int(limiter_phase)
            nxt = (idx + 1) % len(limiter)
            frac_idx = limiter_phase - idx
            value += (limiter[idx] * (1.0 - frac_idx)
                      + limiter[nxt] * frac_idx) \
                * DEMO_LIMITER_TRIM * limiter_mix
            out.append(value * master)
        prev_rpm = rpm1
    out = np.array(out)
    peak = np.max(np.abs(out))
    if peak > 0.95:
        out *= 0.95 / peak
    pcm = np.clip(np.round(out * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR_OUT)
        w.writeframes(pcm.tobytes())
    print("demo: %.1f s -> %s (peak %.3f)" % (len(out) / SR_OUT, path,
                                              np.max(np.abs(out))))


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    os.chdir(root)
    args = sys.argv[1:]
    demo_path = None
    if "--demo" in args:
        i = args.index("--demo")
        demo_path = args[i + 1]
        args = args[:i] + args[i + 2:]
    source = args[0] if args else DEFAULT_SOURCE
    if not os.path.isfile(source):
        sys.exit("source not found: " + source)
    mono, sr = load_source(source)
    if sr != SR_OUT:
        sys.exit("unexpected sample rate: %d" % sr)
    os.makedirs(OUT_DIR, exist_ok=True)
    print("source %.2f s, rms %.4f" % (len(mono) / sr, rms(mono)))

    built = {}
    for name in ("idle", "mid", "midhigh"):
        built[name] = build_cut(mono, name)
    built["high"] = build_high(mono)
    built["limiter"] = build_limiter(mono)

    samples = {}
    for name in ("idle", "mid", "midhigh", "high", "limiter"):
        sig, note = built[name]
        samples[name] = write_sample(name, sig, note)
        report(name, samples[name], note)
    if demo_path:
        render_demo(samples, demo_path)


if __name__ == "__main__":
    main()
