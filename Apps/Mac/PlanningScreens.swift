import SwiftUI
import BucksleyKit
import BucksleyUI

struct CategoriesScreen: View {
    /// This month's spending per category, with income categories showing what came in.
    func monthTotals(_ ledger: Ledger) -> [String: Decimal] {
        var totals = Dictionary(uniqueKeysWithValues: ledger.spending().map { ($0.categoryID, $0.amount) })
        for c in ledger.workspace.categories where c.kind == .income { totals[c.id] = -ledger.spent(c.id, month: MonthKey.current) }
        return totals
    }
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var newCategory = ""
    @State private var newCategoryGroup = "lifestyle"
    @State private var newGroup = ""
    @State private var ruleText = ""
    @State private var ruleCategory = "other"
    @State private var ruleRename = ""
    @State private var ruleReviewed = false
    @State private var ruleOverridesEdits = false

    var body: some View {
        let ledger = model.ledger
        let ws = ledger.workspace
        let spend = monthTotals(ledger)
        ScreenScaffold("Categories & Rules", subtitle: "\(ws.categories.count) categories in \(ws.groups.count) groups · \(ws.rules.count) rules") {
            EmptyView()
        } content: {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(ws.groups) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            SectionHeader(group.name) {
                                MoneyText(ws.categories.filter { $0.groupID == group.id }.reduce(0) { $0 + (spend[$1.id] ?? 0) }, size: 12, cents: false)
                            }
                            ForEach(ws.categories.filter { $0.groupID == group.id }) { c in
                                HStack(spacing: 10) {
                                    EmojiPickerButton(category: c)
                                    Text(c.name).font(.system(size: 13, weight: .medium))
                                    Text(c.kind == .expense ? "" : c.kind.rawValue.capitalized).font(.system(size: 11)).foregroundStyle(palette.muted)
                                    Spacer()
                                    MoneyText(spend[c.id] ?? 0, size: 12, cents: false, weight: .regular)
                                    Menu {
                                        Menu("Move to group") { ForEach(ws.groups) { g in Button(g.name) { model.updateWorkspace { w in if let i = w.categories.firstIndex(where: { $0.id == c.id }) { w.categories[i].groupID = g.id } } } } }
                                        Menu("Color") { ForEach(0..<6, id: \.self) { n in Button("Color \(n + 1)") { model.updateWorkspace { w in if let i = w.categories.firstIndex(where: { $0.id == c.id }) { w.categories[i].colorIndex = n } } } } }
                                        Button("Show transactions") { TransactionsFilter.shared.categoryID = c.id; model.selection = .transactions }
                                    } label: { Image(systemName: "ellipsis") }
                                    .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 26)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Add").font(.system(size: 12, weight: .semibold))
                            HStack {
                                TextField("New category", text: $newCategory).textFieldStyle(.roundedBorder)
                                ChoiceButton(ws.groups.map { (value: $0.id, title: $0.name, emoji: nil) }, selection: $newCategoryGroup).frame(width: 150)
                                Button("Add") {
                                    let name = newCategory.trimmingCharacters(in: .whitespaces)
                                    guard !name.isEmpty else { return }
                                    model.updateWorkspace { w in w.categories.append(Category(id: UUID().uuidString, name: name, symbol: "tag", groupID: newCategoryGroup, colorIndex: w.categories.count % 6)) }
                                    newCategory = ""
                                }
                            }
                            HStack {
                                TextField("New group", text: $newGroup).textFieldStyle(.roundedBorder)
                                Button("Add group") {
                                    let name = newGroup.trimmingCharacters(in: .whitespaces)
                                    guard !name.isEmpty else { return }
                                    model.updateWorkspace { $0.groups.append(CategoryGroup(id: UUID().uuidString, name: name)) }
                                    newGroup = ""
                                }
                            }
                        }
                        .font(.system(size: 12))
                    }
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader("Rules") { Text("First match wins").font(.system(size: 11)).foregroundStyle(palette.muted) }
                    Text("Rules set the category, name and tags for matching transactions, past and future. Your own edits on a transaction always win.")
                        .font(.system(size: 12)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                    ForEach(ws.rules) { rule in
                        let matches = ledger.entries.filter { $0.ruleID == rule.id }.count
                        let handEdited = ledger.preview(rule).editedByHand
                        VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Toggle("", isOn: Binding(get: { rule.enabled }, set: { v in model.updateWorkspace { w in if let i = w.rules.firstIndex(where: { $0.id == rule.id }) { w.rules[i].enabled = v } } }))
                                .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Name contains “\(rule.matchText)”").font(.system(size: 12, weight: .semibold))
                                Text(ruleSummary(rule, ws) + " · \(matches) match\(matches == 1 ? "" : "es")").font(.system(size: 11)).foregroundStyle(palette.muted)
                            }
                            Spacer()
                            Button { model.updateWorkspace { $0.rules.removeAll { $0.id == rule.id } } } label: { Image(systemName: "trash") }
                                .buttonStyle(.plain).foregroundStyle(palette.muted).accessibilityLabel("Delete rule")
                        }
                        .opacity(rule.enabled ? 1 : 0.55)
                        if rule.enabled, let target = rule.setCategoryID, !handEdited.isEmpty {
                            Button("Also apply to \(handEdited.count) you filed by hand") {
                                for e in handEdited { try? model.store.edit(e.id) { $0.categoryID = target } }
                                model.reload(force: true); model.shareSoon()
                            }
                            .buttonStyle(.plain).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accent)
                            .help(handEdited.prefix(5).map(\.name).joined(separator: ", "))
                        }
                        }
                        .padding(10).background(palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius))
                    }
                    Panel {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("New rule").font(.system(size: 12, weight: .semibold))
                            TextField("When the name contains…", text: $ruleText).textFieldStyle(.roundedBorder)
                            HStack(spacing: 8) {
                                Text("Set category").font(.system(size: 12)).foregroundStyle(palette.muted)
                                ChoiceButton(ws.categoryChoices(), selection: $ruleCategory).frame(maxWidth: 240)
                            }
                            TextField("Rename to (optional)", text: $ruleRename).textFieldStyle(.roundedBorder)
                            Toggle("Mark reviewed", isOn: $ruleReviewed)
                            let draft = Rule(matchText: ruleText.trimmingCharacters(in: .whitespaces), setCategoryID: ruleCategory)
                            let preview = ruleText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : ledger.preview(draft)
                            if let preview, !preview.matches.isEmpty {
                                VStack(alignment: .leading, spacing: 3) {
                                    ForEach(preview.matches.prefix(4)) { e in
                                        HStack {
                                            Text(e.name).lineLimit(1)
                                            Spacer()
                                            Text(DayKey.short(e.day)).foregroundStyle(palette.muted)
                                            MoneyText(e.amount, size: 11, cents: true, weight: .regular)
                                        }
                                        .font(.system(size: 11))
                                    }
                                    if preview.matches.count > 4 { Text("and \(preview.matches.count - 4) more").font(.system(size: 11)).foregroundStyle(palette.muted) }
                                }
                                .padding(8).background(palette.canvas, in: RoundedRectangle(cornerRadius: 8))
                                if !preview.editedByHand.isEmpty {
                                    Toggle("Also change the \(preview.editedByHand.count) you filed by hand", isOn: $ruleOverridesEdits)
                                }
                            }
                            HStack {
                                Text(preview.map { "Matches \($0.matches.count) existing transaction\($0.matches.count == 1 ? "" : "s")" } ?? "").font(.system(size: 11)).foregroundStyle(palette.muted)
                                Spacer()
                                Button("Add rule") {
                                    let text = ruleText.trimmingCharacters(in: .whitespaces)
                                    guard !text.isEmpty else { return }
                                    if ruleOverridesEdits, let preview {
                                        for e in preview.editedByHand { try? model.store.edit(e.id) { $0.categoryID = ruleCategory } }
                                    }
                                    model.updateWorkspace { $0.rules.insert(Rule(matchText: text, setCategoryID: ruleCategory, rename: ruleRename.isEmpty ? nil : ruleRename, markReviewed: ruleReviewed), at: 0) }
                                    ruleText = ""; ruleRename = ""; ruleReviewed = false; ruleOverridesEdits = false
                                }
                                .buttonStyle(PrimaryButtonStyle())
                            }
                        }
                        .font(.system(size: 12))
                    }
                }
                .frame(width: 380)
            }
        }
    }

    func ruleSummary(_ rule: Rule, _ ws: Workspace) -> String {
        var parts: [String] = []
        if let c = rule.setCategoryID { parts.append("→ \(ws.category(c)?.name ?? c)") }
        if let r = rule.rename { parts.append("rename “\(r)”") }
        if !rule.addTags.isEmpty { parts.append(rule.addTags.map { "#" + $0 }.joined(separator: " ")) }
        if rule.markReviewed { parts.append("reviewed") }
        return parts.joined(separator: ", ")
    }
}

