"""Generates Footfall's alarm tones. Every sound is synthesised here, so there is no
third-party audio in the app. Each file is 28 seconds (iOS alert sounds over 30 seconds
fall back to the default) and rises in volume, so the first seconds are gentler.

Run: python3 Brand/sounds-src/make_tones.py Upright/Sounds
"""
import sys
import wave
from pathlib import Path

import numpy as np

RATE = 22050
LENGTH = 28.0


def envelope(n, attack=0.005, release=0.08):
    """Short fade in and out so notes do not click."""
    env = np.ones(n)
    a = max(1, int(attack * RATE))
    r = max(1, int(release * RATE))
    env[:a] = np.linspace(0, 1, a)
    env[-r:] = np.linspace(1, 0, r)
    return env


def tone(freq, seconds, kind="sine", decay=None):
    t = np.arange(int(seconds * RATE)) / RATE
    if kind == "sine":
        wave_ = np.sin(2 * np.pi * freq * t)
    elif kind == "soft-square":
        # First few odd harmonics only: bright but not harsh.
        wave_ = sum(np.sin(2 * np.pi * freq * k * t) / k for k in (1, 3, 5, 7))
        wave_ /= 1.4
    elif kind == "bell":
        # Two-operator FM gives a bell.
        mod = 1.4 * np.exp(-t * 3) * np.sin(2 * np.pi * freq * 2.76 * t)
        wave_ = np.sin(2 * np.pi * freq * t + mod)
    else:
        raise ValueError(kind)
    out = wave_ * envelope(len(t))
    if decay:
        out *= np.exp(-t * decay)
    return out


def place(track, clip, at):
    start = int(at * RATE)
    end = min(len(track), start + len(clip))
    if start < len(track):
        track[start:end] += clip[: end - start]


def rise_curve(n, start=0.18, full_at=18.0):
    """Volume from `start` to full over `full_at` seconds, then full."""
    t = np.arange(n) / RATE
    return np.clip(start + (1 - start) * (t / full_at), start, 1.0)


def sunrise():
    track = np.zeros(int(LENGTH * RATE))
    notes = [523.25, 659.25, 783.99, 1046.5]  # C E G C
    at, gap = 0.0, 0.42
    while at < LENGTH - 1:
        for f in notes:
            place(track, tone(f, 0.5, "sine", decay=3.5) * 0.8, at)
            at += gap
        at += gap
        gap = max(0.2, gap * 0.93)  # speeds up
    return track * rise_curve(len(track))


def pulse():
    track = np.zeros(int(LENGTH * RATE))
    at = 0.0
    while at < LENGTH - 1:
        for i in range(4):
            place(track, tone(880, 0.09, "soft-square") * 0.7, at + i * 0.14)
        at += 1.0
    return track * rise_curve(len(track), start=0.3, full_at=14)


def chime():
    track = np.zeros(int(LENGTH * RATE))
    scale = [587.33, 659.25, 783.99, 880.0, 987.77, 1174.66]  # D pentatonic
    order = [0, 2, 4, 3, 5, 4, 2, 1]
    at, i = 0.0, 0
    while at < LENGTH - 1.5:
        f = scale[order[i % len(order)]]
        place(track, tone(f, 1.6, "bell", decay=2.2) * 0.6, at)
        at += 0.55
        i += 1
    return track * rise_curve(len(track), start=0.15, full_at=20)


def siren():
    track = np.zeros(int(LENGTH * RATE))
    at, high = 0.0, False
    while at < LENGTH - 0.5:
        place(track, tone(1046.5 if high else 784.0, 0.24, "soft-square") * 0.6, at)
        at += 0.26
        high = not high
    return track * rise_curve(len(track), start=0.45, full_at=10)


def drum():
    track = np.zeros(int(LENGTH * RATE))
    t = np.arange(int(0.35 * RATE)) / RATE
    # A low thump: falling pitch with fast decay.
    thump = np.sin(2 * np.pi * (110 * np.exp(-t * 9) + 45) * t) * np.exp(-t * 11)
    at = 0.0
    beat = 0
    while at < LENGTH - 0.5:
        place(track, thump * 0.95, at)
        if beat % 4 == 3:
            place(track, tone(440, 0.35, "soft-square", decay=4) * 0.35, at)
        at += 0.36
        beat += 1
    return track * rise_curve(len(track), start=0.35, full_at=12)


TONES = {
    "footfall-sunrise": sunrise,
    "footfall-pulse": pulse,
    "footfall-chime": chime,
    "footfall-siren": siren,
    "footfall-drum": drum,
}


def write(path, samples):
    peak = np.max(np.abs(samples)) or 1.0
    data = np.int16(samples / peak * 0.92 * 32767)
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def resolve():
    """Played once when a mission is done, not an alarm: a suspended chord that settles
    into major, 1.6 seconds, soft bells. The sun has come up."""
    n = int(1.6 * RATE)
    track = np.zeros(n)
    # C5, F5, G5 (sus4), then F5 falls to E5: C major.
    for freq, at in ((523.25, 0.0), (698.46, 0.04), (783.99, 0.08)):
        place(track, tone(freq, 0.55, kind="bell", decay=3.0) * 0.5, at)
    for freq, at in ((523.25, 0.5), (659.25, 0.52), (783.99, 0.54), (1046.5, 0.58)):
        place(track, tone(freq, 1.05, kind="bell", decay=2.2) * 0.5, at)
    fade = np.ones(n)
    fade[-int(0.25 * RATE):] = np.linspace(1, 0, int(0.25 * RATE))
    return track * fade


# Sounds the app plays itself. Short, and not alarm tones.
EFFECTS = {"footfall-resolve": resolve}


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    out.mkdir(parents=True, exist_ok=True)
    for name, make in TONES.items():
        write(out / f"{name}.wav", make())
        print(name)
    for name, make in EFFECTS.items():
        write(out / f"{name}.wav", make())
        print(name)
