import XCTest

final class RaftUITests: XCTestCase {
  override func setUp() {
    super.setUp()
    continueAfterFailure = false
  }
  @MainActor func testFirstWorkoutAndReadOnlyRecovery() throws {
    let app = XCUIApplication()
    app.launchArguments = ["-RaftUITestFresh"]
    app.launch()
    print(
      "Acceptance appearance: \(UITraitCollection.current.userInterfaceStyle.rawValue), Reduce Motion: \(UIAccessibility.isReduceMotionEnabled)"
    )
    func press(
      _ title: String, _ timeout: TimeInterval = 10, file: StaticString = #filePath,
      line: UInt = #line
    ) {
      let button = app.buttons[title].firstMatch
      XCTAssertTrue(
        button.waitForExistence(timeout: timeout), "Missing " + title, file: file, line: line)
      if button.exists { button.tap() }
    }
    press("Get started")
    for _ in 0..<6 { press("Continue") }
    let pet = "Clover"
    let petField = app.textFields["Pup’s name"]
    XCTAssertTrue(petField.exists)
    petField.tap()
    let existingName = try XCTUnwrap(petField.value as? String)
    petField.typeText(
      String(repeating: XCUIKeyboardKey.delete.rawValue, count: existingName.count) + pet + "\n")
    press("Continue")
    press("Continue")
    press("Maybe later")
    let vow = app.buttons["commit-paw"].firstMatch
    XCTAssertTrue(vow.waitForExistence(timeout: 5))
    vow.press(forDuration: 1.3)
    let field = app.textFields["Your first name"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.tap()
    field.typeText("River\n")
    let age = app.switches["I’m 13 or older"].firstMatch
    XCTAssertTrue(age.exists)
    age.tap()
    press("Continue in local simulator")
    press("Start simulator trial", 20)
    press("Create invitation")
    press("Continue to the cove")
    press("Open the cove")
    XCTAssertTrue(app.staticTexts[pet].waitForExistence(timeout: 5))
    press("Snap a workout")
    press("Take workout photo")
    let flight = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    flight.name = "Motion feeding from shutter"
    flight.lifetime = .keepAlways
    add(flight)
    XCTAssertTrue(app.staticTexts["You · 1/3"].waitForExistence(timeout: 12))
    press("Feed")
    let posted = app.staticTexts["Fed the pup"].firstMatch
    XCTAssertTrue(posted.waitForExistence(timeout: 35), app.debugDescription)
    app.buttons["Cove"].tap()
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Cove with first workout"
    shot.lifetime = .keepAlways
    add(shot)
    press("Snap a workout")
    press("Take workout photo")
    XCTAssertTrue(app.staticTexts["Saved to your feed"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["You · 1/3"].exists)
    press("Feed")
    XCTAssertTrue(app.staticTexts["Extra photo"].waitForExistence(timeout: 10))
    press("Album")
    XCTAssertTrue(app.staticTexts[pet + "’s portraits"].exists)
    press("Settings")
    XCTAssertTrue(app.staticTexts["Weekly goal"].exists || app.steppers.firstMatch.exists)
    press("Preview stage-up")
    Thread.sleep(forTimeInterval: 1.6)
    let transition = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    transition.name = "Motion stage transition"
    transition.lifetime = .keepAlways
    add(transition)
    let albumButton = app.buttons["See it in the album"]
    let ready = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "exists == true AND hittable == true AND enabled == true"),
      object: albumButton)
    XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 9), .completed)
    XCTAssertTrue(app.staticTexts["Pup → Paddler"].exists)
    XCTAssertTrue(app.staticTexts[pet + " is a Paddler now"].exists)
    XCTAssertTrue(app.staticTexts[pet].exists)
    XCTAssertTrue(app.staticTexts["0 Together Weeks · Stage 2 of 5"].exists)
    let portrait = XCTAttachment(screenshot: app.screenshot())
    portrait.name = "Motion stage portrait"
    portrait.lifetime = .keepAlways
    add(portrait)
    press("See it in the album")
    XCTAssertTrue(app.staticTexts["Paddler"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts[pet + "’s portraits"].exists)
    let album = XCTAttachment(screenshot: app.screenshot())
    album.name = "Motion album portrait"
    album.lifetime = .keepAlways
    add(album)
    press("Settings")
    press("Preview stage-up")
    if !UIAccessibility.isReduceMotionEnabled {
      // Tap where the primary action will later be. This gesture can only skip.
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.83)).tap()
    }
    let back = app.buttons["Back to the cove"]
    XCTAssertTrue(back.waitForExistence(timeout: 4))
    press("Back to the cove")
    XCTAssertTrue(app.staticTexts["New portrait in the album"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.buttons["Album"].value as? String, "New portrait")
    press("Album")
    XCTAssertNotEqual(app.buttons["Album"].value as? String, "New portrait")
    press("Settings")
    press("Preview stage-up")
    XCUIDevice.shared.press(.home)
    app.activate()
    XCTAssertTrue(app.staticTexts["Pup → Paddler"].waitForExistence(timeout: 4))
    press("Back to the cove")
    app.terminate()
    app.launchArguments = []
    app.launch()
    XCTAssertTrue(app.buttons["Snap a workout"].waitForExistence(timeout: 10))
  }
  @MainActor func testInvitedPartnerSeesSharedPlanAndCanRestPair() async throws {
    func call(_ path: String, _ body: [String: Any], _ token: String = "") async throws -> [String:
      Any]
    {
      var req = URLRequest(url: URL(string: "http://127.0.0.1:55431/" + path)!)
      req.httpMethod = "POST"
      req.httpBody = try JSONSerialization.data(withJSONObject: body)
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
      let (data, res) = try await URLSession.shared.data(for: req)
      XCTAssertEqual(
        (res as? HTTPURLResponse)?.statusCode, 200, String(decoding: data, as: UTF8.self))
      return (try JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }
    let token = try await call("dev/signin", [:])["access_token"] as! String
    _ = try await call(
      "functions/v1/pair",
      ["command": "profile", "args": ["name": "Sam", "zone": "America/New_York"]], token)
    _ = try await call(
      "functions/v1/pair",
      [
        "command": "create",
        "args": ["name": "Clover", "rock": 2, "goal": 3, "dow": 1, "zone": "America/New_York"],
      ], token)
    _ = try await call("dev/trial", [:], token)
    let code = try await call("functions/v1/create-invite", [:], token)["code"] as! String
    let app = XCUIApplication()
    app.launchArguments = ["-RaftUITestFresh"]
    app.launch()
    app.open(URL(string: "raft://join/" + code)!)
    XCTAssertTrue(
      app.staticTexts["Sam wants to raise Clover with you."].waitForExistence(timeout: 12))
    app.buttons["Continue"].tap()
    app.buttons["Continue"].tap()
    app.buttons["Maybe later"].tap()
    app.buttons["commit-paw"].press(forDuration: 1.2)
    let name = app.textFields["Your first name"]
    name.tap()
    name.typeText("Reed\n")
    app.switches["I’m 13 or older"].tap()
    app.buttons["Continue in local simulator"].tap()
    XCTAssertTrue(app.buttons["Snap a workout"].waitForExistence(timeout: 15))
    XCTAssertTrue(app.staticTexts["Clover"].exists)
    _ = try await call("dev/uploads", ["online": false], token)
    app.buttons["Snap a workout"].tap()
    app.buttons["Take workout photo"].tap()
    XCTAssertTrue(app.buttons["1 waiting to upload"].waitForExistence(timeout: 8))
    let pending = XCTAttachment(screenshot: app.screenshot())
    pending.name = "Motion pending credit"
    pending.lifetime = .keepAlways
    add(pending)
    app.terminate()
    app.launchArguments = []
    app.launch()
    XCTAssertTrue(app.buttons["1 waiting to upload"].waitForExistence(timeout: 8))
    _ = try await call("dev/uploads", ["online": true], token)
    app.buttons["Feed"].tap()
    XCTAssertTrue(app.staticTexts["Fed the pup"].waitForExistence(timeout: 30))
    app.buttons["Cove"].tap()
    XCTAssertTrue(app.staticTexts["Clover"].waitForExistence(timeout: 8))
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Paired cove"
    shot.lifetime = .keepAlways
    add(shot)
    app.buttons["Settings"].tap()
    app.buttons["Send a nudge"].tap()
    XCTAssertTrue(app.buttons["OK"].waitForExistence(timeout: 10))
    app.buttons["OK"].tap()
    XCTAssertFalse(app.buttons["Send a nudge"].isEnabled)
    let state =
      try await call("functions/v1/pair", ["command": "state"], token)["pair"] as! [String: Any]
    XCTAssertEqual(state["fish"] as? Int, 1)
    let sample = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
      UIColor.systemMint.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
    }
    _ = try await call(
      "functions/v1/submit-checkin",
      [
        "id": UUID().uuidString.lowercased(), "pairID": try XCTUnwrap(state["id"] as? String),
        "jpeg": try XCTUnwrap(sample.jpegData(compressionQuality: 0.85)).base64EncodedString(),
        "caption": "Morning swim", "zone": "America/New_York", "catchup": false,
        "capturedAt": ISO8601DateFormatter().string(from: Date()),
      ], token)
    app.buttons["Feed"].tap()
    XCTAssertTrue(app.staticTexts["Morning swim"].waitForExistence(timeout: 15))
    app.buttons["Cove"].tap()
    let photo = app.buttons["Dismiss partner photo"]
    if photo.exists { photo.tap() }
    let camera = app.buttons["Snap a workout"]
    let frame = camera.frame
    func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
      app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    point(0.50, 0.48).tap()
    point(0.50, 0.49).press(forDuration: 0.18, thenDragTo: point(0.51, 0.66))
    XCTAssertFalse(photo.exists)
    point(0.70, 0.60).press(forDuration: 0.15, thenDragTo: point(0.70, 0.70))
    XCTAssertFalse(photo.exists)
    point(0.25, 0.56).press(
      forDuration: 0.35, thenDragTo: point(0.72, 0.57), withVelocity: .slow,
      thenHoldForDuration: 0.5)
    XCTAssertEqual(camera.frame, frame)
    let guided = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    guided.name = "Motion guided cove"
    guided.lifetime = .keepAlways
    add(guided)
    point(0.30, 0.30).press(forDuration: 0.12, thenDragTo: point(0.30, 0.52))
    XCTAssertTrue(photo.waitForExistence(timeout: 3))
    photo.tap()
    point(0.50, 0.17).press(forDuration: 0.12, thenDragTo: point(0.50, 0.40))
    XCTAssertTrue(photo.waitForExistence(timeout: 3))
    photo.tap()
    app.buttons["Settings"].tap()
    _ = try await call("functions/v1/pair", ["command": "unpair"], token)
    XCTAssertTrue(app.staticTexts["Resting in the sanctuary"].waitForExistence(timeout: 12))
    app.buttons["Keep my private archive"].tap()
    XCTAssertTrue(app.buttons["Get started"].exists)
  }
}
