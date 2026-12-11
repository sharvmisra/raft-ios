import SwiftUI
import XCTest

@testable import Raft

final class OtterPhysicsTests: XCTestCase {
  private func advance(
    _ world: OtterPhysics, _ seconds: Double, roll: Double = 0, pitch: Double = 0
  ) {
    for _ in 0..<Int(seconds * 60) { world.step(dt: 1 / 60, roll: roll, pitch: pitch) }
  }
  @MainActor func testSubmergedTintPreservesSilhouetteAlphaAndIncreasesWithDepth() throws {
    let subject = HStack(spacing: 0) {
      Color.clear
      Color.blue
      Color.blue.opacity(0.5)
    }.frame(width: 30, height: 200)
      .modifier(SubmergedTint(water: .red, waterline: 100, height: 200))
    let image = try XCTUnwrap(ImageRenderer(content: subject).cgImage)
    var bytes = [UInt8](repeating: 0, count: 30 * 200 * 4)
    try bytes.withUnsafeMutableBytes { buffer in
      let context = try XCTUnwrap(
        CGContext(
          data: buffer.baseAddress, width: 30, height: 200, bitsPerComponent: 8, bytesPerRow: 120,
          space: CGColorSpace(name: CGColorSpace.sRGB)!,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      context.draw(image, in: CGRect(x: 0, y: 0, width: 30, height: 200))
    }
    for y in [80, 100, 114, 160] {
      func pixel(_ x: Int, _ channel: Int) -> Double {
        Double(bytes[(30 * y + x) * 4 + channel]) / 255
      }
      XCTAssertEqual(pixel(5, 3), 0)
      XCTAssertEqual(pixel(15, 3), 1)
      XCTAssertEqual(pixel(25, 3), 0.5, accuracy: 0.01)
      let expected = y < 100 ? 0.0 : y == 100 ? 0.35 : 0.75
      XCTAssertEqual(pixel(15, 0), expected, accuracy: 0.025, "Tint at row \(y)")
    }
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
    var crossedAt: Double?
    for frame in 1...120 {
      advance(world, 1 / 60, roll: 15)
      if world.p.x >= 0.70 && crossedAt == nil { crossedAt = Double(frame) / 60 }
    }
    XCTAssertNotNil(crossedAt)
    XCTAssertGreaterThanOrEqual(world.p.x, 0.70)
    print("15-degree x after 2 s:", world.p.x, "first reached 0.70 at:", crossedAt ?? .infinity)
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
    for guide in [
      CGPoint(x: 0.22, y: 0.565), CGPoint(x: 0.65, y: 0.575),
      CGPoint(x: 0.74, y: 0.595),
    ] {
      let w = OtterPhysics()
      w.guide = guide
      advance(w, 3)
      w.guide = nil
      advance(w, 11.8)
      XCTAssertGreaterThan(abs(w.p.x - Layout.rest.x), 0.04)
      advance(w, 4.2)
      print("At 16 s idle from", guide, "position:", w.p, "speed (W/s):", w.speed)
      // Stay inside the rest tolerance as well as meeting the deadline.
      for _ in 0...120 {
        XCTAssertLessThanOrEqual(
          hypot(
            w.p.x - Layout.rest.x,
            (w.p.y - Layout.rest.y) * w.size.height / w.size.width), 0.01)
        XCTAssertLessThan(w.speed, 0.01)
        w.step(dt: 1 / 60, roll: 0, pitch: 0)
      }
      w.running(false)
      XCTAssertEqual(w.p, Layout.rest)
      XCTAssertTrue(w.wakes.isEmpty)
    }
  }
}
