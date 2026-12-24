import XCTest

final class Journey: XCTestCase {
  @MainActor func testReuse() throws {
    #if targetEnvironment(simulator)
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-package"]
      app.launch()
      app.tabBars.buttons["Mi plan"].tap()
      app.buttons["Mis productos"].tap()
      app.buttons["product-Limpieza"].tap()
      app.buttons["Usar producto guardado"].tap()
      app.buttons["reuse-Hidratante"].tap()
      app.buttons["Guardar"].tap()
      let photos = app.buttons.matching(identifier: "Ampliar foto del envase")
      XCTAssertTrue(photos.element(boundBy: 1).waitForExistence(timeout: 5))
      app.terminate()
      app.launchArguments = ["-preview"]
      app.launch()
      app.tabBars.buttons["Mi plan"].tap()
      app.buttons["Mis productos"].tap()
      XCTAssertTrue(photos.element(boundBy: 1).waitForExistence(timeout: 5))
    #endif
  }
  @MainActor func testProduct() throws {
    #if targetEnvironment(simulator)
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-guide", "-package"]
      app.launch()
      let photo = app.buttons["Ampliar foto del envase"]
      XCTAssertTrue(photo.waitForExistence(timeout: 8))
      photo.tap()
      app.buttons["Cerrar"].tap()
      app.buttons["product-Hidratante"].tap()
      let label = app.textFields["Nombre y marca"]
      XCTAssertTrue(label.waitForExistence(timeout: 5))
      label.tap()
      label.typeText("Envase azul")
      app.buttons["Guardar"].tap()
      XCTAssertTrue(app.staticTexts["Envase azul"].waitForExistence(timeout: 5))
      app.terminate()
      app.launchArguments = ["-preview", "-guide"]
      app.launch()
      XCTAssertTrue(app.staticTexts["Envase azul"].waitForExistence(timeout: 6))
      XCTAssertTrue(photo.exists)
      app.buttons["Listo, siguiente paso"].tap()
      XCTAssertTrue(app.staticTexts["Protector solar"].waitForExistence(timeout: 4))
      XCTAssertFalse(photo.exists)
    #endif
  }
  @MainActor func testJourney() throws {
    #if targetEnvironment(simulator)
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-guide"]
      app.launch()
      let man = app.buttons["Masculina"]
      XCTAssertTrue(man.waitForExistence(timeout: 6))
      man.tap()
      let step = app.buttons["Listo, siguiente paso"]
      XCTAssertTrue(step.waitForExistence(timeout: 8))
      step.tap()
      app.terminate()
      app.launch()
      XCTAssertTrue(app.staticTexts["Protector solar"].waitForExistence(timeout: 6))
      XCTAssertTrue(app.descendants(matching: .any)["guide-masculine"].exists)
      XCTAssertFalse(app.buttons["Masculina"].exists)
      step.tap()
      let finish = app.buttons["Terminar sin foto"]
      XCTAssertTrue(finish.waitForExistence(timeout: 5))
      finish.tap()
      XCTAssertTrue(app.staticTexts["Completada"].waitForExistence(timeout: 5))
      app.terminate()
      app.launchArguments = ["-history"]
      app.launch()
      XCTAssertTrue(app.staticTexts["Tu progreso"].waitForExistence(timeout: 6))
      XCTAssertTrue(
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Completada'")).firstMatch
          .waitForExistence(timeout: 4))
    #endif
  }

