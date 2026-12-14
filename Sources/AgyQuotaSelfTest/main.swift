import Foundation
import AgyQuotaCore

@discardableResult
func expect(_ condition: Bool, _ message: String) -> Bool {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
    return true
}

// 1. Real agy usage --json capture format
do {
    let json = """
    {
      "status": "SUCCESS",
      "command": {
        "name": "usage",
        "data": {
          "groups": [
            {
              "name": "Gemini Models",
              "description": "Models within this group: Gemini 3.8 Flash, Gemini 4 Pro",
              "buckets": [
                {"window": "weekly", "remaining_fraction": 0.7994889, "reset_time": "2026-12-20T07:03:14Z"},
                {"window": "5h", "remaining_fraction": 0.30, "reset_time": "2026-12-13T12:03:14Z"}
              ]
            },
            {
              "name": "Claude and GPT models",
              "description": "Models within this group: Claude Sonnet 4.6, Claude Opus 4.6, GPT-OSS 120B",
              "buckets": [
                {"window": "weekly", "remaining_fraction": 1.0, "reset_time": "2026-12-20T00:00:00Z"},
                {"window": "5h", "remaining_fraction": 0.125, "reset_time": "2026-12-13T11:30:00Z"}
              ]
            }
          ]
        }
      }
    }
    """
    let report = QuotaParser.parseUsageJSON(json)
    expect(report != nil, "Real usage JSON should parse")
    expect(report?.geminiWeekly?.remainingPercent == 80, "geminiWeekly should round half-up to 80")
    expect(report?.gemini5h?.remainingPercent == 30, "gemini5h should be 30")
    expect(report?.claudeWeekly?.remainingPercent == 100, "claudeWeekly should be 100")
    expect(report?.claude5h?.remainingPercent == 13, "claude5h should round half-up to 13")
    expect(report?.headlinePercent == 80, "headline should match Hank’s weekly remaining quota")
    expect(report?.separatePools.isEmpty == true, "separatePools should be empty")
    print("PASS: testParseRealUsageFormat")
}

