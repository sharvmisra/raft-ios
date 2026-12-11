import SwiftUI
import XCTest

@testable import Raft

final class CelebrationLedgerTests: XCTestCase {
  func testCreditOnceAcrossRelaunchAndExpiry() {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var now = Date()
    var ledger = CelebrationLedger(defaults: defaults, now: { now })
    XCTAssertTrue(
      ledger.capture(
        id: "a", user: "u", pair: "p", day: "today", week: "w", count: 1, fish: 2,
        countedToday: false))
    XCTAssertTrue(ledger.catchFish("a"))
    XCTAssertFalse(ledger.catchFish("a"))
    ledger = CelebrationLedger(defaults: defaults, now: { now })
    XCTAssertFalse(ledger.catchFish("a"))
    XCTAssertFalse(ledger.credit("a"))
    XCTAssertTrue(ledger.receive("a", counted: true))
    XCTAssertFalse(ledger.receive("a", counted: true))
    XCTAssertTrue(ledger.credit("a"))
    XCTAssertFalse(ledger.credit("a"))
    XCTAssertFalse(
      ledger.capture(
        id: "b", user: "u", pair: "p", day: "today", week: "w", count: 2, fish: 3,
        countedToday: false))
    XCTAssertTrue(ledger.receive("b", counted: false))
    XCTAssertEqual(ledger.entries["b"]?.phase, .extra)
    now.addTimeInterval(48 * 3600)
    ledger.prune()
    XCTAssertTrue(ledger.entries.isEmpty)
  }
  func testUndismissedStageRestoresToFinalAndClosedStageStaysSeen() throws {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    var ledger = CelebrationLedger(defaults: defaults)
    ledger.registerStage(pair: "p", from: 1, to: 2)
    let stage = try XCTUnwrap(ledger.latestStage("p"))
    XCTAssertFalse(stage.started)
    ledger.startStage(stage.id)
    ledger = CelebrationLedger(defaults: defaults)
    XCTAssertTrue(try XCTUnwrap(ledger.latestStage("p")).started)
    ledger.closeStage(stage.id)
    ledger.readStage(stage.id)
    ledger = CelebrationLedger(defaults: defaults)
    ledger.registerStage(pair: "p", from: 1, to: 2)
    let restored = try XCTUnwrap(ledger.latestStage("p"))
    XCTAssertTrue(restored.closed)
    XCTAssertNotNil(restored.seen)
    XCTAssertFalse(restored.unread)
    XCTAssertNil(ledger.latestStage("other pair"))
    let secondSuite = UUID().uuidString
    let secondDevice = UserDefaults(suiteName: secondSuite)!
    defer { secondDevice.removePersistentDomain(forName: secondSuite) }
    let partnerLedger = CelebrationLedger(defaults: secondDevice)
    partnerLedger.registerStage(pair: "p", from: 1, to: 2)
    XCTAssertFalse(try XCTUnwrap(partnerLedger.latestStage("p")).started)
    XCTAssertNil(try XCTUnwrap(partnerLedger.latestStage("p")).seen)
  }
  @MainActor func testReducedFeedingRendersOnlyAtPawsThenClears() throws {
    let size = CGSize(width: 200, height: 200)
    let paws = CGPoint(x: 68, y: 100)
    let flight = FeedingFlight(
      capture: CaptureMoment(id: "sample", photo: nil, started: Date(), extra: false),
      headBounds: { .zero }
    ) { paws }
    for time in [0.15, 0.30, 0.42] {
      let renderer = ImageRenderer(
        content: ZStack {
          Color.black
          flight.artwork(at: time, size: size, reduced: true)
        }.frame(width: size.width, height: size.height).id(time))
      renderer.isOpaque = true
      let image = try XCTUnwrap(renderer.cgImage)
      var pixels = [UInt8](repeating: 0, count: 200 * 200 * 4)
      try pixels.withUnsafeMutableBytes { buffer in
        let context = try XCTUnwrap(
          CGContext(
            data: buffer.baseAddress, width: 200, height: 200,
            bitsPerComponent: 8, bytesPerRow: 800, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(origin: .zero, size: size))
        context.flush()
      }
      let visible = (0..<40000).filter {
        pixels[$0 * 4] > 16 || pixels[$0 * 4 + 1] > 16 || pixels[$0 * 4 + 2] > 16
      }
      XCTAssertEqual(
        visible.isEmpty, time >= 0.4, "At \(time) s: \(visible.count) colored pixels")
      XCTAssertTrue(visible.allSatisfy { abs($0 % 200 - 68) <= 10 && abs($0 / 200 - 100) <= 10 })
    }
  }
  @MainActor func testPolaroidClearsDriftingHeadThroughLiftAndExtraPhoto() {
    for size in [
      CGSize(width: 375, height: 667), CGSize(width: 390, height: 844),
      CGSize(width: 430, height: 932),
    ] {
      for roll in [-30.0, 0, 30] {
        let world = OtterPhysics()
        world.size = size
        world.step(dt: 1 / 60, roll: 0, pitch: 0)
        for _ in 0..<120 { world.step(dt: 1 / 60, roll: roll, pitch: -10) }
        world.centerForMoment()
        for frame in 0...144 {
          let t = Double(frame) / 120
          world.step(dt: 1 / 120, roll: roll, pitch: -10)
          let head = world.feedingHeadBounds
          let lift = FeedingFlight.spring(Motion.rewardSpring, elapsed: t - 0.42, duration: 0.30)
          let extra = FeedingFlight.spring(Motion.standardSpring, elapsed: t - 0.72, duration: 0.45)
          let card = FeedingFlight.cardLayout(size: size, head: head, lift: lift, extra: extra)
          let box = CGRect(origin: card.center, size: .zero)
            .insetBy(dx: -0.56 * card.width, dy: -0.56 * card.width)
          XCTAssertFalse(box.intersects(head), "Card crossed the head at \(t) s, roll \(roll)")
          if frame == 0 || frame == 87 || frame == 144 {
            let expected =
              frame == 0
              ? CGPoint(x: 0.50, y: 0.24)
              : frame == 87 ? CGPoint(x: 0.50, y: 0.20) : CGPoint(x: 0.375, y: 0.95)
            XCTAssertEqual(card.center.x / size.width, expected.x, accuracy: 0.001)
            XCTAssertEqual(card.center.y / size.height, expected.y, accuracy: 0.001)
          }
        }
      }
    }
  }
  @MainActor func testFishLocksToMovingTargetForFinalSixtyMilliseconds() {
    for i in 0...6 {
      let target = CGPoint(x: 150 + i, y: 370 - i)
      XCTAssertEqual(
        FeedingFlight.flightPoint(
          from: CGPoint(x: 200, y: 250), to: target, height: 852, t: 1.50 + Double(i) / 100), target
      )
    }
  }
}
