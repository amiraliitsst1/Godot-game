#!/usr/bin/env python3
"""Builds the original game sounds: an Iranian-flavoured driving music loop,
car and truck horns, the whoosh of a passing car and a tyre squeal loop."""
import wave
import numpy as np

RATE = 22050
OUT = "assets/audio/game/"
rng = np.random.default_rng(1404)


def save(name, data, peak=0.9):
    data = data / max(np.abs(data).max(), 1e-9) * peak
    with wave.open(OUT + name, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((data * 32767).astype("<i2").tobytes())


def pluck(freq, seconds, decay=0.996):
    """Karplus-Strong string, close to a santur or setar."""
    size = int(RATE / freq)
    ring = rng.uniform(-1, 1, size)
    out = np.empty(int(RATE * seconds))
    for i in range(len(out)):
        j = i % size
        out[i] = ring[j]
        ring[j] = decay * 0.5 * (ring[j] + ring[(j + 1) % size])
    return out


def drum(low):
    """Tombak: the deep "tom" or the sharp "bak"."""
    t = np.arange(int(RATE * (0.35 if low else 0.12))) / RATE
    if low:
        return np.sin(2 * np.pi * (95 * t + 40 * np.exp(-t * 25) / 25)) * np.exp(-t * 12)
    noise = rng.uniform(-1, 1, len(t))
    return (noise - np.roll(noise, 1)) * np.exp(-t * 45) * 0.6 + np.sin(2 * np.pi * 420 * t) * np.exp(-t * 40) * 0.4


def music():
    beat = 60 / 112 / 2  # eighth notes
    bars = 16
    total = int(RATE * beat * 6 * bars)
    mix = np.zeros(total)

    def add(sound, step, gain):
        at = int(RATE * beat * step) % total
        index = (at + np.arange(len(sound))) % total  # tails wrap: seamless loop
        np.add.at(mix, index, sound * gain)

    # A scale in the manner of dastgah Shur on D (the second is a quarter tone low).
    cents = [0, 150, 300, 500, 700, 800, 1000, 1200, 1350, 1500]
    note = [293.66 * 2 ** (c / 1200) for c in cents]
    phrases = [
        [3, 3, 4, 3, 2, 1], [2, 1, 0, 1, 2, 2], [3, 4, 5, 4, 3, 2], [3, 2, 1, 0, 0, -1],
        [4, 4, 5, 6, 5, 4], [5, 4, 3, 4, 5, 4], [7, 6, 5, 4, 3, 4], [3, 2, 1, 2, 0, -1],
        [7, 7, 8, 7, 6, 5], [6, 5, 4, 5, 6, 7], [8, 7, 6, 7, 5, 4], [5, 4, 3, 2, 3, -1],
        [3, 4, 3, 2, 3, 4], [5, 3, 4, 2, 3, 1], [2, 3, 2, 1, 0, 1], [0, -1, 0, -1, 0, -1],
    ]
    for bar, phrase in enumerate(phrases):
        for i, n in enumerate(phrase):
            step = bar * 6 + i
            if n >= 0:
                add(pluck(note[n], 0.9), step, 0.42)
                if i == 0:  # riz: the quick tremolo of the santur
                    add(pluck(note[n], 0.5), step + 0.5, 0.20)
        root = [146.83, 196.0, 174.61, 146.83][(bar // 2) % 4]
        for i in (0, 3):
            add(pluck(root / (1 if i == 0 else 0.75), 1.1, 0.998), bar * 6 + i, 0.36)
        # 6/8 dance rhythm of the tombak.
        for i, low, gain in [(0, True, 0.9), (2, False, 0.35), (3, False, 0.5), (4, True, 0.45), (5, False, 0.3)]:
            add(drum(low), bar * 6 + i, gain * 0.6)
    return mix


def horn(freqs, pattern):
    parts = []
    for on, off in pattern:
        t = np.arange(int(RATE * on)) / RATE
        tone = sum(np.sign(np.sin(2 * np.pi * f * t)) * 0.4 + np.sin(2 * np.pi * f * 2 * t) * 0.3 for f in freqs)
        envelope = np.minimum(1, np.minimum(t / 0.012, (on - t) / 0.03))
        tone = np.convolve(tone, np.ones(4) / 4, "same")
        parts.append(tone * envelope)
        parts.append(np.zeros(int(RATE * off)))
    return np.concatenate(parts)


def whoosh():
    seconds = 0.7
    t = np.arange(int(RATE * seconds)) / RATE
    noise = rng.uniform(-1, 1, len(t))
    out = np.zeros(len(t))
    state = 0.0
    for i in range(len(t)):
        near = np.exp(-((t[i] - 0.3) / 0.13) ** 2)
        cut = 0.03 + 0.30 * near
        state += cut * (noise[i] - state)
        out[i] = state * near
    return out


def squeal():
    seconds = 1.0
    t = np.arange(int(RATE * seconds)) / RATE
    # Whole numbers of cycles per second keep the loop seamless.
    out = sum(a * np.sin(2 * np.pi * f * t + 1.6 * np.sin(2 * np.pi * 9 * t + f)) for f, a in [(1180, 1.0), (1463, 0.6), (2210, 0.25)])
    noise = rng.uniform(-1, 1, len(t))
    out = out * (0.8 + 0.2 * np.sin(2 * np.pi * 23 * t)) + (noise - np.roll(noise, 1)) * 0.5
    return out


if __name__ == "__main__":
    save("music.wav", music(), 0.8)
    save("horn_car.wav", horn([415.0, 523.0], [(0.16, 0.08), (0.30, 0.0)]))
    save("horn_truck.wav", horn([233.0, 277.0, 311.0], [(0.55, 0.0)]))
    save("whoosh.wav", whoosh())
    save("squeal.wav", squeal(), 0.6)
