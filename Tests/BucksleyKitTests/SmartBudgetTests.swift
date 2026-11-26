import Foundation
import Testing
@testable import BucksleyKit

@Suite struct SmartBudgets {
    func ledger(_ workspace: Workspace = Workspace()) -> Ledger {
        var transactions: [Transaction] = []
        for (i, month) in ["2026-08", "2026-09", "2026-10"].enumerated() {
            transactions += [
                tx("pay\(i)", "\(month)-01", 5000, "ACME PAYROLL"),
                tx("rent\(i)", "\(month)-02", -2000, "MAPLE RENT"),
                tx("groc\(i)", "\(month)-05", -600, "TRADER JOE S"),
                tx("dine\(i)", "\(month)-07", -1200, "RESTAURANT ROW"),
                tx("shop\(i)", "\(month)-09", -900, "AMAZON MKTPLACE"),
                tx("tiny\(i)", "\(month)-10", -4, "BLUE BOTTLE COFFEE SHOP KIOSK MOVIE")
            ]
        }
        return Ledger(workspace: workspace, transactions: transactions, edits: [:], balances: [])
    }

    @Test func fixedBillsMatchSpendingAndFlexibleSpendingStartsALittleUnder() {
        let plan = ledger().smartBudgetPlan(savingsRate: 0, today: "2026-11-15")
        #expect(plan.income == 5000)
        #expect(plan.months == 3)
        let byID = Dictionary(uniqueKeysWithValues: plan.items.map { ($0.categoryID, $0) })
        #expect(byID["home"]?.fixed == true)
        #expect(byID["home"]?.recommended == 2000)           // rent, never cut
        #expect(byID["groceries"]?.recommended == 550)       // $600 less 8%, to the nearest $25
        #expect(byID["dining"]?.recommended == 1100)         // $1,204 less 8%, to the nearest $50
        #expect(plan.items.first?.fixed == true)
        #expect(plan.items.allSatisfy { $0.typical >= 10 })
    }

    @Test func savingsGoalTrimsFlexibleOnlyAndNeverBelowEightyPercent() {
        let plan = ledger().smartBudgetPlan(savingsRate: 30, today: "2026-11-15")
        let byID = Dictionary(uniqueKeysWithValues: plan.items.map { ($0.categoryID, $0) })
        #expect(byID["home"]?.recommended == 2000)
        #expect(plan.flexible.allSatisfy { $0.recommended >= Ledger.friendly($0.typical * Decimal(string: "0.8")!) })
        #expect((byID["dining"]?.recommended ?? 0) < 1100)
        #expect(plan.summary.contains("savings goal"))
    }

    @Test func aCategoryMarkedFixedIsNeverCut() {
        var ws = Workspace()
        if let i = ws.categories.firstIndex(where: { $0.id == "dining" }) { ws.categories[i].fixed = true }
        let plan = ledger(ws).smartBudgetPlan(savingsRate: 30, today: "2026-11-15")
        let dining = plan.items.first { $0.categoryID == "dining" }
        #expect(dining?.fixed == true, "\(String(describing: dining))")
        #expect((dining?.recommended ?? 0) >= (dining?.typical ?? 1))
        #expect(Category(id: "x", name: "Car Insurance", symbol: "", groupID: "lifestyle", colorIndex: 0).isFixed)
        #expect(!Category(id: "y", name: "Entertainment", symbol: "", groupID: "lifestyle", colorIndex: 0).isFixed)
    }

    @Test func applyKeepsRolloverAndOtherBudgets() {
        var ws = Workspace()
        ws.budgets = [Budget(categoryID: "dining", amount: 50, rollover: true), Budget(categoryID: "travel", amount: 300)]
        let plan = ledger().smartBudgetPlan(today: "2026-11-15")
        SmartBudgetPlan.apply(plan.items.filter { $0.categoryID == "dining" }, amounts: ["dining": 999], to: &ws)
        #expect(ws.budgets.first { $0.categoryID == "dining" }?.amount == 999)
        #expect(ws.budgets.first { $0.categoryID == "dining" }?.rollover == true)
        #expect(ws.budgets.contains { $0.categoryID == "travel" })
    }

    @Test func askIsLabeledByWhoAnswers() throws {
        Keychain.memory = Keychain.memory ?? [:]
        Keychain.remove(.openAIKey)
        #expect(AskBucksley.title(for: .apple) == "Ask Apple Intelligence")
        #expect(AskBucksley.title(for: .openai) == "Ask Apple Intelligence")
        try Keychain.set("k", for: .openAIKey)
        #expect(AskBucksley.title(for: .openai) == "Ask OpenAI")
        let saved = AskBucksley.installedAgents
        defer { AskBucksley.installedAgents = saved }
        AskBucksley.installedAgents = { [.claudeCode, .codex, .gemini] }
        #expect(AskBucksley.title(for: .claudeCode) == "Ask Claude")
        #expect(AskBucksley.title(for: .codex) == "Ask Codex")
        #expect(AskBucksley.title(for: .gemini) == "Ask Gemini")
        Keychain.remove(.openAIKey)
    }

    /// An installed agent never answers on its own: a fresh setup stays on Apple Intelligence.
    @Test func installedAgentIsNeverUsedWithoutOptIn() {
        let saved = AskBucksley.installedAgents
        defer { AskBucksley.installedAgents = saved }
        AskBucksley.installedAgents = { [.claudeCode, .codex] }
        var settings = Settings()
        #expect(AskBucksley.provider(for: settings) == .apple)
        settings.askProvider = .codex
        #expect(AskBucksley.provider(for: settings) == .codex)
        AskBucksley.installedAgents = { [] }
        #expect(AskBucksley.provider(for: settings) == .apple)
    }
}
