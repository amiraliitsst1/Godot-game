#!/usr/bin/env python3
"""Builds the player's indicator tick-tock from the user's recording
"musicnation782-car-indicator-297268_89_is1z.mp3" (sent 2026-12-31 as
«ساند افکت برای راهنمای ماشین»).

What the 7.76 s stereo 44.1 kHz file contains (1 ms RMS envelope):
  - a relay click every ~0.35 s, alternating loud / soft (envelope peak
    ~0.021 / ~0.013 in mono), i.e. a tick-tock pair every ~0.70 s;
  - very quiet overall (peak 0.038, -28 dBFS) with a low noise floor
    (rms ~0.0006 between clicks); each click decays in ~60 ms (loud)
    or ~30 ms (soft).
The game's lamp blink is slower (period 0.85 s: on 0.45 s, off 0.40 s,
see PlayerCar._simulate), so the recording is NOT looped as-is: the loud
click becomes the "tick" played the moment the lamp turns on and the soft
click the "tock" played when it turns off (GameAudio drives both from the
same blink timing). That keeps the real relay timbre and locks every
click to the lamp instead of drifting against it.

Editing: the first five clicks of each kind (1.08-4.56 s, the stretch
where successive clicks correlate > 0.95) are time-aligned by
cross-correlation and averaged, which halves the noise floor without
smearing the attack. Each average is trimmed to start 2 ms before the
attack, cut to 0.16 s with a cosine fade-out from 70 ms, normalised so
the tick peaks at 0.90 (the tock keeps the recording's relative level,
trimmed a further 0.8x so the lamp-on click reads clearly), resampled
to mono 22050 Hz and written as base64 text (indicator_tick.txt /
indicator_tock.txt, 16-bit PCM) because the tool that pushes this
repository only accepts UTF-8 files; GameAudio decodes them at runtime,
like EngineAudio does for pars_sport_*.txt.

Usage: build_indicator_sound.py [source.mp3]
"""

import base64
import subprocess
import sys
from pathlib import Path

import numpy as np

SR = 44100
OUT_RATE = 22050
ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "audio" / "game"


def decode_mono(path: str) -> np.ndarray:
    raw = subprocess.check_output(
        ["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR),
         "-f", "f32le", "-"])
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def find_clicks(x: np.ndarray) -> tuple[list[float], list[float]]:
    """Onsets (s) of the loud and soft clicks in the clean 1.0-7.4 s stretch."""
    width = 44  # ~1 ms
    frames = len(x) // width
    env = np.sqrt((x[:frames * width].reshape(frames, width) ** 2).mean(axis=1))
    groups: list[list[int]] = []
    for i in np.where(env > 0.004)[0]:
        if groups and i - groups[-1][-1] <= 100:
            groups[-1].append(int(i))
        else:
            groups.append([int(i)])
    loud, soft = [], []
    for group in groups:
        onset = group[0] / 1000.0
        if not 1.0 <= onset < 7.4:
            continue
        peak = max(env[i] for i in group)
        (loud if peak >= 0.017 else soft).append(onset)
    return loud, soft


def average_clicks(x: np.ndarray, onsets: list[float]) -> np.ndarray:
    """Mean of the clicks, each aligned to the first by cross-correlation."""
    pre, dur = 0.04, 0.24
    segments = []
    for onset in onsets:
        start = int((onset - pre) * SR)
        segments.append(x[start:start + int(dur * SR)].copy())
    win_lo, win_hi = int(0.03 * SR), int(0.08 * SR)
    reference = segments[0][win_lo:win_hi]
    aligned = [segments[0]]
    for segment in segments[1:]:
        best_shift, best_score = 0, -np.inf
        for shift in range(-353, 354):  # +-8 ms
            cand = segment[win_lo + shift:win_hi + shift]
            score = np.dot(reference, cand) / (np.linalg.norm(cand) + 1e-12)
            if score > best_score:
                best_shift, best_score = shift, score
        moved = np.zeros_like(segment)
        if best_shift >= 0:
            moved[:len(segment) - best_shift] = segment[best_shift:]
        else:
            moved[-best_shift:] = segment[:len(segment) + best_shift]
        aligned.append(moved)
    return np.mean(aligned, axis=0)


def trim_click(average: np.ndarray) -> np.ndarray:
    """0.16 s from 2 ms before the attack, cosine fade-out from 70 ms."""
    peak = np.abs(average).max()
    attack = int(np.where(np.abs(average) > 0.15 * peak)[0][0])
    start = max(attack - int(0.002 * SR), 0)
    click = average[start:start + int(0.16 * SR)].copy()
    fade_start = int(0.07 * SR)
    fade = 0.5 * (1.0 + np.cos(np.linspace(0.0, np.pi, len(click) - fade_start)))
    click[fade_start:] *= fade
    return click


def to_pcm16_22050(samples: np.ndarray) -> bytes:
    raw = subprocess.check_output(
        ["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1",
         "-i", "-", "-ar", str(OUT_RATE), "-f", "f32le", "-"],
        input=samples.astype(np.float32).tobytes())
    mono = np.frombuffer(raw, dtype=np.float32)
    return (np.clip(mono, -1.0, 1.0) * 32767.0).astype("<i2").tobytes()


def write_txt(name: str, pcm: bytes, note: str) -> None:
    encoded = base64.b64encode(pcm).decode()
    lines = [f"# {name}: mono 16-bit PCM, {OUT_RATE} Hz, base64 "
             "(binary wav cannot be pushed; decoded by GameAudio)",
             f"# source: musicnation782-car-indicator-297268_89_is1z.mp3; {note}"]
    lines += [encoded[i:i + 100] for i in range(0, len(encoded), 100)]
    path = OUT_DIR / f"{name}.txt"
    path.write_text("\n".join(lines) + "\n")
    print(f"{path.relative_to(ROOT)}: {len(pcm) / 2 / OUT_RATE:.3f} s, "
          f"{path.stat().st_size} bytes")


def main() -> None:
    source = sys.argv[1] if len(sys.argv) > 1 else (
        "/home/hatch/workspace/user/files/"
        "musicnation782-car-indicator-297268_89_is1z.mp3")
    x = decode_mono(source)
    loud, soft = find_clicks(x)
    print(f"clicks: {len(loud)} loud, {len(soft)} soft "
          f"(pair period ~0.70 s, click every ~0.35 s)")
    tick = trim_click(average_clicks(x, loud[:5]))
    tock = trim_click(average_clicks(x, soft[:5]))
    gain = 0.90 / np.abs(tick).max()
    print(f"normalise gain x{gain:.1f} (recording peak "
          f"{np.abs(x).max():.3f}); tick peak {np.abs(tick).max() * gain:.2f}, "
          f"tock peak {np.abs(tock).max() * gain * 0.8:.2f}")
    write_txt("indicator_tick", to_pcm16_22050(tick * gain),
              "loud click (mean of 5 aligned), played as the lamp turns on")
    write_txt("indicator_tock", to_pcm16_22050(tock * gain * 0.8),
              "soft click (mean of 5 aligned), played as the lamp turns off")


if __name__ == "__main__":
    main()
