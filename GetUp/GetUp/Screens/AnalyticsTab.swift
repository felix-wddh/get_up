import SwiftUI
import SwiftData

/// Analytics tab — only shows metrics backed by local app state. Metrics
/// that need alarm fire / scan history stay visible as explicit hardening
/// markers until the app stores those events.
struct AnalyticsTab: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: [SortDescriptor(\AlarmEntity.hour), SortDescriptor(\AlarmEntity.minute)])
    private var alarms: [AlarmEntity]

    private let hardeningMarker = MetricsHardening.marker

    private var connectedTagHashes: Set<String> {
        var hashes = Set(alarms.compactMap(\.tagIdentifierHash))
        if let onboardingHash = UserDefaults.standard.string(forKey: "onboardingTagHash") {
            hashes.insert(onboardingHash)
        }
        return hashes
    }

    private var scheduledGetUpDates: Set<Date> {
        AppMetrics.scheduledGetUpDates(from: alarms)
    }

    private var scheduledUsageStreak: Int {
        AppMetrics.scheduledUsageStreak(from: scheduledGetUpDates)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DesignSystem.Colors.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: DesignSystem.Spacing.xl) {
                        heroSetupCard
                        alarmMetricsCard
                        scanTimesCard
                        percentileCard
                        hardeningSection
                    }
                    .padding(.horizontal, DesignSystem.Spacing.lg)
                    .padding(.top, DesignSystem.Spacing.md)
                    // Clearance for the floating tab bar.
                    .padding(.bottom, 120)
                }
                .hidesTabBarOnScroll($appState.isTabBarHidden)
            }
            .navigationTitle("Analytics")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(DesignSystem.Colors.canvas, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    SettingsBurgerButton()
                }
            }
        }
    }

    // MARK: - Hero: setup state

    private var heroSetupCard: some View {
        HeroCard {
            VStack(spacing: DesignSystem.Spacing.md) {
                Text("GETUP SETUP")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(DesignSystem.Colors.textTertiary)
                    .tracking(1.4)

                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("\(connectedTagHashes.count)")
                        .font(.system(size: 88, weight: .heavy, design: .rounded))
                        .foregroundColor(DesignSystem.Colors.primary)
                        .tracking(-4)
                    Text(connectedTagHashes.count == 1 ? "tag" : "tags")
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundColor(DesignSystem.Colors.primary)
                        .offset(y: -6)
                }

                Text("Connected tags are counted from onboarding and NFC-bound alarms stored on this device.")
                    .font(DesignSystem.Font.secondaryBody)
                    .foregroundColor(DesignSystem.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, DesignSystem.Spacing.sm)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Alarm metrics

    private var alarmMetricsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
                HStack {
                    Text("Alarm usage")
                        .font(DesignSystem.Font.headline)
                        .foregroundColor(DesignSystem.Colors.textPrimary)
                    Spacer()
                    Image(systemName: "alarm.fill")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(DesignSystem.Colors.primary)
                }

                HStack(spacing: DesignSystem.Spacing.md) {
                    metricColumn(value: "\(AppMetrics.activeAlarmCount(from: alarms))", label: "Active")
                    divider
                    metricColumn(value: "\(AppMetrics.nfcBoundAlarmCount(from: alarms))", label: "NFC-bound")
                    divider
                    metricColumn(value: "\(scheduledUsageStreak)", label: "Streak")
                }
            }
        }
    }

    // MARK: - Scan times — today / week / all time

    private var scanTimesCard: some View {
        Card {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
                HStack {
                    Text("Time to scan")
                        .font(DesignSystem.Font.headline)
                        .foregroundColor(DesignSystem.Colors.textPrimary)
                    Spacer()
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundColor(DesignSystem.Colors.primary)
                }

                HStack(spacing: DesignSystem.Spacing.md) {
                    metricColumn(value: "\(hardeningMarker)s", label: "Today")
                    divider
                    metricColumn(value: "\(hardeningMarker)s", label: "This week")
                    divider
                    metricColumn(value: "\(hardeningMarker)s", label: "All-time")
                }

                Text("67 marks scan-latency history that is not persisted yet.")
                    .font(DesignSystem.Font.caption)
                    .foregroundColor(DesignSystem.Colors.textTertiary)
            }
        }
    }

    private func metricColumn(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundColor(DesignSystem.Colors.textPrimary)
                .tracking(-1)
            Text(LocalizedStringKey(label))
                .font(DesignSystem.Font.caption)
                .foregroundColor(DesignSystem.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var divider: some View {
        Rectangle()
            .fill(DesignSystem.Colors.divider)
            .frame(width: 1, height: 44)
    }

    // MARK: - Percentile / leaderboard comparison

    private var percentileCard: some View {
        Card {
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.md) {
                HStack(spacing: DesignSystem.Spacing.md) {
                    TintedIconContainer(
                        "trophy.fill",
                        size: 48,
                        tint: Color(hex: "#FF8A3D").opacity(0.15),
                        foreground: Color(hex: "#FF8A3D")
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Top \(hardeningMarker)% marker")
                            .font(DesignSystem.Font.headline)
                            .foregroundColor(DesignSystem.Colors.textPrimary)
                        Text("Cohort comparison needs backend/user cohort data.")
                            .font(DesignSystem.Font.secondaryBody)
                            .foregroundColor(DesignSystem.Colors.textSecondary)
                    }
                    Spacer(minLength: 0)
                }

                percentileBar(progress: Double(hardeningMarker) / 100.0)

                HStack {
                    Text("Slowest")
                        .font(DesignSystem.Font.caption)
                        .foregroundColor(DesignSystem.Colors.textTertiary)
                    Spacer()
                    Text("Fastest")
                        .font(DesignSystem.Font.caption)
                        .foregroundColor(DesignSystem.Colors.textTertiary)
                }
            }
        }
    }

    /// A horizontal progress strip with a small marker showing where the
    /// user sits relative to the population.
    private func percentileBar(progress: Double) -> some View {
        GeometryReader { proxy in
            let clamped = max(0.04, min(0.96, progress))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(DesignSystem.Colors.surface)
                    .frame(height: 10)

                Capsule()
                    .fill(DesignSystem.Colors.primary)
                    .frame(width: proxy.size.width * clamped, height: 10)

                // "You are here" marker
                Circle()
                    .fill(DesignSystem.Colors.white)
                    .frame(width: 18, height: 18)
                    .overlay(
                        Circle()
                            .stroke(DesignSystem.Colors.primary, lineWidth: 4)
                    )
                    .designShadow(.card)
                    .offset(x: proxy.size.width * clamped - 9)
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 22)
    }

    // MARK: - Hardening markers

    private var hardeningSection: some View {
        VStack(spacing: DesignSystem.Spacing.md) {
            HStack {
                SectionHeader("Hardening markers")
                Spacer()
            }

            InsightCard(
                icon: "clock.badge.checkmark.fill",
                accent: Color(hex: "#8B5CF6"),   // violet
                title: "Time saved: 67",
                detail: "Needs real alarm fire and successful NFC-dismiss timestamps."
            )

            InsightCard(
                icon: "calendar.badge.clock",
                accent: Color(hex: "#FF8A3D"),   // orange
                title: "Wake history: 67",
                detail: "The app can show scheduled alarm days, but not confirmed wake-up days yet."
            )

            InsightCard(
                icon: "person.2.fill",
                accent: Color(hex: "#14B8A6"),   // teal
                title: "User comparison: 67",
                detail: "Needs real cohort data before showing rankings or percentiles."
            )
        }
    }
}

// MARK: - Insight Card

/// A simple horizontal card: tinted accent icon container on the left,
/// title + body copy on the right. Used in the Analytics tab for metrics
/// that need a persisted event stream before they can be calculated.
struct InsightCard: View {
    let icon: String
    let accent: Color
    let title: String
    let detail: String

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: DesignSystem.Spacing.md) {
                TintedIconContainer(
                    icon,
                    size: 48,
                    tint: accent.opacity(0.15),
                    foreground: accent
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(LocalizedStringKey(title))
                        .font(DesignSystem.Font.headline)
                        .foregroundColor(DesignSystem.Colors.textPrimary)
                    Text(LocalizedStringKey(detail))
                        .font(DesignSystem.Font.secondaryBody)
                        .foregroundColor(DesignSystem.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

#Preview {
    AnalyticsTab()
        .environmentObject(AppState.shared)
        .modelContainer(for: AlarmEntity.self, inMemory: true)
}
