import NearbyScreens
import SwiftUI

@main struct NearbyExample: App {
  // One owner above the WindowGroup. Each window keeps its own navigation.
  @State private var session = ApplicationSession()

  var body: some Scene {
    WindowGroup {
      NearbyRoot(session: session)
        #if os(macOS)
          .frame(minWidth: 360, minHeight: 460)
        #endif
    }
    #if os(macOS)
      .defaultSize(width: 420, height: 680)
    #endif
  }
}
