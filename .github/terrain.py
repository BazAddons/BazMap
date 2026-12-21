from pathlib import Path
import hashlib
import sys
import zipfile

tiles = Path("Tiles")
base = Path(sys.argv[1])
with base.open("rb") as src:
    digest = hashlib.file_digest(src, "sha256").hexdigest()
if digest != "41b83866348f76f24e360e68dfd04d808f659c7814205934205a0ae4736bdf07":
    sys.exit("Unexpected v001 archive")
if Path("GatherData.lua").read_text().strip() != "-- Public package placeholder. The local import includes both notices.":
    sys.exit("Private gathering data must not be released")
tiles.mkdir(exist_ok=True)
with zipfile.ZipFile(base) as archive:
    names = {Path(f).name for f in archive.namelist() if f.startswith("BazMap/Tiles/") and f.endswith(".blp")}
    if len(names) != 6004:
        sys.exit("Incomplete base terrain")
    for name in names:
        patch = Path(".github/terrain") / name
        data = patch.read_bytes() if patch.exists() else archive.read("BazMap/Tiles/" + name)
        (tiles / name).write_bytes(data)
if {f.name for f in tiles.iterdir()} != names:
    sys.exit("Unexpected terrain files")
print(f"Restored {len(names)} tiles")
