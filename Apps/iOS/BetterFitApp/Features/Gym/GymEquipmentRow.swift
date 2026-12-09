import BetterFit
import SwiftUI

struct GymEquipmentRow: View {
    @Environment(\.colorScheme) private var scheme

    let equipment: Equipment
    let isAvailable: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            BFLedgerRow(
                systemImage: equipment.systemImage,
                title: equipment.label,
                meta: equipment.detail,
                dim: !isAvailable
            ) {
                Image(systemName: isAvailable ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(
                        isAvailable
                            ? BFColors.accentText(for: scheme)
                            : BFColors.textTertiary(for: scheme)
                    )
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("gym-equipment-\(equipment.rawValue)")
        .accessibilityLabel(equipment.label)
        .accessibilityValue(isAvailable ? "Available" : "Not available")
        .accessibilityAddTraits(isAvailable ? .isSelected : [])
    }
}
