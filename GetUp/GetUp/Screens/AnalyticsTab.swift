import SwiftUI
import SwiftData

/// Analytics tab — only shows metrics backed by local app state. Metrics
/// that need alarm fire / scan history stay visible as explicit hardening
/// markers until the app stores those events.
struct AnalyticsTab: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: [SortDescriptor(\AlarmEntity.hour), SortDescriptor(\AlarmEntity.minute)])
    private var alarms: [AlarmEntity]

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
}

#Preview {
    AnalyticsTab()
        .environmentObject(AppState.shared)
        .modelContainer(for: AlarmEntity.self, inMemory: true)
}