  @MainActor func testOnboarding() throws {
    #if targetEnvironment(simulator)
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launch()
      app.buttons["Crear mi rutina"].tap()
      let configure = app.buttons.containing(
        NSPredicate(format: "label CONTAINS 'Configura tu rutina'")
      ).firstMatch
      XCTAssertTrue(configure.waitForExistence(timeout: 4))
      configure.tap()
      for (label, value) in [
        ("Nombre de la rutina", "Lectura"), ("Producto o acción", "Abrir libro"),
        ("Instrucción", "Leer una página"),
      ] {
        let field = app.textFields[label]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText(value)
      }
      app.navigationBars.buttons.firstMatch.tap()
      app.buttons["Ver mi semana"].tap()
      let save = app.buttons["Guardar plan"]
      XCTAssertTrue(save.waitForExistence(timeout: 5))
      save.tap()
      XCTAssertTrue(app.staticTexts["Tu rutina"].waitForExistence(timeout: 5))
    #endif
  }
}

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor private func acceptAlarmPrompt() {
      let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
      let prompt = system.alerts.firstMatch
      if prompt.waitForExistence(timeout: 2) {
        let allow = prompt.buttons.matching(
          NSPredicate(format: "label IN %@", ["Allow", "Permitir"])
        ).firstMatch
        if allow.exists { allow.tap() }
      }
    }
    @MainActor private func allowTimerSound(_ app: XCUIApplication) {
      acceptAlarmPrompt()
      XCTAssertTrue(app.staticTexts["Alarma programada"].waitForExistence(timeout: 6))
    }

    @MainActor func testTimerSettings() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.tabBars.buttons["Ajustes"].tap()
      let toggle = app.switches["Sonar al terminar"].firstMatch
      XCTAssertTrue(toggle.waitForExistence(timeout: 5))
      let test = app.buttons["Probar alarma en 10 segundos"]
      if test.exists {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(test.waitForNonExistence(timeout: 4))
      }
      toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
      acceptAlarmPrompt()
      XCTAssertTrue(test.waitForExistence(timeout: 5))
      test.tap()
      XCTAssertTrue(
        app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Prueba en "))
          .firstMatch.waitForExistence(timeout: 4))
      app.terminate()
    }

    @MainActor func testTimer() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-timer", "-guide"]
      app.launch()
      app.buttons["Listo, siguiente paso"].tap()
      allowTimerSound(app)
      XCTAssertTrue(app.buttons["Finalizar pausa"].waitForExistence(timeout: 6))
      app.terminate()
      app.launch()
      XCTAssertTrue(app.staticTexts["Alarma programada"].waitForExistence(timeout: 5))
      app.buttons["Finalizar pausa"].tap()
      XCTAssertTrue(app.staticTexts["Protector solar"].waitForExistence(timeout: 5))
    }
    @MainActor func testStockAndDiary() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-compare"]
      app.launch()
      app.tabBars.buttons["Mi plan"].tap()
      app.buttons["Mi neceser"].tap()
      app.buttons["Agregar producto"].tap()
      app.textFields["Nombre y marca"].tap()
      app.textFields["Nombre y marca"].typeText("Muestra")
      app.buttons["Guardar"].tap()
      XCTAssertTrue(
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Muestra'")).firstMatch
          .waitForExistence(timeout: 6))
      app.tabBars.buttons["Progreso"].tap()
      app.buttons["Mi evolución"].tap()
      XCTAssertTrue(app.sliders.firstMatch.waitForExistence(timeout: 6))
      app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 0.7)
      app.buttons["Nuevo registro"].tap()
      let field = app.textFields["Observaciones"]
      field.tap()
      field.typeText("Prueba de diario")
      app.buttons["Guardar"].tap()
      app.terminate()
      app.launch()
      app.tabBars.buttons["Progreso"].tap()
      app.buttons["Mi evolución"].tap()
      app.swipeUp()
      XCTAssertTrue(app.staticTexts["Prueba de diario"].waitForExistence(timeout: 6))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testAdvanceAndDiary() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-samplePhoto"]
      app.launch()
      app.buttons["Registrar mi piel"].tap()
      app.buttons["Cancelar"].tap()
      app.buttons["Mi neceser"].tap()
      XCTAssertTrue(app.buttons["Agregar producto"].waitForExistence(timeout: 5))
      app.tabBars.buttons["Hoy"].tap()
      app.buttons["day-Noche"].tap()
      app.buttons["Iniciar ahora"].tap()
      app.alerts.buttons["Cancelar"].tap()
      app.buttons["Iniciar ahora"].tap()
      app.alerts.buttons["Iniciar ahora"].tap()
      app.buttons["Listo, siguiente paso"].tap()
      app.buttons["Tomar selfie"].tap()
      let toggle = app.switches["Guardar también en Mi evolución"]
      XCTAssertTrue(toggle.waitForExistence(timeout: 5))
      toggle.tap()
      app.buttons["Guardar y terminar"].tap()
      XCTAssertTrue(app.staticTexts["Completada"].waitForExistence(timeout: 5))
      app.terminate()
      app.launchArguments = ["-history"]
      app.launch()
      app.buttons["Mi evolución"].tap()
      XCTAssertTrue(app.staticTexts["Ya tienes un punto de partida"].waitForExistence(timeout: 5))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testCoach() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["Mi coach"].tap()
      let idea = app.textFields["Una idea o una meta"]
      idea.tap()
      idea.typeText("Leer más")
      app.buttons["Definir mi primer paso"].tap()
      let step = app.textFields["Escribe o ajusta tu acción"]
      step.tap()
      step.typeText("Abrir el libro")
      app.buttons["Guardar como prioridad"].tap()
      app.buttons["Empezar · 2 min"].tap()
      allowTimerSound(app)
      XCTAssertTrue(app.buttons["Lo hice"].waitForExistence(timeout: 5))
      app.buttons["Estacionar una idea"].tap()
      let quick = app.textFields["Se me ocurrió…"]
      quick.tap()
      quick.typeText("Crear un separador")
      app.buttons["Guardar y retomar"].tap()
      XCTAssertTrue(app.buttons["Lo hice"].waitForExistence(timeout: 5))
      app.terminate()
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["Lo hice"].tap()
      app.buttons["Estacionamiento de ideas"].tap()
      XCTAssertTrue(app.staticTexts["Crear un separador"].waitForExistence(timeout: 5))
      app.navigationBars["Estacionamiento de ideas"].buttons["Cerrar"].tap()
      app.buttons["Cerrar mi día"].tap()
      app.buttons["3"].tap()
      app.buttons["Guardar"].tap()
      XCTAssertTrue(app.buttons["Guardar"].waitForNonExistence(timeout: 5))
      app.navigationBars["Mi coach"].buttons["Cerrar"].tap()
      XCTAssertTrue(app.buttons["Cerrar mi día"].waitForNonExistence(timeout: 5))
      app.tabBars.buttons["Progreso"].tap()
      app.buttons["Mi transformación"].tap()
      XCTAssertTrue(app.staticTexts["Energía 3 de 5"].waitForExistence(timeout: 5))
    }
    @MainActor func testRescue() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["Necesito retomar"].tap()
      XCTAssertTrue(app.staticTexts["Hidratante"].waitForExistence(timeout: 5))
      XCTAssertTrue(app.staticTexts["Retoma desde aquí"].exists)
      XCTAssertFalse(app.staticTexts["Limpieza suave"].firstMatch.isHittable)
      app.buttons["Ver todos los pasos"].tap()
      XCTAssertTrue(app.staticTexts["Limpieza suave"].waitForExistence(timeout: 5))
    }
  }
