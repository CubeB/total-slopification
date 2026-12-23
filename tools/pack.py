"""Packs Total Slopification into a btm mod store and prints the digest to give to --client-mod.

    python tools/pack.py [--store DIR]

mod.json holds the manifest's name, version, requires and settings. Every lua/*.lua becomes an unsynced script, in name
order, and every file under data/ an unsynced data file at the same path in the game's namespace (data/objects3d/armcom.3do
replaces objects3d/armcom.3do). "when" in mod.json maps a script's or data file's path to the setting that switches it.
"""
import argparse, hashlib, json, os, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def default_store():
    if os.environ.get("BTM_MOD_STORE"):
        return pathlib.Path(os.environ["BTM_MOD_STORE"])
    if os.name == "nt":
        return pathlib.Path(os.environ["LOCALAPPDATA"]) / "btm" / "store"
    if sys.platform == "darwin":
        return pathlib.Path.home() / "Library/Application Support/btm/store"
    return pathlib.Path(os.environ.get("XDG_DATA_HOME") or pathlib.Path.home() / ".local/share") / "btm/store"


def put(store, data):
    digest = hashlib.sha256(data).hexdigest()
    path = store / "blobs" / digest[:2] / digest
    if not path.exists() or path.read_bytes() != data:
        path.parent.mkdir(parents=True, exist_ok=True)
        temp = store / f"{digest}.tmp"
        temp.write_bytes(data)
        os.replace(temp, path)
    return digest


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--store", type=pathlib.Path, default=default_store())
    store = ap.parse_args().store
    manifest = json.loads((ROOT / "mod.json").read_text("utf-8"))
    when = manifest.pop("when", {})
    parts = []
    for f in sorted((ROOT / "lua").glob("*.lua")):
        # one digest on every machine, whatever the checkout's line ends
        parts.append(("lua/" + f.name, {"kind": "lua", "name": f.name, "digest": put(store, f.read_bytes().replace(b"\r\n", b"\n"))}))
    data = ROOT / "data"
    for f in sorted(p for p in data.rglob("*") if p.is_file() and not p.name.startswith(".")):
        path = f.relative_to(data).as_posix()
        parts.append(("data/" + path, {"kind": "data", "path": path, "digest": put(store, f.read_bytes())}))
    unknown = set(when) - {name for name, _ in parts}
    if unknown:
        sys.exit(f"mod.json: \"when\" names files that aren't there: {', '.join(sorted(unknown))}")
    for name, part in parts:
        part["synced"] = False
        if name in when:
            part["when"] = when[name]
    manifest["parts"] = [part for _, part in parts]
    print(put(store, json.dumps(manifest, indent=1, ensure_ascii=False).encode()))


if __name__ == "__main__":
    main()
