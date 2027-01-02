import BetterFit
import SwiftUI

// MARK: - Muscle Recovery Override Sheet

/// Native sheet to manually set one muscle group's recovery percentage.
struct MuscleRecoverySheet: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let region: BodyRegion
    let regionName: String
    let initialPercentage: Double
    let onSave: (Double) -> Void

    @State private var percentage: Double

    init(
        region: BodyRegion,
        regionName: String,
        initialPercentage: Double,
        onSave: @escaping (Double) -> Void
    ) {
        self.region = region
        self.regionName = regionName
        self.initialPercentage = initialPercentage
        self.onSave = onSave
        _percentage = State(initialValue: initialPercentage)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: BFSpacing.xl) {
                Text("\(Int(percentage.rounded()))% recovered")
                    .font(BFTypography.title2)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))

                Slider(value: $percentage, in: 0...100, step: 1)
                    .tint(BFColors.accent)
                    .accessibilityIdentifier("recovery-override-slider")

                HStack(spacing: BFSpacing.sm) {
                    presetButton("Fresh 100%", value: 100)
                    presetButton("Recovering 60%", value: 60)
                    presetButton("Fatigued 20%", value: 20)
                }

                Spacer()

                Button {
                    onSave(percentage)
                    dismiss()
                } label: {
                    Text("Save")
                        .font(BFTypography.bodyEmphasis)
                        .foregroundStyle(BFColors.identityInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: BFControlSize.buttonLarge)
                        .background(BFColors.accent, in: RoundedRectangle(cornerRadius: BFRadius.button))
                }
                .accessibilityIdentifier("recovery-override-save")
            }
            .padding(BFSpacing.pageHorizontal)
            .navigationTitle(regionName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Presets

    private func presetButton(_ label: String, value: Double) -> some View {
        Button(label) { percentage = value }
            .font(BFTypography.captionEmphasis)
            .foregroundStyle(BFColors.textPrimary(for: colorScheme))
            .padding(.horizontal, BFSpacing.md)
            .padding(.vertical, BFSpacing.sm)
            .background(
                BFColors.surfaceRaised(for: colorScheme),
                in: RoundedRectangle(cornerRadius: BFRadius.pill)
            )
    }
}
