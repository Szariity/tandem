import SwiftUI
import TandemCore

// MARK: - Ambient background (mockup body::before glow)

struct TDAmbient: View {
    let module: TDModule
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let (g1, g2) = module.glow
        ZStack {
            TDC.bg.ignoresSafeArea()
            RadialGradient(colors: [g1.opacity(scheme == .dark ? 0.26 : 0.14), .clear],
                           center: .topTrailing, startRadius: 10, endRadius: 420)
                .ignoresSafeArea()
            RadialGradient(colors: [g2.opacity(scheme == .dark ? 0.18 : 0.10), .clear],
                           center: UnitPoint(x: -0.1, y: 0.1), startRadius: 10, endRadius: 380)
                .ignoresSafeArea()
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Card

struct TDCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(TDC.surfaceFill)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(LinearGradient(colors: [TDC.hairlineTop, TDC.hairline, TDC.hairline],
                                           startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.10), radius: 14, y: 6)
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

extension View {
    func tdCard() -> some View { modifier(TDCardModifier()) }
}

// MARK: - Micro label + numbers

struct MicroLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.5)
            .foregroundStyle(TDC.text3)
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
    var body: some View {
        HStack(spacing: 6) {
            if let s = systemImage { Image(systemName: s).font(.system(size: 11, weight: .semibold)) }
            Text(title).font(.system(size: 13, weight: .semibold))
        }
        .padding(.horizontal, 15).padding(.vertical, 9)
        .foregroundStyle(selected ? accent : TDC.text3)
        .background(selected ? accent.opacity(0.18) : TDC.surfaceFill)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(selected ? accent.opacity(0.4) : TDC.hairline, lineWidth: 1))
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
                        .foregroundStyle(selection == opt ? (activeColor ?? TDC.text) : TDC.text3)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(selection == opt ? TDC.surface2 : .clear)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(TDC.surfaceFill)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(TDC.hairline, lineWidth: 1))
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
            .foregroundStyle(accent)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(accent.opacity(0.14), in: Capsule())
            .overlay(Capsule().stroke(accent.opacity(0.3), lineWidth: 1))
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

/// Ring fill = proportion SPENT (FIN-8): 0–84% accent, 85–99% amber, ≥100% red + over.
struct TDRing: View {
    let progress: Double
    var color: Color = TDC.money
    var lineWidth: CGFloat = 9
    var size: CGFloat = 86

    private var ringColor: Color {
        if progress >= 1.0 { return TDC.negative }
        if progress >= 0.85 { return TDC.warning }
        return color
    }

    var body: some View {
        ZStack {
            Circle().stroke(TDC.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(progress, 1.0))
                .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: ringColor.opacity(0.45), radius: 6)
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
            RoundedRectangle(cornerRadius: size * 0.32)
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
        Image("tdlogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
            .shadow(color: TDC.brand2.opacity(0.25), radius: size * 0.15, y: size * 0.05)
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
            Button { month = month.previous } label: {
                Image(systemName: "chevron.left").font(.system(size: 18))
                    .foregroundStyle(TDC.text3).frame(width: 28, height: 28)
            }
            Text(month.label)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(TDC.text)
            Button { month = month.next } label: {
                Image(systemName: "chevron.right").font(.system(size: 18))
                    .foregroundStyle(TDC.text3).frame(width: 28, height: 28)
            }
            if month != TYearMonth.current() {
                Button("Today") { month = TYearMonth.current() }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TDC.money)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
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
            .background(.regularMaterial)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(TDC.hairline, lineWidth: 1))
            .shadow(radius: 12, y: 4)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
