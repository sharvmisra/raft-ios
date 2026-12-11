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
