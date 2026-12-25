import SwiftUI

/// A layered PCB with copper tracks, mounting holes, a GPIO header and edge connectors.
struct PiCircuitBoard: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 310, y: size.height / 170)
            context.translateBy(x: 5, y: 10)
            func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ color: UInt32) {
                let path = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
                context.fill(path, with: .color(StreetColor.rgb(color)))
            }

            block(0, 4, 300, 150, 12, 0x564B1D)
            block(0, 2, 300, 150, 12, 0x979244)
            block(0, 0, 300, 150, 12, 0x329767)
            block(1, 1, 298, 148, 11, 0x065138)

            for i in 0..<18 {
                let x = 8 + CGFloat(i) * 14
                let y = CGFloat(24 + i % 5 * 20)
                for offset: CGFloat in [0, 2.5, 5] {
                    var path = Path()
                    path.move(to: CGPoint(x: x + offset, y: 11))
                    path.addLine(to: CGPoint(x: x + offset, y: y))
                    path.addLine(to: CGPoint(x: x + offset + 13, y: y + 13))
                    path.addLine(to: CGPoint(x: x + offset + 13, y: 142))
                    context.stroke(path, with: .color(.mint.opacity(0.32)), lineWidth: 0.7)
                }
                block(x, y, 4, 4, 2, 0xBCB581)
                block(x + 1, y + 1, 2, 2, 1, 0x133A2C)
            }

            for x: CGFloat in [5, 261] {
                for y: CGFloat in [5, 132] {
                    block(x, y, 13, 13, 6.5, 0xFFCE6A)
                    block(x + 2, y + 2, 9, 9, 4.5, 0x895323)
                    block(x + 2, y + 3, 9, 8, 4, 0x080F15)
                }
            }

            block(30, 2, 161, 11, 2, 0x111817)
            for pin in 0..<40 {
                let x = 33 + CGFloat(pin) * 4
                for y: CGFloat in [3, 9] {
                    block(x, y - 6, 2, 9, 1, 0x915921)
                    block(x, y - 6, 1, 8, 0.5, 0xFFCD69)
                    block(x, y - 6, 2, 2, 1, 0xFFF4B8)
                }
            }

            for x: CGFloat in [10, 119, 195, 259] {
                for i in 0..<9 {
                    let y = 23 + CGFloat(i) * 12
                    block(x, y, 6, 4, 1, 0xD1C9AA)
                    block(x + 1, y, 4, 4, 0, i.isMultiple(of: 3) ? 0x17221F : 0xAD7C4B)
                    block(x, y + 6, 3, 2, 0.5, 0xEFE4CF)
                }
            }

            // Side ports with a folded metal lip and recessed sockets.
            for i in 0..<3 {
                let y = 6 + CGFloat(i) * 46
                block(270, y, 34, 43, 3, 0x514942)
                block(269, y, 34, 35, 2, 0xE2D9C8)
                block(270, y + 1, 32, 33, 1, 0xB8B1A9)
                block(271, y + 35, 31, 7, 1, 0x111719)
                block(275, y + 36, 23, 2, 1, i == 2 ? 0xD8A443 : 0x337AC5)
                for inset: CGFloat in [7, 23] {
                    block(283, y + inset, 16, 5, 1, 0x544F4A)
                    block(282, y + inset + 1, 14, 4, 1, 0xDAD2C8)
                }
            }
            for x: CGFloat in [32, 80, 124] {
                block(x, 137, 26, 18, 3, 0xE6D7C2)
                block(x + 1, 138, 24, 12, 2, 0xBFB2A5)
                block(x + 1, 149, 24, 7, 3, 0x24201F)
                block(x + 5, 151, 16, 1.5, 0.5, 0xF8C771)
            }
            block(211, 121, 35, 12, 1, 0x192520)
            for i in 0..<8 {
                block(212 + CGFloat(i) * 4, 138, 2, 5, 1, 0xE5CAA2)
            }
        }
        .shadow(color: .black.opacity(0.48), radius: 8, y: 9)
        .accessibilityHidden(true)
    }
}
