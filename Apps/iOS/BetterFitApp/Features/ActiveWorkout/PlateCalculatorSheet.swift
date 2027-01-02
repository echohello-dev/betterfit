import BetterFit
import SwiftUI

// MARK: - Plate Calculator Sheet

/// Fitbod-style barbell plate calculator with a visual plate diagram.
struct PlateCalculatorSheet: View {
    let unit: WeightUnitSetting
    let onApply: ((Double) -> Void)?

    @State private var targetWeight: Double
    @State private var barType: BarbellType
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    init(
        unit: WeightUnitSetting = .lbs,
        initialWeight: Double? = nil,
        barType: BarbellType = .olympic,
        onApply: ((Double) -> Void)? = nil
    ) {
        self.unit = unit
        self.onApply = onApply
        let defaultPair: Double = unit == .lbs ? 90 : 40
        let resolvedWeight = initialWeight ?? (barType.weight(in: unit) + defaultPair)
        _targetWeight = State(initialValue: resolvedWeight)
        _barType = State(initialValue: barType)
    }

    // MARK: - Derived

    private var breakdown: PlateBreakdown {
        PlateCalculator.calculate(
            targetWeight: targetWeight,
            unit: unit,
            barType: barType
        )
    }

    private var step: Double {
        unit == .lbs ? 5 : 2.5
    }

