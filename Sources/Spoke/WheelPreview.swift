import SwiftUI
import UniformTypeIdentifiers

struct SliceShape: Shape {
    var index: Int, count: Int, inner: CGFloat, outer: CGFloat
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let step = 360.0 / Double(count)
        let h = 2.6 * Double(rect.width / 420)      // seam half-width, constant along the slice
        func off(_ r: CGFloat) -> Double { asin(min(h / Double(r), 1)) * 180 / .pi }
        let mid = Double(index) * step - 90
        let o1 = mid - step / 2 + off(outer), o2 = mid + step / 2 - off(outer)
        let i1 = mid - step / 2 + off(inner), i2 = mid + step / 2 - off(inner)
        func pt(_ r: CGFloat, _ a: Double) -> CGPoint { CGPoint(x: c.x + r * CGFloat(cos(a * .pi / 180)), y: c.y + r * CGFloat(sin(a * .pi / 180))) }
        var p = Path()
        let n = 24
        p.move(to: pt(outer, o1))
        for k in 1...n { p.addLine(to: pt(outer, o1 + (o2 - o1) * Double(k) / Double(n))) }
        for k in 0...n { p.addLine(to: pt(inner, i2 - (i2 - i1) * Double(k) / Double(n))) }
        p.closeSubpath()
        return p
    }
}

/// A live picture of the wheel being edited. Click a slice to edit it, drag one onto another to swap them,
/// drop an image file on a slice to use it as that button's icon.
struct WheelPreview: View {
    let items: [Item]
    let pack: EditablePack
    let title: String
    let backTitle: String?
    @Binding var selected: Int?
    var onCenter: () -> Void = {}
    var onSwap: (Int, Int) -> Void = { _, _ in }
    var onDropImage: (Int, URL) -> Void = { _, _ in }
    var size: CGFloat = 420
    /// The wheel's own accent ("#RRGGBB"); empty means the app-wide one.
    var wheelAccent: String? = nil

    @AppStorage("wheelTheme") private var wheelTheme = "dark"
    @AppStorage("accentHex") private var accentHex = ""
    @Environment(\.colorScheme) private var scheme
    @State private var dragFrom: Int?
    @State private var dragTo: Int?
    @State private var dragPoint: CGPoint?
    @State private var dropTarget: Int?

    private var light: Bool { wheelTheme == "light" || (wheelTheme == "auto" && scheme == .light) }
    private var pal: WheelPalette { WheelPalette.make(light: light) }
    private var accent: NSColor? { parseColor(wheelAccent ?? "") ?? parseColor(accentHex) }
    private var resolved: [ResolvedItem] { items.enumerated().map { resolve($1, index: $0, pack: pack.loaded) } }
    private func c(_ n: NSColor) -> Color { Color(nsColor: n) }

    private var inner: CGFloat { size * 0.19 }
    private var outer: CGFloat { size * 0.47 }

    private func slice(at p: CGPoint) -> Int? {
        let dx = p.x - size / 2, dy = p.y - size / 2
        let d = hypot(dx, dy)
        if d < inner * 0.85 || d > outer + 14 || items.isEmpty { return nil }
        var deg = atan2(dy, dx) * 180 / .pi + 90
        if deg < 0 { deg += 360 }
        let step = 360.0 / Double(items.count)
        return Int((deg / step).rounded()) % items.count
    }

