import StreetPiCore
import SwiftUI
import UIKit

/// One service at a glance. The icon and dot sit on top. The name and status sit on the bottom.
struct ServiceSquareTile: View {
    var square: ServiceSquare
    /// Default-size tiles share one row and read as squares.
    var readsAsSquare: Bool = false
    var onOpen: () -> Void

    @Environment(\.afterglowPalette) private var palette
    /// About as tall as a phone tile is wide, so the row reads as squares. It grows with the text.
    @ScaledMetric(relativeTo: .caption) private var squareSide: CGFloat = 78

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 4) {
                    Image(systemName: symbol)
                        .font(.body)
                        .foregroundStyle(palette.accent)
                        .accessibilityHidden(true)
                    Spacer(minLength: 2)
                    StatusDot(tone: square.tone)
                }
                Spacer(minLength: AfterglowShape.line)
                UnbrokenTitle(
                    text: square.title,
                    color: palette.ink,
                    alignment: .left,
                    bold: true,
                    style: .caption1
                )
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                FittingText(
                    text: square.word,
                    color: palette.secondary,
                    style: .caption1,
                    weight: .regular,
                    identifier: "service-status",
                    breaksWords: false
                )
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 3)
            .padding(.vertical, AfterglowShape.line)
            .frame(maxWidth: .infinity, minHeight: readsAsSquare ? squareSide : nil, alignment: .top)
            .background(palette.panel, in: RoundedRectangle(cornerRadius: AfterglowShape.tile, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AfterglowShape.tile, style: .continuous)
                    .strokeBorder(palette.hairline, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(square.title), \(square.word)")
    }

    private var symbol: String {
        switch square.group {
        case .streaming:
            "play.tv"
        case .remoteHelp:
            "display.and.arrow.down"
        case .adBlockerAndDNS:
            "shield.lefthalf.filled"
        case .internet:
            "globe"
        case .address:
            "network"
        case .piHealth:
            "cpu"
        case .backups:
            "externaldrive.badge.timemachine"
        case .monitors:
            "list.bullet.rectangle"
        case .smartHome:
            "homekit"
        }
    }
}

/// Narrow tiles break after a slash, then by character if a word still cannot fit.
struct UnbrokenTitle: UIViewRepresentable {
    var text: String
    var color: Color
    var alignment: NSTextAlignment = .center
    var bold: Bool = false
    var style: UIFont.TextStyle = .subheadline

    func makeUIView(context: Context) -> WholeTitleLabel {
        let label = WholeTitleLabel()
        label.numberOfLines = 0
        label.lineBreakMode = .byCharWrapping
        label.lineBreakStrategy = []
        label.adjustsFontSizeToFitWidth = false
        label.adjustsFontForContentSizeCategory = false
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.accessibilityIdentifier = "service-title"
        updateUIView(label, context: context)
        return label
    }

    func updateUIView(_ label: WholeTitleLabel, context: Context) {
        label.title = self
        label.accessibilityLabel = text
        label.fit()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: WholeTitleLabel, context: Context) -> CGSize? {
        let layout = fittedTitle(width: proposal.width, traits: uiView.traitCollection)
        let rect = layout.title.boundingRect(
            with: CGSize(width: layout.width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        return CGSize(width: layout.width, height: ceil(rect.height))
    }

    /// Use the same line breaks for SwiftUI measurement and the label's final bounds.
    fileprivate func fittedTitle(
        width proposedWidth: CGFloat?, traits: UITraitCollection
    ) -> (width: CGFloat, title: NSAttributedString) {
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits)
        let weight: UIFont.Weight = bold ? .bold : .regular
        let preferred = UIFont.systemFont(ofSize: base.pointSize, weight: weight)
        let full = (text as NSString).size(withAttributes: [.font: preferred]).width
        let hasSlash = text.contains("/")
        // Reserve room for rounding in both the proposed and final tile widths.
        let margin: CGFloat = hasSlash ? 2 : 0
        let natural = ceil(full + margin)
        let width = min(proposedWidth ?? natural, natural)
        let available = width - margin
        let split = hasSlash && full > available
        let display = split ? text.replacingOccurrences(of: "/", with: "/\n") : text

        // Fit individual lines only after choosing the breaks. Accessibility sizes stay full size.
        var font = preferred
        if width > 1, full > available, !traits.preferredContentSizeCategory.isAccessibilityCategory {
            let longest = display.components(separatedBy: "\n").map {
                ($0 as NSString).size(withAttributes: [.font: preferred]).width
            }.max() ?? full
            if longest > available {
                let scale = max(0.7, min(available, width - 1) / longest)
                font = UIFont.systemFont(ofSize: base.pointSize * scale, weight: weight)
            }
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.usesDefaultHyphenation = false
        paragraph.hyphenationFactor = 0
        paragraph.lineBreakMode = .byCharWrapping
        paragraph.lineBreakStrategy = []
        paragraph.alignment = alignment
        let title = NSAttributedString(
            string: display,
            attributes: [.font: font, .foregroundColor: UIColor(color), .paragraphStyle: paragraph]
        )
        return (width, title)
    }
}

/// SwiftUI can probe several widths before it gives the label its final bounds.
final class WholeTitleLabel: UILabel {
    var title: UnbrokenTitle?

    override func layoutSubviews() {
        super.layoutSubviews()
        fit()
    }

    func fit() {
        guard let title else { return }
        let width = bounds.width > 0 ? bounds.width : nil
        let layout = title.fittedTitle(width: width, traits: traitCollection)
        guard attributedText != layout.title else { return }
        textAlignment = title.alignment
        attributedText = layout.title
    }
}