    /// Plates slide onto and off the sleeves with a spring unless Reduce Motion is on.
    private var plateSpring: Animation? {
        reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.78)
    }

    private var animatedBarType: Binding<BarbellType> {
        Binding(
            get: { barType },
            set: { newValue in
                withAnimation(plateSpring) { barType = newValue }
            }
        )
    }

    // MARK: - View

    var body: some View {
        let breakdown = self.breakdown
        NavigationStack {
            ZStack {
                BFColors.backgroundElevated(for: colorScheme)
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: BFSpacing.xl) {
                        barPicker
                            .bfLedgerListRow()
                        targetSection
                            .bfLedgerListRow()
                        barbellCard(breakdown)
                            .bfLedgerListRow()
                        breakdownCard(breakdown)
                            .bfLedgerListRow()
                    }
                    .padding(.horizontal, BFSpacing.pageHorizontal)
                    .padding(.top, BFSpacing.md)
                    .padding(.bottom, 120)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("plate-calculator-sheet")
            .navigationTitle("Plate Calculator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                doneBar(breakdown)
            }
        }
    }

    // MARK: - Bar Picker

    private var barPicker: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            BFEyebrow(text: "Bar")
            Picker("Bar type", selection: animatedBarType) {
                ForEach(BarbellType.allCases, id: \.self) { type in
                    Text(barLabel(for: type)).tag(type)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("plate-calculator-bar-picker")

            Text("Bar weight \(BFFormat.trimmed(barType.weight(in: unit))) \(unit.rawValue)")
                .font(BFTypography.caption)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
        }
    }

    // MARK: - Target Weight

    private var targetSection: some View {
        VStack(alignment: .leading, spacing: BFSpacing.md) {
            BFEyebrow(text: "Target weight")
            HStack(spacing: BFSpacing.lg) {
                stepperButton(
                    systemImage: "minus",
                    label: "Decrease target weight",
                    disabled: targetWeight <= 0
                ) {
                    adjustTarget(by: -step)
                }

                Spacer(minLength: 0)

                Text("\(BFFormat.trimmed(targetWeight)) \(unit.rawValue)")
                    .font(BFTypography.largeTitle)
                    .monospacedDigit()
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("plate-calculator-total")

                Spacer(minLength: 0)

                stepperButton(
                    systemImage: "plus",
                    label: "Increase target weight",
                    disabled: false
                ) {
                    adjustTarget(by: step)
                }
            }
        }
    }

    // MARK: - Barbell Diagram

    private func barbellCard(_ breakdown: PlateBreakdown) -> some View {
        BFDSCard(padding: BFSpacing.lg) {
            VStack(alignment: .leading, spacing: BFSpacing.md) {
                HStack(alignment: .firstTextBaseline) {
                    BFEyebrow(text: "Bar and plates")
                    Spacer(minLength: 0)
                    Text("\(BFFormat.trimmed(breakdown.achievableWeight)) \(unit.rawValue)")
                        .font(BFTypography.statSmall)
                        .monospacedDigit()
                        .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                }
                barbellDiagram(breakdown)
            }
        }
    }

    private func barbellDiagram(_ breakdown: PlateBreakdown) -> some View {
        let expanded = expandedPlates(breakdown.platesPerSide)
        return BarbellDiagram(plates: expanded, barType: barType, unit: unit)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                    .fill(BFColors.surfaceRaised(for: colorScheme).opacity(0.45))
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Barbell load")
            .accessibilityValue(diagramAccessibilityValue(expanded))
    }

    // MARK: - Breakdown List

    private func breakdownCard(_ breakdown: PlateBreakdown) -> some View {
        VStack(alignment: .leading, spacing: BFSpacing.md) {
            BFEyebrow(text: "Per side")
            if breakdown.platesPerSide.isEmpty {
                Text("No plates needed — just the bar.")
                    .font(BFTypography.subheadline)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            } else {
                VStack(spacing: 0) {
                    ForEach(breakdown.platesPerSide, id: \.weight) { plate in
                        plateRow(plate)
                        if plate.weight != breakdown.platesPerSide.last?.weight {
                            BFDivider()
                        }
                    }
                }
            }
            if breakdown.remainder > 0.0001 {
                remainderNote(breakdown)
            }
        }
    }

    private func plateRow(_ plate: PlateCount) -> some View {
        HStack(spacing: BFSpacing.md) {
            BarbellPlateView(
                weight: plate.weight,
                unit: unit,
                height: PlateFinish(weight: plate.weight, unit: unit).height * 0.36,
                thickness: 12,
                showsNumeral: false
            )
            .frame(width: 16, height: 38)
            Text("\(BFFormat.trimmed(plate.weight)) \(unit.rawValue)")
                .font(BFTypography.bodyEmphasis)
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
            Spacer(minLength: 0)
            Text("× \(plate.countPerSide) per side")
                .font(BFTypography.subheadline)
                .monospacedDigit()
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
        }
        .padding(.vertical, BFSpacing.sm)
    }

    private func remainderNote(_ breakdown: PlateBreakdown) -> some View {
        VStack(alignment: .leading, spacing: BFSpacing.xs) {
            Text("Closest loadable: \(BFFormat.trimmed(breakdown.achievableWeight)) \(unit.rawValue)")
                .font(BFTypography.footnoteEmphasis)
                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
            Text("\(BFFormat.trimmed(breakdown.remainder)) \(unit.rawValue) short of target.")
                .font(BFTypography.footnote)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
        }
        .padding(BFSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                .fill(BFColors.warningSurface(for: colorScheme))
        )
    }

    // MARK: - Bottom Bar

    private func doneBar(_ breakdown: PlateBreakdown) -> some View {
        VStack(spacing: 0) {
            BFDivider()
            Button {
                onApply?(breakdown.achievableWeight)
                dismiss()
            } label: {
                Text("Done")
                    .font(BFTypography.headline)
                    .foregroundStyle(BFColors.accentInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: BFControlSize.buttonLarge)
                    .background(Capsule(style: .continuous).fill(BFColors.accent))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("plate-calculator-done")
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.top, BFSpacing.md)
            .padding(.bottom, BFSpacing.sm)
        }
        .background(BFColors.backgroundElevated(for: colorScheme))
    }

    // MARK: - Helpers

    private func barLabel(for type: BarbellType) -> String {
        switch type {
        case .olympic: return "Olympic"
        case .womens: return "Women's"
        case .ezCurl: return "EZ"
        case .trapBar: return "Trap"
        }
    }

    private func adjustTarget(by delta: Double) {
        let next = max(0, targetWeight + delta)
        withAnimation(plateSpring) {
            targetWeight = (next * 4).rounded() / 4
        }
    }

    private func expandedPlates(_ plates: [PlateCount]) -> [Double] {
        let limit = 16
        var result: [Double] = []
        for plate in plates {
            let count = max(0, min(plate.countPerSide, limit - result.count))
            if count > 0 {
                result.append(contentsOf: Array(repeating: plate.weight, count: count))
            }
            if result.count >= limit { break }
        }
        return result
    }

    private func diagramAccessibilityValue(_ plates: [Double]) -> String {
        if plates.isEmpty {
            return "Just the bar"
        }
        let summary = Dictionary(grouping: plates, by: { $0 })
            .map { "\(BFFormat.trimmed($0.key)) \(unit.rawValue) times \($0.value.count)" }
            .sorted()
            .joined(separator: ", ")
        return "\(plates.count) plates per side: \(summary)"
    }

    private func stepperButton(
        systemImage: String,
        label: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(
                    disabled
                        ? BFColors.textTertiary(for: colorScheme)
                        : BFColors.textPrimary(for: colorScheme)
                )
                .frame(width: 48, height: 48)
                .background(Circle().fill(BFColors.surfaceRaised(for: colorScheme)))
                .overlay {
                    Circle().stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(label)
    }
}

