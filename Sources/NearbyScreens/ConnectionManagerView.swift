import AsyncCoreBluetooth
import CoreBluetooth
import SwiftUI

struct ConnectionManagerView: View {
  let centralManager: CentralManager
  let connectionManager: PeripheralConnectionManager

  var body: some View {
    if connectionManager.savedIdentifier == nil {
      // A selection in any window removes the picker in every window.
      NavigationStack {
        VStack(spacing: 16) {
          Image(systemName: "heart.text.square.fill")
            .font(.system(size: 62))
            .foregroundStyle(.red)
            .accessibilityHidden(true)
          Text("NimBLE monitor")
            .font(.largeTitle.bold())
          Text("Connect to \(BLEIdentifiers.name) to see its heart rate readings and control its LED.")
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
          NavigationLink {
            withBluetooth {
              ScanPeripheralsView(search: connectionManager.search) { device in
                connectionManager.select(device)
              }
            }
          } label: {
            Label("Start Scanning", systemImage: "antenna.radiowaves.left.and.right")
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.large)
        }
        .padding(24)
        .frame(maxWidth: 420)
      }
    }
    else {
      withBluetooth {
        let attempt = connectionManager.attempt
        ConnectingToPeripheralView(connectionManager: connectionManager) {
          Task { await connectionManager.removeDevice(for: attempt) }
        }
      }
    }
  }

  // A new user chooses to scan before the first permission prompt.
  // Starting again with a saved device uses the same central manager.
  private func withBluetooth<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    let state = centralManager.bleState.tracked
    return Group {
      if state == .poweredOn {
        content()
      }
      else {
        BLEStateView(state: state)
      }
    }
    .task { await centralManager.start() }
  }
}
