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
            Picker("Bar type", selection: $barType) {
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
        let maxPlate = expanded.max() ?? 1
        let plateWidth: CGFloat = expanded.count > 12 ? 5 : (expanded.count > 8 ? 7 : 10)
        return ZStack {
            Capsule()
                .fill(BFColors.surfaceRaised(for: colorScheme))
                .frame(height: 8)
                .padding(.horizontal, BFSpacing.xs)

            HStack(spacing: 0) {
                plateStack(Array(expanded.reversed()), maxPlate: maxPlate, plateWidth: plateWidth)
                Spacer(minLength: BFSpacing.sm)
                plateStack(expanded, maxPlate: maxPlate, plateWidth: plateWidth)
            }
            .padding(.horizontal, BFSpacing.md)

            if expanded.isEmpty {
                Text("Just the bar")
                    .font(BFTypography.captionEmphasis)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }
        }
        .frame(height: 104)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                .fill(BFColors.surfaceRaised(for: colorScheme).opacity(0.45))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Barbell load")
        .accessibilityValue(diagramAccessibilityValue(expanded))
    }

    private func plateStack(_ plates: [Double], maxPlate: Double, plateWidth: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(plates.enumerated()), id: \.offset) { _, weight in
                plateShape(weight: weight, maxPlate: maxPlate, plateWidth: plateWidth)
            }
        }
    }

    private func plateShape(weight: Double, maxPlate: Double, plateWidth: CGFloat) -> some View {
        let ratio = maxPlate > 0 ? min(1, max(0, weight / maxPlate)) : 0
        let height = 28 + ratio * 60
        return RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(plateColor(for: weight))
            .frame(width: plateWidth, height: height)
            .overlay {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(BFColors.background(for: colorScheme).opacity(0.25), lineWidth: 1)
            }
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
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(plateColor(for: plate.weight))
                .frame(width: 10, height: 28)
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
        targetWeight = (next * 4).rounded() / 4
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

    /// Color-codes plates across the yellow ladder and neutral ink tokens.
    private func plateColor(for weight: Double) -> Color {
        let lbs = WeightUnitSetting.lbs.convert(weight, from: unit)
        if lbs >= 40 { return BFColors.identity }
        if lbs >= 30 { return BFColors.yellowBright }
        if lbs >= 20 { return BFColors.yellowDeep }
        if lbs >= 10 { return BFColors.yellowDim }
        if lbs >= 5 { return BFColors.textSecondary(for: colorScheme) }
        return BFColors.textTertiary(for: colorScheme)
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

#Preview {
    PlateCalculatorSheet(unit: .lbs)
}
