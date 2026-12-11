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
    press("Continue")
    press("Continue")
    press("Continue")
    press("Continue")
    press("Continue")
    press("Continue")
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
    press("Snap a workout")
    press("Take workout photo")
    let flight = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    flight.name = "Motion feeding from shutter"
    flight.lifetime = .keepAlways
    add(flight)
    press("Feed")
    let posted = app.staticTexts["Fed the pup"].firstMatch
    XCTAssertTrue(posted.waitForExistence(timeout: 35), app.debugDescription)
    app.buttons["Cove"].tap()
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Cove with first workout"
    shot.lifetime = .keepAlways
    add(shot)
    press("Album")
    XCTAssertTrue(app.staticTexts["Pip’s portraits"].exists)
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
    let portrait = XCTAttachment(screenshot: app.screenshot())
    portrait.name = "Motion stage portrait"
    portrait.lifetime = .keepAlways
    add(portrait)
    press("See it in the album")
    XCTAssertTrue(app.staticTexts["Paddler"].waitForExistence(timeout: 5))
    let album = XCTAttachment(screenshot: app.screenshot())
    album.name = "Motion album portrait"
    album.lifetime = .keepAlways
    add(album)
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
    _ = try await call("functions/v1/pair", ["command": "unpair"], token)
    XCTAssertTrue(app.staticTexts["Resting in the sanctuary"].waitForExistence(timeout: 12))
    app.buttons["Keep my private archive"].tap()
    XCTAssertTrue(app.buttons["Get started"].exists)
  }
}
