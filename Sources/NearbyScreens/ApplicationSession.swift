import AsyncCoreBluetooth
import Observation
import SwiftUI

/// Shares one Bluetooth manager and device selection across the app’s windows.
///
/// Store one session in the app and pass it to each window’s `NearbyRoot`.
@MainActor @Observable
public final class ApplicationSession {
  private(set) var windows: WindowSession?

  // Creation belongs to the app. Cancelling one view's wait cannot cancel a sibling's session.
  @ObservationIgnored private lazy var opening = Task { @MainActor in
    let central = await CentralManager()
    return WindowSession(PeripheralConnectionManager(central: central))
  }

  /// Create a session. The first window prepares the shared manager.
  public init() {}

  func prepare() async {
    guard windows == nil else { return }
    let shared = await opening.value
    if windows == nil { windows = shared }
  }
}

/// The content of one window, with its own navigation and the app’s shared connection.
@MainActor public struct NearbyRoot: View {
  private let session: ApplicationSession

  /// Use the session owned by the app so that opening a window keeps the current connection.
  public init(session: ApplicationSession) { self.session = session }

  /// Show the device picker or selected device once the shared manager is ready.
  public var body: some View {
    if let windows = session.windows {
      ContentView(shared: windows)
    }
    else {
      ProgressView("Preparing Bluetooth")
        .task { await session.prepare() }
    }
  }
}
