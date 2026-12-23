"""Synthesises the sounds of the hitmarkers and of the combo counter into data/sounds/: 22050 Hz, 16 bits, mono. Every one is made here
from sines and noise; nothing is taken from a recording.

    python tools/make_sounds.py            needs numpy
"""
import pathlib, struct
import numpy as np

OUT = pathlib.Path(__file__).resolve().parent.parent / "data" / "sounds"
RATE = 22050


def time(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def bell(t, tones, fade):
    """Sines (frequency, strength), which die away, the higher the faster."""
    return sum(p * np.sin(2 * np.pi * f * t) * np.exp(-t / (fade * (tones[0][0] / f) ** .5)) for f, p in tones)


def noise(rng, t, low, high, fade):
    """Noise between two frequencies that dies away."""
    spectrum = np.fft.rfft(rng.standard_normal(len(t)))
    f = np.fft.rfftfreq(len(t), 1 / RATE)
    spectrum[(f < low) | (f > high)] = 0
    n = np.fft.irfft(spectrum, len(t))
    return n / np.abs(n).max() * np.exp(-t / fade)


def tick(rng, seconds, pitch, fade):
    """One dry tick: a click of noise on a very short, high, metallic ring."""
    t = time(seconds)
    ring = bell(t, [(2350 * pitch, 1), (3720 * pitch, .8), (5480 * pitch, .55), (7350 * pitch, .3)], fade)
    return ring + 1.1 * noise(rng, t, 2500, 9500, .0022)


def add(out, at, sound, level=1.0):
    i = int(at * RATE)
    n = min(len(sound), len(out) - i)
    out[i:i + n] += level * sound[:n]


def save(name, sound, peak):
    n = min(len(sound), 60)
    sound = sound.copy()
    sound[-n:] *= np.linspace(1, 0, n)                       # no click at the end
    data = (sound / np.abs(sound).max() * peak * 32767).round().astype("<i2").tobytes()
    head = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1, RATE, RATE * 2, 2, 16, b"data", len(data))
    (OUT / f"{name}.wav").write_bytes(head + data)
    print(f"{name}.wav  {len(sound) / RATE * 1000:.0f} ms  {len(data) + 44} bytes")


def hit(seed, pitch):
    """The hitmarker: two ticks, 34 ms apart, the second a little higher."""
    rng = np.random.default_rng(seed)
    out = np.zeros(int(.085 * RATE))
    add(out, 0, tick(rng, .05, pitch, .0065), .8)
    add(out, .034, tick(rng, .05, pitch * 1.09, .0085))
    return out


def kill(seed, pitch):
    """The fuller one of a kill: the double tick on a knock from below, with a short ring after it."""
    rng = np.random.default_rng(seed)
    out = np.zeros(int(.26 * RATE))
    t = time(.12)
    add(out, 0, np.sin(2 * np.pi * (150 * t + 9 * (1 - np.exp(-t / .012)) / 2)) * np.exp(-t / .03), .9)
    add(out, 0, tick(rng, .06, pitch * .82, .011), .8)
    add(out, .040, tick(rng, .08, pitch * .92, .014))
    add(out, .040, bell(time(.21), [(1175 * pitch, .5), (1760 * pitch, .45), (2349 * pitch, .3)], .055), .75)
    return out


def combo(step):
    """A slab of metal that slams down, and a chord on it, a step higher and fuller for each word."""
    rng = np.random.default_rng(100 + step)
    length = .62 + .09 * step
    t = time(length)
    out = np.zeros(len(t))
    thud = np.sin(2 * np.pi * (52 * t + 3.2 * (1 - np.exp(-t / .03)))) * np.exp(-t / (.10 + .015 * step))
    add(out, 0, thud, .6)
    add(out, 0, noise(rng, t, 300, 5000, .022), .9)
    plate = [(f * (1 + .01 * step), p) for f, p in ((311, .5), (507, .5), (823, .45), (1290, .35), (2017, .25), (3103, .18))]
    add(out, 0, bell(t, plate, .11 + .01 * step), .6)
    root = 220 * 2 ** ((0, 2, 4, 5, 7, 9, 12)[step] / 12)
    for i, interval in enumerate((0, 7, 12, 16, 19, 24)[:2 + (step + 1) // 2 + (step == 6)]):
        f, at = root * 2 ** (interval / 12), .045 + .028 * i
        s = time(length - at)
        brass = sum(np.sin(2 * np.pi * f * k * s * (1 + d)) / k ** 1.25 for k in range(1, 9) if f * k < 9000 for d in (-.0018, .0018))
        add(out, at, brass * (1 - np.exp(-s / .008)) * np.exp(-s / (.16 + .03 * step)), .26)
    return np.tanh(out * .9)


OUT.mkdir(parents=True, exist_ok=True)
for i, p in enumerate((1, .965, 1.035, 1.07), 1):
    save(f"slop_hit{i}", hit(i, p), .62)
for i, p in enumerate((1, 1.06), 1):
    save(f"slop_kill{i}", kill(20 + i, p), .75)
for i in range(7):
    save(f"slop_combo{i + 1}", combo(i), .8)
