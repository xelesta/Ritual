import SwiftUI

let coral = Color(red: 0.79, green: 0.29, blue: 0.13)
let ink = Color(red: 0.13, green: 0.105, blue: 0.10)
let apricot = Color(red: 1, green: 0.77, blue: 0.59)
struct Atmosphere: View {
  @Environment(\.colorScheme) var scheme
  var body: some View {
    let dark = scheme == .dark
    ZStack {
      (dark ? Color(red: 0.11, green: 0.085, blue: 0.12) : Color(red: 1, green: 0.98, blue: 0.94))
      RadialGradient(
        colors: [apricot.opacity(dark ? 0.17 : 0.7), .clear], center: .trailing, startRadius: 0,
        endRadius: 360)
      RadialGradient(
        colors: [Color.pink.opacity(dark ? 0.13 : 0.18), .clear], center: .bottomLeading,
        startRadius: 0, endRadius: 450)
      RadialGradient(
        colors: [Color.purple.opacity(0.1), .clear], center: .topLeading, startRadius: 0,
        endRadius: 250)
    }.ignoresSafeArea()
  }
}
struct Primary: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity).padding(
      .vertical, 17
    ).background(ink.gradient, in: Capsule()).opacity(
      !enabled ? 0.52 : configuration.isPressed ? 0.82 : 1
    )
    .scaleEffect(!reduced && configuration.isPressed ? 0.97 : 1)
    .shadow(color: ink.opacity(configuration.isPressed || !enabled ? 0 : 0.12), radius: 8, y: 4)
    .animation(
      configuration.isPressed
        ? RitualMotion(reduced: reduced).touch : RitualMotion(reduced: reduced).change,
      value: configuration.isPressed
    )
    .animation(RitualMotion(reduced: reduced).touch, value: enabled)
  }
}
extension View {
  func panel() -> some View {
    self.padding(18).background(.ultraThinMaterial, in: .rect(cornerRadius: 28)).overlay(
      RoundedRectangle(cornerRadius: 28).stroke(.white.opacity(0.4)))
  }
  func heading() -> some View {
    self.font(.system(.largeTitle, design: .default, weight: .semibold)).tracking(-1.4)
  }
  func eyebrow() -> some View { self.font(.caption.weight(.semibold)).tracking(1.2) }
}
struct Ring: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  let progress: Double
  var body: some View {
    ZStack {
      Circle().stroke(.white.opacity(0.6), lineWidth: 8)
      Circle().trim(from: 0, to: progress).stroke(
        AngularGradient(colors: [.orange, coral, .pink, .orange], center: .center),
        style: StrokeStyle(lineWidth: 8, lineCap: .round)
      ).rotationEffect(.degrees(-90))
      Text(progress, format: .percent.precision(.fractionLength(0))).font(.title3.bold())
        .monospacedDigit()
    }.frame(width: 84, height: 84).animation(
      reduced ? nil : RitualMotion(reduced: reduced).change, value: progress)
  }
}
struct Metric: View {
  let icon: String, title: String, value: String
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label(title, systemImage: icon).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
      Text(value).font(.title2.bold()).minimumScaleFactor(0.75)
    }.frame(maxWidth: .infinity, alignment: .leading).panel()
  }
}
struct Art: View {
  var body: some View {
    GeometryReader { geo in
      Image("Dawn").resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height)
        .clipped().accessibilityHidden(true)
    }
  }
}

extension GuideStyle {
  var title: String {
    switch self {
    case .masculine: return "Masculina"
    case .feminine: return "Femenina"
    case .personal: return "Mi avatar"
    case .neutral: return "Sin rostro"
    }
  }
}
struct GuideArt: View {
  @Environment(Store.self) private var store
  let style: GuideStyle
  var body: some View {
    ZStack {
      LinearGradient(
        colors: [Color(red: 1, green: 0.98, blue: 0.91), Color(red: 1, green: 0.88, blue: 0.82)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
      if style == .personal, let portrait = store.portrait {
        Image(uiImage: portrait).resizable().scaledToFit().padding(.vertical, 8)
      } else if style == .neutral || style == .personal {
        Art()
      } else {
        Image(style == .masculine ? "CareMan" : "Care").resizable().scaledToFit().padding(
          .vertical, 8)
      }
    }.accessibilityHidden(true)
  }
}

struct StyleChoices: View {
  @Environment(Store.self) private var store
  @Binding var selection: GuideStyle?
  @Environment(\.dynamicTypeSize) private var size
  var body: some View {
    let layout =
      size.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 8))
    layout {
      ForEach(GuideStyle.allCases.filter { $0 != .personal || store.portrait != nil }, id: \.self) {
        style in
        let selected = style == selection
        Button {
          selection = style
        } label: {
          VStack(spacing: 7) {
            GuideArt(style: style).frame(height: 94).clipShape(.rect(cornerRadius: 18))
              .overlay {
                RoundedRectangle(cornerRadius: 18).stroke(selected ? coral : .clear, lineWidth: 2)
              }
              .overlay(alignment: .topTrailing) {
                if selected {
                  Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, coral).padding(
                    5)
                }
              }
            Text(style.title).font(.footnote.weight(selected ? .bold : .regular))
              .minimumScaleFactor(0.8)
          }.frame(maxWidth: .infinity)
        }.buttonStyle(.plain).accessibilityLabel(style.title).accessibilityAddTraits(
          selected ? .isSelected : [])
      }
    }.sensoryFeedback(.selection, trigger: selection)
  }
}
