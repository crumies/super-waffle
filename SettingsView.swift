
import SwiftUI

struct RootView: View {
    @EnvironmentObject var ble: DunenBLEManager
    @EnvironmentObject var settings: AppSettings
    @State private var selectedTab: AppTab = .dashboard
    @State private var showSplash: Bool = true

    var currentTelemetry: Telemetry {
        settings.demoMode && !ble.isConnected ? .demo : ble.telemetry
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                Group {
                    switch selectedTab {
                    case .dashboard:
                        DashboardView(telemetry: currentTelemetry)
                    case .quick:
                        QuickSettingView(telemetry: currentTelemetry)
                    case .tuning:
                        TuningView()
                    case .diagnostics:
                        DiagnosticsView(telemetry: currentTelemetry)
                    case .settings:
                        SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                LiquidTabBar(selectedTab: $selectedTab)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }

            if showSplash && settings.startupAnimation {
                StartupSplash()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.1) {
                withAnimation(.easeInOut(duration: 0.35)) {
                    showSplash = false
                }
            }
        }
    }
}
