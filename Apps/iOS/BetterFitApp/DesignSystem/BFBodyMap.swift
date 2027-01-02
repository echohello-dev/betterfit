@preconcurrency import BetterFit
import SwiftUI

// MARK: - Recovery Body Map

/// Sculpted front/back anatomy whose muscle groups map directly to `BodyRegion`.
/// Each region stays independent so it can be recolored, highlighted, or tapped.
struct RecoveryBodyMap: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let regions: [BodyRegion: RecoveryStatus]
    var showsBack = true
    /// Region to emphasise with a gentle breathing pulse (e.g. the one being edited).
    var highlightedRegion: BodyRegion?
    /// When set, muscle groups become directly tappable.
    var onSelectRegion: ((BodyRegion) -> Void)?

    @State private var selectedRegion: BodyRegion?

    var body: some View {
        HStack(spacing: showsBack ? 10 : 0) {
            figure(.front)

            if showsBack {
                figure(.back)
            }
        }
        .aspectRatio(showsBack ? 0.82 : 0.38, contentMode: .fit)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: regions)
        .sensoryFeedback(.selection, trigger: selectedRegion)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Muscle recovery body map")
        .accessibilityValue(accessibilitySummary)
        .accessibilityActions {
            if onSelectRegion != nil {
                ForEach(AnatomyLibrary.trackedRegions, id: \.self) { region in
                    Button("Adjust \(region.bfLabel)") { select(region) }
                }
            }
        }
    }

    private func figure(_ side: BodySide) -> some View {
        AnatomicalFigure(
            side: side,
            regions: regions,
            highlightedRegion: highlightedRegion ?? selectedRegion,
            onSelectRegion: onSelectRegion == nil ? nil : select
        )
    }

    private func select(_ region: BodyRegion) {
        selectedRegion = region
        onSelectRegion?(region)
    }

    private var accessibilitySummary: String {
        AnatomyLibrary.trackedRegions
            .map { region in
                let status = regions[region] ?? .recovered
                return "\(region.bfLabel) \(status.bfLabel)"
            }
            .joined(separator: ", ")
    }
}

/// Compact use of the same addressable anatomy used by the full recovery view.
struct BodyMapCompanion: View {
    @Environment(\.colorScheme) private var colorScheme

    let regions: [BodyRegion: RecoveryStatus]
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            Circle()
                .fill(BFColors.surfaceRaised(for: colorScheme))

            RecoveryBodyMap(regions: regions, showsBack: false)
                .frame(width: size * 0.36, height: size * 0.80)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Anatomical Figure

private struct AnatomicalFigure: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let side: BodySide
    let regions: [BodyRegion: RecoveryStatus]
    let highlightedRegion: BodyRegion?
    let onSelectRegion: ((BodyRegion) -> Void)?

    @State private var isBreathing = false

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.height / AnatomyLibrary.canvas.height
            let showsDetail = proxy.size.height >= 90

