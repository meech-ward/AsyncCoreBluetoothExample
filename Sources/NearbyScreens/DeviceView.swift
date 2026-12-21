import AsyncCoreBluetooth
import CoreBluetooth
import SwiftUI

struct DeviceView: View {
  let connectionManager: PeripheralConnectionManager
  let controls: DeviceControls
  private var lastAcknowledgedLED: Bool? { controls.acknowledgedLED }
  private var requestedLED: Bool? { controls.requestedLED }
  private var requestedNotifications: Bool? { controls.requestedNotifications }

  let peripheral: Peripheral
  let heartRateMeasurementCharacteristic: Characteristic
  let ledControlCharacteristic: Characteristic

  // MARK: - Computed Properties

  private var heartRate: Int? {
    heartRateMeasurementCharacteristic.value.tracked.flatMap(beatsPerMinute)
  }

  private var deviceName: String {
    peripheral.name.tracked ?? "No Name"
  }

  private var deviceIdentifier: String {
    peripheral.identifier.uuidString
  }

  // MARK: - View Body

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 24) {
          deviceHeader
          Divider()
          heartRateSection
          Divider()
          ledControlSection
          disconnectButton
        }
        .padding()
      }
      .task {
        for await _ in peripheral.services.latestValues {
          guard !Task.isCancelled, let device = connectionManager.device,
            device.heartRate === heartRateMeasurementCharacteristic,
            device.connection.isCurrent
          else { return }
          if !heartRateMeasurementCharacteristic.isValid || !ledControlCharacteristic.isValid {
            connectionManager.reconnect()
            return
          }
        }
      }
      .navigationTitle("Connected Device")
    }
  }

  // MARK: - View Components

  private var deviceHeader: some View {
    VStack(spacing: 12) {
      Image(systemName: "antenna.radiowaves.left.and.right")
        .font(.system(size: 40))
        .foregroundColor(.green)

      Text(deviceName)
        .font(.title2)
        .fontWeight(.bold)

      if !deviceIdentifier.isEmpty {
        Text(deviceIdentifier)
          .font(.caption)
          .foregroundColor(.secondary)
      }

      HStack {
        Circle()
          .fill(Color.green)
          .frame(width: 10, height: 10)

        Text("Connected")
          .foregroundColor(.green)
          .font(.caption)
      }
    }
    .padding()
    .frame(maxWidth: .infinity)
    .background(Color.primary.opacity(0.05))
    .cornerRadius(12)
  }

  private var heartRateSection: some View {
    VStack(spacing: 16) {
      HStack {
        Image(systemName: "heart.fill")
          .foregroundColor(.red)
          .font(.title2)

        Text("Last reading")
          .font(.headline)

        Spacer()

        if requestedNotifications != nil {
          ProgressView().controlSize(.small)
        }
        Toggle(
          "Notifications",
          isOn: Binding(
            get: { heartRateMeasurementCharacteristic.isNotifying.tracked },
            set: controls.setNotifications
          )
        )
        .labelsHidden()
        .toggleStyle(.switch)
        .disabled(requestedNotifications != nil)
      }
      if let error = controls.notificationError {
        Text(error).foregroundStyle(.red)
        if heartRateMeasurementCharacteristic.isNotifying.tracked {
          Button("Re-enable notifications") { controls.setNotifications(true) }
        }
      }

      HStack(alignment: .firstTextBaseline) {
        if let heartRate = heartRate {
          Text("\(heartRate)")
            .font(.system(size: 64, weight: .bold))
          Text("BPM")
            .font(.headline)
            .foregroundColor(.secondary)
        }
        else {
          Text("--")
            .font(.system(size: 64, weight: .bold))
            .foregroundColor(.secondary)
          Text("BPM")
            .font(.headline)
            .foregroundColor(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .center)
      .padding(.vertical)
    }
    .padding()
    .background(Color.primary.opacity(0.05))
    .cornerRadius(12)
  }

  private var ledControlSection: some View {
    VStack(spacing: 16) {
      HStack {
        Image(systemName: "lightbulb.fill")
          .foregroundStyle(.secondary)
          .font(.title2)

        Text("LED Control")
          .font(.headline)

        Spacer()

        Button("Turn On") { controls.setLED(true) }
        Button("Turn Off") { controls.setLED(false) }
      }
      .disabled(requestedLED != nil)
      if let requestedLED {
        Text(requestedLED ? "Requesting ON…" : "Requesting OFF…")
      }
      if let error = controls.ledError {
        Text(error).foregroundStyle(.red)
      }

      HStack {
        Text(
          lastAcknowledgedLED.map { $0 ? "Last acknowledged request was ON" : "Last acknowledged request was OFF" }
            ?? "No acknowledged command"
        )
        .fontWeight(.medium)
        .foregroundColor(lastAcknowledgedLED == true ? .green : .secondary)
      }
      .frame(maxWidth: .infinity, alignment: .center)
      .padding(.vertical)
    }
    .padding()
    .background(Color.primary.opacity(0.05))
    .cornerRadius(12)
  }

  private var disconnectButton: some View {
    Button {
      Task {
        await connectionManager.stop()
      }
    } label: {
      HStack {
        Image(systemName: "eject.fill")
        Text("Disconnect")
      }
      .padding()
      .frame(maxWidth: .infinity)
      .background(Color.red.opacity(0.8))
      .foregroundColor(.white)
      .cornerRadius(10)
    }
  }
}
