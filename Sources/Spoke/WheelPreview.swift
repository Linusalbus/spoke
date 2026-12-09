import SwiftUI

struct SliceShape: Shape {
    var index: Int, count: Int, inner: CGFloat, outer: CGFloat
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let step = 360.0 / Double(count), gap = 1.6
        let a1 = Double(index) * step - step / 2 + gap - 90, a2 = Double(index) * step + step / 2 - gap - 90
        func pt(_ r: CGFloat, _ a: Double) -> CGPoint { CGPoint(x: c.x + r * CGFloat(cos(a * .pi / 180)), y: c.y + r * CGFloat(sin(a * .pi / 180))) }
        var p = Path()
        let n = 24
        p.move(to: pt(outer, a1))
        for k in 1...n { p.addLine(to: pt(outer, a1 + (a2 - a1) * Double(k) / Double(n))) }
        for k in 0...n { p.addLine(to: pt(inner, a2 - (a2 - a1) * Double(k) / Double(n))) }
        p.closeSubpath()
        return p
    }
}

/// A live picture of the wheel being edited. Click a slice to edit that button.
struct WheelPreview: View {
    let items: [Item]
    let pack: EditablePack
    let title: String
    let backTitle: String?
    @Binding var selected: Int?
    var onCenter: () -> Void = {}
    var size: CGFloat = 420

    private var resolved: [ResolvedItem] { items.enumerated().map { resolve($1, index: $0, pack: pack.loaded) } }

    var body: some View {
        let inner = size * 0.19, outer = size * 0.47
        let rs = resolved
        ZStack {
            ForEach(Array(rs.enumerated()), id: \.offset) { i, r in
                let on = selected == i
                SliceShape(index: i, count: max(rs.count, 1), inner: inner, outer: on ? outer + 8 : outer)
                    .fill(on ? Color(nsColor: r.color) : Color(red: 0.10, green: 0.09, blue: 0.16).opacity(0.92))
                    .overlay(SliceShape(index: i, count: max(rs.count, 1), inner: inner, outer: on ? outer + 8 : outer)
                        .stroke(Color.white.opacity(on ? 0.4 : 0.1), lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 8)
                icon(r, i, rs.count, inner, outer, on)
            }
            Circle().fill(Color(red: 0.08, green: 0.07, blue: 0.13)).overlay(Circle().stroke(Color.white.opacity(0.14)))
                .frame(width: (inner - 6) * 2, height: (inner - 6) * 2)
            VStack(spacing: 2) {
                Text(selected.flatMap { $0 < items.count ? items[$0].name : nil } ?? (backTitle != nil ? "Back" : title))
                    .font(.system(size: 17, weight: .bold)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.6)
                Text(selected.flatMap { $0 < items.count ? items[$0].kindLabel : nil } ?? (backTitle.map { "‹ " + $0 } ?? "CLICK A BUTTON"))
                    .font(.system(size: 8.5, weight: .semibold)).tracking(1.2).foregroundColor(.white.opacity(0.5))
            }.frame(width: inner * 1.6)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).onEnded { v in
            let dx = v.location.x - size / 2, dy = v.location.y - size / 2
            let d = hypot(dx, dy)
            if d < inner * 0.85 { if backTitle != nil { onCenter() } else { selected = nil }; return }
            if d > outer + 14 { selected = nil; return }
            var deg = atan2(dy, dx) * 180 / .pi + 90
            if deg < 0 { deg += 360 }
            let step = 360.0 / Double(max(items.count, 1))
            selected = Int((deg / step).rounded()) % max(items.count, 1)
        })
    }

    @ViewBuilder
    private func icon(_ r: ResolvedItem, _ i: Int, _ n: Int, _ inner: CGFloat, _ outer: CGFloat, _ on: Bool) -> some View {
        let step = 360.0 / Double(max(n, 1))
        let a = (Double(i) * step - 90) * .pi / 180
        let mid = (inner + outer) / 2
        let sz: CGFloat = (n > 10 ? 36 : 44) * (on ? 1.12 : 1)
        VStack(spacing: 3) {
            Group {
                switch r.tile {
                case "light":
                    Image(nsImage: r.image).resizable().scaledToFit().padding(sz * 0.19).frame(width: sz, height: sz)
                        .background(Color(red: 0.97, green: 0.96, blue: 1)).clipShape(RoundedRectangle(cornerRadius: sz * 0.3))
                case "full":
                    Image(nsImage: r.image).resizable().scaledToFill().frame(width: sz, height: sz).clipShape(RoundedRectangle(cornerRadius: sz * 0.3))
                default:
                    Image(nsImage: r.image).resizable().scaledToFit().frame(width: sz * 0.85, height: sz * 0.85)
                }
            }
            Text(r.item.name).font(.system(size: 10.5, weight: .semibold)).foregroundColor(.white.opacity(on ? 1 : 0.7)).lineLimit(1).frame(width: 70)
        }
        .offset(x: CGFloat(cos(a)) * mid, y: CGFloat(sin(a)) * mid)
        .allowsHitTesting(false)
    }
}
