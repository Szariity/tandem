import SwiftUI
import TandemCore

enum MoneySub: String, CaseIterable {
    case overview = "Overview", transactions = "Transactions", budgets = "Budgets",
         insights = "Insights", accounts = "Accounts", more = "More"
}

struct FormRequest: Identifiable {
    let id = UUID()
    var type: TDTxType
    var editing: TDTransaction? = nil
    var amountMinor: Int64? = nil     // capture prefill
    var payee: String? = nil          // capture prefill
    var date: TLocalDate? = nil       // capture prefill
}

/// Money module root: iPad keeps chip sub-nav + −/+ pill; phone drills down from
/// the overview root (income keeps a one-tap path via the summary card's "+ Income").
struct MoneyRootView: View {
    @Environment(MoneyStore.self) private var store
    @Binding var form: FormRequest?
    @State private var sub: MoneySub = .overview
    @State private var path: [MoneySub] = []
    @Environment(NavBus.self) private var navBus
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Group {
            if sizeClass == .regular { regularBody } else { compactBody }
        }
        .onAppear { consumeLink(); navBus.setSub(.money, sub.rawValue) }
        .onChange(of: navBus.links[.money] ?? "") { consumeLink() }
        .onChange(of: sub) { navBus.setSub(.money, sub.rawValue) }
        .onChange(of: navBus.popTick) { if sizeClass == .compact { path = [] } }
    }

    // MARK: iPad — unchanged

    private var regularBody: some View {
        @Bindable var store = store
        return ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // module sub-nav (mockup .subnav — same on iPad for now)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MoneySub.allCases, id: \.self) { s in
                            Button { sub = s } label: {
                                TDChip(title: s.rawValue, selected: sub == s, accent: TDC.money)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 10)
                }

                dest(sub)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }

            // floating −/+ quick-add pill
            HStack(spacing: 0) {
                Button { form = FormRequest(type: .expense) } label: {
                    Text("− Expense").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(TDC.negative)
                        .padding(.horizontal, 22).padding(.vertical, 13)
                }
                TDC.hairline.frame(width: 1, height: 22)
                Button { form = FormRequest(type: .income) } label: {
                    Text("+ Income").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(TDC.positive)
                        .padding(.horizontal, 22).padding(.vertical, 13)
                }
            }
            .buttonStyle(.plain)
            .tdGlass(Capsule(), interactive: true)
            .padding(.bottom, 24)
        }
    }

    // MARK: phone — overview root + drill rows (rows live inside MoneyOverviewView)

    private var compactBody: some View {
        NavigationStack(path: $path) {
            MoneyOverviewView(
                onDrill: { path.append($0) },
                onIncome: { form = FormRequest(type: .income) },
                goToTransactions: { day in
                    store.dayFilter = day
                    path.append(.transactions)
                })
            // NavigationStack's opaque container covers the ambient — re-add inside
            .background(TDAmbient(module: .money))
            .navigationDestination(for: MoneySub.self) { s in
                dest(s)
                    .background(TDAmbient(module: .money))
                    .navigationTitle(s == .more ? "Recurring" : s.rawValue)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder private func dest(_ s: MoneySub) -> some View {
        switch s {
        case .overview:
            MoneyOverviewView(goToTransactions: { day in
                store.dayFilter = day
                if sizeClass == .compact { path = [.transactions] } else { sub = .transactions }
            })
        case .transactions:
            MoneyTransactionsView(onEdit: { t in
                form = FormRequest(type: t.type, editing: t)
            })
        case .budgets:
            MoneyBudgetsView()
        case .insights:  MoneyInsightsView()
        case .accounts:  MoneyAccountsView()
        case .more:      MoneyMoreView()
        }
    }

    private func consumeLink() {
        guard let link = navBus.consume(.money), let s = MoneySub(rawValue: link) else { return }
        if sizeClass == .compact {
            path = s == .overview ? [] : [s]
        } else {
            sub = s
        }
    }
}

/// Placeholder card for screens landing in later slices.
struct TDComingSoon: View {
    let title: String
    let detail: String
    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Spacer(minLength: 80)
                Image(systemName: "sparkles")
                    .font(.system(size: 30)).foregroundStyle(TDC.text3)
                Text(title).font(.system(size: 22, weight: .bold)).foregroundStyle(TDC.text)
                Text(detail).font(.system(size: 14)).foregroundStyle(TDC.text2)
                    .multilineTextAlignment(.center).frame(maxWidth: 320)
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }
}