struct BudgetsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var month = MonthKey.current
    @State private var explanation: String?
    @State private var explaining = false
    @State private var smart = SmartBudgetFlow.shared

    var body: some View {
        if smart.presented {
            ScreenScaffold("Smart budgets", subtitle: "Built from your income and spending") {
                EmptyView()
            } content: { SmartBudgetWalkthrough() }
        } else {
            budgets
        }
    }

    @ViewBuilder var budgets: some View {
        let ledger = model.ledger
        let ws = ledger.workspace
        let statuses = ledger.budgetStatus(month: month)
        let (budgeted, spent) = ledger.budgetTotals(month: month)
        let suggestions = ledger.budgetSuggestions()
        ScreenScaffold("Budgets", subtitle: MonthKey.title(month)) {
            Button { smart.open() } label: { Label("Smart budgets", systemImage: "sparkles") }
                .buttonStyle(PrimaryButtonStyle()).help("Let Bucksley build budgets from your income and spending")
            HStack(spacing: 6) {
                Button { month = MonthKey.adding(-1, to: month) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Previous month")
                Button { month = MonthKey.adding(1, to: month) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next month").disabled(month >= MonthKey.current)
            }
            .buttonStyle(SecondaryButtonStyle())
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                if !statuses.isEmpty {
                    HStack(spacing: 14) {
                        Panel { stat("Budgeted", budgeted) }
                        Panel { stat("Spent", spent) }
                        Panel { stat(budgeted >= spent ? "Left" : "Over", abs(budgeted - spent)) }
                    }
                }
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader("This month") { Text("Tick shows where you'd be at an even pace").font(.system(size: 11)).foregroundStyle(palette.muted) }
                        if statuses.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("No budgets yet").font(.system(size: 15, weight: .semibold))
                                Text("Bucksley can build a budget for every category you spend in, sized from your income and a typical month, with room left to save.")
                                    .font(.system(size: 13)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                                Button { smart.open() } label: { Label("Build my budgets", systemImage: "sparkles") }.buttonStyle(PrimaryButtonStyle())
                            }
                            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius))
                        }
                        ForEach(statuses) { status in
                            HStack(alignment: .center, spacing: 12) {
                                BudgetProgress(status, name: budgetLabel(status, ledger), colorIndex: ws.category(status.id)?.colorIndex ?? 0)
                                budgetMenu(status.budget)
                            }
                            .padding(.vertical, 4)
                        }
                        AddBudgetRow(month: month)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader("Suggested by Bucksley") { Image(systemName: "sparkles").foregroundStyle(palette.accent) }
                        Text("From your last \(suggestions.first?.months ?? 6) months of spending. Nothing is set until you add it.").font(.system(size: 12)).foregroundStyle(palette.muted)
                        if suggestions.isEmpty { Text("Bucksley needs a month or more of transactions to suggest budgets.").font(.system(size: 13)).foregroundStyle(palette.muted) }
                        ForEach(suggestions.prefix(8)) { s in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(ws.category(s.categoryID).map { "\($0.icon)  \($0.name)" } ?? s.categoryID).font(.system(size: 13, weight: .semibold))
                                    Spacer()
                                    MoneyText(s.amount, size: 14, cents: false)
                                    Text("/mo").font(.system(size: 11)).foregroundStyle(palette.muted)
                                }
                                Text(s.reason).font(.system(size: 12)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
                                Button(ws.budgets.contains { $0.categoryID == s.categoryID } ? "Update budget" : "Add budget") {
                                    model.updateWorkspace { w in
                                        let rollover = w.budgets.first { $0.categoryID == s.categoryID }?.rollover ?? false
                                        w.budgets.removeAll { $0.categoryID == s.categoryID }
                                        w.budgets.append(Budget(categoryID: s.categoryID, amount: s.amount, rollover: rollover))
                                    }
                                    SupportPrompt.recordCoreAction()
                                }
                                .buttonStyle(SecondaryButtonStyle())
                            }
                            .padding(12).background(palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius))
                        }
                        if !suggestions.isEmpty {
                            Button(explaining ? "Thinking…" : "Explain my budget plan") { explain(ledger) }.buttonStyle(PrimaryButtonStyle()).disabled(explaining)
                            if let explanation {
                                Text(explanation).font(palette.theme == .almanac ? .system(size: 14, design: .serif) : .system(size: 13)).fixedSize(horizontal: false, vertical: true)
                                    .padding(12).background(palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius)).textSelection(.enabled)
                            }
                        }
                    }
                    .frame(width: 360)
                }
            }
        }
    }

    func stat(_ label: String, _ value: Decimal) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(palette.muted)
            MoneyText(value, size: 22, cents: false)
        }
    }

    /// "🛒  Groceries", or "Food & Drink (group)", plus a note when this month has its own amount.
    func budgetLabel(_ status: Ledger.BudgetStatus, _ ledger: Ledger) -> String {
        let id = status.budget.categoryID
        var name = ledger.workspace.category(id).map { "\($0.icon)  \($0.name)" } ?? "\(ledger.budgetName(id)) (group)"
        if status.budget.monthAmounts?[month] != nil { name += " · \(MonthKey.title(month).components(separatedBy: " ").first ?? "") only" }
        return name
    }

    func budgetMenu(_ budget: Budget) -> some View {
        let monthName = MonthKey.title(month).components(separatedBy: " ").first ?? "this month"
        return Menu {
            Button("Edit amount…") { BudgetEditor.shared.open(budget.categoryID, amount: budget.amount) }
            Button("Change \(monthName) only…") { BudgetEditor.shared.open(budget.categoryID, amount: budget.amount(for: month), monthOnly: true) }
            if budget.monthAmounts?[month] != nil {
                Button("Use the usual amount in \(monthName)") {
                    model.updateWorkspace { w in if let i = w.budgets.firstIndex(where: { $0.categoryID == budget.categoryID }) { w.budgets[i].monthAmounts?[month] = nil } }
                }
            }
            Toggle("Roll over leftover money", isOn: Binding(get: { budget.rollover }, set: { v in model.updateWorkspace { w in if let i = w.budgets.firstIndex(where: { $0.categoryID == budget.categoryID }) { w.budgets[i].rollover = v } } }))
            Button("Remove budget", role: .destructive) { model.updateWorkspace { $0.budgets.removeAll { $0.categoryID == budget.categoryID } } }
        } label: { Image(systemName: "ellipsis.circle") }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 28)
    }

    func explain(_ ledger: Ledger) {
        explaining = true
        let ws = ledger.workspace
        let plan = ledger.budgetSuggestions().prefix(8).map { "\(ws.category($0.categoryID)?.name ?? $0.categoryID): \(Money.format($0.amount, cents: false)) (typical \(Money.format($0.typical, cents: false)))" }.joined(separator: "; ")
        Task {
            let question = "Here is a suggested monthly budget plan based on my spending: \(plan). In 3 or 4 short sentences, explain whether it looks realistic, which category I should watch most, and one practical way to stay under it."
            do {
                let provider = AskBucksley.provider(for: ws.settings)
                let answer = try await AskBucksley().ask(question, ledger: ledger, provider: provider, model: ws.settings.model(for: provider))
                explanation = answer.text + "\n\n— \(answer.provider)"
            } catch { explanation = error.localizedDescription }
            explaining = false
        }
    }
}

