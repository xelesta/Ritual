import SwiftUI

struct RitualMotion {
  let reduced: Bool
  var touch: Animation { .easeOut(duration: reduced ? 0.08 : 0.13) }
  var change: Animation {
    reduced ? .easeOut(duration: 0.12) : .timingCurve(0.2, 0, 0, 1, duration: 0.32)
  }
  var slide: AnyTransition {
    reduced
      ? .opacity
      : .asymmetric(
        insertion: .offset(y: 14).combined(with: .opacity),
        removal: .offset(y: -9).combined(with: .opacity))
  }
}

struct Touch: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduced
  var size = 0.975
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(!reduced && configuration.isPressed ? size : 1)
      .opacity(configuration.isPressed ? 0.76 : 1)
      .animation(
        configuration.isPressed
          ? RitualMotion(reduced: reduced).touch : RitualMotion(reduced: reduced).change,
        value: configuration.isPressed)
  }
}

private struct Chapter<Key: Hashable>: ViewModifier {
  let key: Key
  @Environment(\.accessibilityReduceMotion) private var reduced
  func body(content: Content) -> some View {
    let motion = RitualMotion(reduced: reduced)
    ZStack(alignment: .topLeading) {
      content.id(key).transition(motion.slide)
    }.animation(motion.change, value: key)
  }
}

extension View {
  func chapter<Key: Hashable>(_ key: Key) -> some View { modifier(Chapter(key: key)) }
}

struct TimeDial: View {
  let start: Date
  let end: Date
  let symbol: String
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var entrance: Date? = Date()
  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { frame in
      let fraction = min(
        1, max(0, end.timeIntervalSince(frame.date) / max(1, end.timeIntervalSince(start))))
      ZStack {
        Circle().fill(
          .radialGradient(
            colors: [apricot.opacity(0.32), .clear], center: .center, startRadius: 0, endRadius: 110
          ))
        Circle().stroke(coral.opacity(0.12), lineWidth: 6)
        if let entrance, !reduced {
          TimelineView(.animation(minimumInterval: 1.0 / 60)) { instant in
            let progress = max(0, min(1, instant.date.timeIntervalSince(entrance) / 0.52))
            arc(fraction * (1 - pow(1 - progress, 3)))
          }
        } else {
          arc(fraction).animation(reduced ? nil : .linear(duration: 1), value: fraction)
        }
        VStack(spacing: 6) {
          Image(systemName: symbol).font(.title2).foregroundStyle(coral)
          Text(timerInterval: start...end, countsDown: true).monospacedDigit()
            .font(.system(.largeTitle, design: .rounded, weight: .semibold)).minimumScaleFactor(
              0.65
            )
            .lineLimit(1).multilineTextAlignment(.center).frame(maxWidth: 158)
        }
      }.frame(width: 190, height: 190)
    }.task(id: end) {
      guard !reduced else {
        entrance = nil
        return
      }
      entrance = Date()
      defer { entrance = nil }
      try? await Task.sleep(for: .milliseconds(530))
    }
  }
  private func arc(_ fraction: Double) -> some View {
    Circle().trim(from: 0, to: fraction)
      .stroke(
        AngularGradient(colors: [apricot, coral, .pink, apricot], center: .center),
        style: StrokeStyle(lineWidth: 6, lineCap: .round)
      )
      .rotationEffect(.degrees(-90))
  }
}
