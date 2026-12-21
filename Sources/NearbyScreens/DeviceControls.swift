import AsyncCoreBluetooth
import Foundation
import MightFail
import Observation

/// A command may outlive the window that issued it. A replacement session uses new controls.
@MainActor @Observable
final class DeviceControls {
  private let connection: Peripheral.Connection
  private let led: Characteristic
  private let heartRate: Characteristic

  private(set) var acknowledgedLED: Bool?
  private(set) var requestedLED: Bool?
  private(set) var requestedNotifications: Bool?
  private(set) var ledError: String?
  private(set) var notificationError: String?

  @ObservationIgnored private var writing: Task<Void, Never>?
  @ObservationIgnored private var subscribing: Task<Void, Never>?

  init(_ connection: Peripheral.Connection, led: Characteristic, heartRate: Characteristic) {
    self.connection = connection
    self.led = led
    self.heartRate = heartRate
  }

  deinit {
    writing?.cancel()
    subscribing?.cancel()
  }

  func setLED(_ on: Bool) {
    guard requestedLED == nil, connection.isCurrent, led.isValid else { return }
    ledError = nil
    requestedLED = on
    writing = Task { [weak self, connection, led] in
      let (error, _, acknowledged) = await mightFail {
        try await connection.writeValueWithResponse(Data([on ? 1 : 0]), for: led)
      }
      guard let self, !Task.isCancelled else { return }
      defer { requestedLED = nil }
      guard connection.isCurrent, led.isValid else { return }
      guard acknowledged else {
        ledError = "Could not set the LED. \(error.localizedDescription)"
        return
      }
      acknowledgedLED = on
    }
  }

  func setNotifications(_ enabled: Bool) {
    guard requestedNotifications == nil, connection.isCurrent, heartRate.isValid else { return }
    notificationError = nil
    requestedNotifications = enabled
    subscribing = Task { [weak self, connection, heartRate] in
      let (error, _, confirmed) = await mightFail {
        try await connection.setNotifyValue(enabled, for: heartRate)
      }
      guard let self, !Task.isCancelled else { return }
      defer { requestedNotifications = nil }
      guard connection.isCurrent, heartRate.isValid else { return }
      guard confirmed else {
        switch error as? Peripheral.NotificationError {
        case .enableRejected, .disableRejected:
          notificationError = "The requested notification state was not confirmed."
        default:
          notificationError = "Could not change notifications. \(error.localizedDescription)"
        }
        return
      }
    }
  }
}
