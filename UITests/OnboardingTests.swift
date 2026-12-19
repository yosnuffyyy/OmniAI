import XCTest

final class OnboardingTests: XCTestCase {
  @MainActor
  func testFirstLaunch() throws {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.buttons["Get Started"].waitForExistence(timeout: 15))
    let capture = XCTAttachment(screenshot: app.screenshot())
    capture.name = "Welcome"
    capture.lifetime = .keepAlways
    add(capture)
  }
}
