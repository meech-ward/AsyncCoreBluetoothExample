import Foundation

/// One connection model for all windows. A visible window registers its
/// interest with a stable identity. Its disappearance cannot cancel a sibling.
@MainActor
final class WindowSession {
  let model: PeripheralConnectionManager
  private var windows: Set<UUID> = []
  var count: Int { windows.count }
  var starts = 0
  private var current: UUID?
  private var observer: Task<Void, Never>?

  init(_ model: PeripheralConnectionManager) { self.model = model }
  deinit { observer?.cancel() }

  func show(_ window: UUID, request: UUID?) {
    guard !Task.isCancelled, request == model.request else { return }
    windows.insert(window)
    guard observer == nil || request != current else { return }
    observer?.cancel()
    current = request
    if request != nil { starts += 1 }
    observer = Task { [model] in await model.observe(request) }
  }

  func hide(_ window: UUID) {
    windows.remove(window)
    guard windows.isEmpty else { return }
    observer?.cancel()
    observer = nil
  }
}
