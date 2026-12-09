import SwiftUI

// MARK: - Exercise Demo

/// The same independently authored movement in the user's preferred display style.
struct ExerciseDemoView: View {
    let exerciseName: String
    var fillsWidth = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(ExerciseDemoStyle.storageKey) private var styleRaw = ExerciseDemoStyle.ink.rawValue

    private var entry: ExerciseDemoEntry? { ExerciseDemoCatalog.entry(for: exerciseName) }
    private var preferredStyle: ExerciseDemoStyle { ExerciseDemoStyle(rawValue: styleRaw) ?? .ink }
    private var style: ExerciseDemoStyle {
        preferredStyle == .generated && entry?.videoURL(style: .generated) == nil ? .ink : preferredStyle
    }
    private var usesDarkRig: Bool { colorScheme == .dark && style != .generated }
    private var videoURL: URL? { entry?.videoURL(style: style, dark: usesDarkRig) }

    private var stageBackground: Color {
        if usesDarkRig || style == .generated { return BFColors.surface(for: colorScheme) }
        return style == .ink ? Color(red: 0.953, green: 0.941, blue: 0.906)
            : Color(red: 0.929, green: 0.918, blue: 0.882)
    }

    static func hasDemo(for exerciseName: String) -> Bool {
        ExerciseDemoCatalog.entry(for: exerciseName)?.videoURL(style: .ink) != nil
    }

    var body: some View {
        content
            .aspectRatio(fillsWidth ? 16.0 / 9.0 : (1 + CGFloat(5).squareRoot()) / 2, contentMode: .fit)
            .frame(maxWidth: fillsWidth ? .infinity : (verticalSizeClass == .compact ? 340 : 618))
            .clipShape(RoundedRectangle(cornerRadius: fillsWidth ? 0 : BFRadius.card, style: .continuous))
            .overlay(alignment: .topTrailing) { badge }
            .overlay(alignment: .topLeading) {
                if entry != nil { stylePicker }
            }
            .frame(maxWidth: .infinity)
            .visualEffect { content, geometry in
                let offset = fillsWidth ? max(0, -geometry.frame(in: .scrollView).minY) : 0
                let progress = min(1, offset / max(1, geometry.size.height))
                return content.opacity(1 - progress)
                    .scaleEffect(reduceMotion ? 1 : 1 - progress * 0.06)
            }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if let videoURL {
            ExerciseDemoClipView(
                url: videoURL,
                posterURL: entry?.posterURL(style: style, dark: usesDarkRig),
                isRig: style != .generated,
                exerciseName: exerciseName
            )
            .id(videoURL)
            .padding(style == .generated ? BFSpacing.sm : 0)
            .background(stageBackground)
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            BFColors.surfaceRaised(for: colorScheme)
            VStack(spacing: BFSpacing.sm) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 44))
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                Text("No demo for this variation yet")
                    .font(BFTypography.subheadlineEmphasis)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }
        }
    }

    // MARK: Chrome

    @ViewBuilder
    private var badge: some View {
        if videoURL != nil {
            Text(style.badge)
                .font(BFTypography.captionEmphasis)
                .foregroundStyle(BFColors.accentInk)
                .padding(.horizontal, BFSpacing.sm)
                .padding(.vertical, BFSpacing.xs)
                .background(Capsule().fill(BFColors.accent))
                .padding(BFSpacing.md)
        }
    }

    private var stylePicker: some View {
        Menu {
            ForEach(ExerciseDemoStyle.allCases) { candidate in
                Button { styleRaw = candidate.rawValue } label: {
                    if candidate == style {
                        Label(candidate.title, systemImage: "checkmark")
                    } else {
                        Text(candidate.title)
                    }
                }
                .disabled(entry?.videoURL(style: candidate) == nil)
                .accessibilityLabel(candidate.title)
                .accessibilityAddTraits(candidate == style ? .isSelected : [])
            }
        } label: {
            Image(systemName: "paintpalette")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(BFColors.accent)
                .frame(width: BFControlSize.minTapTarget, height: BFControlSize.minTapTarget)
                .background(Circle().fill(BFColors.surfaceRaised(for: colorScheme)))
        }
        .accessibilityLabel("Demo style, \(style.title)")
        .accessibilityIdentifier("exercise-demo-source-toggle")
        .padding(BFSpacing.md)
    }
}

// MARK: - Preview

#Preview("Rig and video") {
    VStack(spacing: 20) {
        ExerciseDemoView(exerciseName: "Back Squat")
        ExerciseDemoView(exerciseName: "Barbell Curl")
        ExerciseDemoView(exerciseName: "Lying Leg Curl")
    }
    .padding()
    .background(Color.black)
}
