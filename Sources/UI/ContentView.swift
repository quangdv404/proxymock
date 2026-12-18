import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @State private var showConnectDevice = false

    var body: some View {
        @Bindable var state = appState

        NavigationSplitView {
            VStack(spacing: 0) {
                List(AppState.SidebarItem.allCases, selection: $state.selectedSidebarItem) { item in
                    Label(item.rawValue, systemImage: item.icon)
                        .tag(item)
                }
                .listStyle(.sidebar)

                Divider()

                // Connect Device Button
                Button {
                    showConnectDevice = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "iphone.gen1")
                            .foregroundStyle(.blue)
                        Text("Connect Device...")
                            .foregroundStyle(.blue)
                        Spacer()
                    }
                    .font(.caption)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showConnectDevice) {
                    ConnectDeviceView(proxyPort: appState.port)
                }
                
                // Proxy status badge
                HStack(spacing: 8) {
                    Circle()
                        .fill(appState.isRunning ? Color.green : Color.red.opacity(0.6))
                        .frame(width: 10, height: 10)
                        .shadow(color: appState.isRunning ? .green.opacity(0.6) : .clear, radius: 4)
                    Text(appState.isRunning ? "Proxy Active" : "Proxy Off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(":\(appState.port)")
                        .font(.caption.monospaced())
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 210, max: 260)
        } detail: {
            ZStack {
                DashboardView()
                    .opacity(appState.selectedSidebarItem == .dashboard ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .dashboard)
                    .accessibilityHidden(appState.selectedSidebarItem != .dashboard)
                    .zIndex(appState.selectedSidebarItem == .dashboard ? 1 : 0)

                LogListView()
                    .opacity(appState.selectedSidebarItem == .logs ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .logs)
                    .accessibilityHidden(appState.selectedSidebarItem != .logs)
                    .zIndex(appState.selectedSidebarItem == .logs ? 1 : 0)

                MockRulesView()
                    .opacity(appState.selectedSidebarItem == .mockRules ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .mockRules)
                    .accessibilityHidden(appState.selectedSidebarItem != .mockRules)
                    .zIndex(appState.selectedSidebarItem == .mockRules ? 1 : 0)

                BreakpointsView()
                    .opacity(appState.selectedSidebarItem == .breakpoints ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .breakpoints)
                    .accessibilityHidden(appState.selectedSidebarItem != .breakpoints)
                    .zIndex(appState.selectedSidebarItem == .breakpoints ? 1 : 0)

                MapLocalView()
                    .opacity(appState.selectedSidebarItem == .mapLocal ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .mapLocal)
                    .accessibilityHidden(appState.selectedSidebarItem != .mapLocal)
                    .zIndex(appState.selectedSidebarItem == .mapLocal ? 1 : 0)

                MapRemoteView()
                    .opacity(appState.selectedSidebarItem == .mapRemote ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .mapRemote)
                    .accessibilityHidden(appState.selectedSidebarItem != .mapRemote)
                    .zIndex(appState.selectedSidebarItem == .mapRemote ? 1 : 0)

                DomainFilterView()
                    .opacity(appState.selectedSidebarItem == .domainFilter ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .domainFilter)
                    .accessibilityHidden(appState.selectedSidebarItem != .domainFilter)
                    .zIndex(appState.selectedSidebarItem == .domainFilter ? 1 : 0)

                ThrottleView()
                    .opacity(appState.selectedSidebarItem == .throttle ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .throttle)
                    .accessibilityHidden(appState.selectedSidebarItem != .throttle)
                    .zIndex(appState.selectedSidebarItem == .throttle ? 1 : 0)

                ComposeView()
                    .opacity(appState.selectedSidebarItem == .compose ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .compose)
                    .accessibilityHidden(appState.selectedSidebarItem != .compose)
                    .zIndex(appState.selectedSidebarItem == .compose ? 1 : 0)

                PushNotificationView()
                    .opacity(appState.selectedSidebarItem == .push ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .push)
                    .accessibilityHidden(appState.selectedSidebarItem != .push)
                    .zIndex(appState.selectedSidebarItem == .push ? 1 : 0)

                SettingsView()
                    .opacity(appState.selectedSidebarItem == .settings ? 1 : 0)
                    .allowsHitTesting(appState.selectedSidebarItem == .settings)
                    .accessibilityHidden(appState.selectedSidebarItem != .settings)
                    .zIndex(appState.selectedSidebarItem == .settings ? 1 : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // Breakpoint session overlay (Proxyman)
        .sheet(isPresented: Binding(
            get: { appState.breakpointManager.hasPending },
            set: { if !$0 { appState.breakpointManager.cancelAll() } }
        )) {
            BreakpointSessionView()
        }
    }
}
