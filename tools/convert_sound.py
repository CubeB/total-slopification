"""Turns a recording of your own into the mod's sounds, in data/sounds/.

    python tools/convert_sound.py hit FILE.wav [FOLDER]       the hitmarker: slop_hit1 to 4.wav, and slop_kill1 and 2.wav made from it
    python tools/convert_sound.py triple FILE.wav [FOLDER]    the shout at a triple kill: slop_triple.wav

Any WAV will do: of 8 to 32 bits or floating point, any rate and any number of channels. It is made mono, rid of the silence around it, brought
to a loud level without clipping, and written in 16 bits at 44100 Hz or, if the recording has less, its own rate. Use only a recording that
you may publish. tools/make_sounds.py leaves these files alone from then on. Needs numpy.
"""
import argparse, pathlib, struct, sys
import numpy as np

OUT = pathlib.Path(__file__).resolve().parent.parent / "data" / "sounds"
MOST_RATE, LEAST_RATE = 44100, 8000
MAX_FILE = 1048576                      # bytes that btm plays
LONGEST = {"hit": .15, "triple": 6.0}   # seconds that are kept
KEEP = .92                              # the highest peak


def read(path):
    """The samples, a row for each moment and a column for each channel, from -1 to 1, and the rate."""
    b = path.read_bytes()
    if b[:4] != b"RIFF" or b[8:12] != b"WAVE":
        raise ValueError("it is not a WAV file: save it as one first")
    at, form, data = 12, None, None
    while at + 8 <= len(b) and data is None:
        name, size = b[at:at + 4], struct.unpack_from("<I", b, at + 4)[0]
        if name == b"fmt ":
            kind, channels, rate, _, _, bits = struct.unpack_from("<HHIIHH", b, at + 8)
            if kind == 0xFFFE and size >= 26:
                kind = struct.unpack_from("<H", b, at + 32)[0]
            form = kind, channels, rate, bits
        elif name == b"data":
            data = b[at + 8:at + 8 + size]
        at += 8 + size + size % 2
    if not form or data is None or not form[1] or not form[2]:
        raise ValueError("the WAV has no sound in it")
    kind, channels, rate, bits = form
    data = data[:len(data) - len(data) % (bits // 8 * channels or 1)]
    if kind == 3 and bits in (32, 64):
        a = np.frombuffer(data, f"<f{bits // 8}").astype(float)
    elif kind == 1 and bits == 8:
        a = np.frombuffer(data, "u1") / 128.0 - 1
    elif kind == 1 and bits in (16, 32):
        a = np.frombuffer(data, f"<i{bits // 8}") / 2.0 ** (bits - 1)
    elif kind == 1 and bits == 24:
        three = np.frombuffer(data, "u1").reshape(-1, 3).astype(np.int32)
        a = ((three[:, 0] << 8 | three[:, 1] << 16 | three[:, 2] << 24) >> 8) / 2.0 ** 23
    else:
        raise ValueError(f"a WAV of kind {kind} with {bits} bits can't be read: save it as 16 bit PCM first")
    if not np.isfinite(a).all():
        raise ValueError("the WAV has samples that are no numbers")
    return a.reshape(-1, channels), rate


def mono(a):
    a = a - a.mean(0)
    one = a.mean(1)
    loudest = a[:, (a ** 2).sum(0).argmax()]
    # channels that are each other's opposite would cancel
    return one if (one ** 2).sum() > .25 * (loudest ** 2).sum() else loudest


def resampled(a, ratio):
    """The sound with `ratio` times as many samples."""
    if ratio == 1:
        return a
    padded = np.concatenate([np.zeros(2048), a, np.zeros(2048 + len(a) % 2)])
    n = round(len(padded) * ratio)
    s = np.fft.rfft(padded)
    m = n // 2 + 1
    s = s[:m] if m <= len(s) else np.concatenate([s, np.zeros(m - len(s))])
    out = np.fft.irfft(s, n) * ratio
    start = round(2048 * ratio)
    return out[start:start + round(len(a) * ratio)]


def level(a, rate):
    """How loud it is around each moment."""
    n = max(1, int(.004 * rate))
    return np.sqrt(np.convolve(a ** 2, np.ones(n) / n, "same"))


def faded(a, rate, start, end):
    a = a.copy()
    i, o = min(len(a), int(start * rate)), min(len(a), int(end * rate))
    if i:
        a[:i] *= np.linspace(0, 1, i)
    if o:
        a[-o:] *= np.linspace(1, 0, o)
    return a


def limited(a):
    """What goes past .6 is bent over, and never reaches KEEP."""
    over = np.abs(a) > .6
    a = a.copy()
    a[over] = np.sign(a[over]) * (.6 + (KEEP - .6) * np.tanh((np.abs(a[over]) - .6) / (KEEP - .6)))
    return a


def trimmed(a, rate, least, after):
    """The sound without the silence around it: what is under `least` of its peak, but `after` seconds of its end."""
    there = np.nonzero(np.abs(a) > least * np.abs(a).max())[0]
    return a[there[0]:there[-1] + 1 + int(after * rate)]


def raised(a):
    return a / np.abs(a).max() * KEEP


def tick(a, rate):
    """The recording as it is, with all that leads up to its loudest moment. Only its level is changed."""
    a = trimmed(a, rate, .01, .003)
    if len(a) > LONGEST["hit"] * rate:
        print(f"  only its first {LONGEST['hit'] * 1000:.0f} ms are kept", file=sys.stderr)
        a = a[:int(LONGEST["hit"] * rate)]
    loudest = level(a, rate).argmax() / rate * 1000
    print(f"  its loudest moment is {loudest:.0f} ms after its start" + (": more than a tick of the game, so it will sound late" if loudest > 33 else ""))
    return raised(faded(a, rate, .0001, .002))


def kill(a, rate):
    """The same, a bit fuller by a deeper one under it, and once more after it."""
    deep = resampled(a, 2.0)
    kernel = np.hanning(max(3, int(.0012 * rate)))
    deep = np.convolve(deep, kernel / kernel.sum(), "same")
    deep *= .3 / max(np.abs(deep).max(), 1e-9)
    apart = int(max(.055, min(.085, len(a) / rate * 1.3)) * rate)
    out = np.zeros(apart + max(len(a), len(deep)))
    for at, much in ((0, 1), (apart, .8)):
        out[at:at + len(a)] += much * a
        out[at:at + len(deep)] += much * deep[:len(out) - at]
    return raised(faded(out, rate, 0, .01))


def shout(a, rate):
    a = trimmed(a[np.argmax(np.abs(a) > .02 * np.abs(a).max()):], rate, .004, .02)      # a quiet end is part of a voice
    if len(a) > LONGEST["triple"] * rate:
        print(f"  only its first {LONGEST['triple']:.0f} seconds are kept", file=sys.stderr)
        a = a[:int(LONGEST["triple"] * rate)]
    # as loud as speech can well be: its loud parts at a set level, and the peaks bent
    n = max(1, int(.05 * rate))
    parts = np.sqrt(np.convolve(a ** 2, np.ones(n) / n, "same"))
    gain = min(.3 / max(np.percentile(parts, 90), 1e-9), 3 / np.abs(a).max())
    return limited(faded(a * gain, rate, .003, .03))


def write(folder, name, a, rate):
    data = (a.clip(-1, 1) * 32767).round().astype("<i2").tobytes()
    if len(data) + 44 > MAX_FILE:
        raise ValueError(f"{name}.wav would be larger than btm plays")
    head = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1, rate, rate * 2, 2, 16, b"data", len(data))
    (folder / f"{name}.wav").write_bytes(head + data)
    print(f"{name}.wav  {len(a) / rate * 1000:.0f} ms, {rate} Hz, peak {np.abs(a).max():.2f}, {len(data) + 44} bytes")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("what", choices=["hit", "triple"])
    ap.add_argument("file", type=pathlib.Path)
    ap.add_argument("folder", type=pathlib.Path, nargs="?", default=OUT)
    args = ap.parse_args()
    try:
        a, rate = read(args.file)
        if not len(a) or np.abs(a).max() < 1e-4:
            raise ValueError("it is silent")
        a = mono(a)
        if rate > MOST_RATE or rate < LEAST_RATE:
            to = min(MOST_RATE, max(LEAST_RATE, rate))
            a, rate = resampled(a, to / rate), to
        args.folder.mkdir(parents=True, exist_ok=True)
        if args.what == "triple":
            write(args.folder, "slop_triple", shout(a, rate), rate)
            return
        one = tick(a, rate)
        # nearly the same each time, as it is known by its sameness
        for i, (pitch, much) in enumerate(((1, 1), (.998, .995), (1.002, .995), (1.003, .99)), 1):
            write(args.folder, f"slop_hit{i}", raised(resampled(one, 1 / pitch)) * much, rate)
        for i, pitch in enumerate((1, 1.003), 1):
            write(args.folder, f"slop_kill{i}", kill(resampled(one, 1 / pitch), rate), rate)
    except (OSError, ValueError, struct.error) as e:
        sys.exit(f"{args.file}: {e}")


if __name__ == "__main__":
    main()
