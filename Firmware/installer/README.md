# Stage Nearby firmware

For the complete web page, follow [the installer build](../../Installer/README.md). This step prepares just the firmware and its manifest.

From the Nearby root, use Python 3 and a complete [firmware build](../README.md#build-and-check) in its original location. The compiler database may refer to response files there. Staging needs no SDK activation, packages, network or device.

```sh
python3 Firmware/installer/stage.py Firmware/.build/esp32c6 /path/to/empty-or-missing-directory
```

The tool runs [the image checks](../tests/image.py), checks `flash_args`, then verifies all three SHA-256 pins for the board-tested v1 build (XIAO ESP32-C6, 4 MB, ESP-IDF 6.1.1). A different image needs review, fresh board tests and an intentional pin update in `stage.py`. Stage privately and use the output only after a successful exit.

Keep the five files together. `manifest.json` references `bootloader.bin` at `0x0`, `partition-table.bin` at `0x8000` and `nearby.bin` at `0x10000`. In `checksums.json`, `algorithm` is `"sha256"` and `files` maps those three filenames and `manifest.json` to lowercase hex digests of their exact bytes. Hash the bytes before parsing. These hashes check consistency. Authenticity depends on a trusted distribution channel. Supply the firmware licenses and notices separately with any redistribution.

## Preserve the Bluetooth identity

Leave **Erase device** unchecked. [ESP Web Tools](https://esphome.github.io/esp-web-tools/#creating-your-manifest) can erase by default on a new install, so the manifest explicitly requests the choice. A custom installer should skip pre-erase, disable erase-all and write the three parts separately. A padded merged file could overwrite the gaps.

On the tested layout, even sector-rounded writes skip NVS (`0x9000–0xEFFF`) and PHY data (`0xF000–0xFFFF`). The installation replaces the bootloader, partition table and application. Only rely on NVS preservation with a compatible layout. Nearby stores its Bluetooth address in `nearby/address_v1` on first use. An erase changes that identity and clients may need to remove the old device and scan again. The firmware stops on storage errors without automatically erasing NVS.
