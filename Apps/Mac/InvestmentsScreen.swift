import SwiftUI
import BucksleyKit
import BucksleyUI

/// Brokerage, retirement and crypto accounts in one place: the total with its history, each
/// account's change over the chosen range, and positions when the bank sends them.
struct InvestmentsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var range = 90

    var body: some View {
        let ledger = model.ledger
        let accounts = ledger.visibleAccounts.filter { $0.kind.group == .investments }
        let total = ledger.total(.investments)
        let series = ledger.netWorthSeries(days: range).map {
            Ledger.NetWorthPoint(day: $0.day, total: $0.byGroup[.investments] ?? 0, byGroup: [.investments: $0.byGroup[.investments] ?? 0])
        }
        // Measured per account from its first reading in the range, so a newly connected account
        // never reads as a gain from zero.
        let start = accounts.reduce(Decimal(0)) { $0 + (ledger.accountSeries($1.id, days: range).first?.balance ?? $1.balance) }
        let change = total - start
        let holdings = accounts.flatMap { account in (account.holdings ?? []).map { (account, $0) } }.sorted { $0.1.marketValue > $1.1.marketValue }

        ScreenScaffold("Investments", subtitle: accounts.isEmpty ? "Brokerage, retirement and crypto accounts" : "\(accounts.count) account\(accounts.count == 1 ? "" : "s")") {
            if !accounts.isEmpty { PillPicker([(30, "1M"), (90, "3M"), (365, "1Y"), (730, "All")], selection: $range) }
        } content: {
            VStack(alignment: .leading, spacing: 28) {
                if accounts.isEmpty {
                    empty
                } else {
                    Panel(padding: 22) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                HeroMoney(total)
                                ChangeChip(change, base: start)
                                Spacer()
                            }
                            Text("Total across your investment accounts").font(.system(size: 12)).foregroundStyle(palette.muted)
                            if series.count > 1 { NetWorthChart(series).frame(height: 200) }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader("Accounts") { Text("\(rangeTitle) change").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.muted) }
                        ForEach(accounts) { account in accountRow(account, ledger: ledger) }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader("Holdings") { if !holdings.isEmpty { Text("\(holdings.count) positions").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.muted) } }
                        if holdings.isEmpty {
                            Text("Your bank hasn't sent individual positions yet. SimpleFIN Bridge includes them for most brokerages; they show here after the next sync.")
                                .font(.system(size: 12)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                        } else {
                            Panel(padding: 6) {
                                VStack(spacing: 0) {
                                    ForEach(Array(holdings.enumerated()), id: \.offset) { index, pair in
                                        holdingRow(pair.1, account: pair.0, total: total)
                                        if index < holdings.count - 1 { Rectangle().fill(palette.line.opacity(0.6)).frame(height: 0.5).padding(.horizontal, 10) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    var rangeTitle: String {
        switch range { case 30: "1M"; case 90: "3M"; case 365: "1Y"; default: "All" }
    }

    var empty: some View {
        Panel(padding: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text("No investment accounts yet").font(palette.title(18))
                Text("Add your brokerage (Fidelity, Merrill Edge, Schwab, Vanguard and more) in SimpleFIN Bridge and share it with Bucksley, or connect it with Plaid. Accounts that SimpleFIN sends but Bucksley files under another type can be moved here from Accounts → Type → Investment.")
                    .font(.system(size: 13)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                Button("Connect a brokerage") { model.selection = .settings }.buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    func accountRow(_ account: Account, ledger: Ledger) -> some View {
        let history = ledger.accountSeries(account.id, days: range)
        let start = history.first?.balance ?? account.balance
        return Button { model.selection = .accounts } label: {
            HStack(spacing: 14) {
                MerchantBadge(name: account.institution, colorIndex: 0, size: 36, brand: palette.color(for: account))
                VStack(alignment: .leading, spacing: 3) {
                    Text(account.displayName).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text("\(account.institution) · as of \(account.balanceDate.formatted(.relative(presentation: .named)))").font(.system(size: 12)).foregroundStyle(palette.muted).lineLimit(1)
                }
                Spacer(minLength: 12)
                if history.count > 4 {
                    Sparkline(stride(from: 0, to: history.count, by: max(1, history.count / 14)).map { history[$0].balance.double }, colorIndex: account.balance >= start ? 1 : 4)
                }
                ChangeChip(account.balance - start, base: start)
                MoneyText(account.balance, size: 15).frame(minWidth: 110, alignment: .trailing)
            }
            .padding(.horizontal, palette.ruled ? 4 : 16).padding(.vertical, 14)
            .background(palette.ruled ? Color.clear : palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    func holdingRow(_ holding: Holding, account: Account, total: Decimal) -> some View {
        HStack(spacing: 12) {
            Text(holding.symbol ?? "—")
                .font(palette.figure(12, weight: .semibold))
                .frame(width: 64, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(holding.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                let crypto = account.kind == .crypto
                Text([holding.shares.map { "\(NSDecimalNumber(decimal: $0).doubleValue.formatted(.number.precision(.fractionLength(0...(crypto ? 8 : 4))))) \(crypto ? holding.symbol ?? "" : "shares")" }, account.displayName].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 11)).foregroundStyle(palette.muted).lineLimit(1)
            }
            Spacer(minLength: 12)
            if let gain = holding.gain, let cost = holding.costBasis { ChangeChip(gain, base: cost) }
            MoneyText(holding.marketValue, size: 13).frame(minWidth: 100, alignment: .trailing)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }
}

/// "▲ $1,240 · 2.4%" in gain or loss colors.
struct ChangeChip: View {
    @Environment(\.palette) private var palette
    let change: Decimal
    let base: Decimal
    init(_ change: Decimal, base: Decimal) { self.change = change; self.base = base }

    var body: some View {
        let up = change >= 0
        let percent = base != 0 ? abs((change / base).double) * 100 : 0
        let tint = change == 0 ? palette.muted : up ? palette.gain : palette.loss
        HStack(spacing: 4) {
            Image(systemName: up ? "arrow.up.right" : "arrow.down.right").font(.system(size: 9, weight: .bold))
            Text(Money.format(abs(change), cents: false))
            if base != 0 { Text(String(format: "%.1f%%", percent)).opacity(0.8) }
        }
        .font(palette.figure(11, weight: .semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(tint.opacity(palette.dark ? 0.16 : 0.1), in: Capsule())
        .accessibilityLabel("\(up ? "Up" : "Down") \(Money.format(abs(change), cents: false))")
    }
}
