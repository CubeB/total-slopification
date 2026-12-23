"""Synthesises the sounds of the hitmarkers and of the combo counter into data/sounds/: 22050 Hz, 16 bits, mono. Every one is made here
from sines and noise; nothing is taken from a recording.

A sound that this script didn't make is never overwritten: whoever puts a recording of their own in its place (tools/convert_sound.py) keeps
it. The digests of what it made are in data/sounds/.made. To get a sound of its own back, delete the file first.

    python tools/make_sounds.py [FOLDER]      needs numpy; writes to data/sounds/ unless told another folder
"""
import hashlib, pathlib, struct, sys
import numpy as np

OUT = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent / "data" / "sounds"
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


def tick(pitch, body=1.0):
    """The hitmarker's tick: a hard, dry click with a small wooden body, and the flick of a second one 11 ms after it."""
    t = time(.045)
    out = np.zeros(int(.062 * RATE))

    def click(seed, fade, up):
        rng = np.random.default_rng(seed)
        ring = sum(p * np.sin(2 * np.pi * f * pitch * up * t + 1.2) * np.exp(-t / fade) for f, p in ((2450, 1), (3180, .9), (4270, .6)))
        return ring + 1.5 * noise(rng, t, 2000 * up, 5600 * up, fade * .8)

    wood = np.sin(2 * np.pi * 930 * pitch * t + .6) * np.exp(-t / .0065) + .5 * np.sin(2 * np.pi * 715 * pitch * t + .6) * np.exp(-t / .008)
    add(out, 0, click(5, .0024, 1))
    add(out, 0, wood, .5 * body)
    add(out, .011, click(6, .0017, 1.12), .8)
    add(out, .011, wood, .15 * body)
    return np.tanh(out / np.abs(out).max() * 1.6)


def add(out, at, sound, level=1.0):
    i = int(at * RATE)
    n = min(len(sound), len(out) - i)
    out[i:i + n] += level * sound[:n]


MADE = OUT / ".made"
made = set(MADE.read_text().split()) if MADE.is_file() else set()


def save(name, sound, peak):
    path = OUT / f"{name}.wav"
    if path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest() not in made:
        print(f"{name}.wav  kept: this script didn't make it")
        return
    n = min(len(sound), 60)
    sound = sound.copy()
    sound[-n:] *= np.linspace(1, 0, n)                       # no click at the end
    data = (sound / np.abs(sound).max() * peak * 32767).round().astype("<i2").tobytes()
    head = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1, RATE, RATE * 2, 2, 16, b"data", len(data))
    path.write_bytes(head + data)
    made.add(hashlib.sha256(head + data).hexdigest())
    print(f"{name}.wav  {len(sound) / RATE * 1000:.0f} ms  {len(data) + 44} bytes")


def kill(pitch):
    """The same tick for a kill, twice, on a short knock."""
    out = np.zeros(int(.135 * RATE))
    t = time(.07)
    knock = np.sin(2 * np.pi * (210 * t + 1.5 * (1 - np.exp(-t / .006)))) * np.exp(-t / .016)
    for at, level in ((0, .85), (.058, 1)):
        add(out, at, tick(pitch, 1.5), level)
        add(out, at, knock, .3 * level)
    return np.tanh(out * 1.2)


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
# nearly the same each time, as it is known by its sameness
for i, (p, level) in enumerate(((1, .9), (.994, .89), (1.005, .885), (1.01, .88)), 1):
    save(f"slop_hit{i}", tick(p), level)
for i, p in enumerate((1, 1.01), 1):
    save(f"slop_kill{i}", kill(p), .92)
for i in range(7):
    save(f"slop_combo{i + 1}", combo(i), .8)
# the shout at a triple kill: three slabs, each higher, until there is a recording
shout = np.zeros(int(1.1 * RATE))
for i, step in enumerate((1, 3, 6)):
    add(shout, .15 * i, combo(step), .6 + .2 * i)
save("slop_triple", np.tanh(shout), .9)
MADE.write_text("\n".join(sorted(made)) + "\n", newline="\n")
