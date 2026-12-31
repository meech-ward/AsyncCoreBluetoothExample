"""Compare the firmware codec with the Swift app decoder and known Bluetooth payloads."""
import json
from pathlib import Path
import subprocess
import tempfile

here = Path(__file__).resolve().parent
app = here.parents[1]


def run(*command, data=b""):
    return subprocess.run(command, input=data, stdout=subprocess.PIPE, check=True, timeout=60).stdout


def expect(label, actual, expected):
    if actual != expected:
        raise SystemExit(f"{label}: expected {expected!r}, got {actual!r}")


vectors = json.loads((here / "nearby-v1.json").read_text())
if not all(vectors[key] for key in ("measurements", "truncated", "led")):
    raise SystemExit("Missing a group of Nearby examples")

with tempfile.TemporaryDirectory() as scratch:
    codec = Path(scratch) / "codec"
    decode = Path(scratch) / "decode"
    run("c++", "-std=c++23", "-Wall", "-Wextra", "-Werror", "-I", app / "Firmware/main",
        here / "Codec.cpp", "-o", codec)
    run("swiftc", "-swift-version", "6", "-warnings-as-errors", "-parse-as-library",
        app / "Sources/NearbyScreens/HeartRate.swift", here / "Decode.swift", "-o", decode)

    for bpm, payload in vectors["measurements"]:
        packet = run(codec, "measure", data=str(bpm).encode())
        expect(f"Firmware encoding of {bpm}", packet, bytes.fromhex(payload))
        expect(f"Swift decoding of {payload}", json.loads(run(decode, data=packet)), bpm)

    for payload in vectors["truncated"]:
        expect(f"Truncated measurement {payload!r}", json.loads(run(decode, data=bytes.fromhex(payload))), None)

    for payload, requested in vectors["led"]:
        result = run(codec, "led", data=bytes.fromhex(payload))
        expect(f"LED command {payload!r}", json.loads(result), requested)

print("Nearby measurements, truncated packets and LED commands passed on the host.")