// MARK: - Barbell Diagram

/// Hardware-grade barbell: chrome shaft with knurling, sleeve shoulders, bumper plates,
/// spring collars, and a studio-floor shadow and reflection.
private struct BarbellDiagram: View {
    let plates: [Double]
    let barType: BarbellType
    let unit: WeightUnitSetting

    @Environment(\.colorScheme) private var colorScheme

    private static let barHeight: CGFloat = 108
    private static let reflectionHeight: CGFloat = 30

    // MARK: - View

    var body: some View {
        GeometryReader { proxy in
            let layout = BarbellLayout(width: proxy.size.width, barType: barType)
            ZStack(alignment: .top) {
                floor(layout)
                VStack(spacing: 0) {
                    loadedBar(layout)
                        .frame(height: Self.barHeight)
                    loadedBar(layout)
                        .frame(height: Self.barHeight)
                        .scaleEffect(x: 1, y: -1)
                        .frame(height: Self.reflectionHeight, alignment: .top)
                        .clipped()
                        .opacity(colorScheme == .dark ? 0.32 : 0.2)
                        .mask(
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        )
                }
                if plates.isEmpty {
                    Text("Just the bar")
                        .font(BFTypography.captionEmphasis)
                        .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                        .padding(.top, BFSpacing.sm)
                        .transition(.opacity)
                }
            }
        }
        .frame(height: Self.barHeight + Self.reflectionHeight)
    }

    // MARK: - Layers

    private func loadedBar(_ layout: BarbellLayout) -> some View {
        let slots = plates.enumerated().map { PlateSlot(index: $0.offset, weight: $0.element) }
        let scale = layout.plateScale(for: plates, unit: unit)
        return ZStack {
            BarbellShaftCanvas(barType: barType, layout: layout)
            HStack(spacing: 0) {
                sleeve(slots.reversed(), side: -1, layout: layout, scale: scale)
                    .frame(width: layout.plateRunWidth, alignment: .trailing)
                Spacer(minLength: 0)
                sleeve(slots, side: 1, layout: layout, scale: scale)
                    .frame(width: layout.plateRunWidth, alignment: .leading)
            }
            .padding(.horizontal, layout.inset)
            .padding(.leading, layout.endCapWidth)
            .padding(.trailing, layout.endCapWidth)
        }
    }

    /// One loaded sleeve. `slots` run outermost → innermost on the left, innermost → outermost on the right.
    private func sleeve(_ slots: [PlateSlot], side: CGFloat, layout: BarbellLayout, scale: CGFloat) -> some View {
        let collar = SpringCollarView()
            .transition(plateTransition(side))
        let stack = ForEach(slots) { slot in
            BarbellPlateView(
                weight: slot.weight,
                unit: unit,
                height: PlateFinish(weight: slot.weight, unit: unit).height,
                thickness: PlateFinish(weight: slot.weight, unit: unit).thickness * scale,
                showsNumeral: scale > 0.95
            )
            .transition(plateTransition(side))
        }
        return HStack(spacing: layout.plateGap) {
            if side < 0 {
                if !slots.isEmpty { collar }
                stack
            } else {
                stack
                if !slots.isEmpty { collar }
            }
        }
    }

    private func plateTransition(_ side: CGFloat) -> AnyTransition {
        .offset(x: side * 56).combined(with: .opacity)
    }

