import CoreLocation
import SwiftUI
import UserNotifications

struct HomePoint: Codable {
  let latitude: Double
  let longitude: Double
}
@MainActor final class HomeLocator: NSObject, CLLocationManagerDelegate, ObservableObject {
  private let manager = CLLocationManager()
  @Published var message = ""
  @Published var busy = false
  private var save: ((HomePoint) -> Bool)?
  func locate(save: @escaping (HomePoint) -> Bool) {
    self.save = save
    busy = true
    message = "Localizando…"
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    manager.delegate = self
    request()
  }
  private func request() {
    switch manager.authorizationStatus {
    case .notDetermined: manager.requestWhenInUseAuthorization()
    case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
    default:
      busy = false
      message = "Revisa el permiso de ubicación en Configuración."
    }
  }
  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    Task { @MainActor in
      if self.busy && self.manager.authorizationStatus != .notDetermined { self.request() }
    }
  }
  nonisolated func locationManager(
    _ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]
  ) {
    Task { @MainActor in
      guard self.busy else { return }
      self.busy = false
      guard let loc = locations.last, (0...150).contains(loc.horizontalAccuracy),
        abs(loc.timestamp.timeIntervalSinceNow) < 90
      else {
        self.message = "Falta precisión. Activa la ubicación precisa y vuelve a intentar."
        return
      }
      let point = HomePoint(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
      self.message =
        self.save?(point) == true ? "Casa guardada en este iPhone." : "No se pudo guardar."
    }
  }
  nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    Task { @MainActor in
      self.busy = false
      self.message = "No pude obtener tu ubicación. Vuelve a intentar."
    }
  }
}
struct ArrivalSettings: View {
  let store: Store
  @StateObject private var locator = HomeLocator()
  @State private var confirm = false
  var body: some View {
    Section("Al llegar a casa") {
      Text(
        "Desde casa guarda tu ubicación una vez. iOS puede avisarte al volver a un radio de 200 m si eliges esta opción en un aviso. El punto queda cifrado en el iPhone y se excluye de la exportación."
      ).font(.footnote)
      if store.homePoint != nil {
        Button("Borrar ubicación y aviso de llegada", role: .destructive) {
          if store.saveHome(nil) { locator.message = "Ubicación eliminada." }
        }
      } else {
        Button("Guardar ubicación actual como casa") { confirm = true }.disabled(locator.busy)
      }
      if !locator.message.isEmpty { Text(locator.message).font(.footnote) }
    }.alert("¿Estás en casa?", isPresented: $confirm) {
      Button("Guardar aquí") { locator.locate { store.saveHome($0) } }
      Button("Cancelar", role: .cancel) {}
    }
  }
}
extension Store {
  func saveHome(_ point: HomePoint?) -> Bool {
    guard let db, var j = journal else { return false }
    do {
      if let point {
        try db.put("home-point", JSONEncoder().encode(point))
      } else {
        j.arrivalSession = nil
      }
      try db.save(j, remove: point == nil ? "home-point" : nil)
      journal = j
      homePoint = point
      sync()
      return true
    } catch {
      db.db.rollback()
      self.error = "No se guardó el cambio de ubicación."
      return false
    }
  }
  func remindOnArrival(_ id: String) async {
    guard let point = homePoint, let j = journal, j.alerts,
      j.rows.contains(where: { $0.id == id && $0.active(Date()) })
    else {
      error = "Configura tu casa en Ajustes y comprueba que esta sesión siga activa."
      return
    }
    let auth = CLLocationManager().authorizationStatus
    guard auth == .authorizedAlways || auth == .authorizedWhenInUse else {
      error = "Autoriza la ubicación en Configuración para usar este aviso."
      return
    }
    let region = CLCircularRegion(
      center: .init(latitude: point.latitude, longitude: point.longitude), radius: 200,
      identifier: "ritual")
    region.notifyOnEntry = true
    region.notifyOnExit = false
    let content = UNMutableNotificationContent()
    content.title = "Ritual"
    content.body = "¿Quieres revisar tu próximo paso?"
    content.sound = .default
    content.userInfo = ["key": id, "arrival": true]
    let key = "arrival-" + id
    do {
      try await alerts.center.add(
        UNNotificationRequest(
          identifier: key, content: content,
          trigger: UNLocationNotificationTrigger(region: region, repeats: false)))
      guard var live = journal, homePoint != nil, live.alerts,
        live.rows.contains(where: { $0.id == id && $0.active(Date()) })
      else {
        alerts.center.removePendingNotificationRequests(withIdentifiers: [key])
        return
      }
      live.arrivalSession = id
      if commit(live) {
        route = nil
        tab = 0
      } else {
        alerts.center.removePendingNotificationRequests(withIdentifiers: [key])
      }
    } catch { self.error = "iOS no pudo programar la llegada. Conservamos tus avisos por hora." }
  }
}
