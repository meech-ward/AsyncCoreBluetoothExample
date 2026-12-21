import Foundation
import Testing

@testable import NearbyScreens

@Test("A heart rate measurement uses its flags to select the BPM width")
func readingWidth() {
  #expect(beatsPerMinute(from: Data([0x10, 72, 0xFF, 0x03])) == 72)
  let wide = Data([0xFF, 0x01, 0x2C, 0x01]).dropFirst()
  #expect(beatsPerMinute(from: wide) == 300)
  #expect(beatsPerMinute(from: Data([0x01, 0x2C])) == nil)
}
