import SwiftUI

// MARK: - Identity

/// Brand artwork for identity moments. This is deliberately not an avatar or mascot.
struct BetterFitIdentityBadge: View {
    var size: CGFloat = 64

    var body: some View {
        Image("IconCombo")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: - Profile Avatar

/// Functional profile identity. Guests use the system person glyph; members use initials.
struct ProfileAvatar: View {
    let name: String
    let isGuest: Bool
    var size: CGFloat = 80

    var body: some View {
        ZStack {
            Circle()
                .fill(BFColors.identitySurface)

            Circle()
                .stroke(BFColors.identity.opacity(0.45), lineWidth: 1)

            if isGuest {
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(BFColors.identity)
            } else {
                Text(initials)
                    .font(.system(size: size * 0.30, weight: .black, design: .rounded))
                    .foregroundStyle(BFColors.identity)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(isGuest ? "Guest profile" : "Profile for \(name)")
    }

    private var initials: String {
        let words = name.split(separator: " ").prefix(2)
        let value = words.compactMap(\.first).map(String.init).joined()
        return value.isEmpty ? "BF" : value.uppercased()
    }
}

// MARK: - Workout Movement

enum WorkoutMovementPose {
    case push
    case pull
    case legs
    case cardio

    static func from(workoutName: String) -> WorkoutMovementPose {
        let name = workoutName.lowercased()
        if name.contains("push") || name.contains("chest") { return .push }
        if name.contains("pull") || name.contains("back") { return .pull }
        if name.contains("leg") || name.contains("squat") { return .legs }
        return .cardio
    }
}

/// An anatomically contoured, animated vector athlete. Every pose shares the same
/// tapered limb, torso, and head builders; only joint kinematics and equipment change.
/// Push, pull, and legs loop a controlled rep; cardio loops a running stride.
struct WorkoutMovementIllustration: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pose: WorkoutMovementPose
    var accent: Color = BFColors.accent

    // MARK: - View

    var body: some View {
        let palette = FigurePalette(scheme: colorScheme, accent: accent)
        ZStack {
            BFColors.surfaceRaised(for: colorScheme)

            Circle()
                .fill(accent.opacity(0.16))
                .frame(width: 108, height: 108)
                .offset(x: 34, y: -44)

            TimelineView(.animation(paused: reduceMotion)) { timeline in
                Canvas { context, size in
                    let motion = MovementMotion(
                        pose: pose,
                        time: timeline.date.timeIntervalSinceReferenceDate,
                        reduceMotion: reduceMotion
                    )
                    MovementRenderer(pose: pose, motion: motion, palette: palette)
                        .draw(in: &context, size: size)
                }
            }
            .padding(8)
        }
        .clipShape(RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: BFRadius.card, style: .continuous)
                .stroke(accent.opacity(0.28), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Motion

/// Normalized animation state. `effort` runs 0 (start) → 1 (peak); `stride` is a run-cycle angle.
private struct MovementMotion {
    let effort: CGFloat
    let stride: CGFloat

    init(pose: WorkoutMovementPose, time: TimeInterval, reduceMotion: Bool) {
        if reduceMotion {
            // Static, heroic peak: lockout, chin over bar, working depth, mid-stride.
            switch pose {
            case .push, .pull: self.init(effort: 1, stride: 0)
            case .legs: self.init(effort: 0.62, stride: 0)
            case .cardio: self.init(effort: 0, stride: .pi * 0.5)
            }
            return
        }
        switch pose {
        case .push: self.init(effort: Self.repCurve(time, period: 3.6), stride: 0)
        case .pull: self.init(effort: Self.repCurve(time, period: 3.8), stride: 0)
        case .legs: self.init(effort: Self.repCurve(time, period: 4.2), stride: 0)
        case .cardio: self.init(effort: 0, stride: CGFloat(time / 0.8 * 2 * .pi))
        }
    }

    private init(effort: CGFloat, stride: CGFloat) {
        self.effort = effort
        self.stride = stride
    }

    /// Fast concentric, brief lockout, slow controlled eccentric.
    private static func repCurve(_ time: TimeInterval, period: TimeInterval) -> CGFloat {
        let phase = time.truncatingRemainder(dividingBy: period) / period
        let value: Double
        if phase < 0.36 {
            value = smooth(phase / 0.36)
        } else if phase < 0.48 {
            value = 1
        } else {
            value = 1 - smooth((phase - 0.48) / 0.52)
        }
        return CGFloat(value)
    }

    private static func smooth(_ value: Double) -> Double {
        value * value * (3 - 2 * value)
    }
}

// MARK: - Palette

private struct FigurePalette {
    let lit: Color
    let shade: Color
    let farLit: Color
    let farShade: Color
    let outline: Color
    let rim: Color
    let accent: Color
    let shadow: Color

    init(scheme: ColorScheme, accent: Color) {
        let isDark = scheme == .dark
        lit = isDark ? Color(white: 0.98) : Color(white: 0.44)
        shade = isDark ? Color(white: 0.56) : Color(white: 0.17)
        farLit = isDark ? Color(white: 0.62) : Color(white: 0.30)
        farShade = isDark ? Color(white: 0.34) : Color(white: 0.10)
        outline = isDark ? Color.black.opacity(0.42) : Color.white.opacity(0.55)
        rim = accent
        self.accent = accent
        shadow = Color.black.opacity(isDark ? 0.34 : 0.16)
    }
}

// MARK: - Geometry Helpers

private extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    static prefix func - (point: CGPoint) -> CGPoint { CGPoint(x: -point.x, y: -point.y) }
    static func * (lhs: CGPoint, rhs: CGFloat) -> CGPoint { CGPoint(x: lhs.x * rhs, y: lhs.y * rhs) }

    var length: CGFloat { hypot(x, y) }
    var normalized: CGPoint { length > 0.0001 ? self * (1 / length) : CGPoint(x: 0, y: 1) }
    var normal: CGPoint { CGPoint(x: -y, y: x) }

    func dot(_ other: CGPoint) -> CGFloat { x * other.x + y * other.y }
    func midpoint(with other: CGPoint) -> CGPoint { CGPoint(x: (x + other.x) / 2, y: (y + other.y) / 2) }

    /// Unit vector for an angle measured from straight down, positive toward +x.
    static func direction(_ angle: CGFloat) -> CGPoint { CGPoint(x: sin(angle), y: cos(angle)) }
}

private extension Path {
    /// Smooth closed blob that passes through edge midpoints of the control polygon.
    static func smoothClosed(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard points.count > 2 else { return path }
        let count = points.count
        path.move(to: points[count - 1].midpoint(with: points[0]))
        for index in 0..<count {
            let next = points[(index + 1) % count]
            path.addQuadCurve(to: points[index].midpoint(with: next), control: points[index])
        }
        path.closeSubpath()
        return path
    }
}

/// A tapered, muscle-bulged limb contour between two joints.
private struct Limb {
    let from: CGPoint
    // swiftlint:disable:next identifier_name
    let to: CGPoint
    let startWidth: CGFloat
    let midWidth: CGFloat
    let endWidth: CGFloat
    var midAt: CGFloat = 0.4

    var path: Path {
        let axis = to - from
        let direction = axis.normalized
        let normal = direction.normal
        let middle = from + axis * midAt
        let grow: CGFloat = 1.1
        return Path.smoothClosed([
            from + normal * (startWidth * grow / 2),
            middle + normal * (midWidth * grow / 2),
            to + normal * (endWidth * grow / 2),
            to + direction * (endWidth * 0.62),
            to - normal * (endWidth * grow / 2),
            middle - normal * (midWidth * grow / 2),
            from - normal * (startWidth * grow / 2),
            from - direction * (startWidth * 0.62)
        ])
    }
}

/// A two-bone chain solved from a root toward a target.
private struct Joints {
    let root: CGPoint
    let joint: CGPoint
    let end: CGPoint

    init(root: CGPoint, joint: CGPoint, end: CGPoint) {
        self.root = root
        self.joint = joint
        self.end = end
    }

    /// Two-bone IK. `prefer` picks which way the joint (elbow/knee) bends.
    init(root: CGPoint, target: CGPoint, upper: CGFloat, lower: CGFloat, prefer: CGPoint) {
        let delta = target - root
        let reach = min(max(delta.length, abs(upper - lower) + 0.002), upper + lower - 0.002)
        let direction = delta.normalized
        let along = (upper * upper - lower * lower + reach * reach) / (2 * reach)
        let height = sqrt(max(0, upper * upper - along * along))
        let base = root + direction * along
        let first = base + direction.normal * height
        let second = base - direction.normal * height
        let isFirst = (first - base).dot(prefer) >= (second - base).dot(prefer)
        self.init(root: root, joint: isFirst ? first : second, end: root + direction * reach)
    }
}

/// Maps torso-local coordinates (along hip→shoulder, across) into canvas space.
private struct TorsoFrame {
    let hip: CGPoint
    let shoulder: CGPoint

    var direction: CGPoint { (shoulder - hip).normalized }
    var length: CGFloat { (shoulder - hip).length }

    func point(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
        hip + direction * (along * length) + direction.normal * across
    }

    func path(_ stations: [TorsoStation]) -> Path {
        let plusSide = stations.map { point($0.along, $0.plus) }
        let minusSide = stations.reversed().map { point($0.along, -$0.minus) }
        return Path.smoothClosed(plusSide + minusSide)
    }
}

private struct TorsoStation {
    let along: CGFloat
    let minus: CGFloat
    let plus: CGFloat
}

// MARK: - Renderer

/// Draws the athlete in a unit square. Everything below is expressed in 0…1 coordinates.
private struct MovementRenderer {
    let pose: WorkoutMovementPose
    let motion: MovementMotion
    let palette: FigurePalette

    static let lightDirection = CGPoint(x: -0.6, y: -0.8)
    static let upperArm: CGFloat = 0.13
    static let foreArm: CGFloat = 0.12
    static let thigh: CGFloat = 0.185
    static let shin: CGFloat = 0.175
    static let torso: CGFloat = 0.25

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let side = min(size.width, size.height)
        context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
        context.scaleBy(x: side, y: side)

        switch pose {
        case .push: drawPush(in: &context)
        case .pull: drawPull(in: &context)
        case .legs: drawSquat(in: &context)
        case .cardio: drawRun(in: &context)
        }
    }
}

// MARK: - Shading Primitives

private extension MovementRenderer {
    /// Fills with a lit→shade gradient along `light`, a thin accent rim on the lit edge, and a separation outline.
    func paint(
        _ path: Path,
        light: CGPoint,
        extent: CGFloat,
        far: Bool = false,
        in context: inout GraphicsContext
    ) {
        let rect = path.boundingRect
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let start = center + light * (extent / 2)
        let end = center - light * (extent / 2)
        let colors = far ? [palette.farLit, palette.farShade] : [palette.lit, palette.shade]
        context.fill(path, with: .linearGradient(Gradient(colors: colors), startPoint: start, endPoint: end))
        context.stroke(path, with: .color(palette.outline), lineWidth: 0.003)
        let rim = Gradient(colors: [palette.rim.opacity(far ? 0.12 : 0.62), .clear])
        context.stroke(path, with: .linearGradient(rim, startPoint: start, endPoint: center), lineWidth: 0.005)
    }

    func paint(_ limb: Limb, far: Bool = false, in context: inout GraphicsContext) {
        var normal = (limb.to - limb.from).normalized.normal
        if normal.dot(Self.lightDirection) < 0 { normal = -normal }
        paint(limb.path, light: normal, extent: limb.midWidth * 1.2, far: far, in: &context)
    }

    func paintBlob(_ path: Path, far: Bool = false, in context: inout GraphicsContext) {
        let rect = path.boundingRect
        paint(path, light: Self.lightDirection, extent: max(rect.width, rect.height), far: far, in: &context)
    }

    func ellipse(_ center: CGPoint, _ radiusX: CGFloat, _ radiusY: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radiusX, y: center.y - radiusY, width: radiusX * 2, height: radiusY * 2))
    }

    func groundShadow(centerX: CGFloat, width: CGFloat, in context: inout GraphicsContext) {
        context.fill(ellipse(CGPoint(x: centerX, y: 0.935), width / 2, 0.016), with: .color(palette.shadow))
    }

    // MARK: Equipment

    func verticalShading(_ gradient: Gradient, in rect: CGRect) -> GraphicsContext.Shading {
        .linearGradient(
            gradient,
            startPoint: CGPoint(x: rect.midX, y: rect.minY),
            endPoint: CGPoint(x: rect.midX, y: rect.maxY)
        )
    }

    func chromeGradient(_ rect: CGRect) -> GraphicsContext.Shading {
        let gradient = Gradient(stops: [
            .init(color: Color(white: 0.98), location: 0),
            .init(color: Color(white: 0.64), location: 0.34),
            .init(color: Color(white: 0.30), location: 0.68),
            .init(color: Color(white: 0.74), location: 1)
        ])
        return verticalShading(gradient, in: rect)
    }

    func graphiteGradient(_ rect: CGRect) -> GraphicsContext.Shading {
        let gradient = Gradient(colors: [Color(white: 0.46), Color(white: 0.16), Color(white: 0.08)])
        return verticalShading(gradient, in: rect)
    }

    func chromeBar(from start: CGPoint, to end: CGPoint, thickness: CGFloat, in context: inout GraphicsContext) {
        let rect = CGRect(x: start.x, y: start.y - thickness / 2, width: end.x - start.x, height: thickness)
        context.fill(Path(roundedRect: rect, cornerRadius: thickness / 2), with: chromeGradient(rect))
    }

    func dumbbell(at center: CGPoint, tilt: CGFloat, in context: inout GraphicsContext) {
        var local = context
        local.translateBy(x: center.x, y: center.y)
        local.rotate(by: .radians(tilt))
        chromeBar(from: CGPoint(x: -0.06, y: 0), to: CGPoint(x: 0.06, y: 0), thickness: 0.014, in: &local)
        for side: CGFloat in [-1, 1] {
            let head = CGRect(x: side < 0 ? -0.105 : 0.05, y: -0.034, width: 0.055, height: 0.068)
            local.fill(Path(roundedRect: head, cornerRadius: 0.012), with: graphiteGradient(head))
            let stripe = CGRect(x: head.midX - 0.004, y: head.minY + 0.006, width: 0.008, height: head.height - 0.012)
            local.fill(Path(roundedRect: stripe, cornerRadius: 0.004), with: .color(palette.accent.opacity(0.9)))
        }
    }

    /// Bumper plate seen at an angle; `radius` is the tall dimension.
    func edgePlate(at center: CGPoint, radius: CGFloat, far: Bool = false, in context: inout GraphicsContext) {
        let rect = CGRect(x: center.x - radius * 0.21, y: center.y - radius, width: radius * 0.42, height: radius * 2)
        let body = Path(roundedRect: rect, cornerRadius: radius * 0.2)
        let colors = far
            ? [palette.accent.opacity(0.55), Color(white: 0.10)]
            : [palette.accent, Color(white: 0.10)]
        context.fill(
            body,
            with: .linearGradient(
                Gradient(colors: colors),
                startPoint: CGPoint(x: rect.minX, y: rect.minY),
                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
            )
        )
        context.stroke(body, with: .color(Color.black.opacity(0.35)), lineWidth: 0.003)
        let hub = CGRect(
            x: center.x - radius * 0.07, y: center.y - radius * 0.2,
            width: radius * 0.14, height: radius * 0.4
        )
        context.fill(Path(roundedRect: hub, cornerRadius: radius * 0.07), with: chromeGradient(hub))
    }
}

// MARK: - Anatomy

private extension MovementRenderer {
    /// Sculpted arm: deltoid cap, biceps/triceps swell, tapered forearm.
    func drawArm(_ joints: Joints, far: Bool = false, in context: inout GraphicsContext) {
        paintBlob(ellipse(joints.root, 0.043, 0.047), far: far, in: &context)
        paint(
            Limb(from: joints.root, to: joints.joint, startWidth: 0.08, midWidth: 0.07, endWidth: 0.05, midAt: 0.35),
            far: far,
            in: &context
        )
        paint(
            Limb(from: joints.joint, to: joints.end, startWidth: 0.052, midWidth: 0.056, endWidth: 0.034, midAt: 0.28),
            far: far,
            in: &context
        )
    }

    func drawHand(at point: CGPoint, far: Bool = false, in context: inout GraphicsContext) {
        paintBlob(ellipse(point, 0.026, 0.024), far: far, in: &context)
    }

    /// Sculpted leg: quad/hamstring swell, knee, tapered calf, foot wedge.
    func drawLeg(_ joints: Joints, toe: CGPoint, far: Bool = false, in context: inout GraphicsContext) {
        paint(
            Limb(from: joints.root, to: joints.joint, startWidth: 0.106, midWidth: 0.104, endWidth: 0.066, midAt: 0.32),
            far: far,
            in: &context
        )
        paint(
            Limb(from: joints.joint, to: joints.end, startWidth: 0.068, midWidth: 0.074, endWidth: 0.036, midAt: 0.3),
            far: far,
            in: &context
        )
        paint(
            Limb(from: joints.end, to: toe, startWidth: 0.042, midWidth: 0.04, endWidth: 0.026, midAt: 0.5),
            far: far,
            in: &context
        )
    }

    func drawNeck(from base: CGPoint, to head: CGPoint, in context: inout GraphicsContext) {
        paint(Limb(from: base, to: head, startWidth: 0.062, midWidth: 0.052, endWidth: 0.05, midAt: 0.5), in: &context)
    }

    func drawHeadFront(at center: CGPoint, in context: inout GraphicsContext) {
        let radiusX: CGFloat = 0.05
        let radiusY: CGFloat = 0.062
        let unit: [CGPoint] = [
            CGPoint(x: 0, y: -1), CGPoint(x: 0.82, y: -0.7), CGPoint(x: 1, y: -0.08), CGPoint(x: 0.72, y: 0.66),
            CGPoint(x: 0, y: 1.02), CGPoint(x: -0.72, y: 0.66), CGPoint(x: -1, y: -0.08), CGPoint(x: -0.82, y: -0.7)
        ]
        let points = unit.map { CGPoint(x: center.x + $0.x * radiusX, y: center.y + $0.y * radiusY) }
        paintBlob(Path.smoothClosed(points), in: &context)
        drawBand(from: CGPoint(x: center.x - radiusX * 0.98, y: center.y - radiusY * 0.34),
                 to: CGPoint(x: center.x + radiusX * 0.98, y: center.y - radiusY * 0.34), in: &context)
    }

    /// Profile head facing +x: cranium, brow, nose, jaw.
    func drawHeadSide(at center: CGPoint, tilt: CGFloat, in context: inout GraphicsContext) {
        let radius: CGFloat = 0.056
        let unit: [CGPoint] = [
            CGPoint(x: -0.95, y: 0.05), CGPoint(x: -0.78, y: -0.62), CGPoint(x: -0.2, y: -1.0),
            CGPoint(x: 0.5, y: -0.9),
            CGPoint(x: 0.92, y: -0.4), CGPoint(x: 0.98, y: 0.02), CGPoint(x: 1.1, y: 0.22), CGPoint(x: 0.92, y: 0.34),
            CGPoint(x: 0.9, y: 0.62), CGPoint(x: 0.6, y: 0.92), CGPoint(x: 0.05, y: 0.86), CGPoint(x: -0.5, y: 0.5)
        ]
        func place(_ point: CGPoint) -> CGPoint {
            CGPoint(
                x: center.x + radius * (point.x * cos(tilt) - point.y * sin(tilt)),
                y: center.y + radius * (point.x * sin(tilt) + point.y * cos(tilt))
            )
        }
        paintBlob(Path.smoothClosed(unit.map(place)), in: &context)
        drawBand(from: place(CGPoint(x: -0.9, y: -0.36)), to: place(CGPoint(x: 0.94, y: -0.4)), in: &context)
    }

    func drawBand(from start: CGPoint, to end: CGPoint, in context: inout GraphicsContext) {
        var band = Path()
        band.move(to: start)
        band.addLine(to: end)
        context.stroke(band, with: .color(palette.accent), style: StrokeStyle(lineWidth: 0.012, lineCap: .round))
    }

    // MARK: Torso

    /// Athletic V-taper seen from the front: wide delts/lats narrowing to the waist.
    func drawTorsoFront(_ frame: TorsoFrame, in context: inout GraphicsContext) {
        let stations = [
            TorsoStation(along: 0, minus: 0.072, plus: 0.072),
            TorsoStation(along: 0.22, minus: 0.064, plus: 0.064),
            TorsoStation(along: 0.52, minus: 0.09, plus: 0.09),
            TorsoStation(along: 0.82, minus: 0.116, plus: 0.116),
            TorsoStation(along: 0.98, minus: 0.126, plus: 0.126),
            TorsoStation(along: 1.07, minus: 0.05, plus: 0.05)
        ]
        paintBlob(frame.path(stations), in: &context)
        let detail = GraphicsContext.Shading.color(palette.shade.opacity(0.55))
        var lines = Path()
        for side: CGFloat in [-1, 1] {
            lines.move(to: frame.point(0.76, side * 0.1))
            lines.addQuadCurve(to: frame.point(0.7, side * 0.006), control: frame.point(0.6, side * 0.07))
            lines.move(to: frame.point(0.5, side * 0.05))
            lines.addQuadCurve(to: frame.point(0.16, side * 0.045), control: frame.point(0.34, side * 0.072))
        }
        lines.move(to: frame.point(0.66, 0))
        lines.addLine(to: frame.point(0.1, 0))
        context.stroke(lines, with: detail, style: StrokeStyle(lineWidth: 0.0035, lineCap: .round))
        drawBand(from: frame.point(0.03, -0.072), to: frame.point(0.03, 0.072), in: &context)
    }

    /// Profile torso facing +x: back, lats, chest, abdomen, glutes.
    func drawTorsoSide(_ frame: TorsoFrame, in context: inout GraphicsContext) {
        let stations = [
            TorsoStation(along: 0, minus: 0.082, plus: 0.05),
            TorsoStation(along: 0.2, minus: 0.056, plus: 0.056),
            TorsoStation(along: 0.52, minus: 0.062, plus: 0.074),
            TorsoStation(along: 0.84, minus: 0.064, plus: 0.078),
            TorsoStation(along: 1.0, minus: 0.05, plus: 0.054),
            TorsoStation(along: 1.07, minus: 0.024, plus: 0.03)
        ]
        paintBlob(frame.path(stations), in: &context)
        var lines = Path()
        lines.move(to: frame.point(0.78, 0.07))
        lines.addQuadCurve(to: frame.point(0.62, 0.04), control: frame.point(0.62, 0.09))
        lines.move(to: frame.point(0.5, 0.05))
        lines.addLine(to: frame.point(0.16, 0.04))
        context.stroke(
            lines,
            with: .color(palette.shade.opacity(0.5)),
            style: StrokeStyle(lineWidth: 0.0035, lineCap: .round)
        )
        drawBand(from: frame.point(0.03, -0.08), to: frame.point(0.03, 0.05), in: &context)
    }
}

// MARK: - Push: Overhead Dumbbell Press

private extension MovementRenderer {
    func drawPush(in context: inout GraphicsContext) {
        let effort = motion.effort
        let shoulderY: CGFloat = 0.31
        let hipY: CGFloat = 0.56
        groundShadow(centerX: 0.5, width: 0.5, in: &context)

        for side: CGFloat in [-1, 1] {
            let hip = CGPoint(x: 0.5 + side * 0.06, y: hipY)
            let ankle = CGPoint(x: 0.5 + side * 0.098, y: hipY + 0.352)
            let joints = Joints(
                root: hip, target: ankle, upper: Self.thigh, lower: Self.shin,
                prefer: CGPoint(x: side, y: 0.2)
            )
            drawLeg(joints, toe: ankle + CGPoint(x: side * 0.04, y: 0.024), in: &context)
        }

        let frame = TorsoFrame(hip: CGPoint(x: 0.5, y: hipY), shoulder: CGPoint(x: 0.5, y: shoulderY))
        drawTorsoFront(frame, in: &context)
        drawNeck(from: CGPoint(x: 0.5, y: shoulderY - 0.01), to: CGPoint(x: 0.5, y: shoulderY - 0.075), in: &context)
        drawHeadFront(at: CGPoint(x: 0.5, y: shoulderY - 0.108), in: &context)

        for side: CGFloat in [-1, 1] {
            let shoulder = CGPoint(x: 0.5 + side * 0.112, y: shoulderY + 0.012)
            let target = shoulder + CGPoint(x: side * (0.095 - 0.055 * effort), y: -(0.02 + 0.22 * effort))
            let arm = Joints(
                root: shoulder, target: target, upper: Self.upperArm, lower: Self.foreArm,
                prefer: CGPoint(x: side * 0.7, y: 0.8)
            )
            drawArm(arm, in: &context)
            let forearm = arm.end - arm.joint
            dumbbell(at: arm.end, tilt: atan2(forearm.x, -forearm.y), in: &context)
            drawHand(at: arm.end, in: &context)
        }
    }
}

// MARK: - Pull: Pull-Up

private extension MovementRenderer {
    func drawPull(in context: inout GraphicsContext) {
        let effort = motion.effort
        let barY: CGFloat = 0.175
        let shoulderY = 0.40 - 0.2 * effort
        let hipY = shoulderY + Self.torso

        drawPullRack(barY: barY, in: &context)

        for side: CGFloat in [-1, 1] {
            let hip = CGPoint(x: 0.5 + side * 0.055, y: hipY)
            let knee = hip + CGPoint(x: side * 0.03, y: 0.165)
            let ankle = knee + CGPoint(x: -side * 0.012, y: 0.1)
            let toe = ankle + CGPoint(x: side * 0.018, y: 0.032)
            drawLeg(Joints(root: hip, joint: knee, end: ankle), toe: toe, in: &context)
        }

        let frame = TorsoFrame(hip: CGPoint(x: 0.5, y: hipY), shoulder: CGPoint(x: 0.5, y: shoulderY))
        drawTorsoFront(frame, in: &context)
        drawNeck(from: CGPoint(x: 0.5, y: shoulderY - 0.01), to: CGPoint(x: 0.5, y: shoulderY - 0.075), in: &context)
        drawHeadFront(at: CGPoint(x: 0.5, y: shoulderY - 0.108), in: &context)

        for side: CGFloat in [-1, 1] {
            let shoulder = CGPoint(x: 0.5 + side * 0.112, y: shoulderY + 0.012)
            let grip = CGPoint(x: 0.5 + side * 0.195, y: barY)
            let arm = Joints(
                root: shoulder, target: grip, upper: Self.upperArm, lower: Self.foreArm,
                prefer: CGPoint(x: side, y: 0.5)
            )
            drawArm(arm, in: &context)
            drawHand(at: arm.end, in: &context)
        }
    }

    func drawPullRack(barY: CGFloat, in context: inout GraphicsContext) {
        for side: CGFloat in [-1, 1] {
            let post = CGRect(x: 0.5 + side * 0.4 - 0.008, y: barY, width: 0.016, height: 0.94 - barY)
            context.fill(Path(roundedRect: post, cornerRadius: 0.006), with: .color(palette.shade.opacity(0.22)))
        }
        chromeBar(from: CGPoint(x: 0.1, y: barY), to: CGPoint(x: 0.9, y: barY), thickness: 0.02, in: &context)
    }
}

// MARK: - Legs: Barbell Back Squat

private extension MovementRenderer {
    func drawSquat(in context: inout GraphicsContext) {
        let effort = motion.effort
        let footX: CGFloat = 0.46
        let ankleY: CGFloat = 0.905
        let lean = 0.06 + 0.57 * effort
        let shoulderX = footX + 0.02
        let hip = CGPoint(x: shoulderX - Self.torso * sin(lean), y: 0.545 + 0.17 * effort)
        let shoulder = hip + CGPoint(x: sin(lean), y: -cos(lean)) * Self.torso
        // The bar rides on the traps and stays stacked over mid-foot for the whole rep.
        let bar = shoulder + CGPoint(x: -0.02, y: -0.012)

        groundShadow(centerX: footX + 0.04, width: 0.55, in: &context)
        edgePlate(at: CGPoint(x: footX - 0.2, y: bar.y), radius: 0.1, far: true, in: &context)
        drawBar(from: footX - 0.27, to: footX, y: bar.y, in: &context)

        for far in [true, false] {
            let offset: CGFloat = far ? 0.04 : 0
            let ankle = CGPoint(x: footX + offset, y: ankleY)
            let root = hip + CGPoint(x: far ? 0.012 : 0, y: 0)
            let joints = Joints(
                root: root, target: ankle, upper: Self.thigh, lower: Self.shin,
                prefer: CGPoint(x: 1, y: 0)
            )
            drawLeg(joints, toe: ankle + CGPoint(x: 0.085, y: 0.022), far: far, in: &context)
        }

        drawSquatArm(shoulder: shoulder + CGPoint(x: 0.014, y: 0.012), bar: bar, far: true, in: &context)

        drawTorsoSide(TorsoFrame(hip: hip, shoulder: shoulder), in: &context)
        let headCenter = shoulder + CGPoint(x: sin(lean * 0.35), y: -cos(lean * 0.35)) * 0.108
        drawNeck(from: shoulder + CGPoint(x: 0.004, y: -0.012), to: headCenter, in: &context)
        drawHeadSide(at: headCenter, tilt: lean * 0.3, in: &context)

        drawBar(from: footX, to: footX + 0.27, y: bar.y, in: &context)
        edgePlate(at: CGPoint(x: footX + 0.2, y: bar.y), radius: 0.11, in: &context)
        drawSquatArm(shoulder: shoulder + CGPoint(x: 0, y: 0.012), bar: bar, far: false, in: &context)
    }

    func drawBar(from startX: CGFloat, to endX: CGFloat, y barY: CGFloat, in context: inout GraphicsContext) {
        chromeBar(from: CGPoint(x: startX, y: barY), to: CGPoint(x: endX, y: barY), thickness: 0.016, in: &context)
    }

    func drawSquatArm(shoulder: CGPoint, bar: CGPoint, far: Bool, in context: inout GraphicsContext) {
        let grip = bar + CGPoint(x: far ? 0.026 : 0.016, y: 0.014)
        let arm = Joints(
            root: shoulder, target: grip, upper: Self.upperArm, lower: Self.foreArm,
            prefer: CGPoint(x: -0.6, y: 1)
        )
        drawArm(arm, far: far, in: &context)
        drawHand(at: arm.end, far: far, in: &context)
    }
}

// MARK: - Cardio: Running Stride

private extension MovementRenderer {
    struct RunLeg {
        let thigh: CGFloat
        let shin: CGFloat

        init(phase: CGFloat) {
            thigh = 0.2 + 0.75 * sin(phase)
            let recovery = pow(max(0, cos(phase - 0.3)), 1.4)
            shin = thigh - (0.3 + 1.0 * recovery)
        }

        /// Vertical reach from hip to ankle, used to keep the planted foot on the ground.
        var drop: CGFloat {
            MovementRenderer.thigh * cos(thigh) + MovementRenderer.shin * cos(shin)
        }
    }

    func drawRun(in context: inout GraphicsContext) {
        let phase = motion.stride
        let nearLeg = RunLeg(phase: phase)
        let farLeg = RunLeg(phase: phase + .pi)
        let lowest = max(nearLeg.drop, farLeg.drop)
        let lean: CGFloat = 0.2
        let hip = CGPoint(x: 0.46, y: 0.905 - (0.65 * lowest + 0.35 * 0.34) + 0.008 * cos(2 * phase))
        let shoulder = hip + CGPoint(x: sin(lean), y: -cos(lean)) * Self.torso

        drawRunTrails(in: &context)
        groundShadow(centerX: 0.5, width: 0.5, in: &context)
        let farShoulder = shoulder + CGPoint(x: 0.012, y: 0.01)
        drawRunArm(shoulder: farShoulder, swing: 0.1 + 0.85 * sin(phase), far: true, in: &context)
        drawRunLeg(hip: hip + CGPoint(x: 0.01, y: 0), leg: farLeg, far: true, in: &context)

        drawTorsoSide(TorsoFrame(hip: hip, shoulder: shoulder), in: &context)
        drawRunLeg(hip: hip, leg: nearLeg, far: false, in: &context)
        let headCenter = shoulder + CGPoint(x: sin(0.08), y: -cos(0.08)) * 0.108
        drawNeck(from: shoulder + CGPoint(x: 0.004, y: -0.012), to: headCenter, in: &context)
        drawHeadSide(at: headCenter, tilt: 0.08, in: &context)
        let nearShoulder = shoulder + CGPoint(x: 0, y: 0.012)
        drawRunArm(shoulder: nearShoulder, swing: 0.1 - 0.85 * sin(phase), far: false, in: &context)
    }

    func drawRunLeg(hip: CGPoint, leg: RunLeg, far: Bool, in context: inout GraphicsContext) {
        let knee = hip + CGPoint.direction(leg.thigh) * Self.thigh
        let ankle = knee + CGPoint.direction(leg.shin) * Self.shin
        let footAngle = 0.03 - 0.3 * leg.shin
        let toe = ankle + CGPoint(x: cos(footAngle), y: sin(footAngle)) * 0.085
        drawLeg(Joints(root: hip, joint: knee, end: ankle), toe: toe, far: far, in: &context)
    }

    func drawRunArm(shoulder: CGPoint, swing: CGFloat, far: Bool, in context: inout GraphicsContext) {
        let elbow = shoulder + CGPoint.direction(swing) * Self.upperArm
        let hand = elbow + CGPoint.direction(swing + 1.5) * Self.foreArm
        drawArm(Joints(root: shoulder, joint: elbow, end: hand), far: far, in: &context)
        drawHand(at: hand, far: far, in: &context)
    }

    /// Speed streaks that slide backward and fade, one cycle per stride.
    func drawRunTrails(in context: inout GraphicsContext) {
        let cycle = motion.stride / (2 * .pi)
        for index in 0..<3 {
            let progress = (cycle * 1.0 + CGFloat(index) / 3).truncatingRemainder(dividingBy: 1)
            let fade = 1 - progress
            let startX = 0.26 - progress * 0.14
            var streak = Path()
            streak.move(to: CGPoint(x: startX, y: 0.36 + CGFloat(index) * 0.14))
            streak.addLine(to: CGPoint(x: startX - 0.02 - 0.12 * fade, y: 0.36 + CGFloat(index) * 0.14))
            context.stroke(
                streak,
                with: .color(palette.accent.opacity(0.75 * fade)),
                style: StrokeStyle(lineWidth: 0.012, lineCap: .round)
            )
        }
    }
}
