import CoreBluetooth
import Foundation
import SwiftUI

#if os(iOS)
  import UIKit
#endif

struct BLEStateView: View {
  let state: CBManagerState

  var body: some View {
    switch state {
    case .unknown, .resetting:
      ProgressView("Checking Bluetooth…")
    case .poweredOff:
      ContentUnavailableView(
        "Bluetooth is off",
        systemImage: "antenna.radiowaves.left.and.right.slash",
        description: Text("Turn on Bluetooth in Settings to continue.")
      )
    case .unauthorized:
      ContentUnavailableView {
        Label("Allow Bluetooth access", systemImage: "hand.raised")
      } description: {
        #if os(macOS)
          Text("In System Settings, open Privacy & Security, select Bluetooth and allow Nearby.")
        #else
          Text("Allow Nearby to use Bluetooth in Settings.")
        #endif
      } actions: {
        #if os(iOS)
          Button("Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) {
              UIApplication.shared.open(url)
            }
          }
        #endif
      }
    case .unsupported:
      ContentUnavailableView("Bluetooth is unsupported", systemImage: "exclamationmark.triangle")
    case .poweredOn:
      EmptyView()
    @unknown default:
      ContentUnavailableView("Bluetooth is unavailable", systemImage: "exclamationmark.triangle")
    }
  }
}
