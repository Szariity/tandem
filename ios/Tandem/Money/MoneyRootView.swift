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
}

/// Money module root: sub-nav + the active sub-view + floating −/+ pill.
struct MoneyRootView: View {
    @Environment(MoneyStore.self) private var store
    @Binding var form: FormRequest?
    @State private var sub: MoneySub = .overview
    @Environment(NavBus.self) private var navBus
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        @Bindable var store = store
        ZStack(alignment: .bottom) {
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

                Group {
                    switch sub {
                    case .overview:
                        MoneyOverviewView(goToTransactions: { day in
                            store.dayFilter = day
                            sub = .transactions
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
            .background(.regularMaterial)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(TDC.hairline, lineWidth: 1))
            .shadow(radius: 14, y: 5)
            .padding(.bottom, sizeClass == .compact ? 96 : 24)
        }
        .background(TDAmbient(module: .money))
        .onAppear { consumeLink() }
        .onChange(of: navBus.links[.money] ?? "") { consumeLink() }
    }

    private func consumeLink() {
        guard let link = navBus.consume(.money), let s = MoneySub(rawValue: link) else { return }
        sub = s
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
