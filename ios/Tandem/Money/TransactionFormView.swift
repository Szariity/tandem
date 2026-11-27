import SwiftUI
import TandemCore

/// FIN-9: an expense saves in ≤3 taps after the amount (type is preset by the entry point).
struct TransactionFormView: View {
    @Environment(MoneyStore.self) private var store
    @Environment(ToastBus.self) private var toast
    @Environment(\.dismiss) private var dismiss

    let request: FormRequest

    @State private var type: TDTxType
    @State private var amountText: String
    @State private var categoryID: String?
    @State private var accountID: String
    @State private var toAccountID: String?
    @State private var payee: String
    @State private var notes: String
    @State private var date: Date
    @State private var carryNext: Bool
    @State private var showDatePicker = false
    @State private var suggested: String? = nil
    @State private var showScan = false
    @State private var scanning = false

    init(request: FormRequest) {
        self.request = request
        let e = request.editing
        _type = State(initialValue: e?.type ?? request.type)
        _amountText = State(initialValue: (e?.amountMinor ?? request.amountMinor)
            .map { String(format: "%.2f", Double($0) / 100) } ?? "")
        _categoryID = State(initialValue: e?.categoryID)
        _accountID = State(initialValue: e?.accountID ?? "")
        _toAccountID = State(initialValue: e?.toAccountID)
        _payee = State(initialValue: e?.payee ?? request.payee ?? "")
        _notes = State(initialValue: e?.notes ?? "")
        _date = State(initialValue: (e?.date ?? request.date)?.toDate() ?? Date())
        _carryNext = State(initialValue: e?.carryNext ?? true)
    }

    private var isEditing: Bool { request.editing != nil }

    private var amountMinor: Int64 { TDMoney.parseMinor(amountText) ?? 0 }

    private var categories: [TDCategory] {
        type == .income ? store.incomeCategories() : store.expenseCategories()
    }

    private var canSave: Bool {
        guard amountMinor > 0 else { return false }
        if type == .transfer {
            return !accountID.isEmpty && toAccountID != nil && toAccountID != accountID
        }
        return !accountID.isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                // type seg
                TDSeg(options: [TDTxType.expense, .income, .transfer],
                      label: { $0.rawValue.capitalized },
                      selection: $type,
                      activeColor: type == .expense ? TDC.negative : type == .income ? TDC.positive : TDC.text)
                    .frame(maxWidth: 360)
                    .padding(.top, 14)
                    .onChange(of: type) { _, _ in categoryID = nil; suggested = nil }

                // amount
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("R").font(.system(size: 30, weight: .semibold, design: .rounded)).foregroundStyle(TDC.text3)
                    Text(amountText.isEmpty ? "0.00" : amountText)
                        .font(.system(size: 46, weight: .bold, design: .rounded))
                        .foregroundStyle(amountText.isEmpty ? TDC.text3 : TDC.text)
                }
                .frame(maxWidth: .infinity)

                if type == .transfer {
                    transferAccounts
                } else {
                    categoryGrid
                }

                // chips row
                HStack(spacing: 8) {
                    if type != .transfer {
                        Menu {
                            ForEach(store.accounts) { a in
                                Button(a.name) { accountID = a.id }
                            }
                        } label: { TDChip(title: "\(store.account(accountID)?.name ?? "Account") ▾", selected: true, accent: TDC.money) }
                    }
                    Menu {
                        Button("Today") { date = Date() }
                        Button("Yesterday") { date = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date() }
                        Button("Pick date…") { showDatePicker.toggle() }
                    } label: { TDChip(title: "\(TLocalDate(date).shortLabel()) ▾", selected: true, accent: TDC.money) }
                    if type != .transfer && !isEditing {
                        Button { showScan = true } label: {
                            TDChip(title: scanning ? "Scanning…" : "Scan receipt", selected: true, accent: TDC.money)
                        }
                        .buttonStyle(.plain).disabled(scanning)
                    }
                }
                .sheet(isPresented: $showScan) {
                    CameraPicker { img in
                        scanning = true
                        ReceiptScan.read(img) { r in
                            DispatchQueue.main.async {
                                if let p = r.payee { payee = p }
                                if let a = r.amountMinor { amountText = String(format: "%.2f", Double(a) / 100) }
                                if let d = r.date { date = d }
                                scanning = false
                            }
                        }
                    }
                    .ignoresSafeArea()
                }

                if showDatePicker {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                }