    /// Studio floor line and soft contact shadow under the plates.
    private func floor(_ layout: BarbellLayout) -> some View {
        let floorY = Self.barHeight / 2 + BarbellLayout.referenceRadius
        return ZStack(alignment: .top) {
            Ellipse()
                .fill(Color.black.opacity(colorScheme == .dark ? 0.55 : 0.28))
                .frame(width: layout.width * 0.84, height: 10)
                .blur(radius: 5)
                .offset(y: floorY - 5)
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [.clear, BFColors.borderStrong(for: colorScheme), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(height: 1)
                .offset(y: floorY)
        }
    }
}

private struct PlateSlot: Identifiable {
    let index: Int
    let weight: Double
    var id: Int { index }
}

// MARK: - Layout

private struct BarbellLayout {
    let width: CGFloat
    let barType: BarbellType

    /// Half the diameter of a full-size competition plate; sets the floor line.
    static let referenceRadius: CGFloat = 50

    let inset: CGFloat = 6
    let endCapWidth: CGFloat = 4
    let shoulderWidth: CGFloat = 5
    let collarWidth: CGFloat = 7
    let plateGap: CGFloat = 1

    var sleeveFraction: CGFloat {
        switch barType {
        case .olympic, .womens: return 0.35
        case .ezCurl: return 0.31
        case .trapBar: return 0.3
        }
    }

    var shaftThickness: CGFloat {
        switch barType {
        case .womens: return 7
        case .olympic: return 9
        case .ezCurl, .trapBar: return 8
        }
    }

    var sleeveThickness: CGFloat { 14 }

    var sleeveLength: CGFloat { (width - inset * 2) * sleeveFraction }

    /// Room for plates and collar between the outer end cap and the inner shoulder.
    var plateRunWidth: CGFloat { max(0, sleeveLength - shoulderWidth - endCapWidth) }

    func plateScale(for plates: [Double], unit: WeightUnitSetting) -> CGFloat {
        guard !plates.isEmpty else { return 1 }
        let natural = plates.reduce(CGFloat(0)) { total, weight in
            total + PlateFinish(weight: weight, unit: unit).thickness + plateGap
        }
        let available = plateRunWidth - collarWidth - 2
        return max(0.3, min(1, available / max(1, natural)))
    }
}

// MARK: - Shaft

private struct BarbellShaftCanvas: View {
    let barType: BarbellType
    let layout: BarbellLayout

    var body: some View {
        Canvas { context, size in
            draw(in: &context, size: size)
        }
    }

    // MARK: - Drawing

    private func draw(in context: inout GraphicsContext, size: CGSize) {
        let centerY = size.height / 2
        let leftShoulderX = layout.inset + layout.sleeveLength
        let rightShoulderX = size.width - layout.inset - layout.sleeveLength

        for side: CGFloat in [-1, 1] {
            let outerX = side < 0 ? layout.inset : size.width - layout.inset
            let innerX = side < 0 ? leftShoulderX : rightShoulderX
            drawSleeve(from: outerX, to: innerX, centerY: centerY, in: &context)
        }

        switch barType {
        case .olympic, .womens:
            drawStraightShaft(from: leftShoulderX, to: rightShoulderX, centerY: centerY, in: &context)
        case .ezCurl:
            drawCurvedShaft(from: leftShoulderX, to: rightShoulderX, centerY: centerY, in: &context)
        case .trapBar:
            drawHexFrame(from: leftShoulderX, to: rightShoulderX, centerY: centerY, in: &context)
        }

        for innerX in [leftShoulderX, rightShoulderX] {
            drawShoulder(innerX: innerX, isLeft: innerX == leftShoulderX, centerY: centerY, in: &context)
        }
    }

    private func chrome(_ rect: CGRect, darker: Bool = false) -> GraphicsContext.Shading {
        let stops: [Gradient.Stop] = darker
            ? [
                .init(color: Color(white: 0.82), location: 0),
                .init(color: Color(white: 0.45), location: 0.4),
                .init(color: Color(white: 0.18), location: 0.75),
                .init(color: Color(white: 0.5), location: 1)
            ]
            : [
                .init(color: Color(white: 0.99), location: 0),
                .init(color: Color(white: 0.7), location: 0.3),
                .init(color: Color(white: 0.36), location: 0.66),
                .init(color: Color(white: 0.78), location: 1)
            ]
        return .linearGradient(
            Gradient(stops: stops),
            startPoint: CGPoint(x: rect.midX, y: rect.minY),
            endPoint: CGPoint(x: rect.midX, y: rect.maxY)
        )
    }

