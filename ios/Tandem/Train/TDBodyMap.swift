import SwiftUI
import TandemCore

/// Stylized front-view muscle map for exercise illustrations — each TDArea lights
/// its zone (06-gym "exercise illustrations"). Drawn from overlapping shapes so
/// the figure reads as one connected body, not floating blobs.
struct TDBodyMap: View {
    var area: TDArea?
    var color: Color = TDC.train
    var size: CGFloat = 44

    /// zones: 1 chest, 2 lats/back, 3 shoulders, 4 arms, 5 core, 6 glutes, 7 legs
    private func lit(_ z: Int) -> Bool {
        guard let area else { return (1...7).contains(z) }  // full body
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
            let u = sz.width / 100          // unit on a 100×152 design space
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
            let head = Circle().path(in: CGRect(x: px(42), y: px(2), width: px(16), height: px(16)))
            ctx.fill(head, with: .color(TDC.text3.opacity(0.22)))
            // neck
            zone(CGRect(x: 45, y: 17, width: 10, height: 8), 4, -1)
            // chest (1) — tapered torso, widest at the shoulders
            zone(CGRect(x: 32, y: 25, width: 36, height: 32), 10, 1)
            // lats / back (2) — side wedges between arm and torso
            zone(CGRect(x: 27, y: 30, width: 6, height: 30), 3, 2)
            zone(CGRect(x: 67, y: 30, width: 6, height: 30), 3, 2)
            // deltoids (3) — caps overlapping torso AND arm tops so the arm reads connected
            zone(CGRect(x: 23, y: 26, width: 13, height: 13), 6.5, 3)
            zone(CGRect(x: 64, y: 26, width: 13, height: 13), 6.5, 3)
            // arms (4) — long capsules tucked under the delts, close to the body
            zone(CGRect(x: 21, y: 35, width: 10, height: 42), 5, 4)
            zone(CGRect(x: 69, y: 35, width: 10, height: 42), 5, 4)
            // core (5) — abs, narrower than the chest
            zone(CGRect(x: 38, y: 58, width: 24, height: 19), 7, 5)
            // glutes / hips (6)
            zone(CGRect(x: 34, y: 78, width: 32, height: 17), 8, 6)
            // legs (7) — thighs flowing into calves
            zone(CGRect(x: 36, y: 96, width: 12, height: 50), 6, 7)
            zone(CGRect(x: 52, y: 96, width: 12, height: 50), 6, 7)
        }
        .frame(width: size, height: size * 1.5)
        .accessibilityLabel(area.map { "\($0.rawValue) muscles" } ?? "full body")
    }
}
