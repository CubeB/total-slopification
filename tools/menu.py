"""The main menu's picture with Total Slopification's lettering under the game's title.

The picture is the game's own art, so it isn't in this repository: it is read from the player's copy of the game when the mod is
packed, and only goes into that player's mod store.
"""
import pathlib, struct, zlib

NAME = "bitmaps/FrontendX.pcx"
TOP = 286                       # the row of the picture where the lettering's picture starts, its empty margin included


def _unpack(block):
    """One chunk of an archived file."""
    magic, _, kind, crypt, packed, size, check = struct.unpack_from("<4sBBBIII", block)
    data = block[19:19 + packed]
    if magic != b"SQSH" or sum(data) & 0xFFFFFFFF != check:
        raise ValueError("a damaged chunk")
    if crypt:
        data = bytes(((b - i) ^ i) & 255 for i, b in enumerate(data))
    if kind == 2:
        out = zlib.decompress(data)
    elif kind == 1:
        out, window, at, i = bytearray(), bytearray(4096), 1, 0
        while True:
            tags = data[i]
            i += 1
            for bit in range(8):
                if tags >> bit & 1:
                    word = data[i] | data[i + 1] << 8
                    i += 2
                    if word >> 4 == 0:
                        break
                    copy = [((word >> 4) + k) & 4095 for k in range((word & 15) + 2)]
                else:
                    copy = None
                    literal = data[i]
                    i += 1
                for k in copy or [None]:
                    byte = literal if k is None else window[k]
                    out.append(byte)
                    window[at] = byte
                    at = at + 1 & 4095
            else:
                continue
            break
        out = bytes(out)
    else:
        out = data
    if len(out) != size:
        raise ValueError("a damaged chunk")
    return out


def _from_archive(path, name):
    """A file of an HPI archive, or None when it has none of that name."""
    with open(path, "rb") as f:
        head = f.read(20)
        if len(head) < 20 or head[:8] != b"HAPI\0\0\1\0":
            return None
        end, key, start = struct.unpack_from("<III", head, 8)
        key = ~(key * 4 | key >> 6) & 255 if key else 0

        def read(at, n):
            f.seek(at)
            data = f.read(n)
            return bytes((at + i & 255) ^ key ^ (~b & 255) for i, b in enumerate(data)) if key else data

        directory = bytes(start) + read(start, end - start)
        at = start
        for part in name.lower().split("/"):
            count, entries = struct.unpack_from("<II", directory, at)
            for i in range(count):
                label, data, folder = struct.unpack_from("<IIB", directory, entries + 9 * i)
                if directory[label:directory.index(0, label)].decode("latin-1").lower() == part:
                    at = data
                    break
            else:
                return None
        if folder:
            return None
        offset, size, kind = struct.unpack_from("<IIB", directory, at)
        if not kind:
            return read(offset, size)
        chunks = (size + 65535) // 65536
        lengths = struct.unpack(f"<{chunks}I", read(offset, 4 * chunks))
        offset += 4 * chunks
        out = b""
        for n in lengths:
            out += _unpack(read(offset, n))
            offset += n
        return out


def find(game):
    """The picture as the game in the folder `game` has it: a loose file, else that of the first archive with one."""
    loose = game / NAME
    if loose.is_file():
        return loose.read_bytes()
    for kind in (".gp3", ".ccx", ".ufo", ".hpi"):
        for path in sorted((p for p in game.iterdir() if p.suffix.lower() == kind), key=lambda p: p.name.lower()):
            data = _from_archive(path, NAME)
            if data:
                return data
    return None


def lettered(pcx, logo):
    """The PCX file with the lettering laid on it, in the picture's own palette."""
    import numpy as np
    from PIL import Image

    if pcx[:4] != b"\x0a\x05\x01\x08" or pcx[-769] != 12 or pcx[65] != 1:
        raise ValueError("the menu's picture is not a PCX of 256 colours")
    x0, y0, x1, y1 = struct.unpack_from("<4H", pcx, 4)
    w, h, line = x1 - x0 + 1, y1 - y0 + 1, struct.unpack_from("<H", pcx, 66)[0]
    rows, i = bytearray(), 128
    while len(rows) < line * h:
        b = pcx[i]
        i += 1
        if b >= 0xC0:
            rows += bytes([pcx[i]]) * (b & 63)
            i += 1
        else:
            rows.append(b)
    pixels = np.frombuffer(bytes(rows[:line * h]), "u1").reshape(h, line).copy()
    palette = np.frombuffer(pcx[-768:], "u1").reshape(256, 3).astype(int)
    art = np.asarray(Image.open(logo).convert("RGBA")).astype(float)
    ah, aw = art.shape[:2]
    left = (w - aw) // 2
    part = pixels[TOP:TOP + ah, left:left + aw]
    a = art[..., 3:] / 255
    want = art[..., :3] * a + palette[part] * (1 - a)
    # an ordered dither, as few of the palette's colours are near
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - 0.47
    want += np.tile(bayer, (ah // 4 + 1, aw // 4 + 1))[:ah, :aw, None] * 9
    # 0 and 255 can mean something to the game: only the colours that the picture has already
    used = np.unique(pixels)
    nearest = used[((want[:, :, None] - palette[used]) ** 2).sum(-1).argmin(-1)]
    part[a[..., 0] > 0.02] = nearest[a[..., 0] > 0.02]
    out = bytearray(pcx[:128])
    for row in pixels:
        row, i = row.tobytes(), 0
        while i < line:
            n = 1
            while i + n < line and n < 63 and row[i + n] == row[i]:
                n += 1
            if n > 1 or row[i] >= 0xC0:
                out.append(0xC0 | n)
            out.append(row[i])
            i += n
    return bytes(out) + b"\x0c" + pcx[-768:]


def make(game, logo):
    data = find(pathlib.Path(game))
    return lettered(data, logo) if data else None
