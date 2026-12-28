#!/usr/bin/env python3
"""Generates the pothole textures and impact sounds (numpy + Pillow).
Run from the project root: python3 tools/build_pothole_assets.py
"""
import os
import wave

import numpy as np
from PIL import Image

SIZE = 256
HOLE_FILL = 0.85  # must match PotholeManager.HOLE_FILL
RATE = 44100


def noise(rng, cells):
    small = Image.fromarray((rng.random((cells, cells)) * 255).astype(np.uint8))
    return np.asarray(small.resize((SIZE, SIZE), Image.BICUBIC), dtype=float) / 255.0


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(base, color, amount):
    return base + (np.array(color, dtype=float) - base) * amount[..., None]


def texture(seed):
    rng = np.random.default_rng(seed)
    y, x = (np.mgrid[0:SIZE, 0:SIZE] + 0.5) / SIZE * 2 - 1
    angle = np.arctan2(y, x)
    edge = np.ones_like(x)
    for k, amp in ((2, 0.07), (3, 0.08), (5, 0.05), (9, 0.035)):
        edge += amp * np.sin(k * angle + rng.uniform(0, 6.3))
    edge += (noise(rng, 24) - 0.5) * 0.22
    d = np.hypot(x, y) / (HOLE_FILL * edge)
    grain = noise(rng, 96) - 0.5
    lumps = noise(rng, 20) - 0.5

    rgb = np.zeros((SIZE, SIZE, 3)) + (34, 31, 29)
    rgb += (grain * 40 + lumps * 26)[..., None]
    wall = smooth(0.55, 0.95, d)
    # The far wall (top of the image) catches the light, the near wall is dark.
    rgb = mix(rgb, (112, 100, 88), wall * smooth(0.0, 0.8, -y) * 0.85)
    rgb = mix(rgb, (10, 10, 11), wall * smooth(0.0, 0.7, y) * 0.9)
    # Broken light rim around the hole.
    rim = smooth(0.9, 0.98, d) * (1 - smooth(1.02, 1.14, d))
    rgb = mix(rgb, (126, 124, 122), rim * np.clip(0.45 + lumps * 1.6, 0, 1))
    alpha = 1 - smooth(0.98, 1.06, d)
    # Thin cracks that run out of the hole.
    for _ in range(5):
        a = rng.uniform(-np.pi, np.pi)
        wobble = (noise(rng, 14) - 0.5) * 0.5
        diff = np.angle(np.exp(1j * (angle - a + wobble)))
        dist = np.abs(diff) * np.hypot(x, y)
        crack = (dist < 0.012) * (d > 0.9) * (1 - smooth(1.05, rng.uniform(1.15, 1.35), d))
        rgb = mix(rgb, (16, 16, 18), crack)
        alpha = np.maximum(alpha, crack * 0.85)
    alpha *= 1 - smooth(0.93, 1.0, np.maximum(np.abs(x), np.abs(y)))
    rgba = np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA")


def sound(seed, length, thump_hz, clunk, rattle):
    rng = np.random.default_rng(seed)
    t = np.arange(int(RATE * length)) / RATE

    def lowpass(sig, hz):
        k = np.exp(-2 * np.pi * hz / RATE)
        out = np.empty_like(sig)
        acc = 0.0
        for i, v in enumerate(sig):
            acc = v * (1 - k) + acc * k
            out[i] = acc
        return out

    phase = 2 * np.pi * np.cumsum(thump_hz * (1 + 0.8 * np.exp(-t * 40))) / RATE
    mono = np.sin(phase) * np.exp(-t * 18)                            # tyre thump
    mono += lowpass(rng.uniform(-1, 1, t.size), 900) * np.exp(-t * 45) * 1.6  # slap
    late = np.clip(t - 0.045, 0, None)                                # damper
    gate = (t >= 0.045)
    for hz, amp in ((190, 1.0), (437, 0.5), (911, 0.25)):
        mono += clunk * amp * np.sin(2 * np.pi * hz * late) * np.exp(-late * 38) * gate
    shake = lowpass(rng.uniform(-1, 1, t.size), 2500)
    mono += rattle * shake * np.exp(-late * 14) * np.abs(np.sin(2 * np.pi * 17 * late)) * gate
    mono *= np.minimum(1, t / 0.002) * np.minimum(1, (length - t) / 0.03)
    return mono / np.abs(mono).max() * 0.92


def main():
    os.makedirs("assets/textures/potholes", exist_ok=True)
    os.makedirs("assets/audio/road", exist_ok=True)
    for i in range(4):
        texture(11 + i).save(f"assets/textures/potholes/pothole_{i}.png")
    for name, args in (("light", (1, 0.22, 95, 0.12, 0.0)),
                       ("medium", (2, 0.32, 72, 0.3, 0.35)),
                       ("heavy", (3, 0.45, 55, 0.5, 0.8))):
        data = (sound(*args) * 32767).astype("<i2")
        with wave.open(f"assets/audio/road/pothole_{name}.wav", "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes(data.tobytes())


if __name__ == "__main__":
    main()
