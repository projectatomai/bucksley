import Foundation
import Testing
@testable import BucksleyKit

/// Recorded responses for the connector tests.
struct StubHTTP: HTTPClient {
    let handler: @Sendable (URLRequest) -> (Int, String)
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (status, body) = handler(request)
        return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

func tempStore() throws -> WorkspaceStore {
    if Keychain.memory == nil { Keychain.memory = [:] }   // shared by parallel tests; never wipe it mid-run
    return try WorkspaceStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent("bucksley-tests-\(UUID().uuidString)"))
}

func tx(_ id: String, _ day: String, _ amount: Decimal, _ text: String, account: String = "a1", pending: Bool = false, category: String? = nil) -> Transaction {
    Transaction(id: id, accountID: account, day: day, amount: amount, description: text, bankCategory: category, pending: pending)
}

@Suite struct Resolving {
    @Test func userEditsWinOverRulesAndBankData() {
        let t = tx("t1", "2026-11-02", -84.27, "TRADER JOE S #552 OAKLAND CA")
        let rule = Rule(matchText: "trader joe", setCategoryID: "dining", rename: "TJ's")
        var edit = TransactionEdit(transactionID: "t1"); edit.categoryID = "groceries"; edit.note = "Thanksgiving"
        let plain = Ledger.resolve(t, rules: [], edit: nil)
        #expect(plain.categoryID == "groceries")
        #expect(plain.name == "Trader Joe S")
        let ruled = Ledger.resolve(t, rules: [rule], edit: nil)
        #expect(ruled.categoryID == "dining" && ruled.name == "TJ's" && ruled.ruleID == rule.id)
        let edited = Ledger.resolve(t, rules: [rule], edit: edit)
        #expect(edited.categoryID == "groceries" && edited.name == "TJ's" && edited.note == "Thanksgiving" && edited.edited)
    }

    @Test func mccAndKeywordsPickCategories() {
        #expect(Defaults.guessCategory(tx("x", "2026-11-01", -5.5, "LOCAL GROCER STORE", category: "mcc:5411")) == "groceries")
        #expect(Defaults.guessCategory(tx("x", "2026-11-01", -17.99, "NETFLIX.COM")) == "subscriptions")
        #expect(Defaults.guessCategory(tx("x", "2026-11-01", 3420, "ACME PAYROLL DIRECT DEP")) == "income")
        #expect(Defaults.guessCategory(tx("x", "2026-11-01", -500, "CHASE CREDIT CARD PAYMENT")) == "transfer")
        #expect(Defaults.cleanName("SQ *BLUE BOTTLE COFFEE 0423 OAKLAND CA") == "Blue Bottle Coffee")
    }

    @Test func rulesRespectAmountAndAccount() {
        let rule = Rule(matchText: "amazon", minAmount: 100, accountID: "a1", setCategoryID: "home")
        #expect(rule.matches(tx("1", "2026-11-01", -150, "AMAZON MKTPLACE")))
        #expect(!rule.matches(tx("2", "2026-11-01", -50, "AMAZON MKTPLACE")))
        #expect(!rule.matches(tx("3", "2026-11-01", -150, "AMAZON MKTPLACE", account: "a2")))
    }

    @Test func splitsCountTowardEachCategory() throws {
        let store = try tempStore()
        try store.upsert([tx("t1", DayKey.today, -100, "COSTCO WHOLESALE")])
        try store.edit("t1") { $0.splits = [Split(amount: 70, categoryID: "groceries"), Split(amount: 30, categoryID: "home")] }
        let ledger = try store.ledger()
        #expect(ledger.spent("groceries", month: MonthKey.current) == 70)
        #expect(ledger.spent("home", month: MonthKey.current) == 30)
    }
}

@Suite struct Store {
    @Test func postedChargeReplacesItsPendingOne() throws {
        let store = try tempStore()
        try store.upsert([tx("p1", "2026-11-20", -42.10, "SHELL OIL 1234", pending: true)])
        let counts = try store.upsert([tx("posted-9", "2026-11-22", -42.10, "SHELL OIL 1234")])
        #expect(counts.updated == 1 && counts.added == 0)
        #expect(try store.transactions().map(\.id) == ["posted-9"])
    }

