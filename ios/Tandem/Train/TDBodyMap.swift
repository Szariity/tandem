import SwiftUI
import TandemCore

/// Stylized front-view muscle map for exercise illustrations — each TDArea lights
/// its zone (06-gym "exercise illustrations"). Drawn from simple shapes so it
/// renders identically on both devices and under glass tint.
struct TDBodyMap: View {
    var area: TDArea?
    var color: Color = TDC.train
    var size: CGFloat = 44

    /// zones: head, chest, lats(back), shoulders, arms, core, glutes, legs
    private func lit(_ z: Int) -> Bool {
        guard let area else { return [1, 2, 3, 4, 5, 6, 7].contains(z) }  // full body
        switch (area, z) {
        case (.chest, 1), (.back, 2), (.shoulders, 3), (.arms, 4),
             (.core, 5), (.glutes, 6), (.legs, 7):
            return true
        case (.cardio, _), (.mobility, _):
            return true
        default: return false
        }
    }
    /// full-body exercises glow harder than stretch/mobility
    private var dim: Double { area == .mobility ? 0.45 : 1 }

    var body: some View {
        Canvas { ctx, sz in
            let u = sz.width / 100          // unit on a 100×190 design space
            func px(_ v: CGFloat) -> CGFloat { v * u }
            func zone(_ rect: CGRect, _ radius: CGFloat, _ z: Int) {
                let p = RoundedRectangle(cornerRadius: px(radius), style: .continuous)
                    .path(in: CGRect(x: px(rect.minX), y: px(rect.minY),
                                     width: px(rect.width), height: px(rect.height)))
                if lit(z) {
                    ctx.fill(p, with: .color(color.opacity(0.85 * dim)))
                } else {
                    ctx.fill(p, with: .color(TDC.text3.opacity(0.22)))
                }
            }
            // head
            let head = Circle().path(in: CGRect(x: px(41), y: px(2), width: px(18), height: px(18)))
            ctx.fill(head, with: .color(TDC.text3.opacity(0.22)))
            // neck
            zone(CGRect(x: 44, y: 21, width: 12, height: 8), 4, -1)
            // chest (1)
            zone(CGRect(x: 30, y: 29, width: 40, height: 26), 9, 1)
            // lats / back (2) — side bars
            zone(CGRect(x: 22, y: 31, width: 7, height: 30), 3.5, 2)
            zone(CGRect(x: 71, y: 31, width: 7, height: 30), 3.5, 2)
            // shoulders (3)
            zone(CGRect(x: 24, y: 28, width: 14, height: 14), 7, 3)
            zone(CGRect(x: 62, y: 28, width: 14, height: 14), 7, 3)
            // arms (4)
            zone(CGRect(x: 14, y: 40, width: 9, height: 40), 4.5, 4)
            zone(CGRect(x: 77, y: 40, width: 9, height: 40), 4.5, 4)
            // core (5)
            zone(CGRect(x: 36, y: 57, width: 28, height: 20), 7, 5)
            // glutes / hips (6)
            zone(CGRect(x: 33, y: 79, width: 34, height: 16), 8, 6)
            // legs (7)
            zone(CGRect(x: 36, y: 97, width: 12, height: 48), 6, 7)
            zone(CGRect(x: 52, y: 97, width: 12, height: 48), 6, 7)
        }
        .frame(width: size, height: size * 1.5)
        .accessibilityLabel(area.map { "\($0.rawValue) muscles" } ?? "full body")
    }
}
