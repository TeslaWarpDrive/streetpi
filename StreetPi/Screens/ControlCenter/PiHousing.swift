import StreetPiCore
import SwiftUI

/// The same parts are drawn at board and thumbnail scale.
struct PiHousing: View {
    let kind: HistoryKind
    var selected = false

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let housing = RoundedRectangle(cornerRadius: side * 0.11)
            Canvas { context, size in
                context.scaleBy(x: size.width / 80, y: size.height / 80)
                switch kind {
                case .temperature: fan(in: &context)
                case .processor: processor(in: &context)
                case .memory: memory(in: &context)
                case .disk: disk(in: &context)
                }
            }
            .background(StreetColor.rgb(0x101217), in: housing)
            .clipShape(housing)
            .overlay { housing.strokeBorder(.white.opacity(0.28), lineWidth: 1) }
            .shadow(color: .black.opacity(0.75), radius: 2, y: 3)
            .overlay {
                if selected {
                    housing.stroke(.black, lineWidth: 8)
                    housing.stroke(.white, lineWidth: 4)
                }
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    let diameter = max(21, side * 0.31)
                    Image(systemName: "checkmark")
                        .resizable()
                        .scaledToFit()
                        .fontWeight(.black)
                        .foregroundStyle(.black)
                        .padding(diameter * 0.23)
                        .frame(width: diameter, height: diameter)
                        .background(.white, in: Circle())
                        .overlay { Circle().stroke(.black, lineWidth: 2.5) }
                        .offset(x: diameter * 0.32, y: -diameter * 0.32)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func fan(in context: inout GraphicsContext) {
        for x: CGFloat in [6, 68] {
            for y: CGFloat in [6, 68] {
                let screw = CGRect(x: x, y: y, width: 6, height: 6)
                context.fill(Path(ellipseIn: screw), with: .color(StreetColor.rgb(0xBEA784)))
                context.fill(Path(screw.insetBy(dx: 2, dy: 1)), with: .color(.black))
            }
        }
        context.translateBy(x: 40, y: 40)
        context.fill(Path(ellipseIn: CGRect(x: -36, y: -36, width: 72, height: 72)), with: .color(.black))
        var blade = Path()
        blade.move(to: CGPoint(x: 0, y: -8))
        blade.addCurve(to: CGPoint(x: 23, y: -24), control1: CGPoint(x: 2, y: -22), control2: CGPoint(x: 17, y: -29))
        blade.addQuadCurve(to: CGPoint(x: 29, y: -15), control: CGPoint(x: 27, y: -19))
        blade.addQuadCurve(to: CGPoint(x: 7, y: -3), control: CGPoint(x: 15, y: -18))
        blade.closeSubpath()
        for _ in 0..<8 {
            context.fill(blade, with: .color(StreetColor.rgb(0x43454B)))
            context.stroke(blade, with: .color(.white.opacity(0.3)), lineWidth: 0.8)
            context.rotate(by: .degrees(45))
        }
        let hub = Path(ellipseIn: CGRect(x: -12, y: -12, width: 24, height: 24))
        context.fill(hub, with: .color(StreetColor.rgb(0x24252A)))
        context.stroke(hub, with: .color(.gray), lineWidth: 1)
    }

    private func processor(in context: inout GraphicsContext) {
        context.fill(Path(CGRect(x: 0, y: 0, width: 80, height: 80)), with: .color(StreetColor.rgb(0x19483D)))
        for _ in 0..<4 {
            for pin in 0..<10 {
                let x = CGFloat(pin) * 7 + 7
                context.fill(Path(CGRect(x: x, y: 3, width: 3, height: 4)), with: .color(.yellow.opacity(0.74)))
            }
            context.translateBy(x: 80, y: 0)
            context.rotate(by: .degrees(90))
        }
        let lid = Path(roundedRect: CGRect(x: 11, y: 11, width: 58, height: 58), cornerRadius: 5)
        context.fill(lid, with: .color(StreetColor.rgb(0xBDB7AD)))
        context.stroke(lid, with: .color(.white.opacity(0.8)), lineWidth: 2)
        for y in stride(from: 16, through: 64, by: 3) {
            context.fill(Path(CGRect(x: 14, y: y, width: 52, height: 1)), with: .color(.black.opacity(0.08)))
        }
    }

    private func memory(in context: inout GraphicsContext) {
        for y: CGFloat in [7, 43] {
            for pin in 0..<12 {
                let x = CGFloat(pin) * 6 + 5
                context.fill(Path(CGRect(x: x, y: y, width: 3, height: 30)), with: .color(.gray))
            }
            let chip = Path(roundedRect: CGRect(x: 4, y: y + 4, width: 72, height: 22), cornerRadius: 2)
            context.fill(chip, with: .color(StreetColor.rgb(0x30333C)))
            context.stroke(chip, with: .color(.white.opacity(0.3)), lineWidth: 1)
            context.fill(Path(ellipseIn: CGRect(x: 9, y: y + 8, width: 4, height: 4)), with: .color(.black))
        }
    }

    private func disk(in context: inout GraphicsContext) {
        let metal = Path(roundedRect: CGRect(x: 2, y: 2, width: 76, height: 57), cornerRadius: 6)
        context.fill(metal, with: .color(StreetColor.rgb(0xA29F9B)))
        context.stroke(metal, with: .color(.white), lineWidth: 2)
        for x: CGFloat in [12, 58] {
            context.fill(Path(CGRect(x: x, y: 13, width: 10, height: 29)), with: .color(.black.opacity(0.7)))
        }
        for pin in 0..<8 {
            let x = CGFloat(pin) * 8 + 9
            let contact = Path(roundedRect: CGRect(x: x, y: 62, width: 5, height: 13), cornerRadius: 1)
            context.fill(contact, with: .color(StreetColor.rgb(0xE9B663)))
        }
    }
}
