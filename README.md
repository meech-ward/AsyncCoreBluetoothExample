# Nearby

**Release candidate** · The versioned installation instructions below apply after 2.0.0 ships. To try Nearby now, clone `release/2.x` of [AsyncObservable](https://github.com/meech-ward/AsyncObservable/tree/release/2.x), [AsyncCoreBluetooth](https://github.com/meech-ward/AsyncCoreBluetooth/tree/release/2.x) and this app into sibling directories with their repository names. In these temporary copies, replace the AsyncObservable dependency in the Bluetooth manifest with `.package(path: "../AsyncObservable")` and the Bluetooth dependency in this app’s manifest with `.package(path: "../AsyncCoreBluetooth")`. Leave other dependencies as written. Run `swift test` in the app directory or open the Xcode project below. CI uses temporary tags on the runner to test the version requirements.

A SwiftUI example for iPhone, iPad and Mac. Connect to a NimBLE board, switch heart rate notifications on or off and send an LED command. Open two windows on Mac to see how they share the device and one Bluetooth manager.

The [package](Package.swift) uses AsyncCoreBluetooth from 2.0.0 and MightFail from 0.3.0. The app uses the plain library products and does not require enabling macros.

**Coming from the earlier standalone example?** Nearby uses a new bundle identifier. The earlier example stored several device IDs in `deviceUUIDs`. Nearby remembers a single selection in `connectedDeviceId`. Select your device again on first use. If adapting this for an existing app, preserve its list and let the user choose which device to reconnect.

## Run the app

1. Use Xcode with Swift 6.4 and open [AsyncCoreBluetoothExample.xcodeproj](AsyncCoreBluetoothExample.xcodeproj).
2. Select the **NearbyExample** scheme. Choose My Mac on macOS 15 or newer, or a physical iPhone or iPad running iOS 18 or newer. For a physical iOS device, select your team and a unique bundle identifier in Signing & Capabilities.
3. Run the app and choose **Start Scanning**. Allow Bluetooth access, then select your board. No device is required to open the initial screen.
4. Turn on the heart rate switch to show the latest measurement. **Turn On** and **Turn Off** request an acknowledged write. The text reports the last acknowledged command. Only a separate device report could confirm the LED’s physical state.

Use **Disconnect** to end the shared connection. Choose **Reconnect** to try again or **Remove Device** to forget the selection and return to the start screen. Choose **Start Scanning** to find another device. The app remembers the peripheral identifier on this computer or phone and tries to reconnect on the next launch. It does not enable background restoration.

The [app settings](Nearby.xcconfig) include a Bluetooth purpose string. The [Mac entitlements](Nearby.entitlements) grant the sandboxed app Bluetooth access. The Mac build uses local signing.

The project targets iOS 18 and macOS 15. We exercised the shared session model on an iPhone Air with an ESP32 peripheral sending synthetic heart rates. The checks cover disconnect, reconnect and reopening a window using two simulated window IDs. Check the actual window interactions and the earliest OS versions you ship on your own devices.

## Board profile

This board can omit service UUIDs from advertisements. The picker matches `NimBLE_GATT` against the name Core Bluetooth reports for the peripheral. A missing or cached name can hide a board even when its advertisement carries the expected local name. Use `scanForAdvertisements` to filter on the advertised name itself. Device discovery checks the required attributes after connection. Only choose a board you recognize.

| Service | Characteristic | Operation |
| --- | --- | --- |
| Heart Rate `180D` | Heart Rate Measurement `2A37` | Notifications with flags followed by 8-bit or little-endian 16-bit BPM |
| Automation IO `1815` | `00001525-1212-EFDE-1523-785FEABCD123` | Write with response, one byte, 1 for on or 0 for off |

A standard heart rate strap may lack the custom LED service. For another profile change [BLEIdentifiers](Sources/NearbyScreens/BLEIdentifiers.swift), [discovery](Sources/NearbyScreens/PeripheralConnectionManager.swift) and the relevant controls together.

## What to look for

- [NearbyExample](Sources/NearbyExample/NearbyExample.swift) owns one [ApplicationSession](Sources/NearbyScreens/ApplicationSession.swift) above the window group. Each window navigates independently. Selecting a device ends all open pickers.
- [NearbySearch](Sources/NearbyScreens/NearbySearch.swift) shares one scan. The UI needs a list of unique devices, so it reads `peripheralsScanned.tracked`. Closing the last picker cancels its scan.
- [DeviceControls](Sources/NearbyScreens/DeviceControls.swift) keeps the pending command separate from the observed notification state. If the board rejects a disable and the switch still looks on, choose **Re-enable notifications** to explicitly ask again.
- [DeviceView](Sources/NearbyScreens/DeviceView.swift) displays the last reported value. A recorder that needs every packet should use the notification sequence instead.

## Verify without hardware

From this directory, run `swift test` for the [window ownership](Tests/NearbyScreensTests/SharingTests.swift) and [packet decoding](Tests/NearbyScreensTests/ReadingTests.swift) tests. Use `swift build --product NearbyAppCheck` to compile the same app entry point from SwiftPM. Launch the Xcode app bundle to use the radio and its permission description.
