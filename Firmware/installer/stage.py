"""Stage the hardware-tested Nearby C6 release offline. Requires a complete IDF build."""
import argparse
from contextlib import ExitStack
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys


# Nearby v1, ESP-IDF 6.1.1. Review the layout and repeat the board checks before repinning.
PARTS = (
    (0, "bootloader/bootloader.bin",
     "5f2253ef5406b72dd6fae1af5648fdfb27c333120e7a33b4a6acc908545d7349"),
    (0x8000, "partition_table/partition-table.bin",
     "7f00b6c042a89b15b0cac534f82ed988caf29278ff5700b0c511eb1b5bb7c820"),
    (0x10000, "nearby.bin",
     "8807563c287ffc4494c7e837d7d3fbbc0852ff8feb7a8f172a1d11af07c245e0"),
)


def encode(document):
    return (json.dumps(document, indent=2) + "\n").encode("utf-8")


def bundle(build):
    checker = Path(__file__).resolve().parents[1] / "tests/image.py"
    subprocess.run([sys.executable, "-B", checker, build], check=True, stdout=subprocess.DEVNULL)

    expected_args = ["--flash-mode", "dio", "--flash-freq", "40m", "--flash-size", "4MB"]
    for offset, source, _ in PARTS:
        expected_args.extend((hex(offset), source))
    if (build / "flash_args").read_text().split() != expected_args:
        raise ValueError("Unexpected flash_args for Nearby v1")

    files = {}
    parts = []
    for offset, source, expected in PARTS:
        data = (build / source).read_bytes()
        if sha256(data).hexdigest() != expected:
            raise ValueError(f"{source} differs from the board-tested Nearby v1 image")
        name = Path(source).name
        files[name] = data
        parts.append({"path": name, "offset": offset})

    files["manifest.json"] = encode({
        "name": "Nearby",
        "version": "1",
        # Without this prompt ESP Web Tools can erase the whole chip on a new install.
        "new_install_prompt_erase": True,
        "new_install_improv_wait_time": 0,
        "builds": [{"chipFamily": "ESP32-C6", "parts": parts}],
    })
    files["checksums.json"] = encode({
        "algorithm": "sha256",
        "files": {name: sha256(data).hexdigest() for name, data in files.items()},
    })
    return files


def stage(build, output):
    if output.is_symlink() or (output.exists() and (not output.is_dir() or any(output.iterdir()))):
        raise ValueError("Use a missing or empty output directory, without a symlink")
    files = bundle(build)
    with ExitStack() as rollback:
        if not output.exists():
            output.mkdir(parents=True)
            rollback.callback(output.rmdir)
        for name, data in files.items():
            path = output / name
            with path.open("xb") as stream:
                rollback.callback(path.unlink)
                stream.write(data)
            if path.read_bytes() != data:
                raise OSError(f"Failed readback for {name}")
        rollback.pop_all()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    try:
        stage(args.build, args.output)
    except subprocess.CalledProcessError:
        sys.exit("Nearby image check failed")
    except (OSError, ValueError) as error:
        sys.exit(f"Cannot stage Nearby: {error}")
    print(f"Verified Nearby v1 for ESP32-C6 in {args.output}")
    print("Keep Erase device unchecked to preserve NVS.")
