import AsyncCoreBluetooth
import CoreBluetooth
import Foundation
import Testing

@testable import NearbyScreens

@Test("The first window can leave during setup and the next one still receives the same session")
@MainActor func twoWindows() async throws {
  // Only opening the picker or loading a saved selection starts Bluetooth.
  let app = ApplicationSession()
  let first = Task { @MainActor in
    await app.prepare()
    return app.windows
  }
  let second = Task { @MainActor in
    await app.prepare()
    return app.windows
  }
  first.cancel()
  let a = try #require(await first.value)
  let b = try #require(await second.value)
  #expect(a === b)
  #expect(a.model.central === a.model.search.central)
  #expect(a.model.central.bleState.current == .unknown)
  let left = UUID()
  let right = UUID()
  a.show(left, request: nil)
  b.show(right, request: nil)
  #expect(a.count == 2)
  a.hide(left)
  #expect(b.count == 1)
  await app.prepare()
  #expect(app.windows === b)
  b.hide(right)
  #expect(a.count == 0)
}

@Test("A delayed Remove cannot forget a retry of the same saved device")
@MainActor func removingAnEarlierAttempt() async throws {
  let name = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: name))
  defer { defaults.removePersistentDomain(forName: name) }
  let saved = UUID()
  defaults.connectedDeviceID = saved
  let model = PeripheralConnectionManager(central: await CentralManager(), defaults: defaults)
  let earlier = model.attempt

  model.retry(earlier)
  await model.removeDevice(for: earlier)
  #expect(model.savedIdentifier == saved)
  #expect(defaults.connectedDeviceID == saved)

  await model.removeDevice(for: model.attempt)
  #expect(model.savedIdentifier == nil)
  #expect(defaults.connectedDeviceID == nil)
}
