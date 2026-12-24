import SwiftUI
import UIKit

/// Wrap phrases without hyphens. A single-line name gets its natural width
/// first, then UILabel fits just that name to the space left on its line.
struct FittingText: UIViewRepresentable {
    var text: String
    var color: Color
    var style: UIFont.TextStyle
    var weight: UIFont.Weight
    var identifier: String
    var singleLine = false

    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.adjustsFontForContentSizeCategory = true
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        label.setContentHuggingPriority(.required, for: .vertical)
        label.isAccessibilityElement = true
        apply(label)
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        apply(label)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
        apply(uiView)
        let font = uiView.font ?? UIFont.preferredFont(forTextStyle: style)
        let full = (text as NSString).size(withAttributes: [.font: font])
        let natural = CGSize(width: ceil(full.width), height: ceil(max(full.height, font.lineHeight)))
        guard let limit = proposal.width, limit.isFinite else { return natural }
        if singleLine {
            return CGSize(width: min(limit, natural.width), height: natural.height)
        }
        guard limit + 0.5 < full.width else { return natural }
        let fitted = uiView.sizeThatFits(CGSize(width: limit, height: 10_000))
        return CGSize(width: ceil(limit), height: ceil(max(fitted.height, font.lineHeight)))
    }

    private func apply(_ label: UILabel) {
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: label.traitCollection)
        let font = UIFont.systemFont(ofSize: base.pointSize, weight: weight)
        label.accessibilityIdentifier = identifier
        label.accessibilityLabel = text
        label.numberOfLines = singleLine ? 1 : 0
        label.adjustsFontSizeToFitWidth = singleLine
        if singleLine {
            label.minimumScaleFactor = 0.5
            label.baselineAdjustment = .alignCenters
            label.lineBreakMode = .byClipping
            label.font = font
            label.textColor = UIColor(color)
            label.text = text
            return
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.usesDefaultHyphenation = false
        paragraph.hyphenationFactor = 0
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineBreakStrategy = []
        paragraph.alignment = .left
        label.lineBreakMode = paragraph.lineBreakMode
        label.lineBreakStrategy = paragraph.lineBreakStrategy
        label.attributedText = NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: UIColor(color),
                .paragraphStyle: paragraph,
            ]
        )
    }
}

/// Puts a phrase where the clearance test can read it. The mark does not paint.
struct SpokenMark: UIViewRepresentable {
    var text: String

    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.backgroundColor = .clear
        label.isUserInteractionEnabled = false
        apply(label)
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        apply(label)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UILabel, context: Context) -> CGSize? {
        CGSize(width: 1, height: 1)
    }

    private func apply(_ label: UILabel) {
        label.text = text
        label.textColor = .clear
        label.accessibilityLabel = text
    }
}
