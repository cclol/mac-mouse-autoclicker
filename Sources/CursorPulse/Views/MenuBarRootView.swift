import SwiftUI
import CursorPulseCore

private enum MenuTab: String, CaseIterable, Identifiable {
    case positions = "Positionen"
    case humanization = "Timing"
    case safety = "Sicherheit"

    var id: String { rawValue }
}

struct MenuBarRootView: View {
    @ObservedObject var coordinator: AutomationCoordinator
    @ObservedObject var profileStore: ProfileStore
    @ObservedObject var permissionManager: PermissionManager

    @State private var selectedTab: MenuTab = .positions

    init(coordinator: AutomationCoordinator) {
        self.coordinator = coordinator
        self.profileStore = coordinator.profileStore
        self.permissionManager = coordinator.permissionManager
    }

    var body: some View {
        VStack(spacing: 0) {
            headerSection
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            if !permissionManager.isAccessibilityGranted {
                permissionBanner
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
            }

            Divider()

            Picker("", selection: $selectedTab) {
                ForEach(MenuTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            Group {
                switch selectedTab {
                case .positions:
                    PositionsTabView(coordinator: coordinator, profileStore: profileStore)
                case .humanization:
                    HumanizationTabView(profileStore: profileStore)
                case .safety:
                    SafetyTabView(profileStore: profileStore)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            footerSection
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
        }
        .frame(width: 400, height: 540)
    }

    private var headerSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(coordinator.isRunning ? Color.green : Color.secondary.opacity(0.45))
                    .frame(width: 9, height: 9)

                Text("CursorPulse")
                    .font(.headline)

                Spacer()

                Picker("Profil", selection: $profileStore.selectedProfileID) {
                    ForEach(profileStore.profiles) { profile in
                        Text(profile.name).tag(profile.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 185)
                .disabled(coordinator.isRunning)
            }

            HStack(spacing: 10) {
                Button {
                    coordinator.toggle()
                } label: {
                    HStack {
                        Image(systemName: coordinator.isRunning ? "stop.fill" : "play.fill")
                        Text(coordinator.isRunning ? "Stoppen (⌥⌘K)" : "Starten (⌥⌘K)")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(coordinator.isRunning ? .red : .accentColor)
                .controlSize(.regular)
            }

            if coordinator.isRunning {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    HStack(spacing: 10) {
                        Label("\(coordinator.actionCount)", systemImage: "cursorarrow.click")
                            .font(.caption.monospacedDigit())

                        if let target = coordinator.lastTargetName {
                            Text("· \(target)")
                                .font(.caption)
                                .lineLimit(1)
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        if let next = coordinator.nextActionAt {
                            let remaining = max(0, next.timeIntervalSince(context.date))
                            Text(String(format: "Nächste in %.1fs", remaining))
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }

    private var permissionBanner: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text("Bedienungshilfen erforderlich")
                    .font(.caption.bold())
                Text("Erlaube CursorPulse unter Datenschutz & Sicherheit → Bedienungshilfen.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button("Öffnen") {
                permissionManager.requestPermissionAndOpenSettings()
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var footerSection: some View {
        HStack {
            Text(coordinator.statusMessage)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)

            Spacer()

            Button("Beenden") {
                coordinator.stop(reason: "Beendet")
                profileStore.flushSave()
                NSApp.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .foregroundColor(.secondary)
        }
    }
}
