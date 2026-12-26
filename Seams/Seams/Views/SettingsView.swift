import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var launchManager = LaunchAtLoginManager.shared
    @ObservedObject private var updateManager = UpdateManager.shared
    var onClose: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(spacing: 8) {
                Button(action: onClose) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                        Text("Scores")
                            .font(.subheadline)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Back to scores")
                .keyboardShortcut(.cancelAction)
                .help("Back to scores (Esc)")

                Spacer()

                Text("Settings")
                    .font(.headline)

                Spacer()

                // Balance leading button width so the title stays visually centered.
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                    Text("Scores")
                        .font(.subheadline)
                }
                .opacity(0)
                .accessibilityHidden(true)
            }
            .padding(16)

            Divider()

            // Settings List
            VStack(spacing: 0) {
                settingRow(title: "Launch at login") {
                    Toggle("Launch at login", isOn: Binding(
                        get: { launchManager.isEnabled },
                        set: { launchManager.setEnabled($0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                settingRow(title: "Check for updates automatically") {
                    Toggle("Check for updates automatically", isOn: Binding(
                        get: { updateManager.automaticallyChecksForUpdates },
                        set: { updateManager.setAutomaticChecks($0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                settingRow(title: "Install updates automatically") {
                    Toggle("Install updates automatically", isOn: Binding(
                        get: { updateManager.automaticallyDownloadsUpdates },
                        set: { updateManager.setAutomaticDownloads($0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .disabled(!updateManager.automaticallyChecksForUpdates)
                }

                HStack {
                    Button(updateManager.updateAvailable ? "Install update…" : "Check for updates…") {
                        updateManager.checkForUpdates()
                    }
                    .disabled(!updateManager.canCheckForUpdates)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
            }
            .padding(.vertical, 8)

            if launchManager.requiresApproval || launchManager.errorMessage != nil {
                VStack(spacing: 8) {
                    Text(launchManager.errorMessage ?? "Allow Seams in Login Items to finish setup.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Open Login Items") { launchManager.openSystemSettings() }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }

            Spacer(minLength: 16)

            // App Info
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .onAppear { launchManager.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchManager.refresh()
        }
    }

    private func settingRow<Content: View>(
        title: String,
        @ViewBuilder trailing: () -> Content
    ) -> some View {
        HStack {
            Text(title)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

#Preview {
    SettingsView()
        .frame(width: 360)
}
