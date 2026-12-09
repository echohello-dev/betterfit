import BetterFit
import SwiftUI

struct GymSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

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
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    equipmentQuickActions
                        .padding(.top, BFSpacing.md)

                    VStack(alignment: .leading, spacing: 0) {
                        locationsSection
                        equipmentSection
                    }
                    .padding(.horizontal, BFSpacing.pageHorizontal)
                }
                .padding(.bottom, BFSpacing.lg)
            }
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

    // MARK: - Locations

    private var locationsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            BFSectionRule(
                label: "Locations",
                trailing: "\(profiles.profiles.count) saved"
            )

            ForEach(profiles.profiles) { profile in
                locationRow(profile)
            }

            BFAddRow(label: "Add a location") {
                renamingID = nil
                draftName = ""
                isEditingLocation = true
            }
            .accessibilityIdentifier("gym-add-location")
        }
    }

    private func locationRow(_ profile: GymProfile) -> some View {
        let isActive = profile.id == profiles.activeID
        return HStack(spacing: 0) {
            Button {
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
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("gym-location-row")
            .accessibilityLabel(profile.name)
            .accessibilityValue(isActive ? "Active" : "")
            .accessibilityAddTraits(isActive ? .isSelected : [])

            Menu {
                Button {
                    renamingID = profile.id
                    draftName = profile.name
                    isEditingLocation = true
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                if profiles.profiles.count > 1 {
                    Button(role: .destructive) {
                        profiles.remove(profile.id)
                        commit()
                    } label: {
                        Label("Remove", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(BFColors.textSecondary(for: scheme))
                    .frame(width: BFControlSize.minTapTarget, height: BFControlSize.minTapTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Manage \(profile.name)")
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
                equipmentRow(equipment)
            }

            Text("BetterFit looks for swaps when an exercise needs equipment you don’t have.")
                .font(BFTypography.footnote)
                .foregroundStyle(BFColors.textSecondary(for: scheme))
                .padding(.top, BFSpacing.lg)
        }
    }

    private func equipmentRow(_ equipment: Equipment) -> some View {
        let isAvailable = profiles.availableEquipment.contains(equipment)
        return Button {
            profiles.toggle(equipment, for: profiles.activeID)
            commit()
        } label: {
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

    // MARK: - Persistence

    private func commit() {
        store.save(profiles)
        onEquipmentChange(profiles.availableEquipment)
    }
}
