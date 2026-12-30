import SwiftUI

/// Settings view for CloudKit sync configuration.
struct SyncSettingsView: View {
    var body: some View {
        Form {
            SyncSettingsSections()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }
}

/// Form sections for CloudKit sync, embeddable in any Form.
struct SyncSettingsSections: View {
    @Environment(SyncService.self) private var syncService
    @State private var syncEnabled = SyncSettings.syncEnabled
    @State private var showRestartAlert = false

    private var needsRestart: Bool { syncEnabled != syncService.isSyncConfigured }

    var body: some View {
        Group {
            Section("iCloud Sync") {
                Toggle("Keep my library in iCloud", isOn: $syncEnabled)
                    .onChange(of: syncEnabled) { _, newValue in
                        SyncSettings.syncEnabled = newValue
                        SyncSettings.couldNotStart = false
                        // Switched back to what is running: nothing to restart for.
                        showRestartAlert = needsRestart
                    }

                Text("Sync your library across devices.")
                    .font(.groveBodySmall)
                    .foregroundStyle(Color.textSecondary)

            }

            Section("Status") {
                HStack(spacing: Spacing.sm) {
                    Image(systemName: syncEnabled ? "icloud" : "icloud.slash")
                        .foregroundStyle(syncEnabled ? Color.textPrimary : Color.textSecondary)
                    Text(statusText)
                        .font(.groveBodySecondary)
                }
                if let completedAt = syncService.lastCompletedAt {
                    Text("Last iCloud activity: \(completedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.groveBodySmall)
                        .foregroundStyle(Color.textSecondary)
                }
            }

            Section("How Sync Works") {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    infoRow(icon: "arrow.triangle.2.circlepath", text: "Syncs automatically when connected")
                    infoRow(icon: "wifi.slash", text: "Offline changes sync later")
                    infoRow(icon: "clock", text: "Updates may reach each device at different times")
                    infoRow(icon: "lock.shield", text: "Uses your private iCloud storage")
                }
            }
        }
        .alert("Restart Required", isPresented: $showRestartAlert) {
            Button("OK") { }
        } message: {
            Text("Restart Grove to apply sync settings.")
        }
    }

    private var statusText: String {
        if needsRestart {
            return "Saved locally. Restart to apply sync settings."
        }
        if !syncEnabled, SyncSettings.couldNotStart {
            return "iCloud could not be started, so sync was turned off. Your library is saved on this device."
        }
        return syncService.status.label
    }

    private func infoRow(icon: String, text: String) -> some View {
        HStack(spacing: Spacing.xsm) {
            Image(systemName: icon)
                .font(.groveBodySmall)
                .foregroundStyle(Color.textSecondary)
                .frame(width: 16)
            Text(text)
                .font(.groveBodySmall)
                .foregroundStyle(Color.textSecondary)
        }
    }
}
