import XCTest

@testable import Raft

final class OtterPhysicsTests: XCTestCase {
  private func advance(
    _ world: OtterPhysics, _ seconds: Double, roll: Double = 0, pitch: Double = 0
  ) {
    for _ in 0..<Int(seconds * 60) { world.step(dt: 1 / 60, roll: roll, pitch: pitch) }
  }
  func testDeadZoneAndContact() {
    let w = OtterPhysics()
    advance(w, 1)
    advance(w, 10, roll: 2.9, pitch: -2.9)
    XCTAssertEqual(w.p, Layout.rest)
    XCTAssertTrue(w.wakes.isEmpty)
    XCTAssertEqual(w.transform(anchor: OtterAnchor.contact), w.point(w.p))
  }
  func testBoundsLeanAndWakeDuringReversal() {
    let w = OtterPhysics()
    advance(w, 1)
    var previous = Set<UUID>()
    var origins: [UUID: CGPoint] = [:]
    var emitted = 0
    for n in 0..<1200 {
      w.step(dt: 1 / 60, roll: n < 600 ? 50 : -50, pitch: n < 600 ? -50 : 50)
      XCTAssertTrue((0.22...0.74).contains(w.p.x) && (0.565...0.595).contains(w.p.y))
      XCTAssertLessThanOrEqual(abs(w.lean), 10)
      XCTAssertLessThanOrEqual(w.wakes.count, 6)
      XCTAssertEqual(w.transform(anchor: OtterAnchor.contact), w.point(w.p))
      for ring in w.wakes {
        if !previous.contains(ring.id) {
          emitted += 1
          XCTAssertGreaterThan(w.speed, 0.04)
          let dot =
            (w.p.x - ring.origin.x) * w.v.x * pow(w.size.width, 2) + (w.p.y - ring.origin.y) * w.v.y
            * pow(w.size.height, 2)
          XCTAssertGreaterThan(dot, 0)
          origins[ring.id] = ring.origin
        }
        XCTAssertEqual(ring.origin, origins[ring.id])
      }
      previous = Set(w.wakes.map(\.id))
    }
    XCTAssertGreaterThan(emitted, 0)
  }
  func testSustainedTiltEntersSoftWallAndHardImpactKeepsTailOnScreen() {
    let world = OtterPhysics()
    advance(world, 1)
    advance(world, 2, roll: 15)
    XCTAssertGreaterThan(world.p.x, 0.70)
    print("15-degree position after 2 s:", world.p.x)
    world.reset()
    advance(world, 1)
    var impacted = false
    for _ in 0..<180 {
      world.step(dt: 1 / 60, roll: 45, pitch: 0)
      XCTAssertLessThanOrEqual(world.transform(anchor: OtterAnchor.tail).x, world.size.width)
      if world.squashX <= 0.951 {
        impacted = true
        break
      }
    }
    XCTAssertTrue(impacted)
    var rebounded = false
    for _ in 0..<80 {
      world.step(dt: 1 / 60, roll: 0, pitch: 0)
      rebounded = rebounded || world.squashX > 1.001
    }
    XCTAssertTrue(rebounded)
    XCTAssertEqual(world.squashX, 1, accuracy: 0.001)
  }
  func testHomeSpringAfterIdle() {
    let w = OtterPhysics()
    w.guide = CGPoint(x: 0.65, y: 0.575)
    advance(w, 3)
    w.guide = nil
    advance(w, 11.8)
    XCTAssertGreaterThan(abs(w.p.x - Layout.rest.x), 0.04)
    advance(w, 5)
    XCTAssertEqual(w.p.x, Layout.rest.x, accuracy: 0.01)
    w.running(false)
    XCTAssertEqual(w.p, Layout.rest)
    XCTAssertTrue(w.wakes.isEmpty)
  }
}
