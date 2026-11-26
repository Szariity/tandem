import SwiftUI
import TandemCore

// MARK: - Accounts

struct MoneyAccountsView: View {
    @Environment(MoneyStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(store.accounts) { a in
                    let bal = store.balance(of: a.id)
                    HStack(spacing: 12) {
                        TDIconBadge(systemName: a.icon, color: a.colorKey == "money" ? TDC.money : a.colorKey == "warning" ? TDC.warning : TDC.info)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(TDC.text)
                                .lineLimit(1)
                            Text(a.type.capitalized + (a.includeInNet ? "" : " · excluded from net"))
                                .font(.system(size: 12)).foregroundStyle(TDC.text2).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Text(TDMoney.zarSigned(bal, positivePrefix: ""))
                            .font(.system(size: 15, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(bal >= 0 ? TDC.text : TDC.negative)
                    }
                    .padding(14)
                }
                .tdCard()
                let net = store.accounts.filter(\.includeInNet).reduce(0 as Int64) { $0 + store.balance(of: $1.id) }
                HStack {
                    Text("NET ACROSS ACCOUNTS").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                    Spacer()
                    Text(TDMoney.zarSigned(net, positivePrefix: "+"))
                        .font(.system(size: 16, weight: .bold)).foregroundStyle(net >= 0 ? TDC.positive : TDC.negative)
                }
                .padding(.horizontal, 6)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 150)
        }
    }
}

// MARK: - More (categories · recurring · export)

struct MoneyMoreView: View {
    @Environment(MoneyStore.self) private var store
    @State private var exported = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("CATEGORIES").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                    ForEach(store.categories.sorted { $0.sortOrder < $1.sortOrder }) { c in
                        HStack(spacing: 10) {
                            TDIconBadge(systemName: c.icon, color: c.kind == .income ? TDC.positive : TDC.money, size: 30)
                            Text(c.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                            Spacer()
                            Text(c.kind == .income ? "Income" : "Expense")
                                .font(.system(size: 11)).foregroundStyle(TDC.text3)
                        }
                    }
                    Text("Add/edit categories lands with the settings pass — system categories are fixed.")
                        .font(.system(size: 11)).foregroundStyle(TDC.text3).padding(.top, 4)
                }
                .tdCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("RECURRING").font(.system(size: 10, weight: .bold)).foregroundStyle(TDC.text3)
                    ForEach(store.upcomingSoon) { u in
                        HStack {
                            Text(u.name).font(.system(size: 14, weight: .medium)).foregroundStyle(TDC.text)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text(u.date.shortLabel()).font(.system(size: 11)).foregroundStyle(TDC.text3)
                            Text(TDMoney.zarCompactWhole(u.amountMinor)).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDC.text)
                                .lineLimit(1).fixedSize()
                        }
                    }
                    Text("Recurring rules auto-post on their due date; Mark paid posts early.")
                        .font(.system(size: 11)).foregroundStyle(TDC.text3).padding(.top, 4)
                }
                .tdCard()

                Button {
                    exported = true
                } label: {
                    HStack {
                        Image(systemName: "square.and.arrow.up")
                        Text(exported ? "Exported ✓" : "Export data (JSON)")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(TDC.money)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(TDC.money.opacity(0.1)).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 150)
        }
    }
}
