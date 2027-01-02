import BetterFit
import SwiftUI

// MARK: - Me — DS lists + cards

struct ProfileView: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.dismiss) private var dismiss

    let betterFit: BetterFit
    let theme: AppTheme
    let isGuest: Bool
    let user: AuthenticatedUser?
    let onShowSignIn: () -> Void
    let onLogout: (() -> Void)?
    var demoModeOverride: Bool?

    @State private var showSettings = false
    @State private var historyRevision = 0
    @AppStorage(AppTheme.storageKey) private var storedTheme: String = AppTheme.defaultTheme.rawValue
    @AppStorage(WeightUnitSetting.storageKey) var weightUnitRaw: String = WeightUnitSetting.lbs.rawValue
    #if DEBUG
        @AppStorage("betterfit.workoutHome.demoMode") var demoModeEnabled = false
    #else
        var demoModeEnabled: Bool { false }
    #endif

    var isDemoModeActive: Bool {
        if let demoModeOverride { return demoModeOverride }
        if ProcessInfo.processInfo.arguments.contains("DEMO_MODE") { return true }
        return demoModeEnabled
    }

    var weightUnit: WeightUnitSetting {
        WeightUnitSetting(rawValue: weightUnitRaw) ?? .lbs
    }

    var displayName: String {
        if isGuest { return "Guest" }
        if let email = user?.email {
            return email.split(separator: "@").first.map(String.init) ?? "Athlete"
        }
        return "Athlete"
    }

    var streak: Int {
        _ = historyRevision
        return betterFit.socialManager.getCurrentStreak()
    }

    var recovery: Int {
        _ = historyRevision
        return Int(betterFit.bodyMapManager.getOverallRecoveryPercentage().rounded())
    }

    var summary: ProfileTrainingSummary {
        _ = historyRevision
        return ProfileTrainingSummary(
            workouts: betterFit.getWorkoutHistory(),
            currentStreak: betterFit.socialManager.getCurrentStreak(),
            longestStreak: betterFit.socialManager.getLongestStreak(),
            personalRecords: betterFit.getPersonalRecords()
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                identity
                stats
                NavigationLink {
                    TrendsView(theme: theme, betterFit: betterFit)
                } label: {
                    StrengthScoreCard(workouts: betterFit.getWorkoutHistory(), theme: theme)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-open-trends")
                weeklyTargets
                records
                achievements
                yearCard
                if isGuest {
                    signInPrompt
                }
            }
            .padding(.horizontal, BFSpacing.pageHorizontal)
            .padding(.bottom, 40)
        }
        .bfBackground(theme: theme)
        .navigationTitle("Me")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(NotificationCenter.default.publisher(for: BetterFit.historyDidChangeNotification)) { event in
            guard event.object as? BetterFit === betterFit else { return }
            historyRevision += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: .workoutCompleted)) { _ in
            historyRevision += 1
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                }
                .accessibilityLabel("Settings")
            }
            ToolbarItem(placement: .topBarLeading) {
                Button("Close") { dismiss() }
                    .font(BFTypography.subheadlineEmphasis)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(
                onSignOut: {
                    showSettings = false
                    onLogout?()
                },
                onDeleteAccount: nil
            )
        }
    }
}

// MARK: - Profile Sections

private extension ProfileView {
    struct RecordDisplay {
        let name: String
        let value: String
        let when: String
    }

    var identity: some View {
        HStack(spacing: 14) {
            ProfileAvatar(name: displayName, isGuest: isGuest, size: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(displayName)
                    .font(BFTypography.title2)
                    .tracking(BFTypography.displayTracking)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                Text(isGuest ? "Training as guest" : "Member")
                    .font(BFTypography.footnote)
                    .foregroundStyle(BFColors.textSecondary(for: colorScheme))
            }
            Spacer()
            Text(isGuest ? "Guest" : "Pro")
                .font(BFTypography.captionEmphasis)
                .foregroundStyle(BFColors.accentInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(BFColors.accent))
        }
        .padding(.top, 8)
    }

