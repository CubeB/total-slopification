"""Shows a sharpened unit beside the original, in the browser.

    uv run --no-project units/serve.py [--game ~/.rwe/Data] [--port 8137]

The original is read from your own game files while this runs, and served to this machine only. Nothing of it is written down.
"""
import argparse, base64, http.server, json, os, pathlib, re, struct

import gamefiles

HERE = pathlib.Path(__file__).resolve().parent
DATA = HERE.parent / "dist/sharp"  # what sharpen.py made; ignored by git


def text(d, at):
    return d[at:d.index(0, at)].decode("latin-1")


def model(d):
    pieces, stack = [], [(0, -1)]
    while stack:
        at, parent = stack.pop()
        _, nv, np, sel, x, y, z, name, _, v, p, sib, child = struct.unpack_from("<13i", d, at)
        faces = []
        for i in range(np):
            col, n, _, ia, ta, _, _, _ = struct.unpack_from("<8i", d, p + 32 * i)
            if i != sel and n > 2:
                faces.append({"i": struct.unpack_from(f"<{n}H", d, ia), "t": text(d, ta).lower() if ta else "", "c": col & 255})
        pieces.append({"name": text(d, name).lower(), "parent": parent, "at": [c / 65536 for c in (x, y, z)],
                       "v": [[c / 65536 for c in struct.unpack_from("<3i", d, v + 12 * i)] for i in range(nv)], "f": faces})
        if sib:
            stack.append((sib, parent))
        if child:
            stack.append((child, len(pieces) - 1))
    return pieces


def pixels(d, at):
    w, h, _, _, key, packed, layers = struct.unpack_from("<HHhhBBH", d, at)
    at = struct.unpack_from("<I", d, at + 16)[0]
    if layers:
        return None
    if not packed:
        return w, h, bytes(d[at:at + w * h])
    out = bytearray()
    for _ in range(h):
        n = struct.unpack_from("<H", d, at)[0]
        line, at, row, i = d[at + 2:at + 2 + n], at + 2 + n, bytearray(), 0
        while i < n and len(row) < w:
            c = line[i]
            if c & 1:
                row += bytes([key]) * (c >> 1); i += 1
            elif c & 2:
                row += line[i + 1:i + 2] * ((c >> 2) + 1); i += 2
            else:
                row += line[i + 1:i + 2 + (c >> 2)]; i += 2 + (c >> 2)
        out += (row + bytes([key]) * w)[:w]
    return w, h, bytes(out)


def entries(d):
    for at in struct.unpack_from(f"<{struct.unpack_from('<H', d, 4)[0]}I", d, 12):
        frames = struct.unpack_from("<H", d, at)[0]
        yield text(d[at + 8:at + 40] + b"\0", 0).lower(), [struct.unpack_from("<I", d, at + 40 + 8 * f)[0] for f in range(frames)]


class Library:
    def __init__(self, game):
        self.game = gamefiles.Namespace(game)
        self.tex = {}
        names = [f for f in self.game.list("textures") if f.endswith(".gaf")]
        for f in sorted(names, key=lambda f: f == "logos.gaf"):
            d = self.game.read("textures/" + f)
            for name, frames in entries(d):
                self.tex.setdefault(name, (d, frames))
        p = self.game.read("palettes/palette.pal")
        self.palette = [list(p[i * 4:i * 4 + 3]) for i in range(256)]

    def units(self):
        """Every unit's model, name, description and side."""
        out = {}
        for f in self.game.list("units"):
            if f.endswith(".fbi"):
                t = self.game.read("units/" + f).decode("latin-1")
                get = lambda k: (re.search(rf"(?im)^\s*{k}\s*=\s*([^;]*);", t) or ["", ""])[1].strip()
                out.setdefault((get("objectname") or f[:-4]).lower(), (get("name"), get("description"), get("side")))
        return sorted(([k, *v] for k, v in out.items()), key=lambda u: (u[3], u[1].lower()))

    def pack(self, d, own):
        tex = dict(self.tex)
        if own:
            for f in (DATA / "textures").glob("*.gaf"):
                g = f.read_bytes()
                tex.update({n: (g, fr) for n, fr in entries(g)})
        pieces, out = model(d), {}
        for name in {f["t"] for p in pieces for f in p["f"] if f["t"]}:
            if name in tex:
                g, frames = tex[name]
                got = [pixels(g, a) for a in (frames if len(frames) == 10 else frames[:1])]
                if all(got):
                    out[name] = {"w": got[0][0], "h": got[0][1], "f": [base64.b64encode(x[2]).decode() for x in got]}
        return {"pieces": pieces, "tex": out, "pal": self.palette}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--game", type=pathlib.Path, default=pathlib.Path(os.environ.get("TA_DIR", "~/.rwe/Data")))
    ap.add_argument("--port", type=int, default=8137)
    a = ap.parse_args()
    lib = Library(a.game.expanduser())

    class Page(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            path = self.path.split("?")[0]
            m = re.fullmatch(r"/(ours|game)/([a-z0-9_]+)", path)
            try:
                if path == "/":
                    body, kind = (HERE / "viewer.html").read_bytes(), "text/html; charset=utf-8"
                elif path == "/units":
                    made = {f.stem for f in (DATA / "objects3d").glob("*.3do")}
                    body, kind = json.dumps([u for u in lib.units() if u[0] in made]).encode(), "application/json"
                elif m:
                    own = m[1] == "ours"
                    d = (DATA / f"objects3d/{m[2]}.3do").read_bytes() if own else lib.game.read(f"objects3d/{m[2]}.3do")
                    body, kind = json.dumps(lib.pack(d, own)).encode(), "application/json"
                else:
                    raise KeyError(path)
            except (KeyError, FileNotFoundError):
                return self.send_error(404)
            self.send_response(200)
            self.send_header("Content-Type", kind)
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *_):
            pass

    print(f"http://127.0.0.1:{a.port}/", flush=True)
    http.server.ThreadingHTTPServer(("127.0.0.1", a.port), Page).serve_forever()


if __name__ == "__main__":
    main()
