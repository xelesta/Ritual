#if targetEnvironment(simulator)
  import XCTest

  // Only run on disposable simulators. The test script exchanges encrypted files
  // through On My iPhone. Neither side shares the app container or the keychain.
  final class Continuity: XCTestCase {
    @MainActor private func start(_ side: String, seed: Bool = false) throws -> XCUIApplication {
      try XCTSkipUnless(
        ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == "Ritual-Pruebas-" + side)
      continueAfterFailure = false
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = "30ED12A9-0308-4567-BBC9-D4AA602A3D53"
      if seed { app.launchArguments = ["-preview", "-yesterday"] }
      app.launch()
      return app
    }
    @MainActor private func consent(_ app: XCUIApplication, exporting: Bool, fresh: Bool = false) {
      if fresh {
        app.buttons["Restaurar copia"].tap()
      } else {
        app.tabBars.buttons["Ajustes"].tap()
        app.swipeUp()
        app.buttons["Copias y sincronización"].tap()
      }
      let toggle = app.switches["Autorizo transferir mis registros"].firstMatch
      XCTAssertTrue(toggle.waitForExistence(timeout: 8))
      let target = toggle.coordinate(withNormalizedOffset: .init(dx: 0.92, dy: 0.5))
      target.tap()
      let password = app.secureTextFields["Clave de la copia"]
      if !password.waitForExistence(timeout: 4), toggle.value as? String == "0" { target.tap() }
      XCTAssertTrue(password.waitForExistence(timeout: 6))
      for title in fresh ? ["Clave de la copia"] : ["Clave de la copia", "Repetir clave"] {
        if !exporting && title == "Repetir clave" { continue }
        let field = app.secureTextFields[title]
        field.tap()
        field.typeText("solo-prueba-sintetica")
      }
    }
    @MainActor private func export(_ app: XCUIApplication) {
      consent(app, exporting: true)
      let save = app.buttons["Crear copia cifrada"]
      XCTAssertTrue(save.wait(for: \.isEnabled, toEqual: true, timeout: 6))
      save.tap()
      XCTAssertTrue(app.textFields["DOCPicker.filenameTextField"].waitForExistence(timeout: 30))
      let local = app.descendants(matching: .any).matching(
        NSPredicate(format: "identifier CONTAINS 'com.apple.FileProvider.LocalStorage'")
      ).firstMatch
      if !local.waitForExistence(timeout: 5) {
        let phone = app.descendants(matching: .any).matching(
          NSPredicate(format: "label IN %@", ["On My iPhone", "En mi iPhone"])
        ).firstMatch
        if phone.exists { phone.tap() }
      }
      XCTAssertTrue(local.waitForExistence(timeout: 8))
      app.buttons.matching(NSPredicate(format: "label IN %@", ["Save", "Guardar"])).firstMatch.tap()
      XCTAssertTrue(app.staticTexts["Copia guardada y vinculada."].waitForExistence(timeout: 8))
    }
    @MainActor private func receive(_ app: XCUIApplication, fresh: Bool) {
      consent(app, exporting: false, fresh: fresh)
      app.buttons[fresh ? "Elegir copia para restaurar" : "Recibir versión nueva"].tap()
      let file = app.descendants(matching: .any).matching(
        NSPredicate(format: "label BEGINSWITH 'Entrega'")
      ).firstMatch
      let browse = app.tabBars.buttons.matching(
        NSPredicate(format: "label IN %@", ["Browse", "Explorar"])
      ).firstMatch
      if browse.waitForExistence(timeout: 4), !browse.isSelected { browse.tap() }
      let phone = app.descendants(matching: .any).matching(
        NSPredicate(format: "label IN %@", ["On My iPhone", "En mi iPhone"])
      ).firstMatch
      if !file.waitForExistence(timeout: 2), phone.exists { phone.tap() }
      XCTAssertTrue(file.waitForExistence(timeout: 6))
      file.tap()
      let open = app.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "Abrir"]))
        .firstMatch
      if open.waitForExistence(timeout: 1) { open.tap() }
      let apply = app.alerts.buttons["Aplicar"]
      XCTAssertTrue(apply.waitForExistence(timeout: 6))
      apply.tap()
      XCTAssertTrue(
        app.switches["Autorizo transferir mis registros"].firstMatch.waitForNonExistence(
          timeout: 10))
      if fresh { XCTAssertTrue(app.buttons["day-Viaje"].waitForExistence(timeout: 8)) }
    }
    @MainActor func testSend() throws {
      let app = try start("A", seed: true)
      XCTAssertTrue(app.buttons["day-Viaje"].waitForExistence(timeout: 5))
      export(app)
    }
    @MainActor func testReply() throws {
      let app = try start("B")
      receive(app, fresh: true)
      app.buttons["Ideas"].tap()
      let field = app.textFields["Se me ocurrió…"]
      field.tap()
      field.typeText("Volver al bosque")
      app.buttons["Guardar y volver"].tap()
      export(app)
    }
    @MainActor func testReturn() throws {
      let app = try start("A")
      receive(app, fresh: false)
      app.terminate()
      app.launch()
      XCTAssertTrue(app.buttons["day-Viaje"].waitForExistence(timeout: 8))
      app.buttons["Ideas"].tap()
      XCTAssertTrue(app.staticTexts["Volver al bosque"].waitForExistence(timeout: 6))
    }
  }
#endif