    private func drawSleeve(
        from outerX: CGFloat, to innerX: CGFloat, centerY: CGFloat,
        in context: inout GraphicsContext
    ) {
        let thickness = layout.sleeveThickness
        let rect = CGRect(
            x: min(outerX, innerX), y: centerY - thickness / 2,
            width: abs(innerX - outerX), height: thickness
        )
        context.fill(Path(roundedRect: rect, cornerRadius: 3), with: chrome(rect))
        var glint = Path()
        glint.move(to: CGPoint(x: rect.minX + 3, y: rect.minY + 2.2))
        glint.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY + 2.2))
        context.stroke(glint, with: .color(.white.opacity(0.7)), style: StrokeStyle(lineWidth: 1, lineCap: .round))
    }

    /// Raised collar flange where the sleeve meets the grip shaft.
    private func drawShoulder(innerX: CGFloat, isLeft: Bool, centerY: CGFloat, in context: inout GraphicsContext) {
        let rect = CGRect(
            x: isLeft ? innerX - layout.shoulderWidth : innerX,
            y: centerY - 13,
            width: layout.shoulderWidth,
            height: 26
        )
        context.fill(Path(roundedRect: rect, cornerRadius: 2), with: chrome(rect, darker: true))
        context.stroke(Path(roundedRect: rect, cornerRadius: 2), with: .color(.black.opacity(0.35)), lineWidth: 0.6)
    }

    private func drawStraightShaft(
        from startX: CGFloat, to endX: CGFloat, centerY: CGFloat,
        in context: inout GraphicsContext
    ) {
        let thickness = layout.shaftThickness
        let rect = CGRect(x: startX, y: centerY - thickness / 2, width: endX - startX, height: thickness)
        context.fill(Path(rect), with: chrome(rect))

        // Knurled grip zones either side of the smooth center.
        let span = endX - startX
        let knurlLength = span * 0.3
        let centerX = (startX + endX) / 2
        for zone in [centerX - span * 0.08 - knurlLength, centerX + span * 0.08] {
            drawKnurl(x: zone, length: knurlLength, centerY: centerY, thickness: thickness, in: &context)
        }
        var center = Path()
        center.move(to: CGPoint(x: centerX, y: centerY - thickness / 2))
        center.addLine(to: CGPoint(x: centerX, y: centerY + thickness / 2))
        context.stroke(center, with: .color(.black.opacity(0.5)), lineWidth: 1)
    }

    private func drawKnurl(
        x originX: CGFloat, length: CGFloat, centerY: CGFloat, thickness: CGFloat,
        in context: inout GraphicsContext
    ) {
        var ticks = Path()
        var position = originX
        while position < originX + length {
            ticks.move(to: CGPoint(x: position, y: centerY - thickness / 2 + 0.6))
            ticks.addLine(to: CGPoint(x: position + 1, y: centerY + thickness / 2 - 0.6))
            position += 2.2
        }
        context.stroke(ticks, with: .color(.black.opacity(0.38)), lineWidth: 0.5)
    }

    /// EZ-curl W-shaped shaft built from layered strokes for a tube-like highlight.
    private func drawCurvedShaft(
        from startX: CGFloat, to endX: CGFloat, centerY: CGFloat,
        in context: inout GraphicsContext
    ) {
        let centerX = (startX + endX) / 2
        let span = endX - startX
        let bend = span * 0.12
        let path = shaftPath(points: [
            CGPoint(x: startX, y: centerY),
            CGPoint(x: centerX - span * 0.3, y: centerY),
            CGPoint(x: centerX - span * 0.17, y: centerY - 9),
            CGPoint(x: centerX - bend * 0.2, y: centerY + 9),
            CGPoint(x: centerX + bend * 0.2, y: centerY + 9),
            CGPoint(x: centerX + span * 0.17, y: centerY - 9),
            CGPoint(x: centerX + span * 0.3, y: centerY),
            CGPoint(x: endX, y: centerY)
        ])
        strokeTube(path, width: layout.shaftThickness, in: &context)
    }

    /// Trap-bar hex frame with knurled side handles.
    private func drawHexFrame(
        from startX: CGFloat, to endX: CGFloat, centerY: CGFloat,
        in context: inout GraphicsContext
    ) {
        let centerX = (startX + endX) / 2
        let halfWidth = (endX - startX) * 0.42
        let halfHeight: CGFloat = 32
        let inner = halfWidth * 0.55
        let hex = shaftPath(points: [
            CGPoint(x: centerX - halfWidth, y: centerY),
            CGPoint(x: centerX - inner, y: centerY - halfHeight),
            CGPoint(x: centerX + inner, y: centerY - halfHeight),
            CGPoint(x: centerX + halfWidth, y: centerY),
            CGPoint(x: centerX + inner, y: centerY + halfHeight),
            CGPoint(x: centerX - inner, y: centerY + halfHeight),
            CGPoint(x: centerX - halfWidth, y: centerY)
        ])
        let leftStub = shaftPath(points: [CGPoint(x: startX, y: centerY), CGPoint(x: centerX - halfWidth, y: centerY)])
        let rightStub = shaftPath(points: [CGPoint(x: centerX + halfWidth, y: centerY), CGPoint(x: endX, y: centerY)])
        for path in [leftStub, rightStub, hex] {
            strokeTube(path, width: layout.shaftThickness - 1, in: &context)
        }
        for handleX in [centerX - halfWidth * 0.5, centerX + halfWidth * 0.5] {
            let handle = CGRect(x: handleX - 3, y: centerY - halfHeight + 2, width: 6, height: halfHeight * 2 - 4)
            context.fill(Path(roundedRect: handle, cornerRadius: 2.5), with: .linearGradient(
                Gradient(colors: [Color(white: 0.98), Color(white: 0.4), Color(white: 0.72)]),
                startPoint: CGPoint(x: handle.minX, y: handle.midY),
                endPoint: CGPoint(x: handle.maxX, y: handle.midY)
            ))
            var ticks = Path()
            var position = handle.minY + 3
            while position < handle.maxY - 3 {
                ticks.move(to: CGPoint(x: handle.minX + 0.8, y: position))
                ticks.addLine(to: CGPoint(x: handle.maxX - 0.8, y: position + 1))
                position += 2.2
            }
            context.stroke(ticks, with: .color(.black.opacity(0.38)), lineWidth: 0.5)
        }
    }

    private func shaftPath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        return path
    }

    /// Fakes a cylindrical highlight by stacking narrowing, lightening strokes.
    private func strokeTube(_ path: Path, width: CGFloat, in context: inout GraphicsContext) {
        let style = { (lineWidth: CGFloat) in StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round) }
        context.stroke(path, with: .color(Color(white: 0.3)), style: style(width))
        context.stroke(
            path.offsetBy(dx: 0, dy: -width * 0.1),
            with: .color(Color(white: 0.72)),
            style: style(width * 0.62)
        )
        context.stroke(
            path.offsetBy(dx: 0, dy: -width * 0.22),
            with: .color(.white.opacity(0.9)),
            style: style(width * 0.2)
        )
    }
}