#endif
#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testPrivateMovie() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-compare"]
      app.launch()
      app.tabBars.buttons["Progreso"].tap()
      app.buttons["Mi evolución"].tap()
      app.buttons["Crear video del periodo"].tap()
      XCTAssertTrue(app.staticTexts["Video privado · 2 fotos"].waitForExistence(timeout: 12))
      app.buttons["Cerrar"].firstMatch.tap()
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testLiveReading() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["Lectura"].tap()
      let title = app.textFields["Título del libro"]
      title.tap()
      title.typeText("Viaje")
      app.buttons["Crear rutina"].tap()
      XCTAssertTrue(app.buttons["Volver al coach"].waitForExistence(timeout: 6))
      app.buttons["5 min"].tap()
      let selected = app.descendants(matching: .any).matching(
        NSPredicate(format: "label CONTAINS %@", "Voy a leer 5 min")
      ).firstMatch
      guard selected.waitForExistence(timeout: 4) else {
        XCTFail("La duración elegida no aparece antes de iniciar")
        return
      }
      app.buttons["Iniciar lectura"].tap()
      allowTimerSound(app)

      app.terminate()
      app.launch()
      XCTAssertTrue(app.buttons["Mi coach"].waitForExistence(timeout: 5))
      XCUIDevice.shared.press(.home)
      let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
      XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
      let island = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      island.name = "Island"
      island.lifetime = .keepAlways
      add(island)
      let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.001))
      top.press(
        forDuration: 0.12,
        thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.84)))
      let card = springboard.staticTexts["Lectura"].firstMatch
      let present = card.waitForExistence(timeout: 5)
      let lock = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      lock.name = "Lock"
      lock.lifetime = .keepAlways
      add(lock)
      XCTAssertTrue(present)
      XCTAssertFalse(springboard.staticTexts["Viaje"].exists)
      if present {
        card.tap()
        XCTAssertTrue(app.buttons["Volver al coach"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Alarma programada"].waitForExistence(timeout: 5))
        app.buttons["Archivar rutina"].tap()
        app.buttons["Archivar"].tap()
        XCTAssertTrue(app.buttons["Volver al coach"].waitForNonExistence(timeout: 5))
      }
    }
    @MainActor func testBook() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["Lectura"].tap()
      let title = app.textFields["Título del libro"]
      title.tap()
      title.typeText("Viaje")
      app.buttons["Crear rutina"].tap()
      XCTAssertTrue(app.buttons["Volver al coach"].waitForExistence(timeout: 6))
      app.buttons["1 min"].tap()
      let selected = app.descendants(matching: .any).matching(
        NSPredicate(format: "label CONTAINS %@", "Voy a leer 1 min")
      ).firstMatch
      guard selected.waitForExistence(timeout: 4) else {
        XCTFail("La duración elegida no aparece antes de iniciar")
        return
      }
      app.buttons["Iniciar lectura"].tap()
      allowTimerSound(app)
      XCTAssertTrue(
        app.staticTexts["Al terminar, cuéntalo con tus palabras."].waitForExistence(timeout: 5))
      app.buttons["Estacionar una idea"].tap()
      let note = app.textFields["Se me ocurrió…"]
      note.tap()
      note.typeText("Buscar un mapa")
      app.buttons["Guardar y retomar"].tap()
      XCTAssertTrue(app.buttons["Estacionar una idea"].waitForExistence(timeout: 5))
      XCTAssertTrue(app.staticTexts["Al terminar, cuéntalo con tus palabras."].exists)
      app.terminate()
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["practice-Viaje"].tap()
      XCTAssertTrue(app.buttons["Volver al coach"].waitForExistence(timeout: 5))
      XCTAssertFalse(app.buttons["Guardar lectura"].exists)
      let summary = app.textFields["Lo que entendí"]
      guard summary.waitForExistence(timeout: 72) else {
        XCTFail("No apareció la reflexión")
        return
      }
      summary.tap()
      summary.typeText("El viajero aprendió a orientarse usando las estrellas")
      app.buttons["Pregúntame"].tap()
      let answer = app.textFields["Mi respuesta"]
      XCTAssertTrue(answer.waitForExistence(timeout: 30))
      XCTAssertFalse(app.buttons["Guardar lectura"].isEnabled)
      answer.tap()
      answer.typeText("El cielo le mostró el camino")
      app.buttons["Guardar lectura"].tap()
      XCTAssertTrue(app.staticTexts["Registro completo"].waitForExistence(timeout: 5))
      app.terminate()
      app.launch()
      let book = app.buttons["day-Viaje"]
      XCTAssertTrue(book.waitForExistence(timeout: 6))
      book.tap()
      XCTAssertTrue(app.staticTexts["El cielo le mostró el camino"].waitForExistence(timeout: 5))
    }
    @MainActor func testThreeThings() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["Gratitud"].tap()
      app.buttons["Crear rutina"].tap()
      let card = app.buttons["practice-Tres cosas buenas"]
      XCTAssertTrue(app.textFields["Algo bueno 1"].waitForExistence(timeout: 6))
      for (i, text) in ["Sol", "Café"].enumerated() {
        let field = app.textFields["Algo bueno \(i+1)"]
        field.tap()
        field.typeText(text)
      }
      XCTAssertFalse(app.buttons["Guardar las tres"].isEnabled)
      app.buttons["Volver al coach"].tap()
      app.terminate()
      app.launch()
      app.buttons["Mi coach"].tap()
      card.tap()
      XCTAssertTrue(
        app.staticTexts["2 de 3 · Escribe tres cosas distintas."].waitForExistence(timeout: 6))
      let last = app.textFields["Algo bueno 3"]
      last.tap()
      last.typeText("SOL!")
      XCTAssertFalse(app.buttons["Guardar las tres"].isEnabled)
      last.typeText(" de la tarde")
      app.buttons["Guardar las tres"].tap()
      XCTAssertTrue(app.staticTexts["Registro completo"].waitForExistence(timeout: 5))
    }
  }
