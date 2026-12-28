#!/usr/bin/env python3
"""Generates the three crash sounds (numpy). Run from the project root."""
import os
import wave

import numpy as np

RATE = 44100


def lowpass(sig, hz):
    k = np.exp(-2 * np.pi * hz / RATE)
    out = np.empty_like(sig)
    acc = 0.0
    for i, v in enumerate(sig):
        acc = v * (1 - k) + acc * k
        out[i] = acc
    return out


def crash(seed, length, boom_hz, crunch, glass):
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * length)) / RATE
    noise = lambda: rng.uniform(-1, 1, t.size)
    phase = 2 * np.pi * np.cumsum(boom_hz * (1 + np.exp(-t * 30))) / RATE
    mono = np.sin(phase) * np.exp(-t * 11)
    mono += lowpass(noise(), 3000) * np.exp(-t * 28) * 2.0
    # Crumpling metal: many short bursts.
    for _ in range(int(40 * crunch)):
        start = rng.uniform(0, length * 0.55)
        late = t - start
        on = late >= 0
        hz = rng.uniform(220, 2400)
        burst = np.sin(2 * np.pi * hz * t) + noise() * 0.9
        mono += np.where(on, burst * np.exp(-np.clip(late, 0, None) * 70), 0) * crunch * 0.45 * (1 - start / length)
    # Falling glass.
    for _ in range(int(60 * glass)):
        start = rng.uniform(0.05, length * 0.8)
        late = t - start
        ping = np.sin(2 * np.pi * rng.uniform(3000, 9000) * t) * np.exp(-np.clip(late, 0, None) * 90)
        mono += np.where(late >= 0, ping, 0) * 0.2 * glass
    mono *= np.minimum(1, t / 0.001) * np.minimum(1, (length - t) / 0.05)
    return np.tanh(mono / np.abs(mono).max() * 2.0) / np.tanh(2.0) * 0.92


def main():
    os.makedirs("assets/audio/crash", exist_ok=True)
    for name, args in (("minor", (5, 0.25, 130, 0.2, 0.0)),
                       ("medium", (6, 0.6, 80, 0.7, 0.2)),
                       ("severe", (7, 1.2, 52, 1.0, 1.0))):
        data = (crash(*args) * 32767).astype("<i2")
        with wave.open(f"assets/audio/crash/crash_{name}.wav", "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes(data.tobytes())


if __name__ == "__main__":
    main()