@MainActor @Observable
final class BudgetEditor {
    static let shared = BudgetEditor()
    var categoryID: String?
    var amount: Decimal = 0
    var monthOnly = false
    func open(_ id: String, amount: Decimal, monthOnly: Bool = false) { categoryID = id; self.amount = amount; self.monthOnly = monthOnly }
}

/// Adds or changes a budget on a category or a whole group, for every month or just this one.
struct AddBudgetRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let month: String
    @State private var editor = BudgetEditor.shared
    @State private var onGroup = false
    @State private var category = "groceries"
    @State private var group = ""
    @State private var amount: Decimal = 200
    @State private var rollover = false
    @State private var monthOnly = false

    var body: some View {
        let ws = model.workspace
        let target = onGroup ? (group.isEmpty ? ws.groups.first?.id ?? "" : group) : category
        let existing = ws.budgets.first { $0.categoryID == target }
        let monthName = MonthKey.title(month).components(separatedBy: " ").first ?? "this month"
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                PillPicker([(false, "Category"), (true, "Whole group")], selection: $onGroup).fixedSize()
                if onGroup {
                    ChoiceButton(ws.groups.map { (value: $0.id, title: $0.name, emoji: nil) }, selection: Binding(get: { target }, set: { group = $0 })).frame(width: 170)
                } else {
                    ChoiceButton(ws.categoryChoices { $0.kind == .expense }, selection: $category).frame(width: 190)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                TextField("Amount", value: $amount, format: .currency(code: "USD").precision(.fractionLength(0))).textFieldStyle(.roundedBorder).frame(width: 90)
                if existing != nil {
                    Toggle("\(monthName) only", isOn: $monthOnly).help("Set a different amount for \(MonthKey.title(month)) and keep the usual amount for other months")
                }
                if !monthOnly { Toggle("Rollover", isOn: $rollover) }
                Spacer()
                Button(existing == nil ? "Add budget" : monthOnly ? "Set \(monthName)" : "Update") { save(target, existing: existing) }
                    .buttonStyle(PrimaryButtonStyle()).disabled(target.isEmpty)
            }
            if onGroup {
                Text("A group budget counts every category in the group. Bucksley won't also count a category budget inside it in your totals.")
                    .font(.system(size: 11)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.system(size: 12))
        .padding(12).background(palette.card.opacity(0.6), in: RoundedRectangle(cornerRadius: palette.cardRadius))
        .onChange(of: editor.categoryID) { _, id in
            guard let id else { return }
            onGroup = ws.category(id) == nil
            if onGroup { group = id } else { category = id }
            amount = editor.amount; monthOnly = editor.monthOnly
            rollover = ws.budgets.first { $0.categoryID == id }?.rollover ?? false
            editor.categoryID = nil
        }
    }

    func save(_ target: String, existing: Budget?) {
        model.updateWorkspace { w in
            if monthOnly, existing != nil, let i = w.budgets.firstIndex(where: { $0.categoryID == target }) {
                var amounts = w.budgets[i].monthAmounts ?? [:]
                amounts[month] = amount
                w.budgets[i].monthAmounts = amounts
                return
            }
            let kept = w.budgets.first { $0.categoryID == target }?.monthAmounts
            w.budgets.removeAll { $0.categoryID == target }
            if amount > 0 {
                var budget = Budget(categoryID: target, amount: amount, rollover: rollover)
                budget.monthAmounts = kept
                w.budgets.append(budget)
            }
        }
        monthOnly = false
        SupportPrompt.recordCoreAction()
    }
}

