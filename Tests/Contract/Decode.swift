import Foundation

@main
enum Decode {
  static func main() throws {
    let bytes = try FileHandle.standardInput.readToEnd() ?? Data()
    if let bpm = beatsPerMinute(from: bytes) {
      print(bpm)
    }
    else {
      print("null")
    }
  }
}
