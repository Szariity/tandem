import SwiftUI
import TandemCore

// MARK: - Ambient background — colour field the glass refracts

struct TDAmbient: View {
    let module: TDModule
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let (g1, g2) = module.glow
        let dark = scheme == .dark
        // compact: modules get a clear-but-subtle hue, Home's brand glow eases off
        let boost: Double = sizeClass == .compact ? (module == .home ? 0.9 : 1.35) : 1.0
        ZStack {
            TDC.bg
            RadialGradient(colors: [g1.opacity(min(0.6, (dark ? 0.46 : 0.26) * boost)), .clear],
                           center: .topTrailing, startRadius: 10, endRadius: 640)
            RadialGradient(colors: [g2.opacity(min(0.5, (dark ? 0.34 : 0.20) * boost)), .clear],
                           center: UnitPoint(x: -0.05, y: 0.42), startRadius: 10, endRadius: 540)
            RadialGradient(colors: [g1.opacity(min(0.45, (dark ? 0.26 : 0.16) * boost)), .clear],
                           center: UnitPoint(x: 0.75, y: 1.08), startRadius: 10, endRadius: 580)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Glass (Liquid Glass on iOS 26, material fallback below)

struct TDGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color? = nil
    var interactive = false

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: shape)
        } else {
            content
                .background((tint ?? Color.clear).opacity(tint == nil ? 0 : 0.16), in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(LinearGradient(colors: [TDC.hairlineTop, TDC.hairline, TDC.hairline],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .shadow(color: .black.opacity(0.16), radius: 16, y: 8)
        }
    }

    @available(iOS 26.0, *)
    private var glass: Glass {
        var g: Glass = .regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }
}

extension View {
    /// Glass surface in any shape.
    func tdGlass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(TDGlassModifier(shape: shape, tint: tint, interactive: interactive))
    }
    /// Glass rounded rectangle.
    func tdGlass(radius: CGFloat = 22, tint: Color? = nil, interactive: Bool = false) -> some View {
        tdGlass(RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, interactive: interactive)
    }
    /// Standard content card: 16pt padding on glass.
    func tdCard(tint: Color? = nil) -> some View {
        padding(16).tdGlass(radius: 22, tint: tint)
    }
}

// MARK: - Time formatting — the app speaks 12-hour time

enum TDTime {
    /// "14:30" → minutes since midnight.
    static func minutes(_ hhmm: String?) -> Int? {
        guard let p = hhmm?.split(separator: ":").compactMap({ Int($0) }), p.count == 2 else { return nil }
        return p[0] * 60 + p[1]
    }
    /// 870 → "2:30 PM"
    static func h12(mins: Int, period: Bool = true) -> String {
        let m = ((mins % 1440) + 1440) % 1440
        let h = m / 60, mm = m % 60
        let h12 = h % 12 == 0 ? 12 : h % 12
        let base = mm == 0 && !period ? "\(h12)" : String(format: "%d:%02d", h12, mm)
        return period ? base + (h < 12 ? " AM" : " PM") : base
    }
    /// "14:30" → "2:30 PM"
    static func h12(_ hhmm: String?) -> String {
        guard let m = minutes(hhmm) else { return "" }
        return h12(mins: m)
    }
    /// Hour gutter label: 0 → "12 AM", 13 → "1 PM"
    static func hourLabel(_ h: Int) -> String {
        let hh = h % 24
        return "\(hh % 12 == 0 ? 12 : hh % 12) \(hh < 12 ? "AM" : "PM")"
    }
    /// "14:00" + 90 → "2:00 – 3:30 PM"
    static func range(_ hhmm: String?, durationMin: Int?) -> String {
        guard let s = minutes(hhmm) else { return "" }
        guard let d = durationMin, d > 0 else { return h12(mins: s) }
        let e = s + d
        let samePeriod = (s < 720) == ((e % 1440) < 720)
        return h12(mins: s, period: !samePeriod) + " – " + h12(mins: e)
    }
    /// 135 → "2h 15m"
    static func span(_ mins: Int) -> String {
        mins >= 60 ? (mins % 60 == 0 ? "\(mins / 60)h" : "\(mins / 60)h \(mins % 60)m") : "\(mins)m"
    }
    static func nowMinutes() -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

/// Scale-press feedback — the app-wide "this touched me" feel.
struct TDPressable: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(duration: 0.18), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == TDPressable {
    static var tdPressable: TDPressable { TDPressable() }
}


// MARK: - Micro label + numbers

struct MicroLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(TDC.text2)
    }
}