// MARK: - Plates

/// Color, size, and thickness tiers for competition bumper plates.
private struct PlateFinish {
    let base: Color
    let highlight: Color
    let shadow: Color
    let ring: Color
    let height: CGFloat
    let thickness: CGFloat
    let isLarge: Bool

    init(weight: Double, unit: WeightUnitSetting) {
        let pounds = WeightUnitSetting.lbs.convert(weight, from: unit)
        switch pounds {
        case 40...:
            // 45 lb / 20–25 kg: competition red with a gold ring.
            self.init(
                base: Color(red: 0.74, green: 0.13, blue: 0.12), highlight: Color(red: 0.96, green: 0.38, blue: 0.32),
                shadow: Color(red: 0.32, green: 0.04, blue: 0.05), ring: BFColors.yellowBright,
                height: 100, thickness: 14, isLarge: true
            )
        case 30...:
            // 35 lb / 15 kg: blue-slate.
            self.init(
                base: Color(red: 0.21, green: 0.33, blue: 0.52), highlight: Color(red: 0.46, green: 0.6, blue: 0.8),
                shadow: Color(red: 0.07, green: 0.12, blue: 0.24), ring: Color(red: 0.78, green: 0.85, blue: 0.94),
                height: 88, thickness: 12, isLarge: true
            )
        case 20...:
            // 25 lb / 10 kg: amber.
            self.init(
                base: BFColors.identity, highlight: BFColors.yellowBright,
                shadow: BFColors.yellowDim, ring: Color.white.opacity(0.85),
                height: 76, thickness: 10, isLarge: true
            )
        case 10...:
            // 10 lb / 5 kg: silver graphite.
            self.init(
                base: Color(white: 0.5), highlight: Color(white: 0.84),
                shadow: Color(white: 0.14), ring: Color(white: 0.96),
                height: 60, thickness: 8, isLarge: false
            )
        case 5...:
            // 5 lb / 2.5 kg: compact steel.
            self.init(
                base: Color(red: 0.6, green: 0.63, blue: 0.68), highlight: Color(red: 0.92, green: 0.94, blue: 0.97),
                shadow: Color(red: 0.24, green: 0.26, blue: 0.3), ring: Color.white.opacity(0.9),
                height: 48, thickness: 6, isLarge: false
            )
        default:
            // Fractional change plates.
            self.init(
                base: Color(red: 0.72, green: 0.74, blue: 0.78), highlight: Color.white,
                shadow: Color(red: 0.34, green: 0.36, blue: 0.4), ring: Color.white,
                height: 38, thickness: 5, isLarge: false
            )
        }
    }

