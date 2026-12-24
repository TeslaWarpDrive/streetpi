import StreetPiCore
import SwiftUI

/// Services and containers. Each row is a name with its status beside it, never color alone.
struct MachineListScreen: View {
    var title: String
    var intro: String
    var rows: [NamedRow]
    var note: String?
    var mark: StatusMark
    var groupsServices = false
    var theme: StreetTheme
    var wide: Bool

    var body: some View {
        ControlScreen(wide: wide) {
            ControlTitle(title: title, line: intro, theme: theme)
            if let note {
                PlainTile(title: note, line: LiveReadCopy.tryAgain, theme: theme)
            }
            if !rows.isEmpty {
                if groupsServices {
                    ServiceGroups(rows: rows)
                } else {
                    StatusList(lines: lines, mark: mark)
                }
            }
        }
    }

    private var lines: [StatusLine] {
        rows.map { row in
            StatusLine(
                id: row.id,
                name: row.name,
                word: row.detail,
                tone: StatusLine.tone(forWord: row.detail)
            )
        }
    }
}

/// A timeline of raised alarms. The time shows only when the source gave one.
struct AlertsScreen: View {
    var alerts: [HouseAlert]
    var note: String?
    var theme: StreetTheme
    var wide: Bool

    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        DeskScroll(wide: wide) {
            Text("Alerts")
                .font(AfterglowType.display)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let note, alerts.isEmpty {
                Text(note)
                    .font(.body)
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(LiveReadCopy.tryAgain)
                    .font(.subheadline)
                    .foregroundStyle(palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if alerts.isEmpty {
                AlertsQuiet()
            } else {
                AlertsStayLine()
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(alerts.enumerated()), id: \.element.id) { index, alert in
                        AlertTimelineRow(alert: alert, isLast: index == alerts.count - 1)
                    }
                }
            }
        }
    }

    static let stayLine = "These stay in the app. BetteriHome does not send push notifications."
}

private struct AlertsStayLine: View {
    @Environment(\.afterglowPalette) private var palette
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var space: CGFloat = 4

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // A whole word can exceed the line width. Fit only that word on its own row.
            WordFlow(spacing: space) {
                ForEach(Array(AlertsScreen.stayLine.split(separator: " ").enumerated()), id: \.offset) { _, word in
                    Text(verbatim: String(word))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
            .font(.body)
            .foregroundStyle(palette.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AlertsScreen.stayLine)
        } else {
            FittingText(
                text: AlertsScreen.stayLine, color: palette.secondary, style: .body,
                weight: .regular, identifier: "alerts-stay-line"
            )
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct AlertTimelineRow: View {
    var alert: HouseAlert
    var isLast: Bool
    @ScaledMetric(relativeTo: .title3) private var markerSide: CGFloat = 28

    @Environment(\.afterglowPalette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: AfterglowShape.line) {
            Image(systemName: AfterglowSymbol.status(alert.tone))
                .font(.title3)
                .foregroundStyle(palette.tone(alert.tone))
                .frame(width: markerSide, height: markerSide)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                if let raisedAt = alert.raisedAt {
                    Text(raisedAt, format: .dateTime.weekday(.abbreviated).hour().minute())
                        .font(AfterglowType.metadata)
                        .foregroundStyle(palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(alert.sentence)
                    .font(.body)
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, isLast ? 0 : AfterglowShape.block)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(alignment: .topLeading) {
            if !isLast {
                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 1)
                    .padding(.top, markerSide + 6)
                    .frame(width: markerSide, alignment: .center)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Nothing needs you right now." over a dim aura that never moves.
private struct AlertsQuiet: View {
    @Environment(\.afterglowPalette) private var palette
    @Environment(\.afterglowGate) private var gate
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AfterglowShape.panel, style: .continuous)
        VStack(alignment: .leading, spacing: AfterglowShape.line) {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    Text("Nothing needs you right now.")
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Label {
                        Text("Nothing needs you right now.")
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: AfterglowSymbol.status(.calm))
                            .foregroundStyle(palette.calm)
                            .accessibilityHidden(true)
                    }
                }
            }
            .font(AfterglowType.title)
            .foregroundStyle(palette.ink)
            .accessibilityAddTraits(.isHeader)
            AlertsStayLine()
        }
        .padding(AfterglowShape.panelPadding)
        .padding(.top, 96)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            AuraView(tone: .calm)
                .environment(\.afterglowGate, stillGate)
                .opacity(0.35)
                .accessibilityHidden(true)
        }
        .background(palette.ground)
        .clipShape(shape)
        .overlay { shape.strokeBorder(palette.hairline, lineWidth: 1) }
    }

    /// Always the fixed wash: no mesh, no timeline, whatever Reduce Motion says.
    private var stillGate: AfterglowMotionGate {
        AfterglowMotionGate(reduceMotion: true, still: gate.still, reduceTransparency: gate.reduceTransparency)
    }
}