@MainActor @Observable
final class AskModel {
    static let shared = AskModel()
    struct Turn: Identifiable { let id = UUID(); let question: String; var answer: String?; var provider: String?; var transactionIDs: [String] = []; var offersBudgetPlan = false }
    var turns: [Turn] = []
    var pending: String?
    var busy = false
}

struct AskScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    @State private var ask = AskModel.shared
    @State private var question = ""

    let starters = ["Help me set up budgets", "Where could I cut back next month?", "What are my subscriptions costing me?", "How much did I spend on dining this month?"]

    var body: some View {
        let ws = model.workspace
        let provider = AskBucksley.provider(for: ws.settings)
        let answerer = AskBucksley.answerer(provider)
        VStack(spacing: 0) {
            ScreenScaffold(AskBucksley.title(for: answerer), subtitle: providerLine(ws), provider: answerer) {
                if !ask.turns.isEmpty { Button("Clear") { ask.turns = [] }.buttonStyle(SecondaryButtonStyle()) }
            } content: {
                VStack(alignment: .leading, spacing: 16) {
                    if answerer == .apple, let agent = AskBucksley.installedAgents().first {
                        agentOffer(agent)
                    }
                    if ask.turns.isEmpty {
                        Text("Ask anything about your accounts, spending, budgets or bills. Answers come from your own numbers.")
                            .font(palette.theme == .almanac ? .system(size: 18, design: .serif) : .system(size: 15)).foregroundStyle(palette.muted)
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                            ForEach(starters, id: \.self) { s in
                                Button { send(s) } label: {
                                    Text(s).font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                        .background(palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius)).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    ForEach(ask.turns) { turn in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack { Spacer(); Text(turn.question).font(.system(size: 13, weight: .medium)).padding(.horizontal, 14).padding(.vertical, 9)
                                .foregroundStyle(palette.accentText).background(palette.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous)) }
                            if let answer = turn.answer {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(AskBucksley.formatted(answer)).font(palette.theme == .almanac ? .system(size: 15, design: .serif) : .system(size: 14)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                    let linked = linkedEntries(turn)
                                    if !linked.isEmpty {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(linked.count == 1 ? "TRANSACTION" : "TRANSACTIONS").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.muted).padding(.top, 6)
                                            ForEach(linked) { entry in
                                                Button { model.selection = .transactions; model.open(entry) } label: {
                                                    TransactionRow(entry, workspace: model.workspace, showAccount: true).contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain).help("Open in Transactions")
                                            }
                                        }
                                    }
                                    if turn.offersBudgetPlan {
                                        Button { model.selection = .budgets; SmartBudgetFlow.shared.open() } label: { Label("Set up smart budgets", systemImage: "sparkles") }
                                            .buttonStyle(PrimaryButtonStyle()).padding(.top, 4)
                                    }
                                    if let p = turn.provider { Text(p).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.muted) }
                                }
                                .padding(14).frame(maxWidth: 620, alignment: .leading)
                                .background(palette.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            } else {
                                ProgressView().controlSize(.small).padding(10)
                            }
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(palette.accent)
                TextField("Ask about your money…", text: $question).textFieldStyle(.plain).font(.system(size: 14)).onSubmit { send(question) }
                Button { send(question) } label: { Image(systemName: "arrow.up").font(.system(size: 13, weight: .bold)).frame(width: 30, height: 30) }
                    .buttonStyle(.plain).foregroundStyle(palette.accentText).background(palette.accent, in: Circle()).disabled(ask.busy)
                    .accessibilityLabel("Ask")
            }
            .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
            .background(palette.card, in: Capsule()).overlay { Capsule().strokeBorder(palette.line) }
            .padding(.horizontal, 28).padding(.bottom, 20)
        }
        .onAppear { if let p = ask.pending { ask.pending = nil; send(p) } }
    }

    /// The transactions the answer looked up, newest ledger data, at most eight.
    func linkedEntries(_ turn: AskModel.Turn) -> [LedgerEntry] {
        let byID = Dictionary(model.ledger.entries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return Array(turn.transactionIDs.compactMap { byID[$0] }.prefix(8))
    }

    /// An agent is signed in on this Mac but Ask still uses Apple Intelligence: offer the switch here,
    /// behind the same confirm step as Settings.
    func agentOffer(_ agent: AskProvider) -> some View {
        let name = agent == .claudeCode ? "Claude" : agent.title
        return HStack(spacing: 12) {
            ProviderMark(agent, size: 18, tint: agent == .claudeCode ? nil : palette.text)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(agent.title) is on this Mac").font(.system(size: 13, weight: .semibold))
                Text("Answer with \(name) for deeper answers. Bucksley shows what it would read before anything leaves this Mac.")
                    .font(.system(size: 12)).foregroundStyle(palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Use \(name)") { AskSource.choose(agent, current: .apple, model: model) }.buttonStyle(PrimaryButtonStyle())
        }
        .padding(14)
        .background(palette.card, in: RoundedRectangle(cornerRadius: palette.cardRadius))
    }

    func providerLine(_ ws: Workspace) -> String {
        let provider = AskBucksley.provider(for: ws.settings)
        switch provider {
        case .apple: return "Apple Intelligence on this Mac · \(AskBucksley.appleModelStatus)"
        case .claude: return "Claude with your key (\(ws.settings.claudeModel))"
        case .openai: return "OpenAI with your key (\(ws.settings.openAIModel))"
        case .gemini:
            let model = AskAgent.models(provider).first { $0.id == ws.settings.model(for: provider) }?.name ?? "Gemini 4 Carbon"
            return "Gemini on this Mac (\(model)) · answers from a summary of your numbers"
        case .claudeCode, .codex:
            let model = AskAgent.models(provider).first { $0.id == ws.settings.model(for: provider) }?.name ?? "default model"
            return "\(provider.title) on this Mac (\(model)) · reads your numbers through Bucksley's tools"
        }
    }

    func send(_ text: String) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !ask.busy else { return }
        question = ""
        ask.turns.append(.init(question: q))
        let index = ask.turns.count - 1
        ask.busy = true
        let ledger = model.ledger, settings = model.workspace.settings
        Task {
            do {
                let provider = AskBucksley.provider(for: settings)
                let answer = try await AskBucksley().ask(q, ledger: ledger, provider: provider, model: settings.model(for: provider))
                ask.turns[index].answer = answer.text; ask.turns[index].provider = answer.provider
                ask.turns[index].transactionIDs = answer.transactionIDs
                ask.turns[index].offersBudgetPlan = answer.offersBudgetPlan
                SupportPrompt.recordCoreAction()
            } catch {
                ask.turns[index].answer = error.localizedDescription
            }
            ask.busy = false
        }
    }
}

/// A category's emoji in its tinted tile. Click it to pick another from a grid of buttons.
struct EmojiPickerButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var palette
    let category: BucksleyKit.Category
    @State private var picking = false

    var body: some View {
        Button { picking = true } label: {
            Text(category.icon).font(.system(size: 14))
                .frame(width: 28, height: 28)
                .background(palette.color(category.colorIndex).opacity(palette.dark ? 0.22 : 0.15), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .help("Change the emoji for \(category.name)")
        .accessibilityLabel("Emoji for \(category.name)")
        .popover(isPresented: $picking, arrowEdge: .bottom) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 4), count: 8), spacing: 4) {
                ForEach(Defaults.emojiChoices, id: \.self) { emoji in
                    Button {
                        model.updateWorkspace { w in if let i = w.categories.firstIndex(where: { $0.id == category.id }) { w.categories[i].emoji = emoji } }
                        picking = false
                    } label: {
                        Text(emoji).font(.system(size: 18)).frame(width: 32, height: 32)
                            .background(emoji == category.icon ? palette.accent.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
        }
    }
}
