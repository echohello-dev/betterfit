import BetterFit
import SwiftUI

// MARK: - Exertion Rating Control

/// Compact "How hard was this exercise?" chip selector.
struct ExertionRatingControl: View {
    @Binding var rating: ExertionRating?
    @Environment(\.colorScheme) private var colorScheme

    init(rating: Binding<ExertionRating?>) {
        _rating = rating
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            Text("How hard was this exercise?")
                .font(BFTypography.footnoteEmphasis)
                .foregroundStyle(BFColors.textSecondary(for: colorScheme))

            HStack(spacing: BFSpacing.xs) {
                ForEach(ExertionRating.allCases, id: \.self) { option in
                    chip(option)
                }
            }

            if let rating {
                Text(rating.detail)
                    .font(BFTypography.caption)
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exertion-rating-control")
    }

    private func chip(_ option: ExertionRating) -> some View {
        let isSelected = rating == option
        return Button {
            rating = isSelected ? nil : option
        } label: {
            Text(chipTitle(option))
                .font(BFTypography.footnoteEmphasis)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .padding(.vertical, BFSpacing.sm)
                .background(
                    Capsule(style: .continuous)
                        .fill(isSelected ? BFColors.accent : BFColors.surfaceRaised(for: colorScheme))
                )
                .overlay {
                    if !isSelected {
                        Capsule(style: .continuous)
                            .stroke(BFColors.border(for: colorScheme), lineWidth: 1)
                    }
                }
                .foregroundStyle(isSelected ? BFColors.accentInk : BFColors.textPrimary(for: colorScheme))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("exertion-option-\(option.rawValue)")
    }

    private func chipTitle(_ option: ExertionRating) -> String {
        option == .maxEffort ? "Max" : option.displayName
    }
}

// MARK: - Set Type Badge Menu

/// Tappable set-type badge. Tap cycles W → • → D → F; long press picks directly.
struct SetTypeBadgeMenu: View {
    @Binding var setType: SetType
    let index: Int
    var onChange: ((SetType) -> Void)?

    @Environment(\.colorScheme) private var colorScheme

    init(
        setType: Binding<SetType>,
        index: Int = 0,
        onChange: ((SetType) -> Void)? = nil
    ) {
        _setType = setType
        self.index = index
        self.onChange = onChange
    }

    var body: some View {
        Menu {
            ForEach(SetType.allCases, id: \.self) { type in
                Button {
                    select(type)
                } label: {
                    Label(type.displayName, systemImage: setType == type ? "checkmark" : iconName(for: type))
                }
            }
        } label: {
            badge
        } primaryAction: {
            advance()
        }
        .accessibilityLabel("Set type")
        .accessibilityValue(setType.displayName)
        .accessibilityIdentifier("set-type-badge-\(index)")
    }

    private var badge: some View {
        Text(setType.badgeLabel)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(badgeForeground)
            .frame(width: 30, height: 30)
            .background(Circle().fill(badgeBackground))
            .overlay {
                Circle().stroke(badgeBorder, lineWidth: 1)
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private var badgeBackground: Color {
        switch setType {
        case .warmup:
            return BFColors.accentSurface
        case .normal:
            return BFColors.surfaceRaised(for: colorScheme)
        case .dropSet:
            return BFColors.yellowBright.opacity(0.35)
        case .failure:
            return BFColors.textPrimary(for: colorScheme)
        }
    }

    private var badgeForeground: Color {
        switch setType {
        case .warmup:
            return BFColors.accentText(for: colorScheme)
        case .normal:
            return BFColors.textSecondary(for: colorScheme)
        case .dropSet:
            return BFColors.textPrimary(for: colorScheme)
        case .failure:
            return BFColors.background(for: colorScheme)
        }
    }

    private var badgeBorder: Color {
        switch setType {
        case .warmup:
            return BFColors.accent.opacity(0.45)
        case .normal:
            return BFColors.border(for: colorScheme)
        case .dropSet:
            return BFColors.yellowDeep.opacity(0.6)
        case .failure:
            return BFColors.textPrimary(for: colorScheme)
        }
    }

    private func iconName(for type: SetType) -> String {
        switch type {
        case .warmup: return "flame"
        case .normal: return "circle.fill"
        case .dropSet: return "arrow.down.right"
        case .failure: return "exclamationmark.triangle"
        }
    }

    private func advance() {
        guard let currentIndex = SetType.allCases.firstIndex(of: setType) else {
            select(.normal)
            return
        }
        let nextIndex = SetType.allCases.index(after: currentIndex)
        let next = nextIndex < SetType.allCases.endIndex ? SetType.allCases[nextIndex] : SetType.allCases[0]
        select(next)
    }

    private func select(_ type: SetType) {
        setType = type
        onChange?(type)
    }
}

// MARK: - Exercise Note Field

/// Collapsible inline note editor backed by `ExerciseNoteStore`.
struct ExerciseNoteField: View {
    let exerciseName: String
    @Binding var note: String

    private let store: ExerciseNoteStore
    @Environment(\.colorScheme) private var colorScheme
    @State private var isExpanded: Bool
    @FocusState private var isFocused: Bool

    init(
        exerciseName: String,
        note: Binding<String>,
        store: ExerciseNoteStore = ExerciseNoteStore(),
        initiallyExpanded: Bool = true
    ) {
        self.exerciseName = exerciseName
        _note = note
        self.store = store
        _isExpanded = State(initialValue: initiallyExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BFSpacing.sm) {
            header
            if isExpanded {
                editor
            }
        }
        .onAppear {
            loadStoredNoteIfNeeded()
        }
        .onChange(of: note) { _, newValue in
            store.setNote(newValue, for: exerciseName)
        }
    }

    private var header: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: BFSpacing.sm) {
                Image(systemName: "note.text")
                    .font(.system(size: 13, weight: .semibold))
                Text("Notes")
                    .font(BFTypography.footnoteEmphasis)
                if !isExpanded, !trimmedNote.isEmpty {
                    Text(trimmedNote)
                        .font(BFTypography.caption)
                        .lineLimit(1)
                        .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                }
                Spacer(minLength: 0)
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
            }
            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? "Collapse notes" : "Expand notes")
        .accessibilityIdentifier("exercise-note-toggle")
    }

    private var editor: some View {
        TextField("Add a note for this exercise", text: $note, axis: .vertical)
            .font(BFTypography.subheadline)
            .lineLimit(2...4)
            .foregroundStyle(BFColors.textPrimary(for: colorScheme))
            .padding(BFSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                    .fill(BFColors.surfaceRaised(for: colorScheme))
            )
            .overlay {
                RoundedRectangle(cornerRadius: BFRadius.medium, style: .continuous)
                    .stroke(
                        isFocused ? BFColors.accent : BFColors.border(for: colorScheme),
                        lineWidth: isFocused ? 1.5 : 1
                    )
            }
            .focused($isFocused)
            .accessibilityIdentifier("exercise-note-field")
    }

    private var trimmedNote: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func loadStoredNoteIfNeeded() {
        guard trimmedNote.isEmpty else { return }
        let stored = store.note(for: exerciseName)
        guard !stored.isEmpty else { return }
        note = stored
    }
}

#Preview("Exertion Rating") {
    ExertionRatingControl(rating: .constant(.ideal))
        .padding()
}

#Preview("Set Type Badge") {
    SetTypeBadgeMenu(setType: .constant(.normal), index: 0)
        .padding()
}

#Preview("Exercise Note") {
    ExerciseNoteField(exerciseName: "Bench Press", note: .constant(""))
        .padding()
}
