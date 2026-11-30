import XCTest

/// Captures real app screens. Only the existing DEBUG sample import supplies fictional data.
final class AppStoreCaptureTests: XCTestCase {
  override func setUpWithError() throws { continueAfterFailure = false }

  func testCaptureStoreScreenshots() {
    XCUIDevice.shared.orientation = .portrait
    defer { XCUIDevice.shared.orientation = .portrait }
    let app = XCUIApplication()
    app.launchArguments = [
      "--ui-testing", "--ui-reset", "--ui-sample", "-AppleInterfaceStyle", "Light",
    ]
    app.launch()
    XCTAssertTrue(app.buttons["photo-1"].waitForExistence(timeout: 240))
    let size = app.windows.firstMatch.frame.size
    let opensWide = UIDevice.current.userInterfaceIdiom == .phone && min(size.width, size.height) >= 600
    let captureOrientation: UIDeviceOrientation = opensWide ? .landscapeLeft : .portrait
    XCUIDevice.shared.orientation = captureOrientation
    idle(app)
    #if targetEnvironment(simulator)
      // Capture the actual original-background workflow. Apple person segmentation
      // is tested/captured separately on the physical iPhone, not mocked here.
      app.buttons["batchSettings"].tap()
      let original = app.buttons["원본"]
      for _ in 0..<6 where !original.isHittable { app.swipeUp() }
      original.tap()
      // A compact sheet can collapse its navigation controls while scrolling.
      let apply = app.buttons["applySettings"]
      for _ in 0..<4 where !apply.isHittable { app.swipeDown() }
      XCTAssertTrue(apply.waitForExistence(timeout: 5) && apply.isHittable)
      apply.tap()
      idle(app)
    #endif
    app.buttons["photo-1"].tap()
    XCTAssertTrue(app.images["editorCanvas"].waitForExistence(timeout: 20))
    // Verify both window shapes, including a phone whose inner display is wide.
    verifyAdaptiveEditor(app)
    app.buttons["tool-밝기"].tap()
    XCUIDevice.shared.orientation = opensWide ? .portrait : .landscapeLeft
    verifyAdaptiveEditor(app)
    XCTAssertTrue(app.staticTexts["1 / 2"].exists)
    XCTAssertTrue(app.sliders.firstMatch.exists, "Active adjustment survives resizing")
    capture(app, "09-editor-landscape")
    XCUIDevice.shared.orientation = captureOrientation
    app.buttons["tool-구도"].tap()
    verifyAdaptiveEditor(app)
    capture(app, "03-editor")
    app.buttons["tool-배경"].tap()
    capture(app, "04-background")
    app.buttons["완료"].tap()
    XCTAssertTrue(app.buttons["photo-1"].waitForExistence(timeout: 20))
    app.buttons["photo-1"].press(forDuration: 0.8)
    app.buttons["photo-2"].tap()
    XCTAssertEqual(app.staticTexts["selectedPhotoCount"].label, "2장 선택")
    capture(app, "05-selection")
    app.buttons["batchExport"].tap()
    XCTAssertTrue(app.buttons["savePhotos"].waitForExistence(timeout: 10))
    capture(app, "06-export")
    back(app)
    app.buttons["cancelPhotoSelection"].tap()
    back(app)
    for name in ["10월 승급 심사", "유단자 심사"] {
      app.buttons["newFolder"].tap()
      let field = app.textFields["folderName"]
      XCTAssertTrue(field.waitForExistence(timeout: 10))
      field.tap()
      field.typeText(name + "\n")
      XCTAssertTrue(app.buttons["folder-\(name)"].waitForExistence(timeout: 10))
    }
    app.buttons["folder-unfiled"].tap()
    app.buttons["photo-1"].press(forDuration: 0.8)
    app.buttons["photo-2"].tap()
    app.buttons["moveSelectedPhotos"].tap()
    app.buttons["moveTo-10월 승급 심사"].tap()
    expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["photo-1"])
    waitForExpectations(timeout: 10)
    back(app)
    capture(app, "02-folders")
    selectHome(app)
    XCTAssertTrue(app.buttons["openSettings"].waitForExistence(timeout: 10))
    if app.windows.firstMatch.frame.width >= 820 {
      verifyWideHome(app)
      XCUIDevice.shared.orientation = opensWide ? .portrait : .landscapeLeft
      verifyWideHome(app)
      capture(app, "10-home-rotated")
      XCUIDevice.shared.orientation = captureOrientation
      verifyWideHome(app)
    }
    capture(app, "01-home")
    app.scrollViews["homeContent"].swipeUp()
    capture(app, "08-home-actions")
    app.scrollViews["homeContent"].swipeDown()
    app.buttons["openSettings"].tap()
    XCTAssertTrue(app.buttons["applySettings"].waitForExistence(timeout: 10))
    capture(app, "07-settings")
    app.buttons["취소"].tap()
  }

  private func verifyAdaptiveEditor(_ app: XCUIApplication) {
    let canvas = app.images["editorCanvas"]
    let tool = app.buttons["tool-맞춤"]
    XCTAssertTrue(canvas.waitForExistence(timeout: 10))
    XCTAssertTrue(tool.waitForExistence(timeout: 10))
    XCTAssertGreaterThan(canvas.frame.width, 100)
    // Controls must sit beside or below the preview without overlapping it.
    expectation(for: NSPredicate { _, _ in
      canvas.frame.maxX <= tool.frame.minX || canvas.frame.maxY <= tool.frame.minY
    }, evaluatedWith: app)
    waitForExpectations(timeout: 10)
  }
  private func verifyWideHome(_ app: XCUIApplication) {
    let example = app.buttons["homeExamplePhoto"]
    let picker = app.buttons["importPhotos"]
    expectation(
      for: NSPredicate { _, _ in
        example.exists && picker.exists && example.frame.maxY < picker.frame.minY
      }, evaluatedWith: app)
    waitForExpectations(timeout: 10)
  }
  private func selectHome(_ app: XCUIApplication) {
    let tab = app.tabBars.buttons["홈"]
    if tab.exists { tab.tap() } else { app.buttons["홈"].firstMatch.tap() }
  }
  private func back(_ app: XCUIApplication) {
    let back = app.buttons["BackButton"].firstMatch
    if back.isHittable { back.tap() } else { app.navigationBars.buttons.element(boundBy: 0).tap() }
  }
  private func idle(_ app: XCUIApplication) {
    expectation(
      for: NSPredicate(format: "exists == false"),
      evaluatedWith: app.otherElements["processingOverlay"])
    waitForExpectations(timeout: 180)
  }
  private func capture(_ app: XCUIApplication, _ name: String) {
    idle(app)
    _ = XCTWaiter.wait(for: [], timeout: 0.6)
    // With two integrated displays the main screen may be the inactive outer panel.
    let window = app.windows.firstMatch.frame
    let ratio = window.width / window.height
    let screens = XCUIScreen.screens
    let screenshot = screens.lazy.map { $0.screenshot() }.first { shot in
      let size = shot.image.size
      return abs(size.width / size.height - ratio) < 0.01
    }
    guard let screenshot else {
      XCTFail("No display matches the active app window: " + String(describing: window))
      return
    }
    let shot = XCTAttachment(screenshot: screenshot)
    shot.name = "store-" + name
    shot.lifetime = .keepAlways
    add(shot)
  }
}
