import AsyncCoreBluetooth
import SwiftUI

struct ScanPeripheralsView: View {
  let search: NearbySearch
  let selectDevice: (Peripheral) -> Void

  @State private var identity = UUID()

  var body: some View {
    // Some boards omit service UUIDs from advertising. Match the name here
    // and confirm the required characteristics during discovery.
    let central = search.central
    let matches = central.peripheralsScanned.tracked.filter { $0.name.tracked == BLEIdentifiers.name }

    List {
      if let message = search.errorMessage {
        Text(message).foregroundStyle(.red)
      }
      else if central.isScanning.tracked {
        HStack {
          ProgressView().controlSize(.small)
          Text("Looking for \(BLEIdentifiers.name)…")
            .foregroundStyle(.secondary)
        }
      }
      else if matches.isEmpty {
        Text("No matching devices found.")
          .foregroundStyle(.secondary)
      }

      ForEach(matches, id: \.identifier) { device in
        Button {
          selectDevice(device)
        } label: {
          HStack {
            VStack(alignment: .leading) {
              Text(BLEIdentifiers.name).font(.headline)
              Text(device.identifier.uuidString)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
              .foregroundStyle(.secondary)
          }
          .padding(.vertical, 8)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Connect to this device")
      }
    }
    .listStyle(.plain)
    .navigationTitle("Nearby devices")
    .onAppear { search.show(identity) }
    .onDisappear { search.hide(identity) }
  }
}
