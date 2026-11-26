import SwiftUI
import BucksleyKit
import BucksleyUI

/// The review queue: swipe right to mark reviewed, tap to recategorize or add a note. Every change
/// goes back to the Mac through iCloud.
struct InboxScreen: View {
    @Environment(PhoneModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var search = ""
    @State private var editing: LedgerEntry?
    @State private var showAll = false

    var body: some View {
        let ledger = model.ledger
        let queue = search.isEmpty ? (showAll ? ledger.entries : ledger.prioritizedReviewQueue()) : ledger.search(search)
        let flags = Dictionary(ledger.flags().map { ($0.entryID, $0.reason) }, uniquingKeysWith: { first, _ in first })
        VStack(spacing: 0) {
            List {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        Text(showAll || !search.isEmpty ? "Transactions" : "Inbox").font(palette.title(32)).tracking(palette.titleTracking)
                        Spacer()
                        Picker("", selection: $showAll) { Text("To review").tag(false); Text("All").tag(true) }.pickerStyle(.segmented).frame(width: 170)
                    }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    if ledger.entries.isEmpty {
                        EmptyMac().listRowBackground(Color.clear).listRowSeparator(.hidden)
                    } else if queue.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "checkmark.seal.fill").font(.system(size: 30)).foregroundStyle(palette.gain)
                            Text("All caught up").font(palette.title(20))
                            Text("New transactions land here after your Mac syncs.").font(.system(size: 14)).foregroundStyle(palette.muted)
                        }
                        .padding(.vertical, 24).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    } else {
                        Text(search.isEmpty ? "\(ledger.reviewQueue.count) to review · swipe right when it looks right" : "\(queue.count) matches")
                            .font(.system(size: 13)).foregroundStyle(palette.muted).listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                }
                ForEach(queue.prefix(300)) { entry in
                    Button { editing = entry } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            TransactionRow(entry, workspace: ledger.workspace, showAccount: true)
                            if !entry.reviewed, let reason = flags[entry.id] {
                                Label(reason, systemImage: "eye").font(.system(size: 12)).foregroundStyle(palette.loss).padding(.leading, 46)
                            }
                        }
                    }
                        .buttonStyle(.plain)
                        .listRowBackground(palette.canvas)
                        .listRowSeparatorTint(palette.line)
                        .swipeActions(edge: .leading, allowsFullSwipe: true) {
                            Button { model.edit(entry.id) { $0.reviewed = !entry.reviewed } } label: { Label(entry.reviewed ? "Unreview" : "Reviewed", systemImage: "checkmark") }
                                .tint(palette.gain)
                        }
                        .swipeActions(edge: .trailing) {
                            Button { editing = entry } label: { Label("Edit", systemImage: "pencil") }.tint(palette.accent)
                        }
                }
                if !queue.isEmpty && search.isEmpty && !showAll {
                    Button("Mark all \(min(queue.count, 300)) reviewed") {
                        for entry in queue.prefix(300) { model.edit(entry.id) { $0.reviewed = true } }
                    }
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accent).listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .background(palette.canvas.ignoresSafeArea())
        .searchable(text: $search, prompt: "Search transactions")
        .refreshable { await model.refresh() }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $editing) { entry in TransactionEditor(entry: entry).presentationDetents([.large]) }
        .task(id: ledger.entries.count) {
            if ProcessInfo.processInfo.environment["BUCKSLEY_SHOW"] == "edit", editing == nil, let first = ledger.reviewQueue.first { editing = first }
        }
    }
}

struct TransactionEditor: View {
    @Environment(PhoneModel.self) private var model
    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    let entry: LedgerEntry
    @State private var name = ""
    @State private var note = ""
    @State private var categoryID = ""
    @State private var tags = ""

