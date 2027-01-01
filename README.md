# Nearby

Open two windows on a Mac. Connect to a Bluetooth board in one, turn on heart rate readings in the other, then light the LED on the board. Both windows share a single connection.

Nearby is a SwiftUI example for [AsyncCoreBluetooth](https://github.com/meech-ward/AsyncCoreBluetooth). It runs on Mac, iPhone and iPad. For a single recording screen, start with [Workout](https://github.com/meech-ward/AsyncCoreBluetooth/tree/release/2.x/Examples/Workout).

## Run the app

For the full example, plug a spare **Seeed Studio XIAO ESP32-C6 (4 MB)** into your computer with a USB data cable. [Install Nearby in desktop Chrome or Edge](https://meech-ward.github.io/AsyncCoreBluetoothExample/) or [build the firmware yourself](Firmware/README.md). Installation replaces the board’s firmware. The board generates synthetic readings and uses its built-in LED.

You can also use [another compatible peripheral](#board-profile) or open the app without a board. Building the app requires only Xcode.

1. Open [AsyncCoreBluetoothExample.xcodeproj](AsyncCoreBluetoothExample.xcodeproj) in Xcode with Swift 6.4. The [package](Package.swift) uses AsyncCoreBluetooth from 2.0.0 and MightFail from 0.3.0. No macros are required.
2. Choose **NearbyExample** and run on **My Mac** with macOS 15 or later. For an iPhone or iPad, use a physical device running iOS 18 or later and set your team and a unique bundle identifier in **Signing & Capabilities**.
3. On first launch, choose **Start Scanning**, allow Bluetooth access and select **NimBLE_GATT**. Check its identifier if several boards have the same name.
4. Turn on the switch beside **Last reading**. The XIAO sends a reading right away, then once a second. Its sequence starts with 72, 73, 73, 75. The repeated 73 is intentional. Choose **Turn On** and **Turn Off** to control the user LED.

The XIAO accepts one connection at a time. Choose **Disconnect** on the Mac before trying the phone. If the switch is off, the last reading can still be visible.

## Things to try

| Try this | What to watch for | Where it happens |
| --- | --- | --- |
| Open a second window with ⌘N on Mac. | Each window navigates independently. They share one Bluetooth manager. | [ApplicationSession](Sources/NearbyScreens/ApplicationSession.swift) |
| Scan in both windows and pick a board in one. | Both lists close on selection. Until then, the pickers share one scan. | [NearbySearch](Sources/NearbyScreens/NearbySearch.swift) |
| Turn on the switch beside **Last reading**. | Both windows show the confirmed switch state and the latest heart rate. | [DeviceView](Sources/NearbyScreens/DeviceView.swift) |
| Choose **Turn On** or **Turn Off**. | The app reports the last acknowledged LED command. Check the board to see whether the light changed. | [DeviceControls](Sources/NearbyScreens/DeviceControls.swift) |
| Choose **Disconnect**. | Both windows offer **Reconnect**. Closing and reopening a window leaves the connection stopped. | [PeripheralConnectionManager](Sources/NearbyScreens/PeripheralConnectionManager.swift) |
| Quit and open the app again. | Nearby tries the saved device on launch. Choose **Remove Device** from the disconnected screen to forget it. | [UserDefaults](Sources/NearbyScreens/UserDefaults.swift) |

A fresh launch starts a new session. The app doesn’t enable background restoration. If you used the earlier standalone example, select your device again. Nearby has a new bundle identifier and saves one selection.

## Board profile

For your own board, use `NimBLE_GATT` for both the advertised name and the GAP device name. Provide both services. A standard heart rate strap may lack the LED service.

| Service | Characteristic | What the board needs to do |
| --- | --- | --- |
| Heart Rate `180D` | Heart Rate Measurement `2A37` | Send updates when subscribed. Use a flags byte followed by an 8-bit BPM value if bit zero is clear, or a little-endian 16-bit BPM value if it’s set. |
| Automation IO `1815` | `00001525-1212-EFDE-1523-785FEABCD123` | Accept writes with response. One byte, `1` for on and `0` for off. |

For a quick check, send the two bytes `00 48` in hex after the switch turns on. The app should display 72 BPM. Send `01 33 01` to check the 16-bit path with 307 BPM.

**Stuck on Connecting after erasing the board?** A normal restart keeps the XIAO’s Bluetooth address. A full erase gives it a new one. Choose **Remove Device** on the connecting screen, then scan and select it again.

**Board missing?** Check that another device hasn’t connected. The XIAO advertises both services, but the app also works with boards that omit those UUIDs from advertisements. The [picker](Sources/NearbyScreens/ScanPeripheralsView.swift) filters by the name Core Bluetooth reports, which can be missing or cached. To filter by the advertised name itself, use `scanForAdvertisements`. For a different board, change [BLEIdentifiers](Sources/NearbyScreens/BLEIdentifiers.swift), [discovery](Sources/NearbyScreens/PeripheralConnectionManager.swift) and the controls together.

## Adapting the example

Nearby uses [MightFail](https://github.com/might-fail/swift-might-fail) to handle errors in a `guard`. The user controls notifications through `setNotifyValue`. The view reads `heartRateMeasurementCharacteristic.value.tracked`. To record individual updates under that same switch, register `heartRateMeasurementCharacteristic.packets()` before enabling it. The first packet can arrive before the app confirms that notifications are on. When a listening task should control notifications itself, use `peripheral.notifications(for:in:)`.

For your host app, see the [Bluetooth purpose string](Nearby.xcconfig) and the [sandboxed Mac app’s Bluetooth entitlement](Nearby.entitlements).

## Verify without hardware

Run `swift test` for the [window ownership](Tests/NearbyScreensTests/SharingTests.swift) and [packet decoding](Tests/NearbyScreensTests/ReadingTests.swift) checks. Run `swift build --product NearbyAppCheck` to compile the app entry point from SwiftPM. Launch the Xcode app bundle to use Bluetooth.

To check the firmware logic and the bytes shared with Swift, run these from the repository root with Xcode and Python 3 installed.

```sh
bash Firmware/check.sh
python3 Tests/Contract/check.py
```

The [packet examples](Tests/Contract/nearby-v1.json) exercise the firmware encoder, Swift decoder and LED command parser. Use a board to check Bluetooth delivery and the light itself.

## Updating dependencies

SwiftPM and Xcode each keep a `Package.resolved`. To update Bluetooth, run `swift package update asynccorebluetooth` for the tests, then update AsyncCoreBluetooth in Xcode for the app. Review the [test versions](Package.resolved) and [app versions](AsyncCoreBluetoothExample.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved) together. [CI](.github/workflows/build.yml) checks that the packages and revisions match.

**Pulling into an older clone?** If Git says it would overwrite an untracked `Package.resolved`, close Xcode. Move only the untracked files Git names outside the checkout, keeping their directories so the two files stay distinct. Pull again and compare the saved versions and revisions before discarding anything.

## License

[MIT](LICENSE)
