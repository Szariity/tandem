import SwiftUI
import TandemCore

/// Quick-add sheet (mockup capture.html): type chips, one natural-language field,
/// a live preview card, and "Full form" as the escape hatch.
struct CaptureSheet: View {
    @Environment(PlanStore.self) private var plan
    @Environment(MoneyStore.self) private var money
    @Environment(ToastBus.self) private var toast
    @Environment(\.dismiss) private var dismiss

    let context: TDModule
    var onFullForm: (TDCaptureParse) -> Void

    @State private var text = ""
    @State private var kind: TDCaptureKind
    @FocusState private var focused: Bool

    init(context: TDModule, onFullForm: @escaping (TDCaptureParse) -> Void) {
        self.context = context
        self.onFullForm = onFullForm
        _kind = State(initialValue: CaptureSheet.defaultKind(for: context))
    }

    static func defaultKind(for m: TDModule) -> TDCaptureKind {
        switch m {
        case .plan: return .task
        case .money: return .expense
        default: return .auto
        }
    }

    private var parsed: TDCaptureParse {
        TDCapture.parse(text, preferred: kind, today: .today())
    }
    private var canSave: Bool {
        switch parsed.kind {
        case .expense, .income: return parsed.amountMinor != nil && parsed.amountMinor! > 0
        case .transfer, .auto: return false
        default: return !parsed.title.isEmpty
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            // type chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TDCaptureKind.allCases, id: \.self) { k in
                        Button { kind = k } label: {
                            TDChip(title: k.label, selected: kind == k,
                                   accent: k == .auto ? TDC.brand1 : tint(k))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }

            Text("Opened from \(context.label) — defaulted to \(CaptureSheet.defaultKind(for: context) == .auto ? "Auto detect" : CaptureSheet.defaultKind(for: context).label) · switch anytime")
                .font(.system(size: 12)).foregroundStyle(TDC.text3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)

            // the one field — "coffee R45 cash", "dentist friday 2pm"
            HStack(spacing: 10) {
                TextField(placeholder, text: $text)
                    .font(.system(size: 17)).foregroundStyle(TDC.text)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit { if canSave { save() } }
                Image(systemName: "mic").font(.system(size: 15)).foregroundStyle(TDC.text3)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .tdGlass(radius: 16, interactive: true)
            .padding(.horizontal, 20)

            if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                preview.transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(spacing: 10) {
                Button { onFullForm(parsed) } label: {
                    Text("Full form").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(TDC.text2)
                        .padding(.horizontal, 18).padding(.vertical, 13)
                        .tdGlass(radius: 14, interactive: true)
                }
                .buttonStyle(.tdPressable)

                Button { save() } label: {
                    Text("Save").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(
                            LinearGradient(colors: [TDC.brand1, TDC.brand2],
                                           startPoint: .leading, endPoint: .trailing),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: TDC.brand2.opacity(0.4), radius: 10, y: 4)
                        .opacity(canSave ? 1 : 0.45)
                }
                .buttonStyle(.tdPressable)
                .disabled(!canSave)
            }
            .padding(.horizontal, 20).padding(.top, 2)
        }
        .padding(.top, 10).padding(.bottom, 20)
        .animation(.spring(duration: 0.3), value: text.isEmpty)
        .onAppear { focused = true }
    }

    private var placeholder: String {
        switch kind {
        case .expense: return "coffee R45 cash"
        case .income: return "+500 refund takealot"
        case .event: return "lunch with Steven friday 12:30"
        case .block: return "deep work tomorrow 9am 2h"
        default: return "book dentist friday morning"
        }
    }

    // MARK: preview card — what this will save

    private var preview: some View {
        let p = parsed
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                TDIconBadge(systemName: icon(p.kind), color: tint(p.kind), size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.kind.label.uppercased()).font(.system(size: 11, weight: .bold))
                        .tracking(0.5).foregroundStyle(tint(p.kind))
                    Text(p.title.isEmpty ? "…" : p.title)
                        .font(.system(size: 16, weight: .bold)).foregroundStyle(TDC.text)
                        .lineLimit(1)
                    Text(subtitle(p)).font(.system(size: 12)).foregroundStyle(TDC.text3)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            let chips = chips(p)
            if !chips.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(chips, id: \.0) { c in
                            Text(c.0).font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(c.1)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(c.1.opacity(0.16), in: Capsule())
                        }
                    }
                }
            }
        }
        .padding(14)
        .tdGlass(radius: 18)
        .padding(.horizontal, 20)
    }

    private func chips(_ p: TDCaptureParse) -> [(String, Color)] {
        var out: [(String, Color)] = []
        if let d = p.date {
            out.append(("Date · " + (d == .today() ? "Today" : d.shortLabel()), TDC.plan))
        }
        if let m = p.minutes { out.append(("Time · " + TDTime.h12(mins: m), TDC.focus)) }
        if let a = p.amountMinor { out.append(("Amount · " + TDMoney.zar(a), TDC.money)) }
        if p.kind == .task && p.date == nil { out.append(("Lands in Inbox", TDC.plan)) }
        return out
    }

    private func subtitle(_ p: TDCaptureParse) -> String {
        switch p.kind {
        case .task: return "Task · \(p.date.map { $0 == .today() ? "today" : $0.shortLabel() } ?? "inbox")"
        case .event: return "Event · \((p.date ?? .today()).shortLabel())\(p.timeString.map { " · " + TDTime.h12($0) } ?? "")"
        case .block: return "Time block · \((p.date ?? .today()).shortLabel())"
        case .expense: return "Expense · today"
        case .income: return "Income · today"
        case .transfer: return "Opens the transfer form"
        case .auto: return "…"
        }
    }

    private func icon(_ k: TDCaptureKind) -> String {
        switch k {
        case .task: return "checkmark.circle"
        case .event: return "calendar"
        case .block: return "clock"
        case .expense: return "arrow.up.right"
        case .income: return "arrow.down.left"
        case .transfer: return "arrow.left.arrow.right"
        case .auto: return "sparkles"
        }
    }
    private func tint(_ k: TDCaptureKind) -> Color {
        switch k {
        case .task, .event, .block: return TDC.plan
        case .expense: return TDC.money
        case .income: return TDC.positive
        case .transfer: return TDC.info
        case .auto: return TDC.brand1
        }
    }

    // MARK: save

    private func save() {
        let p = parsed
        switch p.kind {
        case .task:
            let scheduled = p.minutes != nil
            plan.save(TDItem(id: UUID().uuidString, kind: .task, title: p.title,
                             dueDate: scheduled ? nil : p.date,
                             scheduledDate: scheduled ? (p.date ?? .today()) : nil,
                             startTime: p.timeString,
                             estimateMin: nil))
            toast.show("Task saved")
        case .event, .block:
            plan.save(TDItem(id: UUID().uuidString, kind: p.kind == .event ? .event : .block,
                             title: p.title,
                             scheduledDate: p.date ?? .today(),
                             startTime: p.timeString ?? "09:00",
                             durationMin: 60))
            toast.show("\(p.kind == .event ? "Event" : "Block") saved")
        case .expense, .income:
            guard let amt = p.amountMinor, amt > 0 else { return }
            let t = TDTransaction(id: UUID().uuidString,
                                  type: p.kind == .income ? .income : .expense,
                                  amountMinor: amt, date: p.date ?? .today(),
                                  categoryID: TDDemo.ns + ".cat.uncategorised",
                                  accountID: money.defaultAccount?.id ?? "",
                                  payee: p.title)
            _ = money.add(t)
            toast.show("\(p.kind == .income ? "Income" : "Expense") saved",
                       undo: { _ = money.delete(id: t.id) })
        default: return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
