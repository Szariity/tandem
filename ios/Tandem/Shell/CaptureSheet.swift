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
    /// Optional close path for overlay hosts (no presentation to dismiss).
    var onClose: (() -> Void)? = nil
    private func close() { if let onClose { onClose() } else { dismiss() } }
    var onFullForm: (TDCaptureParse) -> Void

    @State private var text: String
    @State private var kindOverride: TDCaptureKind? = nil   // nil = auto-detect
    @State private var showVoice = false
    @FocusState private var focused: Bool

    init(context: TDModule, initialText: String = "",
         onClose: (() -> Void)? = nil,
         onFullForm: @escaping (TDCaptureParse) -> Void) {
        self.context = context
        self.onClose = onClose
        self.onFullForm = onFullForm
        _text = State(initialValue: initialText)
    }

    static func defaultKind(for m: TDModule) -> TDCaptureKind {
        switch m {
        case .plan: return .task
        case .money: return .expense
        default: return .task
        }
    }

    private static let swipableKinds: [TDCaptureKind] = [.task, .event, .block, .expense, .income, .transfer]

    /// What's shown at the top: manual override, else auto-resolved (or the
    /// context default while the field is still empty).
    private var shown: TDCaptureKind {
        let k = kindOverride ?? (text.isEmpty ? CaptureSheet.defaultKind(for: context) : parsed.kind)
        return k == .auto ? .task : k
    }

    private var parsed: TDCaptureParse {
        TDCapture.parse(text, preferred: kindOverride ?? .auto, today: .today(),
                        nowMinutes: TDTime.nowMinutes())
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
            // type selector — one label, swipe left/right to change
            HStack(spacing: 0) {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .bold)).foregroundStyle(TDC.text3)
                Spacer()
                VStack(spacing: 2) {
                    Text(shown.label.uppercased())
                        .font(.system(size: 16, weight: .bold, design: .rounded)).tracking(1.6)
                        .foregroundStyle(tint(shown))
                        .contentTransition(.numericText())
                    Text(kindOverride == nil ? "auto · swipe to change"
                                             : "swipe to change · tap for auto")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(TDC.text3)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(TDC.text3)
            }
            .padding(.horizontal, 34).padding(.vertical, 6)
            .contentShape(Rectangle())
            .onTapGesture { kindOverride = nil }
            .gesture(DragGesture(minimumDistance: 24).onEnded { v in
                if v.translation.width < 0 { cycleKind(1) } else if v.translation.width > 0 { cycleKind(-1) }
            })

            // the one field — "coffee R45 cash", "dentist friday 2pm"
            HStack(spacing: 10) {
                TextField(placeholder, text: $text)
                    .font(.system(size: 17)).foregroundStyle(TDC.text)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit { if canSave { save() } }
                Button { showVoice = true } label: {
                    Image(systemName: "mic").font(.system(size: 15)).foregroundStyle(TDC.brand1)
                }
                .buttonStyle(.plain)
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
        .presentationDetents([.height(text.trimmingCharacters(in: .whitespaces).isEmpty ? 310 : 470)])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showVoice) {
            VoiceCaptureView(context: context, onFullForm: onFullForm)
        }
        .onAppear { focused = true }
    }

    private func cycleKind(_ dir: Int) {
        let kinds = CaptureSheet.swipableKinds
        let i = kinds.firstIndex(of: shown) ?? 0
        kindOverride = kinds[(i + dir + kinds.count) % kinds.count]
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private var placeholder: String {
        switch shown {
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
        else if p.allDay { out.append(("All day", TDC.violet)) }
        if let loc = p.location { out.append(("Place · " + loc, TDC.violet)) }
        if let a = p.amountMinor { out.append(("Amount · " + TDMoney.zar(a), TDC.money)) }
        if let d = p.durationMin { out.append(("Dur · \(d)m", TDC.focus)) }
        if p.recur != nil { out.append(("Repeats", TDC.plan)) }
        if let rm = p.reminderMin { out.append(((rm == 0 ? "Remind me" : "Remind \(rm)m before"), TDC.info)) }
        let n = TDCapture.split(text).count
        if n > 1 { out.append(("×\(n) items", TDC.info)) }
        if p.kind == .task && p.date == nil { out.append(("Lands in Inbox", TDC.plan)) }
        return out
    }

    private func subtitle(_ p: TDCaptureParse) -> String {
        switch p.kind {
        case .task: return "Task · \(p.date.map { $0 == .today() ? "today" : $0.shortLabel() } ?? "inbox")"
        case .event: return "Event · \((p.date ?? .today()).shortLabel())\(p.allDay ? " · all day" : p.timeString.map { " · " + TDTime.h12($0) } ?? "")"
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
        // "pay rent and buy milk" → two items (each side must stand on its own);
        // "buy milk and bread" stays one. Money never splits — it's one charge.
        if p.kind == .task || p.kind == .event || p.kind == .block {
            let pieces = TDCapture.split(text)
            if pieces.count > 1 {
                for piece in pieces {
                    saveParse(TDCapture.parse(piece, preferred: p.kind, today: .today(),
                                              nowMinutes: TDTime.nowMinutes()))
                }
                toast.show("\(pieces.count) items saved")
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                close()
                return
            }
        }
        saveParse(p)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        close()
    }

    private func saveParse(_ p: TDCaptureParse) {
        switch p.kind {
        case .task:
            let scheduled = p.minutes != nil
            plan.save(TDItem(id: UUID().uuidString, kind: .task, title: p.title,
                             dueDate: scheduled ? nil : p.date,
                             scheduledDate: scheduled ? (p.date ?? .today()) : nil,
                             startTime: p.timeString,
                             estimateMin: p.durationMin,
                             reminderOffsetMin: p.reminderMin,
                             rrule: p.recur, seriesStart: p.recur != nil ? (p.date ?? .today()) : nil))
            toast.show("Task saved")
        case .event, .block:
            var item = TDItem(id: UUID().uuidString, kind: p.kind == .event ? .event : .block,
                              title: p.title,
                              scheduledDate: p.date ?? .today(),
                              startTime: p.allDay ? nil : (p.timeString ?? "09:00"),
                              durationMin: p.allDay ? nil : (p.durationMin ?? 60),
                              allDay: p.allDay,
                              reminderOffsetMin: p.reminderMin,
                              rrule: p.recur, seriesStart: p.recur != nil ? (p.date ?? .today()) : nil)
            item.location = p.location
            plan.save(item)
            toast.show("\(p.kind == .event ? "Event" : "Block") saved")
        case .expense, .income:
            guard let amt = p.amountMinor, amt > 0 else { return }
            let type: TDTxType = p.kind == .income ? .income : .expense
            if let rule = p.recur {
                // "netflix R199 monthly" → a real recurring rule + its first
                // scheduled occurrence; each due date shows in Upcoming →
                // Mark paid posts the actual txn.
                money.addRecurring(name: p.title, type: type, amountMinor: amt,
                                   rrule: rule, seriesStart: p.date ?? .today())
                toast.show("Recurring \(type == .income ? "income" : "expense") saved")
            } else {
                let t = TDTransaction(id: UUID().uuidString, type: type,
                                      amountMinor: amt, date: p.date ?? .today(),
                                      categoryID: money.categoryFor(payee: p.title)
                                          ?? TDDemo.ns + ".cat.uncategorised",
                                      accountID: money.defaultAccount?.id ?? "",
                                      payee: p.title)
                _ = money.add(t)
                toast.show("\(p.kind == .income ? "Income" : "Expense") saved",
                           undo: { _ = money.delete(id: t.id) })
            }
        default: return
        }
    }
}