    var body: some View {
        let ws = model.workspace
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack { MerchantBadge(name: entry.name, colorIndex: ws.category(categoryID)?.colorIndex ?? 5, size: 40); Spacer(); CategoryTag(ws.category(categoryID)) }
                        MoneyText(entry.amount, size: 30, signed: true)
                        Text("\(TransactionRow.shortDay(entry.day)) · \(ws.account(entry.accountID)?.displayName ?? "")").font(.system(size: 13)).foregroundStyle(palette.muted)
                        Text("Bank: \(entry.transaction.description)").font(.system(size: 12)).foregroundStyle(palette.muted)
                    }
                    .listRowBackground(palette.card)
                }
                Section("Name") { TextField(entry.name, text: $name) }.listRowBackground(palette.card)
                Section("Category") {
                    Picker("Category", selection: $categoryID) {
                        ForEach(ws.groups) { g in Section(g.name) { ForEach(ws.categories.filter { $0.groupID == g.id }) { Text($0.name).tag($0.id) } } }
                    }
                }
                .listRowBackground(palette.card)
                Section("Note") { TextField("Add a note", text: $note, axis: .vertical) }.listRowBackground(palette.card)
                Section("Tags") { TextField("comma, separated", text: $tags) }.listRowBackground(palette.card)
                Section {
                    Button(entry.excluded ? "Count in spending again" : "Exclude from spending") { model.edit(entry.id) { $0.excluded = !entry.excluded }; dismiss() }
                }
                .listRowBackground(palette.card)
            }
            .scrollContentBackground(.hidden)
            .background(palette.canvas)
            .navigationTitle(entry.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save & Review") { save(review: true) }.fontWeight(.semibold)
                }
            }
        }
        .onAppear { name = entry.name; note = entry.note ?? ""; categoryID = entry.categoryID; tags = entry.tags.joined(separator: ", ") }
    }

    func save(review: Bool) {
        let tagList = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        model.edit(entry.id) { e in
            if name != entry.name { e.name = name }
            if categoryID != entry.categoryID { e.categoryID = categoryID }
            if note != (entry.note ?? "") { e.note = note }
            if tagList != entry.tags { e.tags = tagList }
            if review { e.reviewed = true }
        }
        dismiss()
    }
}

struct PhoneAccountsScreen: View {
    @Environment(PhoneModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var range = 90

    var body: some View {
        let ledger = model.ledger
        PhoneScreen("Accounts") {
            if ledger.visibleAccounts.isEmpty { EmptyMac() } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(palette.theme == .afterhours ? "NET WORTH" : "Net worth").font(.system(size: 12, weight: .bold)).tracking(palette.theme == .afterhours ? 1 : 0).foregroundStyle(palette.muted)
                    HeroMoney(ledger.netWorth, size: 38)
                    let change = ledger.change(days: range)
                    Text("\(Money.format(change, cents: false, signed: true)) over \(range == 30 ? "the past month" : range == 90 ? "3 months" : "the past year")")
                        .font(palette.figure(13, weight: .medium)).foregroundStyle(change >= 0 ? palette.gain : palette.loss)
                }
                PillPicker([(30, "1M"), (90, "3M"), (365, "1Y")], selection: $range)
                NetWorthChart(ledger.netWorthSeries(days: range)).frame(height: 190)
                ForEach(AccountGroup.allCases, id: \.self) { group in
                    let accounts = ledger.visibleAccounts.filter { $0.kind.group == group }
                    if !accounts.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            SectionHeader(group.title) { MoneyText(ledger.total(group), size: 13, cents: false) }
                            ForEach(accounts) { a in
                                HStack(spacing: 12) {
                                    MerchantBadge(name: a.institution, colorIndex: group == .credit ? 4 : group == .investments ? 0 : 1, size: 34)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(a.displayName).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                                        Text(a.institution).font(.system(size: 12)).foregroundStyle(palette.muted).lineLimit(1)
                                    }
                                    Spacer()
                                    MoneyText(a.balance, size: 15)
                                }
                                .padding(12)
                                .background(palette.ruled ? Color.clear : palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius, style: .continuous))
                                .overlay(alignment: .bottom) { if palette.ruled { Rectangle().fill(palette.line).frame(height: 0.5) } }
                            }
                        }
                    }
                }
                Panel {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader("Spending this month")
                        SpendingChart(ledger.spending(), workspace: ledger.workspace, compact: true)
                    }
                }
                Text(model.status).font(.system(size: 12)).foregroundStyle(palette.muted)
            }
        }
    }
}

struct PhoneBudgetsScreen: View {
    @Environment(PhoneModel.self) private var model
    @Environment(\.palette) private var palette

