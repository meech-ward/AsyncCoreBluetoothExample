import Foundation

extension UserDefaults {
  private static let deviceKey = "connectedDeviceId"

  /// Preserve the JSON string (or null) stored by earlier versions of the sample.
  var connectedDeviceID: UUID? {
    get {
      guard let data = data(forKey: Self.deviceKey),
        let value = try? JSONDecoder().decode(String.self, from: data)
      else { return nil }
      return UUID(uuidString: value)
    }
    set {
      guard let data = try? JSONEncoder().encode(newValue?.uuidString) else { return }
      set(data, forKey: Self.deviceKey)
    }
  }
}