            ZStack {
                silhouette(scale: scale)

                ForEach(AnatomyLibrary.regions(for: side), id: \.self) { region in
                    regionLayer(region, scale: scale, showsDetail: showsDetail)
                }

                if showsDetail {
                    AnatomyLineworkShape(side: side)
                        .stroke(lineworkColor, style: StrokeStyle(lineWidth: 0.7 * scale, lineCap: .round))
                        .allowsHitTesting(false)
                }
            }
        }
        .aspectRatio(0.42, contentMode: .fit)
        .onAppear { startBreathing() }
        .onChange(of: reduceMotion) { startBreathing() }
    }

    // MARK: - Layers

    private func silhouette(scale: CGFloat) -> some View {
        let shape = AnatomySilhouetteShape()
        return shape
            .fill(
                LinearGradient(
                    colors: [baseColor, baseColor.opacity(0.6)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay { shape.stroke(baseColor, lineWidth: 0.8 * scale) }
    }

    private func regionLayer(_ region: BodyRegion, scale: CGFloat, showsDetail: Bool) -> some View {
        let status = regions[region] ?? .recovered
        return AnatomyRegionLayer(
            region: region,
            side: side,
            color: status.bfColor(for: colorScheme),
            scheme: colorScheme,
            scale: scale,
            showsDetail: showsDetail,
            isHighlighted: highlightedRegion == region,
            isBreathing: isBreathing
        )
        .contentShape(AnatomyRegionShape(region: region, side: side))
        .onTapGesture { onSelectRegion?(region) }
        .allowsHitTesting(onSelectRegion != nil)
    }

    private func startBreathing() {
        guard !reduceMotion else {
            isBreathing = false
            return
        }
        withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
            isBreathing = true
        }
    }

    // MARK: - Palette

    private var baseColor: Color {
        colorScheme.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }

    private var lineworkColor: Color {
        colorScheme.isDark ? Color.black.opacity(0.42) : Color.black.opacity(0.22)
    }
}

// MARK: - Region Layer

/// One muscle group, sculpted with an inner highlight/shadow emboss so each
/// muscle belly reads as a rounded form rather than a flat patch.
private struct AnatomyRegionLayer: View {
    let region: BodyRegion
    let side: BodySide
    let color: Color
    let scheme: ColorScheme
    let scale: CGFloat
    let showsDetail: Bool
    let isHighlighted: Bool
    let isBreathing: Bool

    var body: some View {
        let shape = AnatomyRegionShape(region: region, side: side)
        let pulsing = isHighlighted && isBreathing

        shape
            .fill(
                LinearGradient(
                    colors: [color.opacity(0.98), color.opacity(0.74)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                if showsDetail {
                    sculpting(shape)
                }
            }
            .overlay {
                shape.stroke(Color.black.opacity(scheme.isDark ? 0.45 : 0.25), lineWidth: 0.5 * scale)
            }
            .overlay {
                if isHighlighted {
                    shape
                        .stroke(BFColors.textPrimary(for: scheme), lineWidth: 1.2 * scale)
                        .shadow(color: color.opacity(0.9), radius: (pulsing ? 7 : 3) * scale)
                }
            }
            .scaleEffect(pulsing ? 1.018 : 1, anchor: shape.anchor)
    }

    private func sculpting(_ shape: AnatomyRegionShape) -> some View {
        let offset = 1.1 * scale
        return ZStack {
            // Light from the upper left: rim highlight inside the top-left edges.
            shape
                .stroke(Color.white.opacity(scheme.isDark ? 0.32 : 0.5), lineWidth: 2.2 * scale)
                .offset(x: offset, y: offset)
                .blur(radius: 1.1 * scale)
            // Core shadow inside the lower-right edges gives each belly its volume.
            shape
                .stroke(Color.black.opacity(scheme.isDark ? 0.55 : 0.32), lineWidth: 3 * scale)
                .offset(x: -offset, y: -offset * 1.4)
                .blur(radius: 1.6 * scale)
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}

// MARK: - Shapes

private enum BodySide {
    case front
    case back
}

private struct AnatomySilhouetteShape: Shape {
    func path(in rect: CGRect) -> Path {
        AnatomyLibrary.silhouette.applying(AnatomyLibrary.transform(into: rect))
    }
}

private struct AnatomyRegionShape: Shape {
    let region: BodyRegion
    let side: BodySide

    var anchor: UnitPoint {
        let bounds = AnatomyLibrary.path(for: region, side: side).boundingRect
        guard !bounds.isEmpty else { return .center }
        return UnitPoint(
            x: bounds.midX / AnatomyLibrary.canvas.width,
            y: bounds.midY / AnatomyLibrary.canvas.height
        )
    }

    func path(in rect: CGRect) -> Path {
        AnatomyLibrary.path(for: region, side: side).applying(AnatomyLibrary.transform(into: rect))
    }
}

private struct AnatomyLineworkShape: Shape {
    let side: BodySide

    func path(in rect: CGRect) -> Path {
        let linework = side == .front ? AnatomyLibrary.frontLinework : AnatomyLibrary.backLinework
        return linework.applying(AnatomyLibrary.transform(into: rect))
    }
}

// MARK: - Outline Geometry

/// A left-half outline in a 100 × 220 canvas. Segments are
/// `[x, y]` (line), `[x, y, cx, cy]` (quad) or `[x, y, c1x, c1y, c2x, c2y]` (cubic).
private struct AnatomyOutline {
    let start: CGPoint
    let segments: [[CGFloat]]
    var closed = true

    init(_ startX: CGFloat, _ startY: CGFloat, _ segments: [[CGFloat]], closed: Bool = true) {
        self.start = CGPoint(x: startX, y: startY)
        self.segments = segments
        self.closed = closed
    }

    /// The outline plus its mirror image across the body's midline.
    var bilateralPath: Path {
        var path = Path()
        path.addPath(halfPath)
        path.addPath(halfPath.applying(AnatomyLibrary.mirror))
        return path
    }

    var halfPath: Path {
        var path = Path()
        path.move(to: start)
        for segment in segments {
            Self.append(segment, to: &path)
        }
        if closed {
            path.closeSubpath()
        }
        return path
    }

    /// One continuous closed outline: the left half forwards, then the mirrored
    /// half in reverse, so the midline has no seam.
    var symmetricPath: Path {
        let width = AnatomyLibrary.canvas.width
        var path = Path()
        path.move(to: start)
        var ends = [start]
        for segment in segments {
            Self.append(segment, to: &path)
            ends.append(CGPoint(x: segment[0], y: segment[1]))
        }
        for index in segments.indices.reversed() {
            let segment = segments[index]
            let previous = ends[index]
            var reversed: [CGFloat] = [width - previous.x, previous.y]
            if segment.count == 6 {
                reversed += [width - segment[4], segment[5], width - segment[2], segment[3]]
            } else if segment.count == 4 {
                reversed += [width - segment[2], segment[3]]
            }
            Self.append(reversed, to: &path)
        }
        path.closeSubpath()
        return path
    }

    private static func append(_ segment: [CGFloat], to path: inout Path) {
        let end = CGPoint(x: segment[0], y: segment[1])
        switch segment.count {
        case 6:
            path.addCurve(
                to: end,
                control1: CGPoint(x: segment[2], y: segment[3]),
                control2: CGPoint(x: segment[4], y: segment[5])
            )
        case 4:
            path.addQuadCurve(to: end, control: CGPoint(x: segment[2], y: segment[3]))
        default:
            path.addLine(to: end)
        }
    }
}

private struct AnatomyMuscle {
    let region: BodyRegion
    let outline: AnatomyOutline
}

// MARK: - Anatomy Library

private enum AnatomyLibrary {
    static let canvas = CGSize(width: 100, height: 220)
    static let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: canvas.width, ty: 0)
    static let trackedRegions = BodyRegion.allCases.filter { $0 != .other }

    static func transform(into rect: CGRect) -> CGAffineTransform {
        CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / canvas.width, y: rect.height / canvas.height)
    }

    static func regions(for side: BodySide) -> [BodyRegion] {
        side == .front
            ? [.back, .core, .chest, .legs, .arms, .shoulders]
            : [.core, .back, .legs, .arms, .shoulders]
    }

    static func path(for region: BodyRegion, side: BodySide) -> Path {
        (side == .front ? frontPaths : backPaths)[region] ?? Path()
    }

    static let silhouette = silhouetteOutline.symmetricPath
    static let frontPaths = combine(frontMuscles)
    static let backPaths = combine(backMuscles)

    private static func combine(_ muscles: [AnatomyMuscle]) -> [BodyRegion: Path] {
        muscles.reduce(into: [:]) { paths, muscle in
            var path = paths[muscle.region] ?? Path()
            path.addPath(muscle.outline.bilateralPath)
            paths[muscle.region] = path
        }
    }

    private static func linework(_ outlines: [AnatomyOutline]) -> Path {
        outlines.reduce(into: Path()) { path, outline in
            path.addPath(outline.bilateralPath)
        }
    }
}

// MARK: - Silhouette Data

private extension AnatomyLibrary {
    /// Crown → ear → jaw → neck → trapezius → deltoid → arm → hand → torso → leg → foot → crotch.
    static let silhouetteOutline = AnatomyOutline(50, 2, [
        [41.8, 11, 44.8, 2, 41.9, 5.5], [41.6, 14, 41.7, 12, 41.6, 13],
        [42.2, 20.5, 40.2, 14.5, 40.6, 20], [46.2, 27, 43, 23.8, 44.6, 26],
        [45.6, 32, 46.4, 29, 45.9, 30.8], [35.5, 37.2, 43.2, 34.6, 39.2, 35.6],
        [25.6, 45, 30, 38, 26, 40.8], [23.8, 63, 24.8, 50.5, 23.5, 57],
        [23.4, 81, 24.1, 69, 23.3, 75], [20.3, 105, 23.2, 89, 21.6, 98],
        [19.8, 110, 20.1, 107, 19.9, 108.5], [18.6, 123.5, 18.6, 114, 17.9, 119.5],
        [23.2, 126, 19.3, 127.2, 21.8, 127.6], [24.2, 112, 24.6, 122, 24.7, 116],
        [27.8, 86, 25, 104, 28, 94], [29.6, 64, 27.7, 78, 29.9, 70],
        [31.8, 50, 29.4, 58, 30.4, 53], [33.8, 70, 33.3, 56, 34.3, 63],
        [35.6, 90, 33.2, 78, 34.6, 85], [33.4, 104, 36.2, 95, 33.8, 99],
        [32.6, 135, 32.4, 112, 31.6, 124], [35.6, 156, 33.6, 145, 35.6, 150],
        [34.6, 176, 35.4, 162, 33.2, 169], [38.6, 204, 36.2, 188, 38.4, 197],
        [35.2, 212.5, 38.2, 207.5, 35.6, 209.5], [43.2, 215, 34.6, 216, 40.5, 216.2],
        [44, 204, 44.6, 212.5, 44.2, 208], [46.6, 176, 43.8, 195, 47, 185],
        [46.2, 156, 46.2, 168, 45.6, 161], [48.6, 118, 46.6, 145, 48.2, 130],
        [50, 112, 48.9, 115, 49.5, 113]
    ])

    static let deltoid = AnatomyOutline(36.4, 38.6, [
        [26.4, 46, 30, 37.6, 26.6, 40.6], [28.6, 60, 25.9, 51, 26.9, 56],
        [33.2, 48, 30.6, 55, 32.2, 51], [36.4, 38.6, 35, 45, 36.9, 41]
    ])

    static let forearm = AnatomyOutline(23.9, 82.5, [
        [21, 104, 23.6, 90, 22, 98], [24, 106, 22, 106.5, 23.2, 106.5],
        [27.2, 86, 25, 98, 27.2, 91], [23.9, 82.5, 26.6, 82, 24.8, 81.5]
    ])
}

// MARK: - Front Muscle Data

private extension AnatomyLibrary {
    static let frontMuscles: [AnatomyMuscle] = [
        // Upper trapezius visible above the clavicle.
        AnatomyMuscle(region: .back, outline: AnatomyOutline(46.1, 31.6, [
            [36.6, 37.6, 43.5, 34.5, 39.5, 36], [45.6, 37.3, 40, 38.6, 43, 38.1]
        ])),
        AnatomyMuscle(region: .shoulders, outline: deltoid),
        // Pectoralis major: clavicular head to a sweeping lower border.
        AnatomyMuscle(region: .chest, outline: AnatomyOutline(49.4, 42, [
            [36.8, 41, 45, 40.6, 40, 40.5], [33.8, 50, 34.6, 43, 33.8, 47],
            [42, 62, 34.6, 57, 38, 61.5], [49.4, 60.5, 45.5, 62.5, 48.5, 62]
        ])),
        // Rectus abdominis (left of the linea alba).
        AnatomyMuscle(region: .core, outline: AnatomyOutline(49.5, 63.2, [
            [42.6, 64.6, 47, 63.2, 44, 63.5], [43.6, 96, 41.9, 75, 42.6, 88],
            [49.5, 106, 45, 101, 48, 105]
        ])),
        // External oblique with the V-taper into the hip.
        AnatomyMuscle(region: .core, outline: AnatomyOutline(34.6, 64, [
            [41.5, 66, 37, 64.2, 39.5, 65], [42.4, 95, 41, 76, 41.6, 88],
            [36.8, 101, 40.8, 99, 38.5, 101], [36.2, 90, 36.2, 97, 36.5, 93],
            [34.6, 64, 34, 80, 34, 70]
        ])),
        // Biceps brachii.
        AnatomyMuscle(region: .arms, outline: AnatomyOutline(29.9, 55, [
            [25, 66, 27.4, 56.5, 25, 61], [26.2, 79.5, 25, 71, 25.3, 76.5],
            [28.5, 78.5, 26.9, 81.2, 28.4, 80.6], [29.9, 55, 29.2, 70, 30.3, 62]
        ])),
        AnatomyMuscle(region: .arms, outline: forearm)
    ] + frontLegMuscles

    static let frontLegMuscles: [AnatomyMuscle] = [
        // Vastus lateralis: the outer quad sweep.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(34.2, 107, [
            [33.4, 132, 33.1, 114, 32.8, 124], [36.8, 151, 34, 141, 35.2, 148],
            [39.4, 143, 38.4, 151, 39.6, 147], [38.6, 114, 39.6, 132, 39.6, 121],
            [34.2, 107, 37.6, 109.5, 35.8, 107.2]
        ])),
        // Rectus femoris down the centre of the thigh.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(41.4, 109, [
            [42, 141, 46, 120, 45, 133], [41.4, 109, 39.9, 133, 39.3, 120]
        ])),
        // Vastus medialis teardrop above the knee.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(45.8, 131, [
            [44.6, 151, 47.2, 138, 46.9, 147], [40.4, 150.5, 43.4, 153.5, 41.2, 153],
            [45.8, 131, 40.6, 144, 43, 135]
        ])),
        // Adductors on the inner thigh.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(48.3, 115, [
            [46.6, 129, 48.5, 120, 47.8, 125], [45.2, 117, 45.6, 125, 44.9, 120],
            [48.3, 115, 45.6, 114.5, 47.2, 114.2]
        ])),
        // Tibialis anterior and peroneals along the outer shin.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(36.4, 160, [
            [35.4, 175, 35.9, 165, 35, 170], [39.2, 199, 36.2, 186, 38.4, 194],
            [40.4, 197, 39.7, 200, 40.3, 199], [40.2, 162, 40.8, 186, 41, 170],
            [36.4, 160, 39.2, 159, 37.4, 159]
        ])),
        // Medial gastrocnemius seen from the front.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(42, 161, [
            [46, 175, 44.6, 164, 46.3, 169.5], [43.6, 191, 45.8, 182, 44.9, 187],
            [41.8, 176, 42.2, 186, 41.5, 181], [42, 161, 41.6, 169, 41.5, 164]
        ]))
    ]

    static let frontLinework = linework([
        AnatomyOutline(48.8, 40.2, [[37.5, 39, 43, 38.6]], closed: false),          // clavicle
        AnatomyOutline(44.8, 25.5, [[48.6, 39, 45.6, 33.5]], closed: false),        // sternocleidomastoid
        AnatomyOutline(42.6, 21.5, [[47.4, 27.1, 44, 25.6]], closed: false),        // jawline
        AnatomyOutline(43.2, 72.5, [[49.3, 72, 46.2, 73.8]], closed: false),        // abdominal
        AnatomyOutline(43.4, 81.5, [[49.3, 81, 46.3, 82.8]], closed: false),        //   tendinous
        AnatomyOutline(43.6, 90, [[49.3, 89.5, 46.4, 91.2]], closed: false),        //   intersections
        AnatomyOutline(37, 101.5, [[47, 111, 42, 104.5]], closed: false),           // inguinal line
        AnatomyOutline(41.5, 147, [                                                 // patella
            [44.4, 153, 43.4, 147, 44.4, 149.8], [41.5, 159, 44.4, 156.5, 43.2, 159],
            [38.6, 153, 39.8, 159, 38.6, 156.5], [41.5, 147, 38.6, 149.8, 39.6, 147]
        ], closed: false)
    ])
}