    @Test func newerEditWinsFieldByField() throws {
        let store = try tempStore()
        try store.edit("t1", device: "Mac") { $0.note = "from the Mac"; $0.categoryID = "dining" }
        var phone = TransactionEdit(transactionID: "t1", updatedAt: Date.now.addingTimeInterval(60), device: "iPhone")
        phone.reviewed = true
        #expect(try store.mergeEdits([phone]) == 1)
        let merged = try store.edits()["t1"]!
        #expect(merged.reviewed == true && merged.note == "from the Mac" && merged.categoryID == "dining" && merged.device == "iPhone")
        var stale = TransactionEdit(transactionID: "t1", updatedAt: .distantPast, device: "iPhone"); stale.reviewed = false
        #expect(try store.mergeEdits([stale]) == 0)
        #expect(try store.edits()["t1"]!.reviewed == true)
    }

    @Test func balancesBackfillFromTransactions() throws {
        let store = try tempStore()
        let today = "2026-11-25"
        try store.upsert([tx("1", "2026-11-25", -100, "A"), tx("2", "2026-11-24", 500, "B"), tx("3", "2026-11-20", -50, "C")])
        let account = Account(id: "a1", connectionID: "c", name: "Checking", institution: "Bank", kind: .checking, balance: 1000)
        try store.recordBalances([account], today: today)
        let points = Dictionary(uniqueKeysWithValues: try store.balances().map { ($0.day, $0.balance) })
        #expect(points["2026-11-25"] == 1000)
        #expect(points["2026-11-24"] == 1100)
        #expect(points["2026-11-23"] == 600)
        #expect(points["2026-11-19"] == 650)
    }
}

@Suite struct Budgets {
    func ledger(budgets: [Budget], txs: [Transaction]) throws -> Ledger {
        let store = try tempStore()
        try store.upsert(txs)
        try store.update { $0.budgets = budgets }
        return try store.ledger()
    }

    @Test func rolloverCarriesWhatWasLeft() throws {
        let l = try ledger(budgets: [Budget(categoryID: "groceries", amount: 600, rollover: true, startMonth: "2026-09")],
                           txs: [tx("1", "2026-09-10", -500, "TRADER JOES"), tx("2", "2026-10-10", -650, "TRADER JOES"), tx("3", "2026-11-05", -300, "TRADER JOES")])
        let status = l.budgetStatus(month: "2026-11", today: "2026-11-15").first!
        #expect(status.carried == 50)          // +100 in Sep, −50 in Oct
        #expect(status.available == 650 && status.spent == 300 && status.remaining == 350)
        #expect(abs(Decimal(status.pace) - Decimal(0.5)) < Decimal(0.01))
    }

    @Test func paceFlagsOverspendingEarly() throws {
        let l = try ledger(budgets: [Budget(categoryID: "dining", amount: 300)], txs: [tx("1", "2026-11-03", -240, "SWEETGREEN")])
        let status = l.budgetStatus(month: "2026-11", today: "2026-11-10").first!
        #expect(status.aheadOfPace)
        #expect(AskBucksley.suggestion(l, today: "2026-11-10")?.contains("Dining") == true)
    }

    @Test func suggestionsComeFromPastMonths() throws {
        var txs: [Transaction] = []
        for (i, m) in ["2026-05", "2026-06", "2026-07", "2026-08", "2026-09", "2026-10"].enumerated() {
            txs.append(tx("g\(i)", m + "-12", -Decimal(480 + i * 10), "WHOLE FOODS"))
        }
        let l = try ledger(budgets: [], txs: txs)
        let s = l.budgetSuggestions(today: "2026-11-15")
        #expect(s.first?.categoryID == "groceries")
        #expect(s.first?.amount == 475) // last three months average $520, less 8%, to the nearest $25
        #expect(Ledger.friendly(312) == 325 && Ledger.friendly(87) == 90 && Ledger.friendly(12) == 15)
    }
}

@Suite struct Recurring {
    @Test func findsMonthlySubscriptions() throws {
        let store = try tempStore()
        try store.upsert(["2026-08-03", "2026-09-03", "2026-10-03", "2026-11-03"].enumerated().map { tx("n\($0)", $1, -17.99, "NETFLIX.COM") }
                         + [tx("x1", "2026-10-07", -12, "RANDOM CAFE"), tx("x2", "2026-11-19", -40, "RANDOM CAFE"), tx("x3", "2026-11-20", -9, "RANDOM CAFE")])
        let items = try store.ledger().recurring(today: "2026-11-20")
        #expect(items.count == 1)
        #expect(items.first?.cadence == .monthly && items.first?.nextDay == "2026-12-03" && items.first?.amount == Decimal(string: "17.99"))
    }
}

