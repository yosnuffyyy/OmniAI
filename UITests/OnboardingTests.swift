import XCTest

final class OnboardingTests: XCTestCase {
  @MainActor
  private func capture(_ name: String, _ app: XCUIApplication) {
    // Allow the longest decorative entrance to settle for the visual record only.
    RunLoop.current.run(until: Date().addingTimeInterval(0.75))
    let capture = XCTAttachment(screenshot: app.screenshot())
    capture.name = name
    capture.lifetime = .keepAlways
    add(capture)
  }

  @MainActor
  private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(
      element.waitForExistence(timeout: 15), "Missing \(element)", file: file, line: line)
    element.tap()
  }

  @MainActor
  func testFirstLaunch() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
    ]
    app.launch()
    XCTAssertTrue(app.staticTexts["OmniAI"].firstMatch.waitForExistence(timeout: 45))
    capture("Welcome AX", app)
    app.swipeUp()
    capture("Trust AX", app)
    app.terminate()
    app.launchArguments = []
    app.launch()
    let start = app.buttons["Get Started"]
    XCTAssertTrue(start.waitForExistence(timeout: 45))
    capture("Welcome", app)
    tap(app.buttons["Privacy & open source"])
    XCTAssertTrue(app.buttons["closePrivacy"].waitForExistence(timeout: 10))
    capture("Privacy details", app)
    tap(app.buttons["closePrivacy"])
    start.tap()
    capture("Choose", app)
    tap(app.buttons["Explore providers and models"])
    capture("Models", app)
    tap(app.buttons["Cloud"])
    XCTAssertTrue(
      app.staticTexts["QwenCloud"].waitForExistence(timeout: 10) || app.buttons["QwenCloud"].exists)
    capture("Cloud guide", app)
    tap(app.buttons["QwenCloud"])
    XCTAssertTrue(app.navigationBars["QwenCloud"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.secureTextFields["providerKey"].exists)
    capture("Provider restrictions", app)
    tap(app.navigationBars["QwenCloud"].buttons.firstMatch)
    tap(app.buttons["closeGuide"])
    tap(app.buttons["Allow cloud later"])
    tap(app.buttons["Continue"])
    XCTAssertTrue(app.switches["offline"].firstMatch.waitForExistence(timeout: 10))
    XCTAssertEqual(app.switches["offline"].firstMatch.value as? String, "0")
    capture("Preferences", app)
    tap(app.buttons["Back"])
    tap(app.buttons["Offline Only"])
    tap(app.buttons["Continue"])
    tap(app.buttons["Save preferences"])
    let open = app.buttons["Open workspace"]
    XCTAssertTrue(open.waitForExistence(timeout: 20))
    capture("Saved", app)
    open.tap()
    let tabs = app.tabBars.firstMatch
    XCTAssertTrue(tabs.waitForExistence(timeout: 15))
    capture("Chat", app)
    tap(app.buttons["Live voice"])
    XCTAssertTrue(app.staticTexts["offlineUnavailable"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Start live voice"].exists)
    capture("Offline voice", app)
    tap(app.buttons["Done"])
    tap(tabs.buttons["Create"])
    capture("Create", app)
    for studio in ["Image", "Video", "Speech", "Sound Effects", "Music"] {
      let link = app.buttons[studio]
      if !link.isHittable { app.swipeUp() }
      tap(link)
      let bar = app.navigationBars["\(studio) Studio"]
      XCTAssertTrue(bar.waitForExistence(timeout: 10))
      capture(studio, app)
      if studio == "Sound Effects" {
        let render = app.buttons["Render sound"]
        for _ in 0..<5 where !render.isHittable { app.swipeUp() }
        tap(render)
        XCTAssertTrue(app.staticTexts["studioResult"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        let edit = app.buttons["Edit media"]
        for _ in 0..<4 where !edit.isHittable { app.swipeUp() }
        tap(edit)
        XCTAssertTrue(app.navigationBars["Edit Sound Effects"].waitForExistence(timeout: 10))
        capture("Audio editing", app)
        tap(app.buttons["Done"])
      }
      tap(bar.buttons.firstMatch)
    }
    tap(tabs.buttons["OmniCode"])
    capture("Code", app)
    tap(app.buttons["sampleProject"])
    let config = app.buttons["project.config.json"]
    tap(config)
    tap(app.buttons["formatProject"])
    capture("Project diff", app)
    tap(app.buttons["rejectPatch"])
    XCTAssertTrue(app.buttons["formatProject"].waitForExistence(timeout: 10))
    tap(app.buttons["formatProject"])
    tap(app.buttons["applyPatch"])
    XCTAssertTrue(app.staticTexts["projectNotice"].waitForExistence(timeout: 12))
    tap(app.buttons["undoPatch"])
    XCTAssertTrue(app.staticTexts["projectNotice"].waitForExistence(timeout: 10))
    XCTAssertEqual(app.staticTexts["projectNotice"].label, "Last change undone")
    capture("Project files", app)
    #if OMNI_C
      tap(app.buttons["linuxLab"])
      tap(app.buttons["linuxBoot"])
      XCTAssertTrue(app.staticTexts["Linux riscv64"].waitForExistence(timeout: 20))
      tap(app.buttons["ls /"])
      tap(app.buttons["linuxSend"])
      XCTAssertTrue(app.staticTexts["$ ls /"].waitForExistence(timeout: 10))
      capture("Linux console", app)
      tap(app.buttons["linuxShutdown"])
      XCTAssertTrue(app.staticTexts["Temporary session ended."].waitForExistence(timeout: 15))
      #if OMNI_C_REPORT
        tap(app.buttons["linuxReport"])
        XCTAssertTrue(app.staticTexts["bootDuration"].waitForExistence(timeout: 10))
        tap(app.segmentedControls.buttons["Recovery"])
        XCTAssertTrue(app.staticTexts["Saved test file recovered"].waitForExistence(timeout: 10))
        capture("Linux Lab", app)
        tap(app.buttons["labDone"])
      #endif
      tap(app.buttons["consoleDone"])
    #endif
    #if OMNI_B
      tap(app.buttons["terminalOpen"])
      tap(app.buttons["terminalAllow"])
      tap(app.buttons["ls | wc -l"])
      tap(app.buttons["terminalRun"])
      let output = app.staticTexts["terminalOutput"]
      XCTAssertTrue(output.waitForExistence(timeout: 10))
      XCTAssertEqual(output.label.trimmingCharacters(in: .whitespacesAndNewlines), "3")
      tap(app.buttons["packageLibrary"])
      tap(app.buttons["toggle-omnistats"])
      XCTAssertTrue(app.buttons["Remove omnistats"].waitForExistence(timeout: 5))
      capture("Packages", app)
      tap(app.buttons["packagesDone"])
      tap(app.buttons["python -c 'print(sum(range(6)))'"])
      tap(app.buttons["terminalRun"])
      let printed = app.staticTexts.matching(
        NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "terminalOutput", "15")
      ).firstMatch
      XCTAssertTrue(printed.waitForExistence(timeout: 10))
      capture("Terminal", app)
      tap(app.buttons["terminalDone"])
    #endif
    tap(app.buttons["projectGit"])
    XCTAssertTrue(app.navigationBars["Git"].waitForExistence(timeout: 10))
    capture("Git status", app)
    tap(app.buttons["Done"])
    tap(app.buttons["projectBatch"])
    XCTAssertTrue(app.navigationBars["Multi-file edits"].waitForExistence(timeout: 10))
    capture("Multi-file", app)
    tap(app.buttons["Close"].firstMatch)
    tap(app.buttons["jsonTool"])
    tap(app.buttons["Check and format"])
    XCTAssertTrue(
      app.staticTexts["Check the JSON syntax and the 32 KB size limit."].waitForExistence(
        timeout: 10))
    capture("JSON error", app)
    let code = app.descendants(matching: .any)["draft"].firstMatch
    tap(code)
    code.typeText("[1,2]")
    if app.buttons["Done"].exists { app.buttons["Done"].tap() }
    tap(app.buttons["Check and format"])
    let preview = app.descendants(matching: .any)["jsonPreview"].firstMatch
    XCTAssertTrue(preview.waitForExistence(timeout: 12))
    app.swipeUp()
    capture("JSON preview", app)
    tap(tabs.buttons["Library"])
    capture("Library", app)
    tap(tabs.buttons["Chat"])
    let input = app.descendants(matching: .any)["draft"].firstMatch
    tap(input)
    input.typeText("Sample draft")
    capture("Composer", app)
    if app.buttons["Done"].exists { app.buttons["Done"].tap() }
    let addDraft = app.buttons["Add to Library"]
    if !addDraft.isHittable { app.swipeUp() }
    tap(addDraft)
    tap(tabs.buttons["Library"])
    XCTAssertTrue(
      app.descendants(matching: .any).containing(
        NSPredicate(format: "label CONTAINS %@", "Sample draft")
      ).firstMatch.waitForExistence(timeout: 10))
    capture("Session drafts", app)
    tap(tabs.buttons["Settings"])
    capture("Settings", app)
    tap(app.buttons["enableVault"])
    XCTAssertTrue(app.buttons["Encrypt Library"].waitForExistence(timeout: 10))
    capture("Encryption consent", app)
    tap(app.buttons["Cancel"])
    tap(tabs.buttons["Library"])
    XCTAssertTrue(
      app.descendants(matching: .any).containing(
        NSPredicate(format: "label CONTAINS %@", "Sample draft")
      ).firstMatch.waitForExistence(timeout: 10))
    tap(tabs.buttons["Settings"])
    tap(app.buttons["Privacy Center"])
    let offline = app.switches["offline"].firstMatch
    XCTAssertTrue(offline.waitForExistence(timeout: 10))
    XCTAssertEqual(offline.value as? String, "1")
    // SwiftUI can expose a switch and its containing row as two nested switches.
    let thumb = offline.switches.firstMatch
    (thumb.exists ? thumb : offline).tap()
    XCTAssertEqual(offline.value as? String, "0")
    capture("Privacy", app)
    tap(app.buttons["savePrivacy"])
    XCTAssertTrue(
      app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Privacy setting encrypted'"))
        .firstMatch.waitForExistence(timeout: 10))
    app.terminate()
    app.launch()
    tap(tabs.buttons["Settings"])
    tap(app.buttons["Models and providers"])
    XCTAssertTrue(app.buttons["importStory"].waitForExistence(timeout: 10))
    capture("Offline models", app)
    for format in ["GGUF", "MLX"] {
      tap(app.buttons[format])
      XCTAssertTrue(app.buttons["importCompact"].waitForExistence(timeout: 10))
      capture(format + " models", app)
    }
    tap(app.buttons["Cloud"])
    tap(app.buttons["OpenAI"])
    XCTAssertTrue(app.secureTextFields["providerKey"].firstMatch.waitForExistence(timeout: 12))
    XCTAssertTrue(app.textFields["customModel"].firstMatch.waitForExistence(timeout: 10))
    capture("Provider setup", app)
    tap(app.buttons["Browse model IDs"])
    tap(app.buttons["closeCatalog"])
    XCTAssertTrue(app.textFields["customModel"].firstMatch.waitForExistence(timeout: 10))
    app.terminate()
    app.launchArguments = [
      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
    ]
    app.launch()
    tap(tabs.buttons["Library"])
    XCTAssertTrue(app.staticTexts["No drafts yet"].firstMatch.waitForExistence(timeout: 10))
    tap(tabs.buttons["Settings"])
    tap(app.buttons["Privacy Center"])
    XCTAssertTrue(offline.waitForExistence(timeout: 10))
    XCTAssertEqual(offline.value as? String, "0")
    capture("Large text", app)
  }
}