    private init(
        base: Color, highlight: Color, shadow: Color, ring: Color,
        height: CGFloat, thickness: CGFloat, isLarge: Bool
    ) {
        self.base = base
        self.highlight = highlight
        self.shadow = shadow
        self.ring = ring
        self.height = height
        self.thickness = thickness
        self.isLarge = isLarge
    }
}

/// A beveled bumper plate seen edge-on: vertical metallic shading, colored ring, steel hub, stamped weight.
private struct BarbellPlateView: View {
    let weight: Double
    let unit: WeightUnitSetting
    let height: CGFloat
    let thickness: CGFloat
    var showsNumeral = true

    var body: some View {
        let finish = PlateFinish(weight: weight, unit: unit)
        let corner = min(thickness * 0.4, 4)
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        return ZStack {
            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: finish.highlight, location: 0),
                        .init(color: finish.base, location: 0.3),
                        .init(color: finish.base, location: 0.55),
                        .init(color: finish.shadow, location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            Rectangle()
                .fill(finish.ring.opacity(0.8))
                .frame(width: max(1, thickness * 0.2), height: height - corner * 2)
            hub
            if showsNumeral, finish.isLarge, thickness >= 9 {
                Text(BFFormat.trimmed(weight))
                    .font(.system(size: min(thickness * 0.66, 9), weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .fixedSize()
                    .rotationEffect(.degrees(-90))
                    .offset(y: -height * 0.3)
            }
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.6), Color.white.opacity(0.05), Color.black.opacity(0.45)],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                lineWidth: 0.8
            )
        }
        .frame(width: thickness, height: height)
        .shadow(color: .black.opacity(0.3), radius: 1.5, x: 0, y: 1)
    }

    private var hub: some View {
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(white: 0.98), Color(white: 0.46), Color(white: 0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(width: thickness + 1, height: max(8, height * 0.15))
    }
}

/// Metal spring clip locking the plates onto the sleeve.
private struct SpringCollarView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.96), Color(white: 0.5), Color(white: 0.18), Color(white: 0.7)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 7, height: 24)
            VStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { _ in
                    Rectangle()
                        .fill(Color.black.opacity(0.35))
                        .frame(width: 7, height: 0.7)
                    Spacer(minLength: 0)
                }
            }
            .frame(width: 7, height: 20)
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(Color(white: 0.85))
                .frame(width: 3, height: 5)
                .offset(y: -14)
        }
    }
}

#Preview {
    PlateCalculatorSheet(unit: .lbs)
}
