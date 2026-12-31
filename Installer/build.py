"""Stage a self-contained installer from the tested C6 build. Use an activated IDF shell."""
from hashlib import sha256
from pathlib import Path
import argparse
import os
import shutil
import subprocess
import sys
import tempfile

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("build", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()
source = Path(__file__).resolve().parent
root = source.parent
build, output = args.build.resolve(), args.output.absolute()
if output.exists() or output.is_symlink():
    sys.exit("Choose a new output directory.")
os.chdir(root)
revision = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()

with tempfile.TemporaryDirectory(dir=output.parent) as work:
    site = Path(work) / "site"
    subprocess.run([sys.executable, "Firmware/installer/stage.py", build, site], check=True)
    notices = subprocess.check_output([sys.executable, "Firmware/installer/notices.py"])
    modules = source / "node_modules"
    loader = modules / "@espressif/esptool-js"
    shutil.copyfile(loader / "bundle.js", site / "esptool.js")
    with (site / "notices.txt").open("wb") as stream:
        stream.write(notices)
        for name, path in [
            ("@espressif/esptool-js", loader / "LICENSE"),
            ("esp-flasher-stub", modules / "esp-flasher-stub/LICENSE-MIT"),
            ("atob-lite", modules / "atob-lite/LICENSE.md"),
            ("pako", modules / "pako/LICENSE"),
        ]:
            stream.write(f"\n\n{name}\n\n".encode() + path.read_bytes())
        zlib = (modules / "pako/lib/zlib/deflate.js").read_bytes().split(b"const {", 1)[0]
        stream.write(b"\n\nzlib (pako)\n\n" + zlib)
    digest = sha256((site / "checksums.json").read_bytes()).hexdigest()
    for name in ("index.html", "style.css", "radio.svg", "xiao.svg", "install.js", "firmware.js"):
        text = (source / name).read_text(encoding="utf-8")
        text = text.replace("SOURCE_REF", revision).replace("CHECKSUM_DIGEST", digest)
        (site / name).write_text(text, encoding="utf-8")
    (site / ".nojekyll").touch()
    site.rename(output)
print(f"Staged {output} from {revision}")
