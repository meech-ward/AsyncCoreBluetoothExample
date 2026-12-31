"""Check this demo's build settings and image identities offline. No serial port."""
from hashlib import sha256
import json
from pathlib import Path
import shlex
import sys

build = Path(sys.argv[1]).resolve()


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def read(name):
    return json.loads((build / name).read_text())


def arguments(entry):
    for arg in shlex.split(entry["command"]):
        if arg.startswith("@"):
            yield from shlex.split((Path(entry["directory"]) / arg[1:]).read_text())
        else:
            yield arg


project = read("project_description.json")
require(project["target"] == "esp32c6" and project["project_name"] == "nearby",
        "Expected the Nearby ESP32-C6 project")
config = (build / "sdkconfig").read_text().splitlines()
for setting in ("CONFIG_BT_NIMBLE_ENABLED=y", "CONFIG_BT_NIMBLE_MAX_CONNECTIONS=1",
                "CONFIG_BT_NIMBLE_DEFER_CONN_EVENTS_UNTIL_CONNECT=y",
                "# CONFIG_BT_NIMBLE_ENABLE_CONN_REATTEMPT is not set",
                "CONFIG_APP_REPRODUCIBLE_BUILD=y", "CONFIG_ESP_CONSOLE_USB_SERIAL_JTAG=y",
                "CONFIG_ESPTOOLPY_FLASHSIZE_4MB=y"):
    require(setting in config, f"Check sdkconfig.defaults and use a clean build. Expected {setting}")

commands = read("compile_commands.json")
for unit in ("main/main.cpp", "main/board.cpp", "host/src/ble_att.c", "host/src/ble_att_svr.c"):
    matches = [c for c in commands if c["file"].endswith("/" + unit)]
    require(len(matches) == 1, f"Expected exactly one compile command for {unit}")
    flags = set(arguments(matches[0]))
    needed = ({"-std=gnu++26", "-Os", "-fno-rtti", "-fno-exceptions", "-Werror"}
              if unit.endswith(".cpp") else
              {"-DMYNEWT_VAL_BLE_ATT_SVR_WRITE_NO_RSP=0", "-DMYNEWT_VAL_BLE_ATT_SVR_SIGNED_WRITE=0"})
    require(needed <= flags, f"Missing flags for {unit}: {needed - flags}")

manifest = read("flasher_args.json")
files = {"0x0": "bootloader/bootloader.bin", "0x8000": "partition_table/partition-table.bin",
         "0x10000": "nearby.bin"}
require(manifest["extra_esptool_args"]["chip"] == "esp32c6" and manifest["flash_files"] == files,
        "Unexpected chip or partition layout")
require(manifest["flash_settings"] == {"flash_mode": "dio", "flash_size": "4MB", "flash_freq": "40m"},
        "Expected 4 MB DIO flash at 40 MHz")
for name in ("bootloader/bootloader.bin", "nearby.bin"):
    image = (build / name).read_bytes()
    require(image[:1] == b"\xe9" and image[2:4] == b"\x02\x20" and image[12:14] == b"\x0d\x00",
            f"Unexpected ESP32-C6 header in {name}")
    require(image[23] == 1 and sha256(image[:-32]).digest() == image[-32:],
            f"Missing or invalid image digest in {name}")

elf = sha256((build / "nearby.elf").read_bytes()).digest()
require(image[80:112].rstrip(b"\0") == b"nearby" and image[176:208] == elf,
        "Application descriptor does not match nearby.elf")
require(image[144:176].rstrip(b"\0").decode() == project["git_revision"], "SDK version mismatch")
print(f"PASS Nearby for ESP32-C6, 4 MB, {project['git_revision']}, GNU C++26, -Os")
print("PASS one connection, deferred events, manual advertising retry, ATT commands disabled")
print(f"Application {len(image)} bytes. Console elf={elf.hex()}")
for name in files.values():
    print(sha256((build / name).read_bytes()).hexdigest(), name)
