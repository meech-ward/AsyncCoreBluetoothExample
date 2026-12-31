# Nearby installer

[Install the demo](https://meech-ward.github.io/AsyncCoreBluetoothExample/) on a spare **Seeed Studio XIAO ESP32-C6 with 4 MB of flash**. The page uses Web Serial and [Espressif’s esptool-js](https://github.com/espressif/esptool-js). All files are served from this site. The browser downloads and verifies the firmware before offering to connect.

**Connect board** opens the serial picker and resets the selected board. The installer can check the chip and capacity. You need to confirm the physical board model. **Install Nearby** replaces the bootloader, partition table and application. Back up any data you need. With the [Nearby partition layout](../Firmware/installer/README.md), the three separate writes leave the saved Bluetooth identity in place.

If a write is interrupted, unplug the board, plug it back in and repeat the full installation. Close any open serial monitor first. You can also [flash from source](../Firmware/README.md).

## Build the page

From a Git checkout at the repository root, activate ESP-IDF 6.1.1 with its C6 tools. Use Node.js with npm. You only need these tools to build the installer.

```sh
bash Firmware/build.sh
npm ci --prefix Installer --ignore-scripts
python3 Installer/build.py Firmware/.build/esp32c6 Installer/dist
python3 -m http.server 8000 --bind 127.0.0.1 --directory Installer/dist
```

Open [the local page](http://127.0.0.1:8000/). Use a new output directory for each build. The script checks the [firmware pins](../Firmware/installer/stage.py), assembles license notices and links to the current Git revision. Different host toolchains can change the embedded ELF identifier. The tested images match on Apple silicon and Ubuntu ARM64. If a pin fails, investigate the build before updating it.

## Publish a verified build

CI stages the site without deploying it. For a firmware update, verify the new images on hardware before changing the pins. Use a clean, pushed revision. Install from the staged page, verify the three flash regions against the staged files and check reconnect, readings and LED commands in Nearby.

Publish only the contents of the staged directory, including `.nojekyll` and `notices.txt`, at the root of the dedicated `gh-pages` branch. Check the served hashes against the staging directory. To roll back, restore the last verified site in a new commit on that branch. This affects future downloads. Already flashed boards keep their installed firmware.