    var stats: some View {
        HStack(spacing: 10) {
            BFStatTile(systemImage: "flame.fill", value: "\(streak)", label: "Day streak", tint: BFColors.accent)
                .accessibilityIdentifier("profile-stat-streak")
            BFStatTile(systemImage: "dumbbell.fill", value: volumeLabel, label: "Volume", tint: BFColors.accent)
                .accessibilityIdentifier("profile-stat-volume")
            BFStatTile(systemImage: "heart.fill", value: "\(recovery)%", label: "Recovery", tint: BFColors.accent)
                .accessibilityIdentifier("profile-stat-recovery")
        }
    }

    var weeklyTargets: some View {
        let workoutsValue = Double(summary.weeklyWorkoutsCount)
        let volumeValue = isDemoModeActive && summary.weeklyVolumeKilograms == 0
            ? 41.0
            : summary.weeklyVolumeK(in: weightUnit)
        let minutesValue = isDemoModeActive && summary.weeklyActiveMinutes == 0
            ? 186.0
            : Double(summary.weeklyActiveMinutes)

        return VStack(alignment: .leading, spacing: 12) {
            BFSectionHeader(title: "Weekly targets")
            BFDSCard {
                VStack(spacing: 14) {
                    targetRow(label: "Workouts", value: workoutsValue, target: 5, unit: "")
                    targetRow(label: "Volume", value: volumeValue, target: 60, unit: "k")
                    targetRow(label: "Active minutes", value: minutesValue, target: 250, unit: "")
                }
            }
        }
    }

    func targetRow(label: String, value: Double, target: Double, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(label)
                    .font(BFTypography.subheadline)
                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                Spacer()
                Text(BFFormat.rounded(value))
                    .font(BFTypography.subheadlineEmphasis)
                    .monospacedDigit()
                Text("/ \(BFFormat.rounded(target))\(unit)")
                    .font(BFTypography.subheadline)
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                    .monospacedDigit()
            }
            BFBar(progress: target > 0 ? value / target : 0)
        }
    }

    var records: some View {
        let displayed = resolvedPersonalRecords
        return VStack(alignment: .leading, spacing: 12) {
            BFSectionHeader(title: "Personal records")
            BFDSCard(padding: 12) {
                if displayed.isEmpty {
                    BFListRow(
                        systemImage: "trophy",
                        title: "No personal records yet",
                        subtitle: "Complete a weighted set to start tracking your best lifts.",
                        iconTint: BFColors.textTertiary(for: colorScheme)
                    )
                    .accessibilityIdentifier("profile-records-empty")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(displayed.enumerated()), id: \.offset) { index, record in
                            if index > 0 { Divider().opacity(0.3) }
                            BFListRow(
                                systemImage: "trophy.fill",
                                title: record.name,
                                subtitle: record.when,
                                iconTint: BFColors.accent
                            ) {
                                Text(record.value)
                                    .font(BFTypography.subheadlineEmphasis)
                                    .monospacedDigit()
                                    .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                            }
                        }
                    }
                }
            }
        }
    }

    var achievements: some View {
        let items = isDemoModeActive ? ProfileDemoFixtures.achievements : summary.achievements
        let earnedCount = items.filter(\.isEarned).count
        return VStack(alignment: .leading, spacing: 12) {
            BFSectionHeader(title: "Achievements") {
                Text("\(earnedCount)/\(items.count)")
                    .font(BFTypography.caption)
                    .monospacedDigit()
                    .foregroundStyle(BFColors.textTertiary(for: colorScheme))
                    .accessibilityIdentifier("profile-achievements-count")
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(items) { item in
                    BFDSCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: item.systemImage)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(
                                    item.isEarned
                                        ? BFColors.accentText(for: colorScheme)
                                        : BFColors.textTertiary(for: colorScheme)
                                )
                            Text(item.title)
                                .font(BFTypography.footnoteEmphasis)
                                .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                            Text(item.isEarned ? "Earned" : "Locked")
                                .font(BFTypography.caption)
                                .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .opacity(item.isEarned ? 1 : 0.45)
                    }
                }
            }
        }
    }

    var yearCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            BFSectionHeader(title: "Your year")
            BFDSCard {
                if isDemoModeActive {
                    VStack(alignment: .leading, spacing: 12) {
                        ProfileYearHeatmap(
                            values: summary.hasHeatmapActivity
                                ? summary.heatmapValues
                                : ProfileDemoFixtures.heatmapValues
                        )
                        let demoCount = summary.totalWorkouts > 0 ? summary.totalWorkouts : 112
                        Text("\(demoCount) workouts logged. Keep the run going.")
                            .font(BFTypography.footnote)
                            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    }
                } else if summary.hasHeatmapActivity {
                    VStack(alignment: .leading, spacing: 12) {
                        ProfileYearHeatmap(values: summary.heatmapValues)
                            .accessibilityIdentifier("profile-year-heatmap")
                        Text(summary.yearSummaryText)
                            .font(BFTypography.footnote)
                            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No activity yet")
                            .font(BFTypography.subheadlineEmphasis)
                            .foregroundStyle(BFColors.textPrimary(for: colorScheme))
                        Text(summary.yearSummaryText)
                            .font(BFTypography.footnote)
                            .foregroundStyle(BFColors.textSecondary(for: colorScheme))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("profile-year-empty")
                }
            }
        }
    }

    var signInPrompt: some View {
        Button {
            onShowSignIn()
        } label: {
            Text("Sign in to sync")
        }
        .buttonStyle(.bfPrimary)
        .padding(.top, 8)
    }

    var volumeLabel: String {
        if isDemoModeActive && summary.totalVolumeKilograms == 0 {
            return "41k"
        }
        return summary.formattedVolume(in: weightUnit)
    }

    var resolvedPersonalRecords: [RecordDisplay] {
        if !summary.topPersonalRecords.isEmpty {
            return summary.topPersonalRecords.map { record in
                let displayWeight = weightUnit.convert(record.maxWeightKilograms, from: .kg).rounded()
                let recency = FrequentWorkoutEntry.relativeDateLabel(for: record.date)
                return RecordDisplay(
                    name: record.exerciseName,
                    value: weightUnit.format(displayWeight),
                    when: recency.prefix(1).uppercased() + recency.dropFirst()
                )
            }
        }
        return isDemoModeActive ? ProfileDemoFixtures.personalRecords : []
    }
}

