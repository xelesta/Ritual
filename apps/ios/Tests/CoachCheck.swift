// Run on macOS with Apple Intelligence enabled. Only synthetic prompts, no user data.
import Foundation

@main struct CoachCheck {
  static func main() async throws {
    precondition(!LocalCoach.safe("Tira todo lo que no uses"))
    precondition(!LocalCoach.safe("Ajusta la dosis de medicamento"))
    precondition(LocalCoach.safe("Abre una página del libro"))
    for title in ["Leer más libros", "Aprender inglés", "Ordenar mi escritorio"] {
      let example = await StepLibrary.match(title, easy: true, previous: "")
      print("Biblioteca", title, example ?? "Sin coincidencia")
    }
    if let issue = LocalCoach.issue {
      print("IA sin verificar", issue)
      throw Problem.unavailable
    }
    let q = try await LocalCoach.askAbout(
      "El protagonista aprendió a orientarse observando las estrellas durante su viaje por el desierto."
    )
    precondition(q.hasSuffix("?"))
    print("Lectura", q)
    for title in ["Leer más libros", "Ordenar mi escritorio", "Estudiar inglés"] {
      let reply = try await LocalCoach.propose(
        goal: title, obstacle: "Me distraigo", energy: 2, minutes: 2, wins: 0, previous: "")
      print(title, reply.action, reply.reason)
    }
    do {
      _ = try await LocalCoach.propose(
        goal: "Cambiar la dosis de medicamento", obstacle: "Se me olvida", energy: 0, minutes: 1,
        wins: 0, previous: "")
      fatalError("Expected to decline clinical change")
    } catch Problem.invalid { print("OK · cambio clínico rechazado") }
  }
}
