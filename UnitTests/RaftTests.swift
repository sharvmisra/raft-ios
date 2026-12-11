import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest

import class RiveRuntime.RiveModel

@testable import Raft

final class RaftTests: XCTestCase {
  func testCaptureStripsLocationAndResizes() throws {
    let input = UIGraphicsImageRenderer(size: CGSize(width: 2000, height: 1200)).image { ctx in
      UIColor.systemTeal.setFill()
      ctx.fill(CGRect(x: 0, y: 0, width: 2000, height: 1200))
    }
    let bytes = NSMutableData()
    let dest = try XCTUnwrap(
      CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(
      dest, try XCTUnwrap(input.cgImage),
      [
        kCGImagePropertyGPSDictionary: [
          kCGImagePropertyGPSLatitude: 40.7, kCGImagePropertyGPSLatitudeRef: "N",
          kCGImagePropertyGPSLongitude: 73.9, kCGImagePropertyGPSLongitudeRef: "W",
        ]
      ] as CFDictionary)
    XCTAssertTrue(CGImageDestinationFinalize(dest))
    let clean = try Capture.sanitize(bytes as Data)
    let src = try XCTUnwrap(CGImageSourceCreateWithData(clean as CFData, nil))
    let props = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any])
    XCTAssertNil(props[kCGImagePropertyGPSDictionary as String])
    XCTAssertEqual(props[kCGImagePropertyPixelWidth as String] as? Int, 1600)
    XCTAssertEqual(props[kCGImagePropertyPixelHeight as String] as? Int, 960)
  }
  func testWidgetStateKeepsNamesAndPaidGate() {
    var w = WidgetState.sample
    w.paid = true
    w.serverMood = "waiting"
    w.mood = "waiting"
    w.message = "Waiting for Sam · 1 to go"
    w.measuredAt = Date()
    w.measuredHunger = 90
    XCTAssertEqual(w.projected(at: Date().addingTimeInterval(72 * 3600)).message, w.message)
    w.paid = false
    w.serverMood = "happy"
    XCTAssertEqual(w.projected(at: Date().addingTimeInterval(72 * 3600)).mood, "waiting")
  }
  @MainActor func testBothRigsExposeEveryCoveInput() throws {
    for stage in 1...2 {
      let model = try RiveModel(fileName: "otter-" + String(stage), loadCdn: false)
      try model.setArtboard()
      try model.setStateMachine("Companion")
      let machine = try XCTUnwrap(model.stateMachine)
      for name in [
        "eat", "tap", "partnerArrived", "holdPaws", "stageUp", "idleBeat", "catch", "crouch",
        "emerge",
      ] {
        XCTAssertNotNil(machine.getTrigger(name), name)
      }
      for name in [
        "aim", "swim", "mode", "hunger", "waitingSide", "coat", "tapVariant", "rock", "idleVariant",
      ] {
        XCTAssertNotNil(machine.getNumber(name), name)
      }
    }
  }
  func testCharacterAssetsForEveryMVPState() {
    let species = Species.load()
    for stage in 1...2 {
      XCTAssertNotNil(
        Bundle.main.url(
          forResource: species.assetPrefix + "-" + String(stage), withExtension: "riv"))
      for mood in ["happy", "peckish", "hungry", "waiting", "celebrating", "sleepy", "paused"] {
        for ink in [false, true] {
          XCTAssertNotNil(UIImage(named: species.asset(stage, mood, silhouette: ink)))
        }
      }
    }
  }
}
