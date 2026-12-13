import XGFocusCore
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

            VStack(spacing: 19) {
                ZStack(alignment: .top) {
                    TimerDial(progress: coordinator.displaySnapshot.progress, tint: XGFocusTheme.teal)
                        .frame(width: 252, height: 208)
                    VStack(spacing: 8) {
                        Image(systemName: "eye")
                            .font(AppFont.font(24, weight: .medium))
                            .foregroundStyle(XGFocusTheme.tealInk)
                            .accessibilityHidden(true)
                        Text(AppState.format(seconds: remaining))
                            .font(AppFont.font(50, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(XGFocusTheme.primaryText)
                            .accessibilityLabel(localized("眼休剩余 \(remaining) 秒", "\(remaining) seconds left in this eye break"))
                        Text(localized(request.message, "Look 20 feet away"))
                            .font(AppFont.font(17, weight: .semibold))
                            .foregroundStyle(XGFocusTheme.primaryText)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: 190, height: 145)
                    .padding(.top, 45)
                }
                Text(localized("放松双眼，倒计时结束后自动关闭", "Rest your eyes. This closes when the timer ends."))
                    .font(AppFont.font(13))
                    .foregroundStyle(XGFocusTheme.secondaryText)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button {
                        coordinator.send(.completeEyeBreak)
                    } label: {
                        Label(localized("完成", "Done"), systemImage: "checkmark")
                            .frame(width: 96)
                    }
                    .buttonStyle(PrimaryPanelButtonStyle(accent: XGFocusTheme.tealInk))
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
            .padding(.vertical, 28)
            .padding(.horizontal, 26)
            .background(XGFocusTheme.cardBackground.opacity(reduceTransparency ? 1 : 0.94))
            .clipShape(RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius + 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppDensityProfile.metrics.cornerRadius + 12, style: .continuous)
                    .stroke(XGFocusTheme.border, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.10), radius: 26, x: 0, y: 12)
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
