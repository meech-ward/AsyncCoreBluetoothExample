import AsyncCoreBluetooth
import Observation
import SwiftUI

/// Keep one of these in the App, above the WindowGroup.
@MainActor @Observable
public final class ApplicationSession {
  private(set) var windows: WindowSession?

  // Creation belongs to the app. Cancelling one view's wait cannot cancel a sibling's session.
  @ObservationIgnored private lazy var opening = Task { @MainActor in
    let central = await CentralManager()
    return WindowSession(PeripheralConnectionManager(central: central))
  }

  public init() {}

  func prepare() async {
    guard windows == nil else { return }
    let shared = await opening.value
    if windows == nil { windows = shared }
  }
}

@MainActor public struct NearbyRoot: View {
  private let session: ApplicationSession

  public init(session: ApplicationSession) { self.session = session }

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
