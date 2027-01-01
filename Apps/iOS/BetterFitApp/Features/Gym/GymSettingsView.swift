import BetterFit
import SwiftUI

struct GymSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @AppStorage(WeightUnitSetting.storageKey) private var weightUnitRaw = WeightUnitSetting.lbs.rawValue

    @Binding var profiles: GymProfileSet
    let onEquipmentChange: (Set<Equipment>) -> Void
    @State private var renamingID: UUID?
    @State private var draftName = ""
    @State private var isEditingLocation = false

    private let store: GymProfileStore

    init(
        profiles: Binding<GymProfileSet>,
        store: GymProfileStore = GymProfileStore(),
        onEquipmentChange: @escaping (Set<Equipment>) -> Void
    ) {
        _profiles = profiles
        self.store = store
        self.onEquipmentChange = onEquipmentChange
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            List {
                header.bfLedgerListRow(inset: 0)
                equipmentQuickActions
                    .padding(.top, BFSpacing.md)
                    .bfLedgerListRow(inset: 0)
                presetsSection
                    .bfLedgerListRow(inset: 0)
                locationsSection
                equipmentSection
                    .padding(.bottom, BFSpacing.sm)
                    .bfLedgerListRow()
                weightsSection
                    .padding(.bottom, BFSpacing.lg)
                    .bfLedgerListRow()
            }
            .bfLedgerList()
            .bfPageBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                dock
            }
            .alert(renamingID == nil ? "Add a location" : "Rename location", isPresented: $isEditingLocation) {
                TextField("Location name", text: $draftName)
                Button("Cancel", role: .cancel) {}
                Button("Save", action: saveLocationName)
                    .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .accessibilityIdentifier("gym-settings")
    }

    // MARK: - Header

    private var header: some View {
        BFHeaderBlock(
            eyebrow: "Training location",
            title: profiles.active.name,
            specs: [
                BFSpecItem(value: "\(profiles.availableEquipment.count)", label: "Equipment"),
                BFSpecItem(value: "\(profiles.profiles.count)", label: "Locations")
            ]
        )
    }

    // MARK: - Dock

    private var dock: some View {
        BFGlassDock {
            BFDockPrimaryButton(
                title: "Done",
                systemImage: nil,
                standalone: false
            ) {
                dismiss()
            }
            .accessibilityIdentifier("gym-settings-done")
        }
        .padding(.bottom, BFSpacing.sm)
    }

    // MARK: - Presets

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(label: "Quick Add Gym from Preset", trailing: "1 tap")
                .padding(.horizontal, BFSpacing.pageHorizontal)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: BFSpacing.sm) {
                    ForEach(GymPreset.allCases) { preset in
                        GymPresetButton(preset: preset) {
                            profiles.add(preset)
                            commit()
                        }
                    }
                }
                .padding(.horizontal, BFSpacing.pageHorizontal)
            }
        }
    }

    // MARK: - Locations

    @ViewBuilder
    private var locationsSection: some View {
        BFSectionRule(label: "Locations", trailing: "\(profiles.profiles.count) saved · Swipe to edit")
            .bfLedgerListRow()

        ForEach(profiles.profiles) { profile in
            locationRow(profile)
                .bfLedgerListRow()
        }

        BFAddRow(label: "Add a location") {
            renamingID = nil
            draftName = ""
            isEditingLocation = true
        }
        .accessibilityIdentifier("gym-add-location")
        .bfLedgerListRow()
    }

    private func locationRow(_ profile: GymProfile) -> some View {
        let isActive = profile.id == profiles.activeID
        return Button {
            profiles.select(profile.id)
            commit()
        } label: {
            BFLedgerRow(
                systemImage: "mappin.and.ellipse",
                title: profile.name,
                meta: "\(profile.equipment.count) of \(Equipment.allCases.count) equipment",
                accentEdge: isActive
            ) {
                if isActive {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(BFColors.accentText(for: scheme))
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("gym-location-row")
        .accessibilityLabel(profile.name)
        .accessibilityValue(isActive ? "Active" : "")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .swipeActions(edge: .leading) {
            Button {
                renamingID = profile.id
                draftName = profile.name
                isEditingLocation = true
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            .tint(BFColors.textSecondary(for: .light))
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if profiles.profiles.count > 1 {
                Button(role: .destructive) {
                    profiles.remove(profile.id)
                    commit()
                } label: {
                    Label("Remove", systemImage: "trash")
                }
                .tint(BFColors.surfaceRaised(for: .dark))
            }
        }
    }

    private func saveLocationName() {
        if let renamingID {
            profiles.rename(renamingID, to: draftName)
        } else {
            profiles.add(name: draftName)
        }
        commit()
    }

    // MARK: - Equipment

    private var equipmentQuickActions: some View {
        BFQuickActions(items: [
            BFQuickAction(systemImage: "figure.stand", label: "Bodyweight only") {
                profiles.setEquipment([.bodyweight], for: profiles.activeID)
                commit()
            },
            BFQuickAction(systemImage: "checkmark.circle", label: "Select all") {
                profiles.setEquipment(Set(Equipment.allCases), for: profiles.activeID)
                commit()
            }
        ])
    }

    private var equipmentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(
                label: "Equipment",
                trailing: "\(profiles.availableEquipment.count) of \(Equipment.allCases.count)"
            )

            ForEach(Equipment.allCases, id: \.self) { equipment in
                GymEquipmentRow(equipment: equipment, isAvailable: profiles.availableEquipment.contains(equipment)) {
                    profiles.toggle(equipment, for: profiles.activeID)
                    commit()
                }
            }

            Text("BetterFit looks for swaps when an exercise needs equipment you don’t have.")
                .font(BFTypography.footnote)
                .foregroundStyle(BFColors.textSecondary(for: scheme))
                .padding(.top, BFSpacing.lg)
        }
    }

    // MARK: - Persistence

    private func commit() {
        store.save(profiles)
        onEquipmentChange(profiles.availableEquipment)
    }
}

// MARK: - Available weights

private extension GymSettingsView {
    var weightsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(label: "Available Weights", trailing: weightUnitLabel)
            barWeightRow
            maxDumbbellRow
            incrementRow
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("gym-weights-section")
    }

    var barWeightRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Barbell")
                    .font(BFTypography.bodyEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: scheme))
                Spacer(minLength: BFSpacing.sm)
                Text("Bar weight")
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: scheme))
            }

            HStack(spacing: BFSpacing.sm) {
                ForEach(barWeightOptions) { option in
                    BFChip(
                        title: option.label(for: weightUnit),
                        isSelected: isSelectedOption(
                            kilograms: option.kilograms,
                            current: profiles.active.barWeightKg,
                            options: barWeightOptions.map(\.kilograms)
                        )
                    ) {
                        profiles.setWeightSettings(barWeightKg: option.kilograms, for: profiles.activeID)
                        commit()
                    }
                    .accessibilityIdentifier("gym-bar-weight-\(option.id)")
                }
            }
        }
        .padding(.vertical, BFSpacing.md)
        .overlay(alignment: .top) { weightRowSeparator }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("gym-bar-weight")
    }

    var maxDumbbellRow: some View {
        HStack(spacing: BFSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Max dumbbell")
                    .font(BFTypography.bodyEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: scheme))
                Text("Heaviest available · \(formattedWeight(displayedMaxDumbbell))")
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: scheme))
            }

            Spacer(minLength: BFSpacing.sm)

            Stepper(
                "Max dumbbell",
                value: maxDumbbellBinding,
                in: maxDumbbellRange,
                step: maxDumbbellStep
            )
            .labelsHidden()
            .tint(BFColors.accent)
            .accessibilityIdentifier("gym-max-dumbbell")
            .accessibilityValue(formattedWeight(displayedMaxDumbbell))
        }
        .padding(.vertical, BFSpacing.md)
        .overlay(alignment: .top) { weightRowSeparator }
    }

    var incrementRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Weight increment")
                    .font(BFTypography.bodyEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: scheme))
                Spacer(minLength: BFSpacing.sm)
                Text("Per step")
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: scheme))
            }

            HStack(spacing: BFSpacing.sm) {
                ForEach(incrementOptions) { option in
                    BFChip(
                        title: option.label(for: weightUnit),
                        isSelected: isSelectedOption(
                            kilograms: option.kilograms,
                            current: profiles.active.weightIncrementKg,
                            options: incrementOptions.map(\.kilograms)
                        )
                    ) {
                        profiles.setWeightSettings(weightIncrementKg: option.kilograms, for: profiles.activeID)
                        commit()
                    }
                    .accessibilityIdentifier("gym-increment-\(option.id)")
                }
            }
        }
        .padding(.vertical, BFSpacing.md)
        .overlay(alignment: .top) { weightRowSeparator }
    }

    var weightRowSeparator: some View {
        Rectangle()
            .fill(BFColors.separator(for: scheme))
            .frame(height: 1)
    }

    var weightUnit: WeightUnitSetting {
        WeightUnitSetting(rawValue: weightUnitRaw) ?? .lbs
    }

    var weightUnitLabel: String {
        weightUnit == .kg ? "Shown in kg" : "Shown in lb"
    }

    var barWeightOptions: [WeightOption] {
        [
            WeightOption(id: "20", kilograms: 20.0, kgLabel: "20 kg", lbLabel: "45 lb"),
            WeightOption(id: "15", kilograms: 15.0, kgLabel: "15 kg", lbLabel: "35 lb")
        ]
    }

    var incrementOptions: [WeightOption] {
        switch weightUnit {
        case .kg:
            return [
                WeightOption(id: "1.25kg", kilograms: 1.25, kgLabel: "1.25 kg", lbLabel: "1.25 kg"),
                WeightOption(id: "2.5kg", kilograms: 2.5, kgLabel: "2.5 kg", lbLabel: "2.5 kg"),
                WeightOption(id: "5kg", kilograms: 5.0, kgLabel: "5 kg", lbLabel: "5 kg")
            ]
        case .lbs:
            return [
                WeightOption(
                    id: "2.5lb",
                    kilograms: WeightUnitSetting.kg.convert(2.5, from: .lbs),
                    kgLabel: "2.5 lb",
                    lbLabel: "2.5 lb"
                ),
                WeightOption(
                    id: "5lb",
                    kilograms: WeightUnitSetting.kg.convert(5.0, from: .lbs),
                    kgLabel: "5 lb",
                    lbLabel: "5 lb"
                ),
                WeightOption(
                    id: "10lb",
                    kilograms: WeightUnitSetting.kg.convert(10.0, from: .lbs),
                    kgLabel: "10 lb",
                    lbLabel: "10 lb"
                )
            ]
        }
    }

    func isSelectedOption(kilograms: Double, current: Double, options: [Double]) -> Bool {
        guard let nearest = options.min(by: { abs($0 - current) < abs($1 - current) }) else {
            return false
        }
        return abs(nearest - kilograms) < 0.0001
    }

    var maxDumbbellStep: Double {
        weightUnit == .kg ? 2.5 : 5.0
    }

    var maxDumbbellRange: ClosedRange<Double> {
        weightUnit == .kg ? 0...100 : 0...220
    }

    var displayedMaxDumbbell: Double {
        let displayValue = weightUnit.convert(profiles.active.maxDumbbellKg, from: .kg)
        return snapped(displayValue, step: maxDumbbellStep)
    }

    var maxDumbbellBinding: Binding<Double> {
        Binding(
            get: { displayedMaxDumbbell },
            set: { newValue in
                let displayValue = snapped(newValue, step: maxDumbbellStep)
                let kilograms = WeightUnitSetting.kg.convert(displayValue, from: weightUnit)
                profiles.setWeightSettings(maxDumbbellKg: kilograms, for: profiles.activeID)
                commit()
            }
        )
    }

    func snapped(_ value: Double, step: Double) -> Double {
        guard step > 0 else { return value }
        return (value / step).rounded() * step
    }

    func formattedWeight(_ displayValue: Double) -> String {
        let unitLabel = weightUnit == .kg ? "kg" : "lb"
        return "\(BFFormat.trimmed(displayValue)) \(unitLabel)"
    }
}

// MARK: - Preset button

private struct GymPresetButton: View {
    @Environment(\.colorScheme) private var scheme

    let preset: GymPreset
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: preset.iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BFColors.accentText(for: scheme))
                    .accessibilityHidden(true)
                Text(preset.displayName)
                    .font(BFTypography.footnoteEmphasis)
                    .foregroundStyle(BFColors.textPrimary(for: scheme))
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(height: BFControlSize.minTapTarget)
            .background(
                Capsule(style: .continuous)
                    .fill(BFColors.surfaceRaised(for: scheme))
            )
            .overlay {
                Capsule(style: .continuous)
                    .stroke(BFColors.border(for: scheme), lineWidth: 1)
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("gym-preset-\(preset.rawValue)")
        .accessibilityLabel(preset.displayName)
        .accessibilityValue(preset.subtitle)
        .accessibilityHint("Adds this gym and makes it active")
    }
}

// MARK: - Weight option

private struct WeightOption: Identifiable {
    let id: String
    let kilograms: Double
    let kgLabel: String
    let lbLabel: String

    func label(for unit: WeightUnitSetting) -> String {
        unit == .kg ? kgLabel : lbLabel
    }
}
