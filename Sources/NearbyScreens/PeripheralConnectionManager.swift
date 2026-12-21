import AsyncCoreBluetooth
import CoreBluetooth
import Foundation
import MightFail
import Observation

@MainActor
@Observable
final class PeripheralConnectionManager {
  struct Device {
    let connection: Peripheral.Connection
    let heartRate: Characteristic
    let led: Characteristic
    let controls: DeviceControls
  }

  let central: CentralManager
  let search: NearbySearch
  private let defaults: UserDefaults
  private(set) var savedIdentifier: UUID? {
    didSet { defaults.connectedDeviceID = savedIdentifier }
  }
  private(set) var peripheral: Peripheral?
  private(set) var device: Device?
  private(set) var error: Error?
  private var attempt: UUID? = UUID()

  init(central: CentralManager, defaults: UserDefaults = .standard) {
    self.central = central
    search = NearbySearch(central: central)
    self.defaults = defaults
    savedIdentifier = defaults.connectedDeviceID
  }

  /// SwiftUI owns the connection observer. A retry replaces the previous task.
  var request: UUID? {
    guard central.bleState.tracked == .poweredOn, savedIdentifier != nil else { return nil }
    return attempt
  }

  func select(_ peripheral: Peripheral) {
    guard savedIdentifier == nil, central.bleState.current == .poweredOn else { return }
    self.peripheral = peripheral
    savedIdentifier = peripheral.identifier
    reconnect()
  }

  func reconnect() {
    device = nil
    error = nil
    attempt = UUID()
  }

  func disconnectUnavailable(_ selected: Peripheral) async {
    guard peripheral === selected else { return }
    error = nil
    let requestID = attempt
    let central = self.central
    let (failure, _, accepted) = await mightFail {
      try await Self.disconnectIfStillUnavailable(selected, on: central)
    }
    guard peripheral === selected, attempt == requestID, !accepted else { return }
    error = failure
  }

  // A delayed button action must leave a newer, usable connection alone.
  @BluetoothActor
  private static func disconnectIfStillUnavailable(_ selected: Peripheral, on central: CentralManager) throws {
    guard selected.connectionState.current == .unavailable else { return }
    try central.requestDisconnection(from: selected)
  }

  func stop(remove: Bool = false) async {
    attempt = nil
    device = nil
    error = nil
    let previous = peripheral
    if remove {
      peripheral = nil
      savedIdentifier = nil
    }
    if let previous {
      let central = self.central
      let (failure, _, accepted) = await mightFail { try await central.requestDisconnection(from: previous) }
      guard peripheral === previous, attempt == nil, !accepted else { return }
      error = failure
    }
  }

  func observe(_ requestID: UUID?) async {
    guard !Task.isCancelled, requestID == request else { return }
    guard let requestID else {
      device = nil
      if central.bleState.current != .poweredOn { peripheral = nil }
      return
    }
    error = nil
    guard let identifier = savedIdentifier else { return }
    let central = self.central
    let (lookupError, retrieved, succeeded) = await mightFail {
      try await central.retrievePeripheral(withIdentifier: identifier)
    }
    guard !Task.isCancelled, requestID == request else { return }
    guard succeeded else {
      error = lookupError
      return
    }
    guard let selected = retrieved ?? peripheral, selected.identifier == identifier else {
      error = CBError(.unknownDevice)
      return
    }
    peripheral = selected
    // Selecting the same device again can race the previous disconnect.
    // Only a new request waits here. A later drop still needs an explicit retry.
    if selected.connectionState.current == .disconnecting {
      for await state in selected.connectionState.latestValues {
        if state != .disconnecting { break }
      }
      guard !Task.isCancelled, requestID == request else { return }
    }
    // A window can open after connection or restoration. Start work only if needed.
    switch selected.connectionState.current {
    case .disconnected, .failedToConnect:
      let (failure, _, accepted) = await mightFail { try await central.requestConnection(to: selected) }
      guard !Task.isCancelled, requestID == request else { return }
      guard accepted else {
        error = failure
        return
      }
    case .connecting, .restoring, .connected, .disconnecting, .unavailable:
      break
    }

    for await state in selected.connectionState.latestValues {
      guard !Task.isCancelled, requestID == request else { return }
      guard case .connected(let connection) = state else {
        device = nil
        error = nil
        continue
      }
      if let device, device.connection == connection, device.heartRate.isValid, device.led.isValid {
        continue
      }
      device = nil
      error = nil
      let (failure, discovered) = await mightFail { try await Self.discover(on: connection) }
      guard !Task.isCancelled, requestID == request else { return }
      guard connection.isCurrent else { continue }
      guard let discovered else {
        error = failure
        return
      }
      device = discovered
    }
  }

  private static func discover(on connection: Peripheral.Connection) async throws -> Device {
    let service = try await connection.discoverService(BLEIdentifiers.Service.heartRate)
    let heartRate = try await connection.discoverCharacteristic(
      BLEIdentifiers.Characteristic.heartRateMeasurement,
      for: service
    )
    let automation = try await connection.discoverService(BLEIdentifiers.Service.automationIO)
    let led = try await connection.discoverCharacteristic(BLEIdentifiers.Characteristic.ledControl, for: automation)
    let controls = DeviceControls(connection, led: led, heartRate: heartRate)
    return Device(connection: connection, heartRate: heartRate, led: led, controls: controls)
  }
}
