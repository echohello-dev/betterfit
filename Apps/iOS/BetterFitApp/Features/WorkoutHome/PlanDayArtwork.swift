import SwiftUI

struct PlanDayArtwork: View {
    let weekday: Int
    let onYellow: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    var body: some View {
        let style = Self.styles[weekday - 1]
        let tint = Color(hue: style.hue, saturation: 0.58, brightness: 0.98)
        let strength = onYellow ? 0.25 : colorScheme == .dark ? 0.64 : 0.40

        ZStack {
            LinearGradient(
                colors: [.clear, tint.opacity(strength * 0.13), tint.opacity(strength * 0.43)],
                startPoint: .leading,
                endPoint: .topTrailing
            )

            Canvas { context, size in
                let path = Self.pattern(for: style, in: size)
                if style.motif == .dots {
                    context.fill(path, with: .color(tint.opacity(strength)))
                } else {
                    context.stroke(path, with: .color(tint.opacity(strength)), lineWidth: 1.25)
                }
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.32),
                        .init(color: .black, location: 0.85)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            }
        }
        .clipped()
        .opacity(reduceMotion || revealed ? 1 : 0)
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.55)) {
                revealed = true
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    // MARK: - Weekday patterns

    private enum Motif {
        case rings, waves, diagonals, grid, dots
    }

    private struct Style {
        let motif: Motif
        let hue: Double
        var spacing: CGFloat = 12
        var mirrored = false
    }

    // Calendar weekday order begins on Sunday.
    private static let styles: [Style] = [
        .init(motif: .waves, hue: 0.88, spacing: 15, mirrored: true),
        .init(motif: .rings, hue: 0.72),
        .init(motif: .diagonals, hue: 0.60, spacing: 14),
        .init(motif: .waves, hue: 0.77),
        .init(motif: .grid, hue: 0.65, spacing: 16),
        .init(motif: .rings, hue: 0.56, spacing: 15, mirrored: true),
        .init(motif: .dots, hue: 0.02, spacing: 14)
    ]

    private static func pattern(for style: Style, in size: CGSize) -> Path {
        let step = style.spacing
        let direction: CGFloat = style.mirrored ? -1 : 1
        return Path { path in
            switch style.motif {
            case .rings:
                let centre = CGPoint(
                    x: size.width * 0.94,
                    y: size.height * (style.mirrored ? 1.12 : -0.15)
                )
                for radius in stride(from: step, to: size.width + size.height, by: step) {
                    path.addEllipse(in: CGRect(
                        x: centre.x - radius * 1.4, y: centre.y - radius,
                        width: radius * 2.8, height: radius * 2
                    ))
                }
            case .waves:
                for row in stride(from: -step * 4, to: size.height + step * 4, by: step) {
                    path.move(to: CGPoint(x: -step, y: row))
                    path.addCurve(
                        to: CGPoint(x: size.width + step, y: row),
                        control1: CGPoint(x: size.width * 0.46, y: row + step * 5 * direction),
                        control2: CGPoint(x: size.width * 0.72, y: row - step * 5 * direction)
                    )
                }
            case .diagonals, .grid:
                for column in stride(from: -size.height, to: size.width + size.height, by: step) {
                    path.move(to: CGPoint(x: column, y: 0))
                    path.addLine(to: CGPoint(x: column + size.height * 0.78, y: size.height))
                    if style.motif == .grid {
                        path.move(to: CGPoint(x: column, y: 0))
                        path.addLine(to: CGPoint(x: column - size.height * 0.78, y: size.height))
                    }
                }
            case .dots:
                for row in stride(from: step / 2, to: size.height, by: step) {
                    for column in stride(from: step / 2, to: size.width, by: step) {
                        let radius = column / max(1, size.width) * 1.5 + 0.75
                        path.addEllipse(in: CGRect(
                            x: column - radius, y: row - radius, width: radius * 2, height: radius * 2
                        ))
                    }
                }
            }
        }
    }
}