@Suite struct Connectors {
    static let simplefinBody = """
    {"errors":[],"accounts":[{"org":{"domain":"beta-bridge.simplefin.org","name":"SimpleFIN Demo"},"id":"ACT-1","name":"SimpleFIN Checking","currency":"USD",
     "balance":"24119.91","available-balance":"24119.91","balance-date":1795600000,
     "transactions":[{"id":"T1","posted":1795500000,"amount":"-05.50","description":"Grocery store","payee":"Grocery store","memo":"LOCAL GROCER","transacted_at":1795500000,"mcc":"5411"}]},
     {"org":{"name":"Card Co"},"id":"ACT-2","name":"Rewards Card","currency":"USD","balance":"-1236.18","balance-date":1795600000,"transactions":[]}]}
    """

    @Test func simpleFINClaimAndPull() async throws {
        let http = StubHTTP { request in
            if request.httpMethod == "POST" { return (200, "https://user:pass@bridge.example/simplefin") }
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Basic " + Data("user:pass".utf8).base64EncodedString())
            #expect(request.url!.absoluteString.hasPrefix("https://bridge.example/simplefin/accounts?start-date="))
            return (200, Connectors.simplefinBody)
        }
        let token = Data("https://bridge.example/simplefin/claim/abc".utf8).base64EncodedString()
        let access = try await SimpleFIN(http: http).claim(setupToken: token)
        #expect(access == "https://user:pass@bridge.example/simplefin")
        let now = Date(timeIntervalSince1970: 1795600000)
        let pull = try await SimpleFIN(http: http).pull(accessURL: access, connectionID: "c1", since: now.addingTimeInterval(-86_400 * 30), now: now)
        #expect(pull.accounts.count == 2)
        #expect(pull.accounts.first { $0.name == "Rewards Card" }?.kind == .credit)
        #expect(pull.transactions.first?.amount == Decimal(string: "-5.5"))
        #expect(pull.transactions.first?.bankCategory == "mcc:5411")
    }

    @Test func accountKindGuessReadsBankNames() {
        #expect(AccountKind.guess(from: "Adv Plus Banking- 2623 (2623)") == .checking)
        #expect(AccountKind.guess(from: "Advantage Savings- 5401 (5401)") == .savings)
        #expect(AccountKind.guess(from: "Unlimited Cash Rewards Visa Signature- 0626 (0626)") == .credit)
        #expect(AccountKind.guess(from: "Business Adv Unlimited Cash Rewards - 1342 (1342)") == .credit)
        #expect(AccountKind.guess(from: "Merrill Edge Self-Directed CMA-Edge 1234") == .investment)
        #expect(AccountKind.guess(from: "CMA-Edge- 5Z04 (5Z04)") == .investment)
        #expect(AccountKind.guess(from: "Roth IRA - 7781") == .investment)
        #expect(AccountKind.guess(from: "Company 401(k)") == .investment)
        #expect(AccountKind.guess(from: "Total Checking 4401") == .checking)
    }

