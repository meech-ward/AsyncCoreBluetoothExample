# Nearby on a XIAO ESP32-C6

Use a **bare Seeed Studio XIAO ESP32-C6 with 4 MB of flash**. The board uses its onboard antenna and active-low user LED. No phone setup, Wi-Fi credentials, sensor or expansion board is required to run the firmware. The readings are synthetic. This single-central demo allows a nearby client to operate the LED. Keep it on a test bench and leave external loads disconnected.

For the quickest setup, [install the tested firmware in desktop Chrome or Edge](https://meech-ward.github.io/AsyncCoreBluetoothExample/). Use a USB data cable. Connecting resets the board. Confirm the model before you choose **Install Nearby**. This replaces the bootloader, partition table and app. Back up anything you need first. Then [run the Swift app](../README.md#run-the-app).

## Build and check

From this directory, use a C++23 host compiler and Bash for the first two checks. The second needs AddressSanitizer and UndefinedBehaviorSanitizer support. For the firmware, activate ESP-IDF with its matching ESP32-C6 tools and Python environment in the same shell. The tested release is [ESP-IDF 6.1.1](https://github.com/espressif/esp-idf/releases/tag/v6.1.1) with RISC-V GCC 15.2.0. The project keeps the SDK’s GNU C++26 mode.

```sh
bash check.sh
SANITIZE=1 bash check.sh
idf.py --version
bash build.sh
```

All commands above run offline with installed tools. They do not open a port. The firmware directory stands alone. The [host tests](tests/host.cpp) exercise the same decisions used by the device. The [image check](tests/image.py) verifies the selected chip, flash settings, key NimBLE options, compiler flags, image headers and ELF identity. On an SDK change use a fresh copy without generated files. Review the two NimBLE definitions in [CMakeLists.txt](CMakeLists.txt) against that SDK.

The output directory is `.build/esp32c6/`. Keep its `flash_args`, three binary images and `nearby.elf` together. Save the printed ELF digest to identify what is running. The application binary alone is insufficient for an empty board.

### When you have a board

Confirm the physical board, flash capacity and USB port first. Use a USB data cable and a single serial monitor. The following **writes firmware**. Set `PORT` to the selected board’s serial port before running it. Close the monitor with Ctrl+].

```sh
idf.py -B .build/esp32c6 -DSDKCONFIG="$PWD/.build/esp32c6/sdkconfig" -p "${PORT:?Set PORT first}" flash monitor
```

1. In Nearby on a Mac, choose **Start Scanning** and select **NimBLE_GATT**. The GAP name and complete advertised name match. Both service UUIDs are advertised. Only one central can connect. Disconnect any other client before trying an iPhone.
2. Turn on the switch beside **Last reading**. Expect 72, 73, 73, 75, 76, 74, 71, 70 BPM in a loop. The first submission is queued on the NimBLE host and subsequent submissions are scheduled one second apart. The repeated 73 can look like one reading. A packet observer on this same connection can count both.
3. Turn the switch off, then back on. Submissions should stop, then start at 72 again. Choose **Turn On** and **Turn Off**. Compare the app acknowledgement with the physical user LED. The power indicator is separate.
4. With the LED on, disconnect. Expect the LED to switch off and advertising to resume. Reconnect and enable readings again. Repeat after a board reset. If the saved selection no longer resolves, use **Remove Device** and scan again.

## What crosses the connection

| Service and characteristic | Contract |
| --- | --- |
| Heart Rate `180D` / `2A37` | Notify while subscribed. `00 48` is 72 BPM. Bit zero selects a little-endian 16-bit value above 255. The codec tests include `01 33 01` for 307 BPM. |
| Automation IO `1815` / `00001525-1212-EFDE-1523-785FEABCD123` | Write with response. Exactly one byte, `01` for on or `00` for off. Reject invalid lengths and other values. A GPIO error leaves the last confirmed command unchanged. |

[wire.hpp](main/wire.hpp) owns the bytes. [session.hpp](main/session.hpp) holds the connection, subscription, deadlines and LED confirmation. [main.cpp](main/main.cpp) connects them to NimBLE. The LED characteristic exposes only write with response. In this SDK the access callback receives the same write operation for commands and requests, so this **whole** Bluetooth server also disables unsigned and signed write commands. Revisit that choice before adding a characteristic that needs writes without response.

- A successful advertisement owns the pending connection until the host gets a result. A failed setup is checked again on a later host turn. SDK auto-retry is disabled.
- Only the host handles connection, subscription and advertising state. A subscription gets a new ticket even when a handle is reused. A queued wake with an obsolete ticket cannot send a reading. A late wake makes one attempt. A failed submission advances the sequence without retrying that value.
- [board.cpp](main/board.cpp) preloads GPIO15 high before enabling output. GPIO3 low enables the antenna switch and GPIO14 low selects the onboard antenna. Startup, disconnect and host reset request LED off. If that request fails at runtime, the board retries before advertising again.
- On the first boot, the board stores a static random Bluetooth address in NVS under `nearby/address_v1`. An ordinary restart or application update that preserves NVS reuses it. Clearing NVS changes the identity. A malformed stored address or startup storage error stops initialization. No automatic erase occurs. A stable address cannot guarantee that a client retains its selection.

## Troubleshooting

**The first number I saw was 73.** The screen shows the latest reading. To check individual packets, register a reader before enabling notifications. On a Mac the reader logged 72 before the controls logged confirmation that notifications were on. At the other end, the board can submit a final packet just before it processes unsubscribe and the app may never receive it.

**An invalid LED command returned code 13.** Keep the error domain alongside the code. On macOS 26.7.5 and iOS 27.0.1, the board rejected `02` with ATT 19 (Value Not Allowed). Both clients reported `CBInternalErrorDomain` 13. Empty and two-byte writes produced `CBATTErrorDomain` 13 (Invalid Attribute Value Length). All three rejections left the previous LED command in effect. Avoid relying on a particular translation by Core Bluetooth.

## Read the console

USB rows start with `NEARBY`. On sync and connect, check the `elf` and `boot` identifiers. In the event rows, `us` is board time in microseconds. Group rows by `boot`, `conn` and `stream`. Watch `sub` for the active subscription. The `stream` number remains visible after it stops.

| Observation | What it establishes |
| --- | --- |
| `event=sample rc=0` | NimBLE accepted the submission. Compare the value and order with an independent client observer for delivery. `submitted` and `failed` count attempts by outcome across this boot. |
| `event=write rc=0` | GPIO accepted the requested level before the server returned success. `led` is the last confirmed logical setting. Verify the client response and visible output separately. |
| `event=write` with a nonzero `rc` | The handler rejected the write. Check `len`, `value` and unchanged `led`. A missing row may mean the request stopped earlier. A value of −1 means no byte was decoded. |
| `event=disconnect` or `event=reset` | Check the reason in `rc`, subscription stop, LED state and next advertising result. An `off_failed` row means the off request failed. |
| Increasing `lost` | The bounded console queue dropped reports. Even a zero count cannot establish that a USB reader captured every row. |

Host checks and compilation do not exercise the radio, the physical LED, real flash retention, operating-system caching or the Swift UI. Record those observations separately.