                // payee + notes
                HStack(spacing: 8) {
                    Text("Payee").font(.system(size: 14)).foregroundStyle(TDC.text3)
                    TextField("e.g. Checkers", text: $payee)
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text)
                        .autocorrectionDisabled()
                        .onChange(of: payee) { _, v in
                            if type == .expense, let s = TDSuggest.expenseCategory(for: v) {
                                if categoryID == nil || categoryID == suggested {
                                    categoryID = s; suggested = s
                                }
                            }
                        }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(TDC.surfaceFill)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(TDC.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                HStack(spacing: 8) {
                    Text("Notes").font(.system(size: 14)).foregroundStyle(TDC.text3)
                    TextField("optional", text: $notes)
                        .font(.system(size: 15)).foregroundStyle(TDC.text)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(TDC.surfaceFill)
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(TDC.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                // carry_next for income (D21)
                if type == .income {
                    Toggle(isOn: $carryNext) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Counts for next month's budget").font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                            Text("Month-end pay funds next month's allocation").font(.system(size: 12)).foregroundStyle(TDC.text3)
                        }
                    }
                    .tint(TDC.money)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(TDC.surfaceFill)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                // keypad
                keypad

                // save
                Button { save() } label: {
                    Text(isEditing ? "Save changes" : "Save \(type.rawValue)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .background(LinearGradient(colors: canSave ? [TDModule.money.gradient.0, TDModule.money.gradient.1] : [TDC.text3, TDC.text3],
                                                   startPoint: .leading, endPoint: .trailing))
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!canSave)

                if isEditing {
                    Button(role: .destructive) {
                        if let removed = store.delete(id: request.editing!.id) {
                            toast.show("Deleted", undo: { store.restore(removed) })
                        }
                        dismiss()
                    } label: {
                        Text("Delete transaction").font(.system(size: 14, weight: .semibold))
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            if accountID.isEmpty { accountID = store.defaultAccount?.id ?? "" }
        }
    }

    // MARK: category grid

    private var categoryGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 12) {
            ForEach(categories) { c in
                Button {
                    categoryID = c.id; suggested = nil
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(categoryID == c.id ? TDC.money.opacity(0.14) : TDC.surfaceFill)
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(categoryID == c.id ? TDC.money : TDC.hairline,
                                        lineWidth: categoryID == c.id ? 2 : 1)
                            Image(systemName: c.icon)
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(categoryID == c.id ? TDC.money : TDC.text2)
                        }
                        .frame(width: 52, height: 52)
                        Text(c.name)
                            .font(.system(size: 11.5, weight: categoryID == c.id ? .semibold : .regular))
                            .foregroundStyle(categoryID == c.id ? TDC.money : TDC.text2)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: transfer accounts

    private var transferAccounts: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                MicroLabel(text: "From")
                Menu {
                    ForEach(store.accounts) { a in Button(a.name) { accountID = a.id } }
                } label: {
                    HStack { Text(store.account(accountID)?.name ?? "Pick").font(.system(size: 15, weight: .semibold)); Spacer(); Text("▾").foregroundStyle(TDC.text3) }
                        .foregroundStyle(TDC.text)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(TDC.surfaceFill)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            Image(systemName: "arrow.right").foregroundStyle(TDC.text3)
            VStack(alignment: .leading, spacing: 4) {
                MicroLabel(text: "To")
                Menu {
                    ForEach(store.accounts.filter { $0.id != accountID }) { a in Button(a.name) { toAccountID = a.id } }
                } label: {
                    HStack { Text(store.account(toAccountID ?? "")?.name ?? "Pick").font(.system(size: 15, weight: .semibold)); Spacer(); Text("▾").foregroundStyle(TDC.text3) }
                        .foregroundStyle(TDC.text)
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .background(TDC.surfaceFill)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    // MARK: keypad

    private let keys: [[String]] = [
        ["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [".", "0", "⌫"],
    ]

    private var keypad: some View {
        VStack(spacing: 8) {
            ForEach(keys, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { k in
                        Button { tap(k) } label: {
                            Text(k)
                                .font(.system(size: 21, weight: .medium))
                                .foregroundStyle(k == "." || k == "⌫" ? TDC.money : TDC.text)
                                .frame(maxWidth: .infinity).frame(height: 52)
                                .background(TDC.surface2.opacity(0.5))
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func tap(_ k: String) {
        switch k {
        case "⌫":
            if !amountText.isEmpty { amountText.removeLast() }
        case ".":
            if !amountText.contains(".") { amountText += amountText.isEmpty ? "0." : "." }
        default:
            if amountText.contains(".") {
                let frac = amountText.split(separator: ".").last.map(String.init) ?? ""
                if frac.count >= 2 { return }
            }
            if amountText == "0" { amountText = k } else { amountText += k }
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    // MARK: save

    private func save() {
        guard canSave else { return }
        let d = TLocalDate(date)
        let catID: String? = type == .transfer ? nil
            : (categoryID ?? TDDemo.ns + ".cat.uncategorised")

        var txn = TDTransaction(
            id: request.editing?.id ?? UUID().uuidString,
            type: type, amountMinor: amountMinor, date: d,
            categoryID: catID, accountID: accountID,
            toAccountID: type == .transfer ? toAccountID : nil,
            payee: payee.trimmingCharacters(in: .whitespaces),
            notes: notes.trimmingCharacters(in: .whitespaces),
            carryNext: type == .income ? carryNext : false)

        if isEditing {
            _ = store.delete(id: request.editing!.id)
        }
        txn = store.add(txn)

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        toast.show(isEditing ? "Saved" : "\(type.rawValue.capitalized) saved", undo: { _ = store.delete(id: txn.id) })
        dismiss()
    }
}
