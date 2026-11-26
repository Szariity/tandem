import SwiftUI
import TandemCore

// MARK: - Home

struct HomeView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(PlanStore.self) private var plan
    @Environment(FocusStore.self) private var focus
    @Environment(TrainStore.self) private var train
    var goTo: (TDModule) -> Void
    var openSettings: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        if h < 12 { return "Good morning" }
        if h < 17 { return "Good afternoon" }
        return "Good evening"
    }

    private func statusLine(_ m: TDModule) -> String {
        switch m {
        case .plan:
            let today = TLocalDate.today()
            let n = plan.items(on: today).count + plan.overdue(today: today).count
            return n == 0 ? "nothing due" : "\(n) today"
        case .focus:
            let sec = focus.dayStats(1).first?.focusSec ?? 0
            return focus.running ? "running" : (sec > 0 ? "\(sec / 60)m today" : "ready")
        case .train:
            let t = train.todayProgram()
            return t.templateID == nil ? "rest day" : t.name
        default:
            return ""
        }
    }

    var body: some View {
        ZStack {
            TDAmbient(module: .home)
            ScrollView {
                VStack(spacing: 12) {
                    HStack {
                        TDBrandMark(size: 32)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(greeting), Bjorn").font(.system(size: 22, weight: .bold)).foregroundStyle(TDC.text)
                            Text(TLocalDate.today().shortLabel()).font(.system(size: 13)).foregroundStyle(TDC.text2)
                        }
                        Spacer()
                        Button(action: openSettings) {
                            Image(systemName: "gearshape.fill").font(.system(size: 17))
                                .foregroundStyle(TDC.text3).frame(width: 36, height: 36)
                                .background(TDC.surfaceFill)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(TDC.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 4)

                    // money at a glance — tap through to the module
                    Button { goTo(.money) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                MicroLabel(text: "Money · \(money.month.label)")
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(TDC.text3)
                            }
                            HStack(alignment: .firstTextBaseline) {
                                NumText(text: TDMoney.zar(money.summary.spent), size: 26)
                                Text("spent").font(.system(size: 13)).foregroundStyle(TDC.text3)
                                Spacer()
                                NumText(text: TDMoney.zarSigned(money.summary.net), size: 16, color: money.summary.net >= 0 ? TDC.positive : TDC.negative)
                            }
                            let total = money.totalBudget
                            if total > 0 {
                                TDBar(progress: Double(money.totalSpentBudgeted) / Double(total), height: 8)
                                Text("\(TDMoney.zarCompactWhole(max(0, total - money.totalSpentBudgeted))) left of \(TDMoney.zarCompactWhole(total))")
                                    .font(.system(size: 12)).foregroundStyle(TDC.text2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .tdCard()
                    }
                    .buttonStyle(.plain)

                    // module tiles — live status lines
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                        ForEach([TDModule.plan, .focus, .train]) { m in
                            Button { goTo(m) } label: {
                                VStack(spacing: 8) {
                                    TDIconBadge(systemName: m.icon, color: m.accent, size: 44)
                                    Text(m.label).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text)
                                    Text(statusLine(m)).font(.system(size: 11)).foregroundStyle(TDC.text3).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .tdCard()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, sizeClass == .regular ? 28 : 20)
                .padding(.top, 8)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
    }
}

// MARK: - Settings (skeleton — grows per milestone)

struct SettingsView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(ToastBus.self) private var toast
    @Environment(\.dismiss) private var dismiss
    @AppStorage("td_theme") private var theme = "system"
    @AppStorage("td_money_lock") private var moneyLock = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $theme) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                }
                Section("Privacy") {
                    Toggle("Lock Money with Face ID", isOn: $moneyLock)
                }
                Section("Data") {
                    Button("Reload demo data") {
                        money.resetDemo()
                        toast.show("Demo data reloaded")
                    }
                    LabeledContent("Import pack", value: "coming with export/import")
                        .foregroundStyle(.secondary)
                }
                Section("About") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                    LabeledContent("Build", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")
                    LabeledContent("Core", value: TandemCore.version)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