// MARK: - Back Muscle Data

private extension AnatomyLibrary {
    static let backMuscles: [AnatomyMuscle] = [
        // Trapezius: upper slope, spine of scapula, lower fibres to T12.
        AnatomyMuscle(region: .back, outline: AnatomyOutline(49.5, 29, [
            [45.5, 32, 48, 29.5, 46.5, 30.5], [36.2, 38, 43.5, 35, 39.5, 36.5],
            [40.5, 44, 38.5, 40, 39.5, 42.5], [49.5, 72, 44, 53, 47.5, 64]
        ])),
        // Infraspinatus / teres over the scapula.
        AnatomyMuscle(region: .back, outline: AnatomyOutline(40.2, 45.5, [
            [33.6, 49, 37.5, 45.2, 34.8, 46.5], [36.6, 58, 33.2, 53, 34.5, 56.5],
            [44.6, 56, 39.5, 59.5, 43, 58.5], [40.2, 45.5, 43.8, 51, 42, 47.5]
        ])),
        // Latissimus dorsi: the V-taper wing.
        AnatomyMuscle(region: .back, outline: AnatomyOutline(33.5, 52, [
            [34.5, 72, 33.3, 60, 34.5, 66], [38, 86.5, 34.3, 79, 35.6, 84],
            [48.8, 82, 41.5, 87, 46.5, 85], [47.5, 74, 49, 79, 48.5, 76],
            [37.5, 60.5, 44, 71, 40, 65.5], [33.5, 52, 35, 57.5, 33.7, 55]
        ])),
        // Erector spinae across the lumbar back.
        AnatomyMuscle(region: .back, outline: AnatomyOutline(49.5, 85.5, [
            [42, 89.5, 46.5, 87.5, 44, 89], [40.6, 97, 40.8, 92, 40.5, 95],
            [49.5, 99.2, 43, 99, 47, 99.2]
        ])),
        // External oblique flank.
        AnatomyMuscle(region: .core, outline: AnatomyOutline(35.3, 86.5, [
            [34.1, 100, 35.9, 92, 34.4, 97], [39.9, 99.3, 36.5, 101, 38.5, 100.5],
            [38.9, 89.8, 40.2, 95, 39.8, 91.8], [35.3, 86.5, 37.5, 88.2, 36.1, 86.8]
        ])),
        AnatomyMuscle(region: .shoulders, outline: deltoid),
        // Triceps brachii.
        AnatomyMuscle(region: .arms, outline: AnatomyOutline(30.6, 54, [
            [24.6, 64, 27.4, 55.6, 24.7, 59.6], [25.6, 79, 24.3, 70, 24.6, 76],
            [29.2, 78, 26.6, 80.6, 28.7, 80.1], [30.6, 54, 30, 68, 30.7, 58]
        ])),
        AnatomyMuscle(region: .arms, outline: forearm)
    ] + backLegMuscles