struct NumText: View {
    let text: String
    var size: CGFloat = 15
    var color: Color = TDC.text
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

// MARK: - Chips + segmented control

struct TDChip: View {
    let title: String
    var selected = false
    var accent: Color = TDC.brand1
    var systemImage: String? = nil
    @Environment(\.horizontalSizeClass) private var sizeClass
    var body: some View {
        let compact = sizeClass == .compact
        HStack(spacing: 5) {
            if let s = systemImage { Image(systemName: s).font(.system(size: compact ? 10 : 11, weight: .semibold)) }
            Text(title).font(.system(size: compact ? 12 : 13, weight: .semibold))
                .lineLimit(1).fixedSize()
        }
        .padding(.horizontal, compact ? 12 : 15).padding(.vertical, compact ? 8 : 9)
        .foregroundStyle(selected ? TDC.text : TDC.text2)
        .tdGlass(Capsule(), tint: selected ? accent.opacity(0.45) : nil)
    }
}

/// iOS-26 style segmented pill (mockup .seg)
struct TDSeg<Option: Hashable>: View {
    let options: [Option]
    let label: (Option) -> String
    @Binding var selection: Option
    var activeColor: Color? = nil

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { opt in
                Button { selection = opt } label: {
                    Text(label(opt))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selection == opt ? (activeColor ?? TDC.text) : TDC.text.opacity(0.72))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(selection == opt ? TDC.surface2 : .clear,
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .tdGlass(radius: 12)
    }
}

/// Compact dropdown selector — replaces cramped chip rows for filters/scopes.
struct TDMenuChip<Option: Hashable>: View {
    let options: [Option]
    let label: (Option) -> String
    @Binding var selection: Option
    var accent: Color = TDC.plan
    var body: some View {
        Menu {
            ForEach(options, id: \.self) { o in
                Button { selection = o } label: {
                    if o == selection { Label(label(o), systemImage: "checkmark") }
                    else { Text(label(o)) }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(label(selection)).font(.system(size: 13, weight: .bold))
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(TDC.text)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .tdGlass(Capsule(), tint: accent.opacity(0.45))
        }
    }
}

// MARK: - Progress bar + ring

struct TDBar: View {
    let progress: Double          // 0…1 (may exceed → clamps visually)
    var colors: (Color, Color) = TDModule.money.gradient
    var height: CGFloat = 10
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(TDC.track)
                Capsule()
                    .fill(LinearGradient(colors: [colors.0, colors.1], startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: height)
    }
}

/// Ring fill = proportion SPENT (FIN-8): <80% green (safe), 80–99% amber, ≥100% red.
/// Glow stays quiet under the limit and flares once a budget is breached.
struct TDRing: View {
    let progress: Double
    var color: Color = TDC.money
    var lineWidth: CGFloat = 9
    var size: CGFloat = 86
    /// Budget semantics (green→amber→red). Off for timers and countdowns.
    var thresholds = true

    private var ringColor: Color {
        guard thresholds else { return color }
        if progress >= 1.0 { return TDC.negative }
        if progress >= 0.8 { return TDC.warning }
        return TDC.positive
    }
    private var glow: (color: Color, radius: CGFloat) {
        guard thresholds else { return (ringColor.opacity(0.45), 6) }
        if progress >= 1.1 { return (TDC.negative.opacity(0.85), 14) }
        if progress >= 1.0 { return (TDC.negative.opacity(0.65), 9) }
        return (ringColor.opacity(0.3), 4)
    }

    var body: some View {
        ZStack {
            Circle().stroke(TDC.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(progress, 1.0))
                .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: glow.color, radius: glow.radius)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Icon badge (row icon)

struct TDIconBadge: View {
    let systemName: String
    var color: Color = TDC.info
    var size: CGFloat = 38
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(color.opacity(0.16))
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Brand mark (gradient T tile — real logo asset lands later)

struct TDBrandMark: View {
    var size: CGFloat = 30
    var body: some View {
        // transparent gradient-T glyph — no tile behind it
        Image("tdlogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: TDC.brand2.opacity(0.3), radius: size * 0.15, y: size * 0.05)
    }
}

// MARK: - List row (mockup .row)

struct TDRow<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .overlay(alignment: .bottom) { TDC.hairline.frame(height: 1) }
    }
}

// MARK: - Month selector (shared across Money views)

struct MonthSelector: View {
    @Binding var month: TYearMonth
    var body: some View {
        HStack(spacing: 16) {
            Button { TDHaptics.tick(); month = month.previous } label: {
                Image(systemName: "chevron.left").font(.system(size: 18))
                    .foregroundStyle(TDC.text3).frame(width: 28, height: 28)
            }
            Text(month.label)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(TDC.text)
            Button { TDHaptics.tick(); month = month.next } label: {
                Image(systemName: "chevron.right").font(.system(size: 18))
                    .foregroundStyle(TDC.text3).frame(width: 28, height: 28)
            }
            if month != TYearMonth.current() {
                Button("Today") { TDHaptics.tick(); month = TYearMonth.current() }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TDC.money)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}

// MARK: - Grouped list (compact drill-down — plain iOS-style sections)

/// Plain section container: micro-label header + subtle rounded fill, no glass.
struct TDGroup<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            MicroLabel(text: title).padding(.leading, 4)
            VStack(spacing: 0) { content }
                .background(TDC.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(TDC.hairline, lineWidth: 1))
        }
    }
}

/// Row inside a TDGroup — draws the hairline above it unless `top` is false (first row).
struct TDGroupRow<Content: View>: View {
    var top = true
    let content: Content
    init(top: Bool = true, @ViewBuilder content: () -> Content) {
        self.top = top
        self.content = content()
    }
    var body: some View {
        VStack(spacing: 0) {
            if top { TDC.hairline.frame(height: 1).padding(.leading, 12) }
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12).padding(.vertical, 11)
                .contentShape(Rectangle())
        }
    }
}

/// Drill row: icon badge, title, right-aligned live detail, chevron — wraps TDGroupRow.
struct TDDrillRow: View {
    let icon: String
    let color: Color
    let title: String
    var detail: String = ""
    var top = true
    var body: some View {
        TDGroupRow(top: top) {
            HStack(spacing: 10) {
                TDIconBadge(systemName: icon, color: color, size: 28)
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text)
                Spacer()
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 13)).foregroundStyle(TDC.text2)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                    .foregroundStyle(TDC.text3)
            }
        }
    }
}

// MARK: - Toast

@Observable
final class ToastBus {
    var message: String? = nil
    var undo: (() -> Void)? = nil
    private var generation = 0

    func show(_ msg: String, undo: (() -> Void)? = nil) {
        generation += 1
        let g = generation
        message = msg
        self.undo = undo
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.2))
            if g == generation { message = nil; self.undo = nil }
        }
    }
}

struct ToastView: View {
    @Environment(ToastBus.self) private var toast
    var body: some View {
        if let msg = toast.message {
            HStack(spacing: 10) {
                Text(msg).font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text)
                if toast.undo != nil {
                    Button("Undo") { toast.undo?(); toast.message = nil; toast.undo = nil }
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(TDC.brand1)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .tdGlass(Capsule(), interactive: true)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// Designed empty state — tinted icon tile, one honest line, optional action.
/// Replaces bare "Nothing here" text so empty screens still feel finished.
struct TDEmptyState: View {
    let icon: String
    let title: String
    var message: String? = nil
    var tint: Color = TDC.text3
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 46, height: 46)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(TDC.text)
            if let message {
                Text(message).font(.system(size: 12.5)).foregroundStyle(TDC.text2)
                    .multilineTextAlignment(.center)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .buttonStyle(.tdPressable)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}
