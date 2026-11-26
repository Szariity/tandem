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
            let open = plan.tasksSorted(
                plan.items(on: today).filter { $0.status == "open" && $0.kind == .task },
                today: today)
            let overdue = plan.overdue(today: today)
            if let next = open.first {
                let extra = open.count + overdue.count - 1
                return extra > 0 ? "Next: \(next.title) · +\(extra) more" : "Next: \(next.title)"
            }
            return overdue.isEmpty ? "nothing due" : "\(overdue.count) overdue"
        case .focus:
            let sec = focus.dayStats(1).first?.focusSec ?? 0
            return focus.running ? "session running" : (sec > 0 ? "\(sec / 60)m focused today" : "tap to focus")
        case .train:
            let t = train.todayProgram()
            if let tid = t.templateID {
                return "\(t.name) · \(train.slots(for: tid).count) exercises"
            }
            return "rest day"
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
                    .buttonStyle(.tdPressable)

                    // module tiles — live status lines
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                        ForEach([TDModule.plan, .focus, .train]) { m in
                            Button { goTo(m) } label: {
                                VStack(spacing: 8) {
                                    TDIconBadge(systemName: m.icon, color: m.accent, size: 44)
                                    Text(m.label).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text)
                                    Text(statusLine(m)).font(.system(size: 11)).foregroundStyle(TDC.text3)
                                        .lineLimit(2).multilineTextAlignment(.center)
                                        .frame(minHeight: 26)
                                }
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .tdCard()
                            }
                            .buttonStyle(.tdPressable)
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

// MARK: - Settings — full page in the app design language

struct SettingsView: View {
    @Environment(MoneyStore.self) private var money
    @Environment(ToastBus.self) private var toast
    @AppStorage("td_theme") private var theme = "system"
    @AppStorage("td_money_lock") private var moneyLock = false

    var body: some View {
        ZStack {
            TDAmbient(module: .settings)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Settings").font(.system(size: 28, weight: .bold)).foregroundStyle(TDC.text)
                        .padding(.top, 26)

                    settingsCard(title: "Appearance") {
                        settingsRow("Theme") {
                            TDSeg(options: ["system", "light", "dark"], label: { $0.capitalized },
                                  selection: $theme, activeColor: TDC.brand1)
                                .frame(maxWidth: 260)
                        }
                    }

                    settingsCard(title: "Privacy") {
                        Toggle(isOn: $moneyLock) {
                            HStack(spacing: 12) {
                                Image(systemName: "faceid").font(.system(size: 18)).foregroundStyle(TDC.money).frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Lock Money with Face ID").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                                    Text("Money stays hidden until unlocked").font(.system(size: 12)).foregroundStyle(TDC.text3)
                                }
                            }
                        }
                        .tint(TDC.money)
                    }

                    settingsCard(title: "Data") {
                        Button {
                            money.resetDemo()
                            toast.show("Demo data reloaded")
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "arrow.clockwise").font(.system(size: 16)).foregroundStyle(TDC.info).frame(width: 26)
                                Text("Reload demo data").font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                        HStack(spacing: 12) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 16)).foregroundStyle(TDC.text3).frame(width: 26)
                            Text("Export / import pack").font(.system(size: 15)).foregroundStyle(TDC.text3)
                            Spacer()
                            Text("soon").font(.system(size: 11, weight: .bold)).foregroundStyle(TDC.text3)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(TDC.surface2, in: Capsule())
                        }
                    }

                    settingsCard(title: "About") {
                        infoRow("Version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
                        infoRow("Build", Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")
                        infoRow("Core", TandemCore.version)
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 110)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func settingsCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title.uppercased()).font(.system(size: 11, weight: .bold)).foregroundStyle(TDC.text3)
                .tracking(1.2)
            VStack(spacing: 16) { content() }
                .padding(18)
                .background(TDC.surfaceFill, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(TDC.hairline, lineWidth: 1))
        }
    }

    private func settingsRow<Content: View>(_ title: String, @ViewBuilder trailing: () -> Content) -> some View {
        HStack {
            Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
            Spacer()
            trailing()
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 15)).foregroundStyle(TDC.text2)
            Spacer()
            Text(value).font(.system(size: 15, weight: .medium)).foregroundStyle(TDC.text)
        }
    }
}