    @Test func simpleFINVersion2ConnectionsAndErrors() async throws {
        let body = """
        {"errlist":[{"code":"con.auth","msg":"Authentication failed for Merrill - Brad","conn_id":"CON-M"}],
         "connections":[{"conn_id":"CON-B","name":"BofA - Brad","org_id":"bofa","org_name":"Bank of America","sfin_url":"x"},
                        {"conn_id":"CON-M","name":"Merrill - Brad","org_id":"ml","org_name":"Merrill","sfin_url":"x"},
                        {"conn_id":"CON-F","name":"Fidelity","org_id":"f","org_name":"Fidelity","sfin_url":"x"}],
         "accounts":[{"id":"ACT-1","name":"Adv Plus Banking- 2623 (2623)","conn_id":"CON-B","currency":"USD","balance":"3067.98","available-balance":"2884.03","balance-date":1795600000,"transactions":[{"id":"T1","posted":1795500000,"amount":"-5","description":"Coffee"},{"bad":true}]},
                     {"id":"ACT-2","name":"CMA-Edge","conn_id":"CON-M","currency":"USD","balance":1520.5,"balance-date":1795600000,
                      "holdings":[{"id":"H1","symbol":"VTI","description":"Vanguard Total Stock Market ETF","shares":"4.5","market_value":"1320.50","cost_basis":"1100"},{"id":"H2","description":"Cash","market_value":200}]}]}
        """
        let http = StubHTTP { request in
            #expect(request.url!.query!.contains("version=2"))
            return (200, body)
        }
        let now = Date(timeIntervalSince1970: 1795600000)
        let pull = try await SimpleFIN(http: http).pull(accessURL: "https://u:p@bridge.example/simplefin", connectionID: "c1", since: now.addingTimeInterval(-86_400 * 10), now: now)
        #expect(pull.accounts.count == 2)
        #expect(pull.accounts.first { $0.name.hasPrefix("Adv Plus") }?.institution == "Bank of America")
        #expect(pull.accounts.first { $0.name.hasPrefix("Adv Plus") }?.kind == .checking)
        #expect(pull.accounts.first { $0.name == "CMA-Edge" }?.balance == Decimal(string: "1520.5"))
        #expect(pull.accounts.first { $0.name == "CMA-Edge" }?.kind == .investment)
        let holdings = pull.accounts.first { $0.name == "CMA-Edge" }?.holdings ?? []
        #expect(holdings.count == 2 && holdings[0].symbol == "VTI" && holdings[0].gain == Decimal(string: "220.5"))
        #expect(pull.transactions.count == 1)
        #expect(pull.warnings.contains { $0.contains("Merrill needs you to sign in again") })
        #expect(pull.warnings.contains { $0.hasPrefix("Fidelity is connected in SimpleFIN Bridge but sent no accounts") })
    }

    @Test func syncKeepsAHandPickedKindButFixesOldGuesses() throws {
        let store = try tempStore()
        let connection = Connection(kind: .simplefin, name: "SimpleFIN Bridge")
        var stale = Account(id: "a1", connectionID: connection.id, name: "Adv Plus Banking", institution: "BofA", kind: .other, balance: 10)
        var picked = Account(id: "a2", connectionID: connection.id, name: "Joint", institution: "BofA", kind: .savings, balance: 10)
        picked.kindChosen = true
        try store.update { $0.accounts = [stale, picked]; $0.connections = [connection] }
        stale.kind = .checking
        var fresh = picked; fresh.kind = .other; fresh.kindChosen = nil
        var pull = BankPull(); pull.accounts = [stale, fresh]
        try BankSync(store: store).apply(pull, to: connection)
        let accounts = try store.load().accounts
        #expect(accounts.first { $0.id == "a1" }?.kind == .checking)
        #expect(accounts.first { $0.id == "a2" }?.kind == .savings)
    }

