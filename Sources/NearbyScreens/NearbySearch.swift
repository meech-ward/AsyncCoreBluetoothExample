import AsyncCoreBluetooth
import CoreBluetooth
import Foundation
import MightFail
import Observation

/// Each visible search screen needs the same set of devices from one central.
@MainActor @Observable
final class NearbySearch {
  let central: CentralManager
  private(set) var errorMessage: String?
  @ObservationIgnored private var viewers: Set<UUID> = []
  @ObservationIgnored private var scan: Task<Void, Never>?

  init(central: CentralManager) { self.central = central }
  deinit { scan?.cancel() }

  func show(_ id: UUID) {
    guard viewers.insert(id).inserted, viewers.count == 1 else { return }
    errorMessage = nil
    scan = Task { [weak self, previous = scan, central] in
      await previous?.value
      for await power in central.bleState.latestValues {
        guard !Task.isCancelled else { return }
        self?.errorMessage = nil
        guard power == .poweredOn else { continue }
        let (failure, _, completed) = await mightFail { try await central.scanForDisplay() }
        guard !Task.isCancelled else { return }
        guard completed else {
          self?.errorMessage = failure.localizedDescription
          continue
        }
      }
    }
  }

  func hide(_ id: UUID) {
    guard viewers.remove(id) != nil, viewers.isEmpty else { return }
    scan?.cancel()
  }
}

extension CentralManager {
  /// The scan stays alive while the UI reads the manager's unique device list.
  fileprivate func scanForDisplay() async throws {
    for await _ in try scanForPeripheralsStream(withServices: nil) {
      try Task.checkCancellation()
    }
  }
}