    var body: some View {
        let ledger = model.ledger
        let ws = ledger.workspace
        let statuses = ledger.budgetStatus()
        PhoneScreen("Budgets") {
            Text(MonthKey.title(MonthKey.current)).font(palette.theme == .almanac ? .system(size: 15, design: .serif).italic() : .system(size: 14)).foregroundStyle(palette.muted)
            if ledger.entries.isEmpty { EmptyMac() }
            if !statuses.isEmpty {
                let (total, spent) = ledger.budgetTotals()
                Panel {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) { Text("Spent").font(.system(size: 12)).foregroundStyle(palette.muted); MoneyText(spent, size: 22, cents: false) }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) { Text(total >= spent ? "Left" : "Over").font(.system(size: 12)).foregroundStyle(palette.muted); MoneyText(abs(total - spent), size: 22, cents: false) }
                    }
                }
            }
            ForEach(statuses) { status in
                BudgetProgress(status, name: ledger.budgetName(status.id), colorIndex: ws.category(status.id)?.colorIndex ?? 0)
                    .padding(.vertical, 4)
            }
            let suggestions = ledger.budgetSuggestions()
            if !suggestions.isEmpty {
                SectionHeader("Suggested by Bucksley") { Image(systemName: "sparkles").foregroundStyle(palette.accent) }
                ForEach(suggestions.prefix(5)) { s in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(ws.category(s.categoryID)?.name ?? s.categoryID).font(.system(size: 15, weight: .semibold))
                            Spacer()
                            MoneyText(s.amount, size: 15, cents: false)
                            Text("/mo").font(.system(size: 12)).foregroundStyle(palette.muted)
                        }
                        Text(s.reason).font(.system(size: 13)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12).background(palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius))
                }
                Text("Add budgets in Bucksley on your Mac.").font(.system(size: 12)).foregroundStyle(palette.muted)
            }
            let recurring = ledger.recurring().filter { $0.status != .dismissed }
            if !recurring.isEmpty {
                SectionHeader("Recurring") { MoneyText(recurring.reduce(Decimal(0)) { $0 + $1.amount * 30 / Decimal($1.cadence.days) }.rounded(0), size: 13, cents: false) }
                ForEach(recurring.prefix(8)) { item in
                    HStack {
                        MerchantBadge(name: item.name, colorIndex: ws.category(item.categoryID)?.colorIndex ?? 5)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).font(.system(size: 14, weight: .semibold))
                            Text("\(item.cadence.title) · next \(TransactionRow.shortDay(item.nextDay))").font(.system(size: 12)).foregroundStyle(palette.muted)
                        }
                        Spacer()
                        MoneyText(item.amount, size: 14)
                    }
                }
            }
        }
    }
}

struct PhoneAskScreen: View {
    @Environment(PhoneModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var question = ""
    @State private var turns: [(q: String, a: String?, p: String?, ids: [String])] = []
    @State private var editing: LedgerEntry?
    @State private var busy = false
    let starters = ["What did I spend on groceries this month?", "What are my subscriptions costing me?", "How is my net worth trending?"]

    var body: some View {
        VStack(spacing: 0) {
            PhoneScreen("Ask") {
                Text("Apple Intelligence · \(AskBucksley.appleModelStatus). Answers come from your own numbers and stay on this iPhone.")
                    .font(.system(size: 13)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                if turns.isEmpty {
                    ForEach(starters, id: \.self) { s in
                        Button { send(s) } label: {
                            Text(s).font(.system(size: 15)).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                .background(palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius))
                        }
                        .buttonStyle(.plain)
                    }
                }
                ForEach(turns.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Spacer(); Text(turns[i].q).font(.system(size: 15, weight: .medium)).padding(.horizontal, 14).padding(.vertical, 9)
                            .foregroundStyle(palette.accentText).background(palette.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous)) }
                        if let a = turns[i].a {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(AskBucksley.formatted(a)).font(palette.theme == .almanac ? .system(size: 16, design: .serif) : .system(size: 15)).fixedSize(horizontal: false, vertical: true)
                                ForEach(linked(turns[i].ids)) { entry in
                                    Button { editing = entry } label: { TransactionRow(entry, workspace: model.ledger.workspace, showAccount: true).contentShape(Rectangle()) }
                                        .buttonStyle(.plain)
                                }
                                if let p = turns[i].p { Text(p).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.muted) }
                            }
                            .padding(14).background(palette.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        } else { ProgressView() }
                    }
                }
            }
            HStack(spacing: 8) {
                TextField("Ask about your money…", text: $question).font(.system(size: 15)).onSubmit { send(question) }
                Button { send(question) } label: { Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).frame(width: 32, height: 32) }
                    .foregroundStyle(palette.accentText).background(palette.accent, in: Circle()).disabled(busy).accessibilityLabel("Ask")
            }
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
            .background(palette.card, in: Capsule()).overlay { Capsule().strokeBorder(palette.line) }
            .padding(.horizontal, 16).padding(.bottom, 10)
            .background(palette.canvas)
        }
        .sheet(item: $editing) { entry in TransactionEditor(entry: entry).presentationDetents([.large]) }
        .task {
            #if DEBUG
            if turns.isEmpty, let q = ProcessInfo.processInfo.environment["BUCKSLEY_TOUR_QUESTION"] { send(q) }
            #endif
        }
    }

    func linked(_ ids: [String]) -> [LedgerEntry] {
        let byID = Dictionary(model.ledger.entries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return Array(ids.compactMap { byID[$0] }.prefix(8))
    }

    func send(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !busy else { return }
        question = ""; turns.append((q, nil, nil, [])); busy = true
        let i = turns.count - 1, ledger = model.ledger
        Task {
            do {
                let answer = try await AskBucksley().ask(q, ledger: ledger, provider: .apple)
                turns[i].a = answer.text; turns[i].p = answer.provider; turns[i].ids = answer.transactionIDs
                SupportPrompt.recordCoreAction()
            } catch { turns[i].a = error.localizedDescription }
            busy = false
        }
    }
}