    static let backLegMuscles: [AnatomyMuscle] = [
        // Gluteus maximus.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(49.5, 100.5, [
            [36.6, 103, 45, 100.3, 39.5, 100.6], [34.6, 114, 34.9, 105.5, 34.3, 110],
            [42, 123.5, 35.1, 120, 38, 123.8], [49.5, 120, 45.5, 123.8, 48.3, 122.5]
        ])),
        // Biceps femoris (outer hamstring).
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(34.4, 120, [
            [33.9, 138, 33.4, 125, 33.4, 132], [38.6, 154, 34.5, 146, 36.6, 152],
            [40.1, 140, 39.9, 150, 40.3, 146], [38.6, 126, 39.9, 133, 39.6, 128.5],
            [34.4, 120, 37.5, 123, 35.9, 121]
        ])),
        // Semitendinosus / semimembranosus (inner hamstring).
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(40.9, 126.5, [
            [45.1, 125, 42.5, 126, 44, 125.3], [46.6, 140, 46.9, 129.5, 47.1, 135],
            [43.1, 154, 46.1, 147, 44.6, 152], [41.1, 140, 41.6, 151, 40.9, 145],
            [40.9, 126.5, 41.3, 134, 40.7, 129.5]
        ])),
        // Gastrocnemius, lateral head.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(36.6, 158.5, [
            [35.1, 174, 35.6, 162, 34.7, 168], [39.6, 184, 35.6, 180, 37.6, 184],
            [40.6, 165, 40.7, 178, 40.9, 170], [36.6, 158.5, 40.1, 160, 38.1, 158.3]
        ])),
        // Gastrocnemius, medial head.
        AnatomyMuscle(region: .legs, outline: AnatomyOutline(42.1, 160, [
            [45.9, 173, 44.5, 162, 46.2, 167], [42.6, 186, 45.8, 180, 44.5, 185.5],
            [41.3, 168, 41.1, 182, 40.9, 174], [42.1, 160, 41.6, 163, 41.6, 161]
        ]))
    ]

    static let backLinework = linework([
        AnatomyOutline(50, 30, [[50, 99]], closed: false),                           // spine
        AnatomyOutline(36.2, 119.5, [[48.8, 124.6, 42, 125.8]], closed: false),     // gluteal fold
        AnatomyOutline(38.5, 156, [[45, 156, 41.8, 157.6]], closed: false),         // popliteal crease
        AnatomyOutline(41.2, 187, [[41.6, 203, 41, 196]], closed: false),           // achilles
        AnatomyOutline(25.3, 80.8, [[28.8, 80.5, 27, 82]], closed: false)           // olecranon
    ])
}

// MARK: - Labels

private extension BodyRegion {
    var bfLabel: String {
        switch self {
        case .chest: return "Chest"
        case .back: return "Back"
        case .shoulders: return "Shoulders"
        case .arms: return "Arms"
        case .core: return "Core"
        case .legs: return "Legs"
        case .other: return "Other"
        }
    }
}

#Preview("Body map") {
    RecoveryBodyMap(
        regions: [.chest: .sore, .legs: .fatigued, .arms: .slightlyFatigued],
        highlightedRegion: .legs
    ) { _ in }
        .frame(height: 320)
        .padding()
        .preferredColorScheme(.dark)
}