// 2. Separate model group does not overwrite shared family pool
do {
    let json = """
    {
      "status": "SUCCESS",
      "command": {
        "name": "usage",
        "data": {
          "groups": [
            {
              "name": "Gemini Models",
              "description": "Models within this group: Gemini 3.8 Flash",
              "buckets": [
                {"id": "gemini-5h", "window": "5h", "remaining_fraction": 0.90, "reset_time": "2026-12-13T12:00:00Z"},
                {"window": "weekly", "remaining_fraction": 0.96, "reset_time": "2026-12-18T00:00:00Z"}
              ]
            },
            {
              "name": "Gemini 4 Experimental",
              "description": "",
              "buckets": [
                {"window": "5h", "remaining_fraction": 0.50, "reset_time": "2026-12-13T13:00:00Z"}
              ]
            }
          ]
        }
      }
    }
    """
    let report = QuotaParser.parseUsageJSON(json)
    expect(report?.gemini5h?.remainingPercent == 90, "gemini5h should stay 90")
    expect(report?.geminiWeekly?.remainingPercent == 96, "geminiWeekly should stay 96")
    expect(report?.separatePools.count == 1, "should have 1 separate pool")
    expect(report?.separatePools.first?.name == "Gemini 4 Experimental", "separate pool name mismatch")
    expect(report?.separatePools.first?.fiveHour?.remainingPercent == 50, "separate pool pct mismatch")
    let disabled = json.replacingOccurrences(of: #""id": "gemini-5h","#, with: #""id": "gemini-5h", "disabled": true,"#)
    expect(QuotaParser.parseUsageJSON(disabled)?.gemini5h == nil, "disabled primary bucket must stay unavailable")
    print("PASS: testSeparateModelGroup")
}

// 3. Invalid outputs return nil
do {
    let badInputs = [
        "",
        "not json",
        "{}",
        "{\"status\":\"ERROR\",\"error\":\"/usage failed\"}",
        "{\"command\":{\"data\":{\"groups\":[]}}}"
    ]
    for input in badInputs {
        expect(QuotaParser.parseUsageJSON(input) == nil, "Invalid input should return nil: \(input)")
    }
    print("PASS: testInvalidOutputsReturnNil")
}

// 4. Official CLI account status
do {
    expect(
        AgyRunner.parseAccountEmail("Signed in as alice@example.com (Google OAuth)") == "alice@example.com",
        "CLI status did not return an email"
    )
    expect(AgyRunner.parseAccountEmail("Not signed in") == nil, "signed-out status should have no email")
    print("PASS: testAccountStatus")
}

// 5. Reset time formatting (Asia/Taipei)
do {
    let now = QuotaParser.parseISO8601("2026-12-13T08:00:00Z")!
    let tz = TimeZone(identifier: "Asia/Taipei")!
    let formatted = QuotaParser.formatResetTime("2026-12-13T10:30:00Z", now: now, timeZone: tz)
    expect(formatted == "2h 30m (18:30)", "unexpected reset format: \(formatted)")
    print("PASS: testFormatResetTime")
}

// 6. Local agy CLI discovery
do {
    let agy = AgyRunner.findAgyBinary()
    expect(agy != nil, "expected to find local agy binary")
    print("PASS: testFindAgyBinary (\(agy ?? ""))")
}

// Crossings only fire once while the balance remains below a threshold.
do {
    expect(QuotaThresholds.crossings(from: nil, to: 4).isEmpty, "first reading establishes a baseline")
    expect(QuotaThresholds.crossings(from: 20, to: 19) == [20], "20 percent crossing")
    expect(QuotaThresholds.crossings(from: 19, to: 5).isEmpty, "5 percent is not below threshold")
    expect(QuotaThresholds.crossings(from: 5, to: 4) == [5], "5 percent crossing")
    expect(QuotaThresholds.crossings(from: 21, to: 3) == [20, 5], "both thresholds must be recorded")
    expect(QuotaThresholds.crossings(from: 4, to: 3).isEmpty, "no repeat alert")
    print("PASS: testQuotaAlertThresholds")
}

do {
    expect(MausActivity.tailnetStatusURL(host: "hank.tail123.ts.net")?.absoluteString
        == "https://hank.tail123.ts.net:8443/agy-bot-status", "tailnet URL must use HTTPS and the relay route")
    expect(MausActivity.tailnetStatusURL(host: "example.com") == nil, "non-tailnet host must be rejected")
    expect(MausActivity.tailnetStatusURL(host: "hank.tail123.ts.net@foo.ts.net") == nil, "userinfo must be rejected")
    print("PASS: testTailnetStatusURL")
}

do {
    let data = Data(#"""
    {"id":"bot","name":"Build Bot","busy":true,"activity":"working",
     "modelSelection":{"instanceId":"codex","model":"default-model"},
     "tasks":[
       {"busy":true,"activity":"working","modelSelection":{"instanceId":"codex","model":"gpt-6.2-sol"}},
       {"busy":true,"activity":"working","modelSelection":{"instanceId":"grok","model":"grok-4.7"}},
       {"busy":true,"activity":"working","modelSelection":{"instanceId":"grok","model":"grok-4.7"}},
       {"busy":false,"activity":"idle","modelSelection":{"instanceId":"codex","model":"idle-model"}}
     ]}
    """#.utf8)
    let bot = try JSONDecoder().decode(MausActivity.Bot.self, from: data)
    expect(bot.workingModels.compactMap(\.model) == ["gpt-6.2-sol", "grok-4.7"], "use distinct models of active threads")
    expect(bot.models(using: ["grok"]).compactMap(\.model) == ["grok-4.7"], "show only models using the opened account")
    expect(bot.models(using: ["antigravity"]).isEmpty, "unrelated account must have no model")
    print("PASS: testWorkingBotModels")
}

// 10. Token usage aggregation (Gemini + Codex + Grok, today / 7d / 15d / 30d, cross-month, per-instance, per-bot)
do {
    let tmpDir = FileManager.default.temporaryDirectory
        .appendingPathComponent("agy-token-usage-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let decLines = """
    {"botName":"Build Bot","instanceId":"codex","driverKind":"codex","model":"gpt-6.2-sol","input":2000000,"output":50000,"cachedInput":1800000,"costUsd":1.25,"endedAt":"2026-12-13T10:00:00.000Z"}
    {"botName":"Build Bot","instanceId":"antigravity-a","driverKind":"antigravityAgent","model":"gemini-4-neon","input":1000000,"output":20000,"cachedInput":800000,"costUsd":0.75,"endedAt":"2026-12-13T09:00:00Z"}
    {"botName":"Job Bot","instanceId":"antigravity","driverKind":"antigravityAgent","model":"gemini-4-hydrogen","input":3000000,"output":100000,"cachedInput":2500000,"costUsd":2.50,"endedAt":"2026-12-10T08:00:00Z"}
    {"botName":"Build Bot","instanceId":"grok","driverKind":"grokAgent","model":"grok-4.7","input":500000,"output":10000,"cachedInput":400000,"costUsd":0.50,"endedAt":"2026-12-13T11:00:00Z"}
    {"botName":"Build Bot","instanceId":"openai-compat-local","driverKind":"openaiCompat","model":"qwen3:14b","input":9999999,"output":1000,"cachedInput":0,"costUsd":0.0,"endedAt":"2026-12-13T11:30:00Z"}
    {"botName":"Mid Bot","instanceId":"codex","driverKind":"codex","model":"gpt-6-sol","input":5000000,"output":1000,"cachedInput":0,"costUsd":5.00,"endedAt":"2026-12-01T00:00:00Z"}
    """
    let novLines = """
    {"botName":"Nov Bot","instanceId":"antigravity","driverKind":"antigravityAgent","model":"gemini-4-neon","input":4000000,"output":0,"cachedInput":0,"costUsd":4.00,"endedAt":"2026-11-20T00:00:00Z"}
    {"botName":"Too Old Bot","instanceId":"codex","driverKind":"codex","model":"gpt-6-sol","input":8000000,"output":0,"cachedInput":0,"costUsd":8.00,"endedAt":"2026-11-01T00:00:00Z"}
    """
    try decLines.write(to: tmpDir.appendingPathComponent("2026-12.jsonl"), atomically: true, encoding: .utf8)
    try novLines.write(to: tmpDir.appendingPathComponent("2026-11.jsonl"), atomically: true, encoding: .utf8)

    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Taipei")!
    let now = QuotaParser.parseISO8601("2026-12-13T14:00:00Z")!

    let snapshot = TokenUsageStore.loadSync(from: tmpDir, now: now, calendar: cal)
    expect(snapshot != nil, "TokenUsageStore should load valid sample")
    expect(snapshot?.today.codex.totalTokens == 2_050_000, "today codex tokens mismatch")
    expect(snapshot?.today.gemini.totalTokens == 1_020_000, "today gemini tokens mismatch")
    expect(snapshot?.today.grok.totalTokens == 510_000, "today grok tokens mismatch")
    expect(snapshot?.today.combined.totalTokens == 3_580_000, "today combined should include grok and exclude local compat")
    expect(abs((snapshot?.today.combined.costUSD ?? 0) - 2.5) < 0.001, "today cost mismatch")
    expect(snapshot?.last7Days.combined.totalTokens == 6_680_000, "7d combined mismatch")
    expect(snapshot?.last15Days.combined.totalTokens == 11_681_000, "15d combined should include Dec 1")
    expect(snapshot?.last30Days.combined.totalTokens == 15_681_000, "30d combined should include Nov 20 and exclude Nov 1")
    expect(snapshot?.last7Days.totals(for: ["grok"])?.totalTokens == 510_000, "grok per-instance lookup mismatch")
    expect(snapshot?.last7Days.byBot.count == 2, "expected 2 bots in 7d summary")
    expect(snapshot?.last7Days.byBot.first?.botName == "Build Bot", "Build Bot should lead when including grok")
    expect(TokenUsageTotals.formatTokens(264_790_000) == "264.79M", "token formatting mismatch")
    print("PASS: testTokenUsageAggregation")
}

// 11. Grok quota JSON parsing
do {
    let json = """
    [{"source":"grok-cli","provider":"grok","usage":{"identity":{"providerID":"grok","accountEmail":"test@example.com","loginMethod":"SuperGrok"},"primary":{"windowMinutes":10080,"usedPercent":33,"resetsAt":"2026-12-17T04:48:07Z"}}}]
    """
    let grok = GrokQuota.parse(json)
    expect(grok != nil, "Grok JSON should parse")
    expect(grok?.weekly?.remainingPercent == 67, "Grok weekly remaining should be 67%")
    expect(grok?.fiveHour == nil, "Grok has no 5h window")
    expect(grok?.plan == "SuperGrok", "Grok plan should be SuperGrok")
    expect(grok?.email == "test@example.com", "Grok email mismatch")
    print("PASS: testGrokQuotaParse")
}

// 12. Daily focus list (max 3 items, toggle, auto-reset next day)
do {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Taipei")!
    let day1 = QuotaParser.parseISO8601("2026-12-14T09:00:00Z")!
    let day2 = QuotaParser.parseISO8601("2026-12-15T09:00:00Z")!

    var state = DailyFocusState(dateKey: DailyFocusState.key(for: day1, calendar: cal))
    expect(state.add("完成 Grok 整合", now: day1, calendar: cal), "should add item 1")
    expect(state.add("修好 Ollama context", now: day1, calendar: cal), "should add item 2")
    expect(state.add("推上 GitHub", now: day1, calendar: cal), "should add item 3")
    expect(!state.add("第四項應該被擋掉", now: day1, calendar: cal), "max 3 items must be enforced")
    expect(state.items.count == 3, "count should be 3")

    state.toggle(id: state.items[0].id)
    expect(state.completedCount == 1, "completed count should be 1")

    let nextDay = state.normalized(for: day2, calendar: cal)
    expect(nextDay.items.isEmpty, "next day should auto-clear focus list")
    print("PASS: testDailyFocusStore")
}

// 13. Dev activity streak calculation
do {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Taipei")!
    let now = QuotaParser.parseISO8601("2026-12-14T10:00:00Z")!

    let activeToday = DevActivityStore.computeStreak(
        activeDays: ["2026-12-14", "2026-12-13", "2026-12-12", "2026-12-10"],
        now: now,
        calendar: cal
    )
    expect(activeToday.days == 3 && activeToday.activeToday, "streak with today active should be 3")

    let activeYesterday = DevActivityStore.computeStreak(
        activeDays: ["2026-12-13", "2026-12-12"],
        now: now,
        calendar: cal
    )
    expect(activeYesterday.days == 2 && !activeYesterday.activeToday, "streak through yesterday should be 2")

    let broken = DevActivityStore.computeStreak(activeDays: ["2026-12-11"], now: now, calendar: cal)
    expect(broken.days == 0, "broken streak should be 0")
    print("PASS: testDevActivityStreak")
}

print("ALL TESTS PASSED (13/13)")


if CommandLine.arguments.contains("--live-hank") {
    var emails = Set<String>()
    for slot in HankAccount.allCases {
        let name = slot.rawValue.uppercased()
        guard slot.isAvailable else {
            print("SKIP: Hank \(name) has no file-backed login")
            continue
        }
        let account = AccountProfile(id: slot.rawValue, name: name, hankAccount: slot)
        guard case .ok(let report, let email?) = await AgyRunner.fetchUsage(account: account) else {
            expect(false, "Hank \(name) failed to return quota")
            break
        }
        expect(emails.insert(email.lowercased()).inserted, "Hank \(name) repeated a login")
        expect(report.geminiWeekly?.resetDate != nil, "Hank \(name) has no weekly reset time")
        if let fiveHour = report.gemini5h {
            expect(fiveHour.resetDate != nil, "Hank \(name) has no five-hour reset time")
        }
        print("PASS: Hank \(name) weekly \(report.geminiWeekly?.remainingPercent ?? -1)%, 5h \(report.gemini5h.map { "\($0.remainingPercent)%" } ?? "unavailable")")
    }
    expect(!emails.isEmpty, "expected a file-backed Hank login")
}

if CommandLine.arguments.contains("--live-isolated") {
    let accounts = AccountStore.loadAccounts().filter { $0.hankAccount == nil }
    expect(!accounts.isEmpty, "expected at least one isolated profile")
    for account in accounts {
        guard case .ok(let report, _) = await AgyRunner.fetchUsage(account: account) else {
            expect(false, "isolated account failed to return quota: \(account.name)")
            break
        }
        expect(report.geminiWeekly?.resetDate != nil, "isolated account has no weekly reset time")
        print("PASS: isolated account \(account.name), weekly \(report.geminiWeekly?.remainingPercent ?? -1)%, 5h \(report.gemini5h.map { "\($0.remainingPercent)%" } ?? "unavailable")")
    }
}


if CommandLine.arguments.contains("--live-codex") {
    guard let quota = await CodexQuota.fetch() else {
        fatalError("CodexBar CLI did not return quota")
    }
    expect(quota.fiveHour?.resetDate != nil, "Codex five-hour window has no reset time")
    expect(quota.weekly?.resetDate != nil, "Codex weekly window has no reset time")
    print("PASS: Codex 5h \(quota.fiveHour?.remainingPercent ?? -1)%, weekly \(quota.weekly?.remainingPercent ?? -1)%")
}

if CommandLine.arguments.contains("--live-maus") {
    guard let bots = await MausActivity.fetch() else {
        fatalError("OpenMausBot did not return live bot availability")
    }
    print("PASS: OpenMausBot reports \(bots.count) active visible bot(s)")
    for bot in bots {
        let names = bot.workingModels.compactMap(\.model).joined(separator: ", ")
        print("  \(bot.name): \(names.isEmpty ? "no model available" : names)")
    }
}


if CommandLine.arguments.contains("--live-relay") {
    let url = URL(string: "http://127.0.0.1:18799/agy-bot-status")!
    guard let bots = await MausActivity.fetch(from: url) else {
        fatalError("Local test relay did not return Bot status")
    }
    print("PASS: relay supplies \(bots.count) visible active bot(s)")
}

if CommandLine.arguments.contains("--live-usage") {
    guard let snap = await TokenUsageStore.load() else {
        fatalError("TokenUsageStore did not find local OpenMausBot usage logs")
    }
    for period in TokenUsagePeriod.allCases {
        let s = snap.summary(for: period)
        print("PASS: live usage \(period.shortLabel) total=\(s.combined.formattedTokens) (\(s.combined.formattedCost)) | Gemini=\(s.gemini.formattedTokens) | Codex=\(s.codex.formattedTokens) | Grok=\(s.grok.formattedTokens) (\(s.grok.formattedCost))")
    }
}

if CommandLine.arguments.contains("--live-grok") {
    guard let grok = await GrokQuota.fetch() else {
        fatalError("CodexBar CLI did not return Grok quota")
    }
    expect(grok.weekly?.resetDate != nil, "Grok weekly window has no reset time")
    print("PASS: Grok (\(grok.plan ?? "Grok")) weekly \(grok.weekly?.remainingPercent ?? -1)% (\(grok.email ?? ""))")
}

if CommandLine.arguments.contains("--live-dev") {
    let dev = await DevActivityStore.load()
    print("PASS: live dev streak=\(dev.streakDays)d (activeToday=\(dev.activeToday)), todayCommits=\(dev.todayCommits), scannedRepos=\(dev.scannedRepoCount)")
}