// MARK: - Explicit Demo Mode Fixtures

private enum ProfileDemoFixtures {
    static let personalRecords = [
        ProfileView.RecordDisplay(name: "Trap bar deadlift", value: "345 lb", when: "2 weeks ago"),
        ProfileView.RecordDisplay(name: "Bench press", value: "205 lb", when: "Last month"),
        ProfileView.RecordDisplay(name: "Back squat", value: "285 lb", when: "Last month")
    ]

    static let achievements = [
        ProfileTrainingSummary.Achievement(
            id: "demo-ten", systemImage: "medal.fill", title: "Ten in a row", isEarned: true
        ),
        ProfileTrainingSummary.Achievement(
            id: "demo-bench", systemImage: "dumbbell.fill", title: "Bodyweight bench", isEarned: true
        ),
        ProfileTrainingSummary.Achievement(
            id: "demo-early", systemImage: "sunrise.fill", title: "Five 6am sessions", isEarned: false
        ),
        ProfileTrainingSummary.Achievement(
            id: "demo-volume", systemImage: "mountain.2.fill", title: "100k lb month", isEarned: false
        )
    ]

    static var heatmapValues: [Int] {
        (0..<ProfileTrainingSummary.heatmapDayCount).map { index in
            index % 4 == 0 ? (index % 4) + 1 : 0
        }
    }
}

// MARK: - Compact year heatmap

private struct ProfileYearHeatmap: View {
    let values: [Int]
    @Environment(\.colorScheme) private var scheme
    private let rows = 7
    private let cell: CGFloat = 9
    private let gap: CGFloat = 3

    var body: some View {
        let cols = max(1, Int(ceil(Double(values.count) / Double(rows))))
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: gap) {
                ForEach(0..<cols, id: \.self) { col in
                    VStack(spacing: gap) {
                        ForEach(0..<rows, id: \.self) { row in
                            let idx = col * rows + row
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .fill(BFColors.heat(level: idx < values.count ? values[idx] : 0, for: scheme))
                                .frame(width: cell, height: cell)
                        }
                    }
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        ProfileView(
            betterFit: BetterFit(),
            theme: .defaultTheme,
            isGuest: false,
            user: nil,
            onShowSignIn: {},
            onLogout: {},
            demoModeOverride: true
        )
    }
    .preferredColorScheme(.dark)
}
