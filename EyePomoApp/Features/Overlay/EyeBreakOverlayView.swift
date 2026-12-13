import EyePomoCore
import SwiftUI

struct EyeBreakOverlayView: View {
    @ObservedObject var coordinator: AppCoordinator
    let request: OverlayRequest
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let remaining = coordinator.state.eyeBreak.remainingSeconds(at: coordinator.currentInstant)
        ZStack {
            overlayBackground
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: "eye")
                    .font(AppFont.font(46, weight: .medium))
                    .foregroundStyle(EyePomoTheme.teal)
                    .symbolRenderingMode(.hierarchical)

                VStack(spacing: 8) {
                    Text(localized("该休息一下眼睛了", "Time to rest your eyes"))
                        .font(AppFont.font(28, weight: .semibold))
                        .foregroundStyle(EyePomoTheme.primaryText)
                    Text(localized(request.message, "Look at something 20 feet away"))
                        .font(AppFont.font(16, weight: .medium))
                        .foregroundStyle(EyePomoTheme.secondaryText)
                    Text(AppState.format(seconds: remaining))
                        .font(AppFont.font(48, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(EyePomoTheme.primaryText)
                        .accessibilityLabel(localized("剩余 \(remaining) 秒", "\(remaining) seconds remaining"))
                }

                HStack(spacing: 10) {
                    Button {
                        coordinator.send(.completeEyeBreak)
                    } label: {
                        Label(localized("完成", "Done"), systemImage: "checkmark")
                            .frame(width: 96)
                    }
                    .buttonStyle(PrimaryPanelButtonStyle(accent: EyePomoTheme.teal))
                    .focusable(false)

                    if coordinator.snoozeAvailability != .unavailable {
                        let canSnooze = coordinator.snoozeAvailability == .available
                        Button {
                            coordinator.send(.snoozeEyeBreak)
                        } label: {
                            let minutes = coordinator.state.preferences.snoozeSeconds / 60
                            Label(
                                canSnooze ? localized("稍后 \(minutes) 分钟", "Snooze \(minutes)m") : localized("已达上限", "Snooze limit"),
                                systemImage: "clock.arrow.circlepath"
                            )
                            .frame(minWidth: 96)
                        }
                        .buttonStyle(SecondaryPanelButtonStyle())
                        .opacity(canSnooze ? 1 : 0.45)
                        .disabled(!canSnooze)
                        .focusable(false)
                    }
                    Button {
                        coordinator.send(.skipEyeBreak)
                    } label: {
                        Label(localized("跳过", "Skip"), systemImage: "forward")
                            .frame(width: 96)
                    }
                    .buttonStyle(SecondaryPanelButtonStyle())
                    .focusable(false)
                }
            }
            .padding(.vertical, 34)
            .padding(.horizontal, 38)
            .background(EyePomoTheme.cardBackground.opacity(reduceTransparency ? 1 : 0.94))
            .clipShape(RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius, style: .continuous)
                    .stroke(EyePomoTheme.border, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.16), radius: 28, x: 0, y: 16)
        }
        .id(coordinator.appSettings)
        .preferredColorScheme(Appearance.resolvedColorScheme(coordinator.appSettings.appearance))
    }

    private var overlayBackground: Color {
        Color.dynamic(
            light: Color(red: 248 / 255, green: 251 / 255, blue: 250 / 255).opacity(reduceTransparency ? 1 : 0.82),
            dark: Color(red: 8 / 255, green: 13 / 255, blue: 16 / 255).opacity(reduceTransparency ? 1 : 0.78)
        )
    }

    private func localized(_ chinese: String, _ english: String) -> String {
        coordinator.appSettings.language == .english ? english : chinese
    }
}