    @Test func plaidSyncNegatesAmountsAndPaginates() async throws {
        nonisolated(unsafe) var pages = 0
        let http = StubHTTP { request in
            let body = (try? JSONSerialization.jsonObject(with: request.httpBody!)) as? [String: Any] ?? [:]
            #expect(body["client_id"] as? String == "cid" && body["secret"] as? String == "sec")
            switch request.url!.path {
            case "/accounts/balance/get":
                return (200, #"{"item":{"institution_name":"First Platypus Bank"},"accounts":[{"account_id":"A","name":"Plaid Checking","mask":"0000","type":"depository","subtype":"checking","balances":{"current":110,"available":100,"iso_currency_code":"USD"}},{"account_id":"B","name":"Plaid Credit Card","type":"credit","subtype":"credit card","balances":{"current":410,"iso_currency_code":"USD"}}]}"#)
            case "/transactions/sync":
                pages += 1
                if pages == 1 { return (200, #"{"added":[{"transaction_id":"t1","account_id":"A","amount":6.33,"date":"2026-11-20","name":"Uber 072515 SF**POOL**","merchant_name":"Uber","pending":false,"personal_finance_category":{"primary":"TRANSPORTATION","detailed":"TRANSPORTATION_TAXIS_AND_RIDE_SHARES"}}],"modified":[],"removed":[],"next_cursor":"c1","has_more":true}"#) }
                return (200, #"{"added":[{"transaction_id":"t2","account_id":"A","amount":-500,"date":"2026-11-21","name":"ACME PAYROLL","pending":false}],"modified":[],"removed":[{"transaction_id":"old","account_id":"A"}],"next_cursor":"c2","has_more":false}"#)
            default: return (400, #"{"error_message":"unexpected"}"#)
            }
        }
        let pull = try await Plaid(environment: .sandbox, clientID: "cid", secret: "sec", http: http).pull(accessToken: "access", connectionID: "p", institution: "Bank", cursor: nil)
        #expect(pull.accounts.first { $0.name.hasPrefix("Plaid Credit") }?.balance == -410)
        #expect(pull.accounts.first?.institution == "First Platypus Bank")
        #expect(pull.transactions.map(\.amount) == [Decimal(string: "-6.33")!, 500])
        #expect(pull.removedTransactionIDs == ["p:A:old"] && pull.plaidCursor == "c2")
        #expect(Defaults.guessCategory(pull.transactions[0]) == "transport")
    }

    @Test func plaidErrorsAreReadable() async throws {
        let http = StubHTTP { _ in (400, #"{"error_code":"ITEM_LOGIN_REQUIRED","error_message":"login required"}"#) }
        await #expect(throws: BucksleyError.self) {
            _ = try await Plaid(environment: .sandbox, clientID: "a", secret: "b", http: http).pull(accessToken: "x", connectionID: "p", institution: "Bank", cursor: nil)
        }
    }

    @Test func copilotCSVKeepsCategoriesNotesAndTags() throws {
        let csv = """
        date,name,amount,status,category,parent category,excluded,tags,type,account,account mask,note,recurring
        2026-11-02,Trader Joe's,84.27,posted,Groceries,Food,false,"family, weekly",regular,Sapphire Card,1234,"Turkey, stuffing",
        2026-11-03,Payroll,-3420.00,posted,Paycheck,,false,,income,Checking,9876,,
        2026-11-04,Netflix,17.99,posted,Subscriptions,,true,,regular,Sapphire Card,1234,,Netflix
        """
        let store = try tempStore()
        let result = try BankSync(store: store).importCSV(csv, fileName: "copilot.csv")
        #expect(result.transactions == 3 && result.accounts == 2)
        let ledger = try store.ledger()
        let tj = ledger.entries.first { $0.transaction.description == "Trader Joe's" }!
        #expect(tj.amount == Decimal(string: "-84.27") && tj.categoryID == "groceries" && tj.note == "Turkey, stuffing" && tj.tags == ["family", "weekly"] && tj.reviewed)
        let pay = ledger.entries.first { $0.transaction.description == "Payroll" }!
        #expect(pay.amount == 3420 && ledger.workspace.category(pay.categoryID)?.kind == .income)
        #expect(ledger.entries.first { $0.transaction.description == "Netflix" }!.excluded)
        #expect(CSVImport.rowsOf("a,\"b,\"\"c\"\"\"\n1,2").last == ["1", "2"])
    }
}

@Suite struct Agents {
    func rpc(_ server: MCPServer, _ method: String, _ params: [String: Any] = [:]) async -> [String: Any] {
        await server.handle(["jsonrpc": "2.0", "id": 1, "method": method, "params": params]) ?? [:]
    }

    @Test func readToolsWorkAndWritesAreGatedAndLogged() async throws {
        let store = try tempStore()
        try store.upsert([tx("t1", DayKey.today, -42, "SHELL OIL")])
        try store.update { $0.accounts = [Account(id: "a1", connectionID: "c", name: "Checking", institution: "Bank", kind: .checking, balance: 900)] }
        let server = MCPServer(store: store, sync: { BankSync.Report() })
        let initialize = await rpc(server, "initialize", ["protocolVersion": "2025-06-18", "clientInfo": ["name": "Claude Code"]])
        #expect((initialize["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-06-18")
        let list = await rpc(server, "tools/list")
        let tools = ((list["result"] as? [String: Any])?["tools"] as? [[String: Any]]) ?? []
        #expect(tools.count == MCPServer.tools.count)
        #expect(tools.allSatisfy { ($0["annotations"] as? [String: Any])?["destructiveHint"] as? Bool == false })

        let status = await rpc(server, "tools/call", ["name": "get_status", "arguments": [:]])
        #expect(((status["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["review_queue"] as? Int == 1)

        let blocked = await rpc(server, "tools/call", ["name": "mark_reviewed", "arguments": ["transaction_ids": ["t1"]]])
        #expect((blocked["result"] as? [String: Any])?["isError"] as? Bool == true)

        try store.update { $0.settings.agentsCanWrite = true }
        _ = await rpc(server, "tools/call", ["name": "mark_reviewed", "arguments": ["transaction_ids": ["t1"]]])
        _ = await rpc(server, "tools/call", ["name": "set_budget", "arguments": ["category_id": "gas", "amount": 200]])
        let ledger = try store.ledger()
        #expect(ledger.reviewQueue.isEmpty)
        #expect(ledger.workspace.budgets.first?.amount == 200)
        #expect(ledger.workspace.agentLog.count == 2 && ledger.workspace.agentLog.allSatisfy { $0.client == "Claude Code" })
        #expect(try store.edits()["t1"]?.device == "Claude Code")
    }
}

@Suite struct Ask {
    @Test func offlineAnswersUseTheNumbers() throws {
        let store = try tempStore()
        try store.upsert([tx("1", DayKey.today, -84.27, "TRADER JOES")])
        let answer = AskBucksley.offlineAnswer("How much on groceries?", ledger: try store.ledger())
        #expect(answer.contains("$84.27") && answer.contains("Groceries"))
        #expect(AskBucksley.context(try store.ledger()).contains("Trader Joes"))
    }
}

@Suite struct Snapshots {
    @Test func phoneAdoptsSnapshotWithoutLosingItsNewerEdits() throws {
        let mac = try tempStore(), phone = try tempStore()
        try mac.upsert([tx("t1", DayKey.today, -10, "A"), tx("t2", DayKey.today, -20, "B")])
        try mac.edit("t1", device: "Mac") { $0.note = "mac note" }
        try phone.edit("t2", device: "iPhone") { $0.reviewed = true }
        try phone.adopt(try CloudSync.snapshot(from: mac))
        let ledger = try phone.ledger()
        #expect(ledger.entries.count == 2)
        #expect(ledger.entries.first { $0.id == "t1" }?.note == "mac note")
        #expect(ledger.entries.first { $0.id == "t2" }?.reviewed == true)
    }
}

@Suite struct StandardSettings {
    func defaults() -> UserDefaults {
        let name = "bucksley-tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func cardWaitsForTheMilestone() {
        let d = defaults()
        for _ in 0..<4 { SupportPrompt.recordCoreAction(in: d) }
        #expect(!SupportPrompt.claim(in: d))
        SupportPrompt.recordCoreAction(in: d)
        #expect(SupportPrompt.claim(in: d))
    }

    @Test func cardReturnsWeeklyUntilEveryBoxIsClicked() {
        let d = defaults()
        for _ in 0..<5 { SupportPrompt.recordCoreAction(in: d) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(SupportPrompt.claim(now: start, in: d))
        #expect(!SupportPrompt.claim(now: start.addingTimeInterval(6 * 86_400), in: d))   // 7-day wait
        #expect(!SupportPrompt.record(.feedback, in: d))                                     // one click doesn't stop it
        #expect(SupportPrompt.claim(now: start.addingTimeInterval(7 * 86_400 + 1), in: d))
        for action in [SupportPrompt.Action.share, .support] { SupportPrompt.record(action, in: d) }
        #expect(SupportPrompt.record(.apps, in: d))                                          // all four now
        #expect(!SupportPrompt.claim(now: start.addingTimeInterval(30 * 86_400), in: d))
    }

    @Test func dontShowAgainStopsTheCardForGood() {
        let name = "bucksley-tests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        for _ in 0..<5 { SupportPrompt.recordCoreAction(in: d) }
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(SupportPrompt.claim(now: start, in: d))
        SupportPrompt.dismissForGood(in: d)
        #expect(SupportPrompt.isDismissedForGood(in: d))
        #expect(!SupportPrompt.claim(now: start.addingTimeInterval(8 * 86_400), in: d))
        // A fresh read of the same store (as after a relaunch) still keeps it hidden.
        let relaunched = UserDefaults(suiteName: name)!
        #expect(!SupportPrompt.claim(now: start.addingTimeInterval(365 * 86_400), in: relaunched))
    }

    @Test func reviewIsRequestedOnceAfterFiveActions() {
        let d = defaults()
        #expect(!SupportPrompt.claimReview(in: d))
        for _ in 0..<5 { SupportPrompt.recordCoreAction(in: d) }
        #expect(SupportPrompt.claimReview(in: d))
        #expect(!SupportPrompt.claimReview(in: d))
    }

    @Test func supportActionsCollectNoMoney() {
        #expect(SupportPrompt.Action.allCases == [.feedback, .share, .support, .apps])
        #expect(SupportPrompt.clicked("tip,share") == [.share])                              // old stored tip clicks are ignored
    }
}