#endif
#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testRecallYesterday() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-yesterday"]
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["practice-Viaje"].tap()
      let field = app.textFields["memory-attempt"]
      XCTAssertTrue(field.waitForExistence(timeout: 6))
      XCTAssertFalse(app.buttons["Iniciar lectura"].exists)
      let source = app.staticTexts["El viajero encontró el camino observando las estrellas."]
      XCTAssertFalse(source.exists)
      XCTAssertFalse(app.buttons["Comparar con mis notas"].isEnabled)
      app.buttons["Dame una pista"].tap()
      field.tap()
      field.typeText("Se guiaba por las estrellas")
      app.buttons["Comparar con mis notas"].tap()
      XCTAssertTrue(source.waitForExistence(timeout: 5))
      app.terminate()
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["practice-Viaje"].tap()
      XCTAssertTrue(source.waitForExistence(timeout: 5))
      app.buttons["Lo recordé"].tap()
      XCTAssertTrue(app.buttons["Iniciar lectura"].waitForExistence(timeout: 5))
      app.terminate()
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["practice-Viaje"].tap()
      XCTAssertTrue(app.buttons["Iniciar lectura"].waitForExistence(timeout: 5))
      XCTAssertFalse(field.exists)
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testMyDay() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-yesterday"]
      app.launch()
      XCTAssertTrue(app.buttons["day-Viaje"].waitForExistence(timeout: 6))
      app.buttons["Añadir rutina"].tap()
      app.buttons["Tomar agua"].tap()
      app.buttons["Crear hábito"].tap()
      let mark = app.buttons["Registrar Tomar agua"]
      XCTAssertTrue(mark.waitForExistence(timeout: 6))
      mark.tap()
      XCTAssertTrue(mark.waitForNonExistence(timeout: 5))
      let today = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      today.name = "Today"
      today.lifetime = .keepAlways
      add(today)
      app.tabBars.buttons["Diario"].tap()
      XCTAssertTrue(app.staticTexts["Tomar agua"].waitForExistence(timeout: 6))
      app.buttons["Escribir sobre hoy"].tap()
      let note = app.textFields["Escribe lo que quieras"]
      note.tap()
      note.typeText("Un paseo en el parque")
      app.buttons["Guardar"].tap()
      XCTAssertTrue(app.staticTexts["Un paseo en el parque"].waitForExistence(timeout: 5))
      let diary = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      diary.name = "Diary"
      diary.lifetime = .keepAlways
      add(diary)
      app.terminate()
      app.launch()
      app.tabBars.buttons["Diario"].tap()
      XCTAssertTrue(app.staticTexts["Un paseo en el parque"].waitForExistence(timeout: 5))
      app.buttons["Día anterior"].tap()
      XCTAssertTrue(app.staticTexts["Viaje"].waitForExistence(timeout: 5))
      XCTAssertFalse(
        app.staticTexts["El viajero encontró el camino observando las estrellas."].exists)
      app.tabBars.buttons["Hoy"].tap()
      app.buttons["day-Tomar agua"].tap()
      app.buttons["Deshacer último registro"].tap()
      app.buttons["Cerrar"].tap()
      XCTAssertTrue(mark.waitForExistence(timeout: 5))
    }

    @MainActor func testAddReadingToday() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["Añadir rutina"].tap()
      app.buttons["Lectura"].tap()
      let title = app.textFields["Título del libro"]
      title.tap()
      title.typeText("Bosque")
      app.buttons["Crear rutina"].tap()
      XCTAssertTrue(app.buttons["Iniciar lectura"].waitForExistence(timeout: 6))
      app.terminate()
      app.launch()
      let row = app.buttons["day-Bosque"]
      XCTAssertTrue(row.waitForExistence(timeout: 6))
      XCTAssertTrue(row.label.contains("15 min"))
      row.tap()
      XCTAssertTrue(app.buttons["Iniciar lectura"].waitForExistence(timeout: 6))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor private func day18() -> XCUIApplication {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-yesterday"]
      app.launch()
      return app
    }
    @MainActor func testFollowUp() throws {
      let app = day18()
      app.buttons["Memoria"].tap()
      app.buttons["Nuevo recuerdo"].tap()
      let field = app.textFields["Quiero volver a esto"]
      field.tap()
      field.typeText("Preparar una charla")
      app.buttons["Preguntar hoy"].tap()
      app.buttons["Guardar"].tap()
      XCTAssertTrue(app.buttons["Nuevo recuerdo"].waitForExistence(timeout: 6))
      app.terminate()
      app.launch()
      let due = app.buttons["follow-up"]
      XCTAssertTrue(due.waitForExistence(timeout: 6))
      due.tap()
      let answer = app.textFields["Cuéntame cómo te fue"]
      answer.tap()
      answer.typeText("Preparé un ejemplo")
      app.buttons["Responder y cerrar"].tap()
      XCTAssertTrue(due.waitForNonExistence(timeout: 6))
      app.buttons["Memoria"].tap()
      XCTAssertTrue(
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Preparé un ejemplo"))
          .firstMatch.waitForExistence(timeout: 6))
    }
    @MainActor func testIdeas() throws {
      let app = day18()
      app.buttons["Ideas"].tap()
      let save = app.buttons["Guardar y volver"]
      XCTAssertTrue(save.waitForExistence(timeout: 6))
      XCTAssertFalse(save.isEnabled)
      let note = app.textFields["Se me ocurrió…"]
      note.tap()
      note.typeText("Grabar una reseña")
      save.tap()
      XCTAssertTrue(app.buttons["Ideas"].waitForExistence(timeout: 6))
      app.terminate()
      app.launch()
      XCTAssertFalse(app.buttons["day-Grabar una reseña"].exists)
      XCTAssertFalse(app.buttons["Revisar ideas"].exists)
      app.buttons["Ideas"].tap()
      XCTAssertTrue(app.staticTexts["Grabar una reseña"].waitForExistence(timeout: 6))
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "Ideas"
      shot.lifetime = .keepAlways
      add(shot)
      app.buttons["Opciones de Grabar una reseña"].tap()
      app.buttons["Definir primer paso"].tap()
      let field = app.textFields["Escribe o ajusta tu acción"]
      field.tap()
      field.typeText("Escribir una frase")
      app.buttons["Guardar como prioridad"].tap()
      XCTAssertTrue(app.buttons["Guardar como prioridad"].waitForNonExistence(timeout: 6))
      app.navigationBars["Estacionamiento de ideas"].buttons["Cerrar"].tap()
      XCTAssertTrue(app.buttons["day-Grabar una reseña"].waitForExistence(timeout: 6))
    }
    @MainActor func testWeeklyIdeas() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-ideas-due"]
      app.launch()
      app.buttons["Revisar ideas"].tap()
      XCTAssertTrue(app.staticTexts["Grabar una reseña de un minuto"].waitForExistence(timeout: 6))
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "Revision"
      shot.lifetime = .keepAlways
      add(shot)
      app.buttons["Próximo domingo"].firstMatch.tap()
      XCTAssertTrue(app.staticTexts["Probar un club de lectura"].waitForExistence(timeout: 5))
      app.buttons["Archivar"].firstMatch.tap()
      XCTAssertTrue(
        app.staticTexts["Todo revisado. Vuelve a lo tuyo."].exists
          || app.buttons["Definir primer paso"].waitForNonExistence(timeout: 4))
      app.terminate()
      app.launch()
      XCTAssertTrue(app.buttons["Ideas"].waitForExistence(timeout: 5))
      XCTAssertFalse(app.buttons["Revisar ideas"].exists)
      app.buttons["Mi coach"].tap()
      app.buttons["Estacionamiento de ideas"].tap()
      app.buttons["Archivadas · 1"].tap()
      app.buttons["Opciones de Probar un club de lectura"].tap()
      app.buttons["Recuperar idea"].tap()
      XCTAssertTrue(app.staticTexts["Guardadas · 2"].waitForExistence(timeout: 5))
    }
    @MainActor func testSocial() throws {
      let app = day18()
      app.buttons["Crear"].tap()
      app.buttons["Mis redes"].tap()
      XCTAssertTrue(app.staticTexts["Conexión pendiente"].waitForExistence(timeout: 6))
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "Redes"
      shot.lifetime = .keepAlways
      add(shot)
      app.buttons["TikTok"].tap()
      XCTAssertTrue(app.buttons["TikTok"].isSelected)
      app.buttons["Registrar métricas manualmente"].tap()
      XCTAssertTrue(app.buttons["Guardar"].waitForExistence(timeout: 5))
      XCTAssertFalse(app.buttons["Guardar"].isEnabled)
      app.buttons["Cancelar"].tap()
      app.terminate()
      app.launch()
      app.buttons["Crear"].tap()
      app.buttons["Mis redes"].tap()
      XCTAssertTrue(app.buttons["TikTok"].waitForExistence(timeout: 6))
      XCTAssertTrue(app.buttons["TikTok"].isSelected)
    }
    @MainActor func testCreator() throws {
      let app = day18()
      app.buttons["Crear"].tap()
      app.buttons["Nuevo guion"].tap()
      app.buttons["Historia"].tap()
      let field = app.textFields["Una idea útil y un ejemplo"]
      field.tap()
      field.typeText("Dejar una pregunta dentro del libro")
      app.buttons["Usar plantilla"].tap()
      XCTAssertTrue(app.buttons["Copiar guion"].waitForExistence(timeout: 6))
      app.swipeUp()
      app.buttons["Sí"].firstMatch.tap()
      app.buttons["Guardar"].tap()
      XCTAssertTrue(app.staticTexts["Sugerencia · Historia"].waitForExistence(timeout: 6))
      app.terminate()
      app.launch()
      app.buttons["Crear"].tap()
      XCTAssertTrue(app.staticTexts["Sugerencia · Historia"].waitForExistence(timeout: 6))
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "Studio"
      shot.lifetime = .keepAlways
      add(shot)
      app.buttons["Nuevo guion"].tap()
      XCTAssertTrue(app.buttons["Historia"].isSelected)
    }
    @MainActor func testResumeStep() throws {
      let app = day18()
      XCTAssertTrue(app.buttons["Un paso"].waitForExistence(timeout: 6))
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = "Home"
      shot.lifetime = .keepAlways
      add(shot)
      app.buttons["Un paso"].tap()
      app.buttons["Me distraje"].tap()
      app.buttons["step-Viaje"].tap()
      XCTAssertTrue(app.textFields["memory-attempt"].waitForExistence(timeout: 8))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor private func snap(_ name: String) {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = name
      shot.lifetime = .keepAlways
      add(shot)
    }
    @MainActor func testPriority() throws {
      let app = day18()
      app.buttons["Mi semana"].tap()
      app.buttons["Elegir Viaje"].tap()
      let save = app.buttons["Elegir esta semana"]
      XCTAssertTrue(save.waitForExistence(timeout: 5))
      snap("Semana")
      save.tap()
      XCTAssertTrue(app.buttons["week-open"].waitForExistence(timeout: 5))
      app.terminate()
      app.launch()
      XCTAssertTrue(app.buttons["week-open"].waitForExistence(timeout: 5))
      snap("Prioridad")
      app.buttons["week-open"].tap()
      XCTAssertTrue(
        app.staticTexts["¿Qué recuerdas de tu última lectura?"].waitForExistence(timeout: 5))
    }
    @MainActor func testIdeaAtDeadline() throws {
      if ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == "Ritual-Movimiento-24" {
        XCTAssertTrue(UIAccessibility.isReduceMotionEnabled)
      }
      continueAfterFailure = false
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-alarm-route", "-idea-expiry"]
      app.launch()
      app.buttons["day-Costa"].tap()
      app.buttons["Estacionar una idea"].tap()
      let note = app.textFields["Se me ocurrió…"]
      note.tap()
      note.typeText("Dibujar un mapa")
      let ended = app.staticTexts["El tiempo terminó. Guarda tu idea para volver."]
      XCTAssertTrue(ended.waitForExistence(timeout: 22))
      XCTAssertTrue(
        app.textFields.matching(NSPredicate(format: "value == %@", "Dibujar un mapa")).firstMatch
          .exists)
      snap("Idea al terminar")
      app.buttons["Guardar y retomar"].tap()
      XCTAssertTrue(app.textFields["Lo que entendí"].waitForExistence(timeout: 5))
      app.terminate()
      app.launch()
      app.buttons["Ideas"].tap()
      XCTAssertTrue(app.staticTexts["Dibujar un mapa"].waitForExistence(timeout: 5))
    }
    @MainActor func testTrialReview() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-trial-finished"]
      app.launch()
      continueAfterFailure = false
      app.buttons["Mi semana"].tap()
      app.swipeUp()
      let keep = app.buttons["Conservar 2 min para este libro"]
      if !keep.isHittable { app.swipeUp() }
      XCTAssertTrue(keep.waitForExistence(timeout: 5))
      snap("Comparación")
      XCTAssertTrue(app.staticTexts["1 de 2 lecturas con reflexión"].exists)
      XCTAssertTrue(
        app.descendants(matching: .any).matching(
          NSPredicate(format: "label CONTAINS '2 de 3 lecturas con reflexión'")
        ).firstMatch.exists)
      keep.tap()
      XCTAssertTrue(keep.waitForNonExistence(timeout: 5))
      app.terminate()
      app.launch()
      app.buttons["day-Costa"].tap()
      XCTAssertTrue(
        app.descendants(matching: .any).matching(
          NSPredicate(format: "label CONTAINS 'Voy a leer 2 min'")
        ).firstMatch.waitForExistence(timeout: 5))
    }
    @MainActor func testPartial() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["Añadir rutina"].tap()
      app.buttons["Lectura"].tap()
      let title = app.textFields["Título del libro"]
      title.tap()
      title.typeText("Bosque")
      app.buttons["Crear rutina"].tap()
      app.buttons["Iniciar lectura"].tap()
      allowTimerSound(app)
      XCTAssertTrue(app.buttons["Estacionar una idea"].waitForExistence(timeout: 6))
      snap("Reloj")
      app.buttons["Dejar un marcador y parar"].tap()
      let note = app.alerts.textFields.firstMatch
      note.tap()
      note.typeText("Capítulo cuatro")
      app.alerts.buttons["Guardar avance parcial"].tap()
      XCTAssertTrue(app.buttons["Leer 2 minutos"].waitForExistence(timeout: 6))
      snap("Retomar")
      app.terminate()
      app.launch()
      app.tabBars.buttons["Diario"].tap()
      XCTAssertTrue(
        app.staticTexts.matching(
          NSPredicate(format: "label BEGINSWITH 'Parcial' AND label CONTAINS 'Capítulo cuatro'")
        ).firstMatch.waitForExistence(timeout: 5))
      app.tabBars.buttons["Hoy"].tap()
      app.buttons["Mi semana"].tap()
      app.swipeUp()
      app.buttons["Probar durante 7 días"].tap()
      XCTAssertTrue(app.buttons["Corregir duración"].waitForExistence(timeout: 5))
      snap("Prueba")
      app.navigationBars["Mi semana"].buttons["Cerrar"].tap()
      app.buttons["day-Bosque"].tap()
      XCTAssertTrue(
        app.descendants(matching: .any).matching(
          NSPredicate(format: "label CONTAINS 'Voy a leer 2 min'")
        ).firstMatch.waitForExistence(timeout: 5))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testProfiles() throws {
      let app = day18()
      app.tabBars.buttons["Ajustes"].tap()
      app.swipeUp()
      app.buttons["Cambiar perfil"].tap()
      let pin = "guardado-para-prueba"
      let key = app.secureTextFields["Clave para volver a este perfil"]
      key.tap()
      key.typeText(pin)
      let repeatKey = app.secureTextFields["Repite tu clave"]
      repeatKey.tap()
      repeatKey.typeText(pin)
      app.buttons["Abrir perfil 2"].tap()
      XCTAssertTrue(app.buttons["Crear mi rutina"].waitForExistence(timeout: 7))
      app.terminate()
      app.launch()
      XCTAssertTrue(app.buttons["Crear mi rutina"].waitForExistence(timeout: 6))
      XCTAssertFalse(app.buttons["day-Viaje"].exists)
      app.buttons["Cambiar perfil"].tap()
      let unlock = app.secureTextFields["Clave del otro perfil"]
      unlock.tap()
      unlock.typeText("incorrecta")
      app.buttons["Abrir perfil 1"].tap()
      XCTAssertTrue(app.staticTexts["La clave no coincide."].waitForExistence(timeout: 5))
      app.buttons["Cancelar"].tap()
      app.buttons["Cambiar perfil"].tap()
      unlock.tap()
      unlock.typeText(pin)
      app.buttons["Abrir perfil 1"].tap()
      XCTAssertTrue(app.buttons["day-Viaje"].waitForExistence(timeout: 7))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testTransferConsent() throws {
      let app = day18()
      app.tabBars.buttons["Ajustes"].tap()
      app.swipeUp()
      app.buttons["Copias y sincronización"].tap()
      let consent = app.switches["Autorizo transferir mis registros"].firstMatch
      XCTAssertTrue(consent.waitForExistence(timeout: 5))
      XCTAssertFalse(app.buttons["Crear copia cifrada"].exists)
      consent.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
      let key = app.secureTextFields["Clave de la copia"]
      let confirmation = app.secureTextFields["Repetir clave"]
      let save = app.buttons["Crear copia cifrada"]
      XCTAssertTrue(save.waitForExistence(timeout: 5))
      XCTAssertFalse(save.isEnabled)
      key.tap()
      key.typeText("frase-de-prueba")
      XCTAssertFalse(save.isEnabled)
      confirmation.tap()
      confirmation.typeText("frase-de-prueba")
      XCTAssertTrue(save.isEnabled)
      save.tap()
      let name = app.textFields["DOCPicker.filenameTextField"]
      XCTAssertTrue(name.waitForExistence(timeout: 8))
      let filename = try XCTUnwrap(name.value as? String)
      XCTAssertTrue(filename.hasPrefix("Ritual-"))
      let local = app.otherElements.matching(
        NSPredicate(format: "identifier CONTAINS 'com.apple.FileProvider.LocalStorage'")
      ).firstMatch
      guard local.exists else {
        throw XCTSkip("Select a local directory in the simulator before exporting.")
      }
      app.buttons.matching(NSPredicate(format: "label IN %@", ["Save", "Guardar"])).firstMatch.tap()
      XCTAssertTrue(app.buttons["Recibir versión nueva"].waitForExistence(timeout: 7))
      app.swipeUp()
      let unlink = app.buttons["Desvincular copias"]
      XCTAssertTrue(unlink.waitForExistence(timeout: 7))
      unlink.tap()
      app.alerts.buttons["Desvincular"].tap()
      XCTAssertTrue(unlink.waitForNonExistence(timeout: 5))
      app.navigationBars.buttons["Cerrar"].tap()
      app.buttons["Cambiar perfil"].tap()
      for label in ["Clave para volver a este perfil", "Repite tu clave"] {
        let field = app.secureTextFields[label]
        field.tap()
        field.typeText("prueba-perfil-uno")
      }
      app.buttons["Abrir perfil 2"].tap()
      let restore = app.buttons["Restaurar copia"]
      XCTAssertTrue(restore.waitForExistence(timeout: 7))
      restore.tap()
      consent.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
      key.tap()
      key.typeText("frase-de-prueba")
      app.buttons["Elegir copia para restaurar"].tap()
      let file = app.descendants(matching: .any).matching(
        NSPredicate(format: "label BEGINSWITH %@", filename)
      ).firstMatch
      let browse = app.tabBars.buttons.matching(
        NSPredicate(format: "label IN %@", ["Browse", "Explorar"])
      ).firstMatch
      if browse.waitForExistence(timeout: 3), !browse.isSelected { browse.tap() }
      let phone = app.descendants(matching: .any).matching(
        NSPredicate(format: "label IN %@", ["On My iPhone", "En mi iPhone"])
      ).firstMatch
      if !file.waitForExistence(timeout: 2), phone.exists { phone.tap() }
      XCTAssertTrue(file.waitForExistence(timeout: 8))
      file.tap()
      let choose = app.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "Abrir"]))
        .firstMatch
      if choose.waitForExistence(timeout: 1) { choose.tap() }
      let apply = app.alerts.buttons["Aplicar"]
      XCTAssertTrue(apply.waitForExistence(timeout: 8))
      apply.tap()
      XCTAssertTrue(app.buttons["day-Viaje"].waitForExistence(timeout: 6))
      app.tabBars.buttons["Ajustes"].tap()
      app.swipeUp()
      let erase = app.buttons["Borrar datos de este perfil"]
      if !erase.isHittable { app.swipeUp() }
      XCTAssertTrue(erase.waitForExistence(timeout: 3))
      erase.tap()
      app.alerts.buttons["Borrar"].tap()
      XCTAssertTrue(restore.waitForExistence(timeout: 7))
      app.buttons["Cambiar perfil"].tap()
      let first = app.secureTextFields["Clave del otro perfil"]
      first.tap()
      first.typeText("prueba-perfil-uno")
      app.buttons["Abrir perfil 1"].tap()
      XCTAssertTrue(app.buttons["day-Viaje"].waitForExistence(timeout: 6))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testAlarmDenied() throws {
      // A fresh disposable simulator keeps this decision out of the regular suite.
      try XCTSkipUnless(
        ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.contains("Ritual-Permisos-21")
          == true)
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-timer", "-guide"]
      app.launch()
      app.buttons["Listo, siguiente paso"].tap()
      let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
      let deny = system.alerts.buttons.matching(
        NSPredicate(format: "label IN %@", ["Don’t Allow", "Don't Allow", "No permitir"])
      ).firstMatch
      XCTAssertTrue(deny.waitForExistence(timeout: 6))
      deny.tap()
      XCTAssertTrue(app.staticTexts["Sin sonido programado"].waitForExistence(timeout: 6))
      XCTAssertFalse(app.staticTexts["Alarma programada"].exists)
      snap("Permiso")
      app.buttons["Finalizar pausa"].tap()
      XCTAssertTrue(app.staticTexts["Protector solar"].waitForExistence(timeout: 5))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testReturnFromAlarm() throws {
      // linkd rejects ad hoc simulator signatures. Use verify-ios-alarm.sh.
      try XCTSkipUnless(
        ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("Ritual-Alarma-")
          == true)
      try returnToReading(tapBody: false)
      try returnToSession("-alarm-focus", expected: "Se acabó el tiempo. ¿Cómo te fue?")
      try returnToSession("-alarm-pause", expected: "Hidratante")
    }
    @MainActor private func returnToSession(_ argument: String, expected: String) throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", argument]
      app.launch()
      continueAfterFailure = false
      try openAlertFromDiary(app, tapBody: false)
      XCTAssertTrue(app.staticTexts[expected].waitForExistence(timeout: 8))
      snap(expected)
    }
    @MainActor func testAlarmBody() throws { try returnToReading(tapBody: true, resumed: true) }
    @MainActor private func returnToReading(tapBody: Bool, resumed: Bool = false) throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = resumed ? ["-preview", "-alarm-route"] : ["-preview"]
      app.launch()
      continueAfterFailure = false
      if resumed {
        app.buttons["day-Costa"].tap()
        if app.buttons["Activar alarma"].exists { app.buttons["Activar alarma"].tap() }
      } else {
        app.buttons["Añadir rutina"].tap()
        app.buttons["Lectura"].tap()
        let title = app.textFields["Título del libro"]
        title.tap()
        title.typeText("Costa")
        app.buttons["Crear rutina"].tap()
        app.buttons["1 min"].tap()
        app.buttons["Iniciar lectura"].tap()
      }
      allowTimerSound(app)
      app.buttons["Volver al coach"].tap()
      app.navigationBars["Mi coach"].buttons["Cerrar"].tap()
      try openAlertFromDiary(app, tapBody: tapBody)
      XCTAssertTrue(app.textFields["Lo que entendí"].waitForExistence(timeout: 7))
      XCTAssertTrue(app.staticTexts["Costa"].exists)
      snap("Reflexión")
    }
    @MainActor private func openAlertFromDiary(_ app: XCUIApplication, tapBody: Bool) throws {
      app.tabBars.buttons["Diario"].tap()
      XCUIDevice.shared.press(.home)
      XCTAssertTrue(app.wait(for: .runningBackground, timeout: 6))
      let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
      let resume = system.descendants(matching: .any).matching(
        NSPredicate(format: "label CONTAINS 'Volver a Ritual'")
      ).firstMatch
      let available = resume.waitForExistence(timeout: 68)
      snap("Alarma")
      XCTAssertTrue(available)
      let button = system.buttons["Volver a Ritual"].firstMatch
      if tapBody {
        resume.tap()
      } else if button.exists && button.isHittable {
        button.tap()
      } else {
        // The compact island may expose only the full alert to XCTest.
        // On this iPhone 17 simulator the arrow is just left of the stop control.
        resume.coordinate(withNormalizedOffset: CGVector(dx: 0.73, dy: 0.5)).tap()
      }
      if !tapBody { XCTAssertTrue(resume.waitForNonExistence(timeout: 8)) }
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testShopping() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-guide"]
      app.launch()
      let entry = app.buttons["shopping-step"]
      XCTAssertTrue(entry.waitForExistence(timeout: 8))
      entry.tap()
      app.buttons["Aún no lo compro"].tap()
      snap("Producto")
      app.buttons["Solo guardar en mi lista"].tap()
      XCTAssertTrue(app.buttons["shopping-resolve"].waitForExistence(timeout: 5))
      app.buttons["Cerrar"].tap()
      XCTAssertTrue(app.staticTexts["Hidratante"].waitForExistence(timeout: 4))
      app.terminate()
      app.launchArguments = ["-preview"]
      app.launch()
      let pending = app.buttons["shopping-list"]
      XCTAssertTrue(pending.waitForExistence(timeout: 6))
      pending.tap()
      app.buttons["shopping-item"].tap()
      XCTAssertTrue(app.staticTexts["Aún no lo compro"].waitForExistence(timeout: 5))
      app.buttons["shopping-resolve"].tap()
      XCTAssertTrue(app.staticTexts["Lista al día"].waitForExistence(timeout: 5))
      app.buttons["Cerrar"].tap()
      XCTAssertTrue(pending.waitForNonExistence(timeout: 4))
    }

    @MainActor func testCatalogOnline() throws {
      try XCTSkipUnless(ProcessInfo.processInfo.environment["RITUAL_LIVE_SHOP"] == "1")
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview", "-guide"]
      app.launch()
      app.buttons["shopping-step"].tap()
      app.buttons["Guardar y buscar"].tap()
      XCTAssertTrue(app.staticTexts["Posibles coincidencias"].waitForExistence(timeout: 18))
      snap("Tienda")
      app.buttons["Activar avisos de Ritual"].tap()
      acceptAlarmPrompt()
      let notice = app.staticTexts.matching(
        NSPredicate(format: "label CONTAINS %@", "Aviso diario a las 11:00")
      ).firstMatch
      XCTAssertTrue(notice.waitForExistence(timeout: 6))
      app.terminate()
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["shopping-list"].tap()
      app.buttons["shopping-item"].tap()
      XCTAssertTrue(app.staticTexts["Posibles coincidencias"].waitForExistence(timeout: 5))
      app.buttons["shopping-resolve"].tap()
      XCTAssertTrue(app.staticTexts["Lista al día"].waitForExistence(timeout: 4))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testChat() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["chat-open"].tap()
      XCTAssertTrue(app.staticTexts["¿En qué te ayudo?"].waitForExistence(timeout: 5))
      snap("Chat")
      app.buttons["Agua"].tap()
      let confirm = app.buttons["chat-confirm"]
      XCTAssertTrue(confirm.waitForExistence(timeout: 5))
      let input = app.textFields["chat-input"]
      input.tap()
      input.typeText("Mejor cada 90 minutos de 9 a 15")
      app.buttons["Enviar"].tap()
      let times = app.staticTexts["chat-times"].firstMatch
      XCTAssertTrue(times.waitForExistence(timeout: 5))
      XCTAssertTrue(times.label.contains("10:30"))
      snap("Horario")
      confirm.tap()
      acceptAlarmPrompt()
      XCTAssertTrue(app.buttons["Ver o editar hábito"].waitForExistence(timeout: 6))
      app.buttons["¿Ya tomé agua?"].tap()
      app.buttons["Registrar ahora"].tap()
      XCTAssertTrue(
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1 de 5 hoy'")).firstMatch
          .waitForExistence(timeout: 5))
      app.terminate()
      app.launch()
      app.buttons["Mi coach"].tap()
      app.buttons["coach-chat-open"].tap()
      let last = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1 de 5 hoy'"))
        .firstMatch
      XCTAssertTrue(last.waitForExistence(timeout: 5))
      app.buttons["¿Ya tomé agua?"].tap()
      XCTAssertTrue(
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Último registro'")).firstMatch
          .waitForExistence(timeout: 5))
      snap("Registro")
      app.buttons["Opciones del chat"].tap()
      app.buttons["Borrar conversación"].tap()
      app.buttons["Borrar chat"].tap()
      XCTAssertTrue(app.staticTexts["¿En qué te ayudo?"].waitForExistence(timeout: 5))
      app.buttons["¿Ya tomé agua?"].tap()
      XCTAssertTrue(
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS '1 de 5 registros'"))
          .firstMatch.waitForExistence(timeout: 5))
    }
  }
#endif

#if targetEnvironment(simulator)
  extension Journey {
    @MainActor func testRecallChat() throws {
      let app = XCUIApplication()
      app.launchEnvironment["TEST_PROFILE"] = UUID().uuidString
      app.launchArguments = ["-preview"]
      app.launch()
      app.buttons["chat-open"].tap()
      let field = app.textFields["chat-input"]
      field.tap()
      field.typeText("Recuerda que leo el libro Senderos de cobre")
      app.buttons["Enviar"].tap()
      XCTAssertTrue(
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'guardé en el chat'"))
          .firstMatch.waitForExistence(timeout: 5))
      app.buttons["Estirarme"].tap()
      XCTAssertTrue(app.buttons["chat-confirm"].waitForExistence(timeout: 5))
      app.terminate()
      app.launch()
      app.buttons["chat-open"].tap()
      field.tap()
      field.typeText("Como se llama el libro que te comente?")
      app.buttons["Enviar"].tap()
      XCTAssertTrue(
        app.staticTexts.matching(
          NSPredicate(format: "label CONTAINS 'me dijiste' AND label CONTAINS 'Senderos de cobre'")
        ).firstMatch.waitForExistence(timeout: 5))
      snap("Memoria")
    }
  }
#endif
