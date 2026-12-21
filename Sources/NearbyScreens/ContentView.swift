import AsyncCoreBluetooth
import SwiftUI

struct ContentView: View {
  @State private var identity = UUID()
  let shared: WindowSession
  private var connectionManager: PeripheralConnectionManager { shared.model }

  var body: some View {
    let central = connectionManager.central
    let request = connectionManager.request
    VStack {
      if let device = connectionManager.device,
        device.connection.peripheral.connectionState.tracked == .connected(device.connection)
      {
        DeviceView(
          connectionManager: connectionManager,
          controls: device.controls,
          peripheral: device.connection.peripheral,
          heartRateMeasurementCharacteristic: device.heartRate,
          ledControlCharacteristic: device.led
        )
        // Either service can be replaced while the other stays valid.
        .id(ObjectIdentifier(device.controls))
      }
      else {
        ConnectionManagerView(centralManager: central, connectionManager: connectionManager)
      }
    }
    .task(id: request) {
      shared.show(identity, request: request)
    }
    .onDisappear { shared.hide(identity) }
  }
}
