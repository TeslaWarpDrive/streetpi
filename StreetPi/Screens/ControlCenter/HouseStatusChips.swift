import StreetPiCore
import SwiftUI

struct HouseStatusChips: View {
    let monitors: MonitorTile
    let backups: BackupTile
    let compact: Bool
    let onMonitors: () -> Void
    let onBackups: () -> Void

    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize >= .xxLarge
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Button(action: onMonitors) {
                HStack(spacing: 6) {
                    StatusDot(tone: monitors.tone)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Monitors").bold()
                        FittingText(
                            text: count, color: palette.secondary, style: .subheadline, weight: .regular,
                            identifier: "monitor-status", breaksWords: false
                        )
                    }
                    chevron
                }
                // On narrow phones leave the spare width for the longer backup description.
                .frame(maxWidth: compact ? nil : .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Monitors. \(count)")
            .reportsLayout("home-monitor-card")
            if !stacked {
                Divider().frame(height: 28)
            }
            Button(action: onBackups) {
                HStack(spacing: 6) {
                    Image(systemName: "clock.arrow.circlepath")
                        .foregroundStyle(palette.tone(backups.tone))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(backups.figure == "Copied" ? "Backup copied" : "Backups").bold()
                        FittingText(
                            text: backup, color: palette.secondary, style: .subheadline, weight: .regular,
                            identifier: "backup-status", breaksWords: false
                        )
                    }
                    chevron
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Backups. \(backup)")
            .reportsLayout("home-backup-card")
        }
        .font(.subheadline)
        .buttonStyle(.plain)
        .foregroundStyle(palette.ink)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.caption.bold())
            .foregroundStyle(palette.tertiary)
            .accessibilityHidden(true)
    }

    private var count: String {
        // A mailbox report can include more checks than it names.
        if monitors.line.contains("are answering") { return "\(monitors.figure) up" }
        return monitors.line.isEmpty ? monitors.figure : monitors.line
    }

    private var backup: String {
        if backups.figure == "Copied" { return "Copy time unavailable" }
        return backups.line.isEmpty ? backups.figure : backups.line
    }
}
