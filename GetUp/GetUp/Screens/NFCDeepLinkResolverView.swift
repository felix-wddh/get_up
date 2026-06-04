import SwiftUI

struct NFCDeepLinkResolverView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var service = NFCDeepLinkService.shared

    var body: some View {
        ZStack {
            DesignSystem.Colors.canvas.ignoresSafeArea()

            VStack(spacing: DesignSystem.Spacing.xl) {
                Spacer(minLength: DesignSystem.Spacing.spacing2xl)

                Card(cornerRadius: DesignSystem.CornerRadius.radius2xl, padding: DesignSystem.Spacing.xl) {
                    VStack(spacing: DesignSystem.Spacing.lg) {
                        icon

                        VStack(spacing: DesignSystem.Spacing.xs) {
                            Text(title)
                                .font(DesignSystem.Font.screenTitle)
                                .foregroundColor(DesignSystem.Colors.textPrimary)
                                .multilineTextAlignment(.center)

                            Text(subtitle)
                                .font(DesignSystem.Font.body)
                                .foregroundColor(DesignSystem.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        actionArea
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, DesignSystem.Spacing.lg)

                Spacer(minLength: DesignSystem.Spacing.spacing2xl)
            }
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch service.state {
        case .idle, .resolving:
            ProgressView()
                .progressViewStyle(.circular)
                .tint(DesignSystem.Colors.primary)
                .frame(width: 64, height: 64)
                .background(
                    Circle().fill(DesignSystem.Colors.primaryLight)
                )
        case .resolved:
            TintedIconContainer(
                "checkmark",
                size: 64,
                shape: .circle,
                tint: DesignSystem.Colors.successBg,
                foreground: DesignSystem.Colors.success
            )
        case .failed:
            TintedIconContainer(
                "exclamationmark",
                size: 64,
                shape: .circle,
                tint: DesignSystem.Colors.errorBg,
                foreground: DesignSystem.Colors.error
            )
        }
    }

    private var title: LocalizedStringKey {
        switch service.state {
        case .idle, .resolving:
            return "Checking tag"
        case .resolved:
            return "Tag confirmed"
        case .failed:
            return "Tag not accepted"
        }
    }

    private var subtitle: LocalizedStringKey {
        switch service.state {
        case .idle:
            return "Hold on while GetUp prepares the tag."
        case .resolving(let link):
            return "Validating \(link.tagID.redactedTagID) with GetUp."
        case .resolved(let resolution):
            if let message = resolution.message, !message.isEmpty {
                return LocalizedStringKey(message)
            }
            return "This tag is active and ready."
        case .failed(let error):
            return LocalizedStringKey(error.localizedDescription)
        }
    }

    @ViewBuilder
    private var actionArea: some View {
        switch service.state {
        case .idle, .resolving:
            EmptyView()
        case .resolved(let resolution):
            PrimaryPillButton("Continue") {
                continueAfterResolution(resolution)
            }
        case .failed:
            VStack(spacing: DesignSystem.Spacing.sm) {
                PrimaryPillButton("Try again", icon: "arrow.clockwise") {
                    service.dismiss()
                }
                GhostButton("Close") {
                    service.dismiss()
                }
            }
        }
    }

    private func continueAfterResolution(_ resolution: NFCTagResolution) {
        switch resolution.action {
        case .dismissAlarm:
            if let alarmID = resolution.alarmID {
                appState.triggerNFCScan(alarmId: alarmID)
            }
        case .openHome, .setupTag:
            break
        }
        service.dismiss()
    }
}

#Preview {
    NFCDeepLinkResolverView()
        .environmentObject(AppState.shared)
}
