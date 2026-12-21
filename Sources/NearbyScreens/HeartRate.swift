import Foundation

/// Bit zero in the flags selects the 8-bit or little-endian 16-bit BPM field.
nonisolated func beatsPerMinute(from measurement: Data) -> Int? {
  guard let flags = measurement.first, let low = measurement.dropFirst().first else { return nil }
  guard flags & 1 != 0 else { return Int(low) }
  guard let high = measurement.dropFirst(2).first else { return nil }
  return Int(low) | (Int(high) << 8)
}
