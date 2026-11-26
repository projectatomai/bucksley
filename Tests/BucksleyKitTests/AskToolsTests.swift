import Foundation
import Testing
@testable import BucksleyKit

@Suite struct AskToolsTests {
    func ledger() -> Ledger {
        var ws = Workspace()
        ws.accounts = [Account(id: "chk", connectionID: "c", name: "Checking", institution: "Bank", kind: .checking, balance: 3000),
                       Account(id: "card", connectionID: "c", name: "Visa", institution: "Bank", kind: .credit, balance: -32400.55)]
        let transactions = [
            tx("pay-out", "2026-11-04", -1500, "Mobile Banking Payment to Confirmation Qhal", account: "chk"),
            tx("pay-in", "2026-11-05", 1500, "Payment From Checking:", account: "card"),
            tx("mortgage-oct", "2026-10-05", -3939.75, "CMG MORTGAGE INC", account: "chk"),
            tx("mortgage", "2026-11-05", -3939.75, "CMG MORTGAGE INC", account: "chk"),
            tx("coffee", "2026-11-10", -6.5, "BLUE BOTTLE COFFEE", account: "card"),
            tx("pay", "2026-11-13", 4267.93, "ACME PAYROLL DIRECT DEP", account: "chk")
        ]
        return Ledger(workspace: ws, transactions: transactions, edits: [:], balances: [])
    }

    @Test func cardPaymentsAreTransfersNotSpendingOrIncome() {
        let l = ledger()
        #expect(l.entries.first { $0.id == "pay-out" }?.categoryID == "transfer")
        #expect(l.entries.first { $0.id == "pay-in" }?.categoryID == "transfer")
        #expect(l.income(month: "2026-11") == Decimal(string: "4267.93"))
        #expect(l.spending(month: "2026-11").reduce(Decimal(0)) { $0 + $1.amount } == Decimal(string: "3946.25"))
        #expect(Defaults.guessCategory(tx("x", "2026-11-01", -40, "MOBIL 0042 OAKLAND")) == "gas")
    }

    @Test func anAnswerThatNamesChargesLinksThemWithoutALookup() {
        let text = "Your largest charges: 1. Cmg Mortgage Inc: –$3,939.75 on Nov 5. 2. Blue Bottle Coffee: $6.50."
        #expect(AskBucksley.linked(text, found: [], ledger: ledger(), today: "2026-11-25") == ["mortgage", "coffee"])
        #expect(AskBucksley.linked("Your card balance is $32,400.55.", found: ["coffee"], ledger: ledger(), today: "2026-11-25") == ["coffee"])
    }

    @Test func largestChargesNeverIncludeABalanceAndAreRemembered() {
        let tools = AskTools(ledger: ledger(), today: "2026-11-25")
        let text = tools.findTransactions(.init(month: "2026-11", direction: "spending", sort: "largest", limit: 2))
        #expect(text.lowercased().contains("mortgage"))
        #expect(!text.contains("32,400"))
        #expect(tools.transactionIDs == ["mortgage", "coffee"])
        #expect(tools.accounts().contains("not transactions"))
    }

    @Test func claudeLooksUpTransactionsAndTheAnswerLinksThem() async throws {
        Keychain.memory = Keychain.memory ?? [:]
        try Keychain.set("test-key", for: .claudeKey)
        let calls = Counter()
        let http = StubHTTP { request in
            let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any] ?? [:]
            #expect((body["tools"] as? [Any])?.count == 5)
            if calls.next() == 1 {
                return (200, #"{"stop_reason":"tool_use","content":[{"type":"tool_use","id":"u1","name":"find_transactions","input":{"month":"2026-11","direction":"spending","sort":"largest","limit":1}}]}"#)
            }
            let messages = body["messages"] as? [[String: Any]] ?? []
            let result = ((messages.last?["content"] as? [[String: Any]])?.first?["content"] as? String) ?? ""
            #expect(result.contains("3,939.75"))
            return (200, #"{"stop_reason":"end_turn","content":[{"type":"text","text":"Your biggest charge was the mortgage."}]}"#)
        }
        let answer = try await AskBucksley(http: http).ask("What was my biggest charge?", ledger: ledger(), provider: .claude)
        #expect(answer.text == "Your biggest charge was the mortgage.")
        #expect(answer.transactionIDs == ["mortgage"])
    }
}