    var body: some View {
        let rs = resolved
        ZStack {
            ForEach(Array(rs.enumerated()), id: \.offset) { i, r in
                let on = selected == i || dragTo == i || dropTarget == i
                let fill: Color = on ? c(accent ?? r.color) : c(pal.slice).opacity(0.95)
                SliceShape(index: i, count: max(rs.count, 1), inner: inner, outer: on ? outer + 8 : outer)
                    .fill(fill)
                    .overlay(SliceShape(index: i, count: max(rs.count, 1), inner: inner, outer: on ? outer + 8 : outer)
                        .stroke(on ? Color.white.opacity(0.4) : c(pal.stroke), style: StrokeStyle(lineWidth: dragTo == i ? 2.5 : 1)))
                    .shadow(color: .black.opacity(light ? 0.15 : 0.35), radius: 8)
                    .opacity(dragFrom == i ? 0.45 : 1)
                icon(r, i, rs.count, on)
            }
            Circle().fill(c(pal.hub))
                .overlay(Circle().stroke(accent.map { c($0) } ?? c(pal.hubStroke), lineWidth: accent == nil ? 1 : 2.5))
                .frame(width: (inner - 6) * 2, height: (inner - 6) * 2)
            VStack(spacing: 2) {
                Text(selected.flatMap { $0 < items.count ? items[$0].name : nil } ?? (backTitle != nil ? "Back" : title))
                    .font(.system(size: 17, weight: .bold)).foregroundColor(c(pal.title)).lineLimit(1).minimumScaleFactor(0.6)
                Text(selected.flatMap { $0 < items.count ? items[$0].kindLabel : nil } ?? (backTitle.map { "‹ " + $0 } ?? "CLICK A BUTTON"))
                    .font(.system(size: 8.5, weight: .semibold)).tracking(1.2).foregroundColor(c(pal.subtitle))
            }.frame(width: inner * 1.6)

            if let f = dragFrom, let p = dragPoint, f < rs.count {
                Image(nsImage: rs[f].image).resizable().scaledToFit().frame(width: 40, height: 40)
                    .padding(8).background(c(rs[f].color)).clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(radius: 8).position(p).allowsHitTesting(false)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if dragFrom == nil { dragFrom = slice(at: v.startLocation) }
                    if dragFrom != nil, hypot(v.translation.width, v.translation.height) > 8 {
                        dragPoint = v.location
                        let t = slice(at: v.location)
                        dragTo = (t != dragFrom) ? t : nil
                    }
                }
                .onEnded { v in
                    let moved = hypot(v.translation.width, v.translation.height) > 8
                    if let f = dragFrom, moved, let t = dragTo { onSwap(f, t) }
                    else if !moved {
                        let p = v.location
                        let dx = p.x - size / 2, dy = p.y - size / 2, d = hypot(dx, dy)
                        if d < inner * 0.85 { if backTitle != nil { onCenter() } else { selected = nil } }
                        else { selected = slice(at: p) }
                    }
                    dragFrom = nil; dragTo = nil; dragPoint = nil
                }
        )
        .onDrop(of: [UTType.fileURL], delegate: ImageDrop(slice: { slice(at: $0) }, target: $dropTarget, onDrop: onDropImage))
    }

    @ViewBuilder
    private func icon(_ r: ResolvedItem, _ i: Int, _ n: Int, _ on: Bool) -> some View {
        let step = 360.0 / Double(max(n, 1))
        let a = (Double(i) * step - 90) * .pi / 180
        let mid = (inner + outer) / 2
        let sz: CGFloat = (n > 10 ? 36 : 44) * (on ? 1.12 : 1)
        let pic = (light && !on) ? (r.alt ?? r.image) : r.image
        VStack(spacing: 3) {
            Group {
                switch r.tile {
                case "light":
                    Image(nsImage: pic).resizable().scaledToFit().padding(sz * 0.19).frame(width: sz, height: sz)
                        .background(Color(red: 0.97, green: 0.96, blue: 1)).clipShape(RoundedRectangle(cornerRadius: sz * 0.3))
                case "full":
                    Image(nsImage: pic).resizable().scaledToFill().frame(width: sz, height: sz).clipShape(RoundedRectangle(cornerRadius: sz * 0.3))
                default:
                    Image(nsImage: pic).resizable().scaledToFit().frame(width: sz * 0.85, height: sz * 0.85)
                }
            }
            Text(r.item.name).font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(on ? .white : c(pal.label)).lineLimit(1).frame(width: 70)
        }
        .offset(x: CGFloat(cos(a)) * mid, y: CGFloat(sin(a)) * mid)
        .opacity(dragFrom == i ? 0.4 : 1)
        .allowsHitTesting(false)
    }
}

struct ImageDrop: DropDelegate {
    let slice: (CGPoint) -> Int?
    @Binding var target: Int?
    let onDrop: (Int, URL) -> Void

    func dropEntered(info: DropInfo) { target = slice(info.location) }
    func dropUpdated(info: DropInfo) -> DropProposal? { target = slice(info.location); return DropProposal(operation: target == nil ? .forbidden : .copy) }
    func dropExited(info: DropInfo) { target = nil }
    func performDrop(info: DropInfo) -> Bool {
        defer { target = nil }
        guard let i = slice(info.location), let p = info.itemProviders(for: [UTType.fileURL]).first else { return false }
        _ = p.loadObject(ofClass: URL.self) { url, _ in
            guard let url = url, ["png", "jpg", "jpeg", "gif", "tiff", "heic", "webp", "icns"].contains(url.pathExtension.lowercased()) else { return }
            DispatchQueue.main.async { onDrop(i, url) }
        }
        return true
    }
}
