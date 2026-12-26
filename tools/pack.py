"""Packs Total Slopification into a btm mod store and prints the digest to give to --client-mod.

    python tools/pack.py [--store DIR] [--game DIR] [--shaders]

mod.json holds the manifest's name, version, requires and settings. Every lua/*.lua becomes an unsynced script, in name
order, and every file under data/ an unsynced data file at the same path in the game's namespace (data/objects3d/armcom.3do
replaces objects3d/armcom.3do). "when" in mod.json maps a script's or data file's path to the setting that switches it.

With --shaders the mod has the steps of shaders/steps.json too, for a btm that runs mods' shaders with pictures of their own (--gpu-renderer
--mod-shaders). An older btm refuses a mod that has any, so without it the mod is packed for every btm, and draws all with its painter.

The main menu's picture is made from the player's own copy of the game (tools/menu.py): --game, else $TA_DIR, else Steam's folder.
Without the game, or Pillow and numpy, the mod is packed without it.
"""
import argparse, hashlib, json, os, pathlib, sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import menu  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
SHADERS = ROOT / "shaders"


def default_store():
    if os.environ.get("BTM_MOD_STORE"):
        return pathlib.Path(os.environ["BTM_MOD_STORE"])
    if os.name == "nt":
        return pathlib.Path(os.environ["LOCALAPPDATA"]) / "btm" / "store"
    if sys.platform == "darwin":
        return pathlib.Path.home() / "Library/Application Support/btm/store"
    return pathlib.Path(os.environ.get("XDG_DATA_HOME") or pathlib.Path.home() / ".local/share") / "btm/store"


def menu_picture(game):
    game = game or os.environ.get("TA_DIR") or "C:/Program Files (x86)/Steam/steamapps/common/Total Annihilation"
    try:
        data = menu.make(game, ROOT / "art" / "logo.png")
        why = f"{menu.NAME} isn't in {game}"
    except (ImportError, OSError, ValueError) as e:
        data, why = None, e
    if data is None:
        print(f"packed without the main menu's lettering: {why}", file=sys.stderr)
    return data


def shader_steps():
    """The pictures of the shaders, and each step's name, text and keys, in the order in which they run.

    A step's text is the pieces of shaders/lib that it "uses", after the base, and its own file: the one "of" its name, or its own name.
    "reads" are the pictures it reads. Its file has the place of each as R_ and the picture's name, or the name before a "=". "with" are
    numbers that make several steps of one file."""
    text = lambda path: path.read_text("utf-8")
    table = json.loads(text(SHADERS / "steps.json"))
    steps = []
    for step in table["steps"]:
        reads = [r.split("=") for r in step.get("reads", "").split()]
        numbers = {f"R_{role[0]}": k for k, role in enumerate(reads)} | step.get("with", {})
        pieces = ["".join(f"const {name}: i32 = {k};\n" for name, k in numbers.items())]
        pieces += [text(SHADERS / "lib" / f"{piece}.wgsl") for piece in ["base", *step["uses"].split()]]
        pieces.append(text(SHADERS / f"{step.get('of', step['name'])}.wgsl"))
        keys = {k: step[k] for k in ("into", "blend", "corners") if k in step}
        if reads:
            keys["reads"] = [r[-1] for r in reads]
        steps.append((f"{step['name']}.wgsl", "\n".join(pieces).encode(), keys))
    return table["pictures"], steps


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
    ap.add_argument("--game", help="the folder of Total Annihilation, for the main menu's picture")
    ap.add_argument("--shaders", action="store_true", help="with the shaders, for a btm that runs them")
    args = ap.parse_args()
    store = args.store
    manifest = json.loads((ROOT / "mod.json").read_text("utf-8"))
    when = manifest.pop("when", {})
    parts = []
    for f in sorted((ROOT / "lua").glob("*.lua")):
        # one digest on every machine, whatever the checkout's line ends
        parts.append(("lua/" + f.name, {"kind": "lua", "name": f.name, "digest": put(store, f.read_bytes().replace(b"\r\n", b"\n"))}))
    if args.shaders:
        manifest["requires"]["shaders"] = 1
        manifest["pictures"], steps = shader_steps()
        for name, text, keys in steps:
            parts.append(("shaders/" + name, {"kind": "shader", "name": name, "digest": put(store, text), **keys}))
    data = ROOT / "data"
    for f in sorted(p for p in data.rglob("*") if p.is_file() and not p.name.startswith(".")):
        path = f.relative_to(data).as_posix()
        parts.append(("data/" + path, {"kind": "data", "path": path, "digest": put(store, f.read_bytes())}))
    picture = menu_picture(args.game)
    if picture:
        parts.append(("menu", {"kind": "data", "path": menu.NAME, "digest": put(store, picture)}))
    unknown = set(when) - {name for name, _ in parts}
    if unknown:
        sys.exit(f"mod.json: \"when\" names files that aren't there: {', '.join(sorted(unknown))}")
    for name, part in parts:
        if part["kind"] != "shader":
            part["synced"] = False
        if name in when:
            part["when"] = when[name]
    manifest["parts"] = [part for _, part in parts]
    print(put(store, json.dumps(manifest, indent=1, ensure_ascii=False).encode()))


if __name__ == "__main__":
    main()
