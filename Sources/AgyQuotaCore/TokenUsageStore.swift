import Foundation

public struct TokenUsageTotals: Equatable, Sendable {
    public var inputTokens: Int
    public var outputTokens: Int
    public var cachedInputTokens: Int
    public var costUSD: Double
    public var pricedCount: Int
    public var totalCount: Int

    public init(
        inputTokens: Int = 0,
        outputTokens: Int = 0,
        cachedInputTokens: Int = 0,
        costUSD: Double = 0,
        pricedCount: Int = 0,
        totalCount: Int = 0
    ) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cachedInputTokens = cachedInputTokens
        self.costUSD = costUSD
        self.pricedCount = pricedCount
        self.totalCount = totalCount
    }

    public var totalTokens: Int {
        inputTokens + outputTokens
    }

    public var cachePercent: Int? {
        guard inputTokens > 0, cachedInputTokens > 0 else { return nil }
        return Int((Double(cachedInputTokens) / Double(inputTokens) * 100.0).rounded())
    }

    public var hasCostEstimate: Bool {
        pricedCount > 0
    }

    public mutating func add(_ other: TokenUsageTotals) {
        inputTokens += other.inputTokens
        outputTokens += other.outputTokens
        cachedInputTokens += other.cachedInputTokens
        costUSD += other.costUSD
        pricedCount += other.pricedCount
        totalCount += other.totalCount
    }

    public mutating func record(input: Int, output: Int, cachedInput: Int, costUSD: Double?) {
        inputTokens += max(0, input)
        outputTokens += max(0, output)
        cachedInputTokens += max(0, cachedInput)
        if let costUSD {
            self.costUSD += max(0, costUSD)
            pricedCount += 1
        }
        totalCount += 1
    }

    public static func formatTokens(_ count: Int) -> String {
        if count >= 1_000_000_000 {
            return String(format: "%.2fB", Double(count) / 1_000_000_000.0)
        }
        if count >= 1_000_000 {
            return String(format: "%.2fM", Double(count) / 1_000_000.0)
        }
        if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000.0)
        }
        return "\(count)"
    }

    public var formattedTokens: String {
        Self.formatTokens(totalTokens)
    }

    public var formattedCost: String {
        guard hasCostEstimate else { return totalTokens > 0 ? "無單價" : "US$0.00" }
        return String(format: "US$%.2f", costUSD)
    }
}

public struct BotTokenUsage: Equatable, Sendable, Identifiable {
    public var id: String { botName }
    public let botName: String
    public let combined: TokenUsageTotals
    public let gemini: TokenUsageTotals
    public let codex: TokenUsageTotals
    public let grok: TokenUsageTotals

    public init(
        botName: String,
        combined: TokenUsageTotals,
        gemini: TokenUsageTotals,
        codex: TokenUsageTotals,
        grok: TokenUsageTotals = TokenUsageTotals()
    ) {
        self.botName = botName
        self.combined = combined
        self.gemini = gemini
        self.codex = codex
        self.grok = grok
    }
}

public struct TokenUsagePeriodSummary: Equatable, Sendable {
    public let combined: TokenUsageTotals
    public let gemini: TokenUsageTotals
    public let codex: TokenUsageTotals
    public let grok: TokenUsageTotals
    public let byInstanceID: [String: TokenUsageTotals]
    public let byBot: [BotTokenUsage]

    public static let empty = TokenUsagePeriodSummary(
        combined: TokenUsageTotals(),
        gemini: TokenUsageTotals(),
        codex: TokenUsageTotals(),
        grok: TokenUsageTotals(),
        byInstanceID: [:],
        byBot: []
    )

    public func totals(for instanceIDs: Set<String>?) -> TokenUsageTotals? {
        guard let instanceIDs, !instanceIDs.isEmpty else { return nil }
        var sum = TokenUsageTotals()
        for id in instanceIDs {
            if let entry = byInstanceID[id] {
                sum.add(entry)
            }
        }
        return sum
    }
}

public enum TokenUsagePeriod: String, CaseIterable, Sendable {
    case today = "today"
    case last7Days = "7d"
    case last15Days = "15d"
    case last30Days = "30d"

    public var shortLabel: String {
        switch self {
        case .today: return "今天"
        case .last7Days: return "7天"
        case .last15Days: return "15天"
        case .last30Days: return "30天"
        }
    }

    public var fullLabel: String {
        switch self {
        case .today: return "今天"
        case .last7Days: return "近 7 天"
        case .last15Days: return "近 15 天"
        case .last30Days: return "近 30 天"
        }
    }
}

public struct TokenUsageSnapshot: Equatable, Sendable {
    public let today: TokenUsagePeriodSummary
    public let last7Days: TokenUsagePeriodSummary
    public let last15Days: TokenUsagePeriodSummary
    public let last30Days: TokenUsagePeriodSummary
    public let updatedAt: Date

    public init(
        today: TokenUsagePeriodSummary,
        last7Days: TokenUsagePeriodSummary,
        last15Days: TokenUsagePeriodSummary,
        last30Days: TokenUsagePeriodSummary,
        updatedAt: Date = Date()
    ) {
        self.today = today
        self.last7Days = last7Days
        self.last15Days = last15Days
        self.last30Days = last30Days
        self.updatedAt = updatedAt
    }

    public func summary(for period: TokenUsagePeriod) -> TokenUsagePeriodSummary {
        switch period {
        case .today: return today
        case .last7Days: return last7Days
        case .last15Days: return last15Days
        case .last30Days: return last30Days
        }
    }
}

public enum TokenUsageStore {
    public enum ProviderFamily: Sendable {
        case gemini
        case codex
        case grok
    }

    private struct RawRecord: Decodable {
        let botName: String?
        let instanceId: String?
        let driverKind: String?
        let model: String?
        let input: Int?
        let output: Int?
        let cachedInput: Int?
        let costUsd: Double?
        let endedAt: String?
        let at: String?
        let startedAt: String?
    }

    public static var defaultUsageDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".openmausbot", isDirectory: true)
            .appendingPathComponent("usage", isDirectory: true)
    }

    public static func classify(instanceId: String?, driverKind: String?, model: String?) -> ProviderFamily? {
        let driver = (driverKind ?? "").lowercased()
        let instance = (instanceId ?? "").lowercased()
        let modelLower = (model ?? "").lowercased()

        if driver == "codex" || instance == "codex" || instance.hasPrefix("codex-") {
            return .codex
        }
        if driver == "grokagent" || driver == "grok" || instance == "grok" || instance.hasPrefix("grok-")
            || modelLower.hasPrefix("grok") {
            return .grok
        }
        if driver == "antigravityagent" || driver == "antigravity"
            || instance == "antigravity" || instance.hasPrefix("antigravity-")
            || modelLower.contains("gemini") {
            return .gemini
        }
        return nil
    }

    public static func load(
        from directory: URL = defaultUsageDirectory,
        now: Date = Date(),
        calendar: Calendar = .current
    ) async -> TokenUsageSnapshot? {
        await Task.detached(priority: .utility) {
            loadSync(from: directory, now: now, calendar: calendar)
        }.value
    }

    public static func loadSync(
        from directory: URL = defaultUsageDirectory,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> TokenUsageSnapshot? {
        let thirtyDaysAgo = now.addingTimeInterval(-30 * 86_400)
        let fifteenDaysAgo = now.addingTimeInterval(-15 * 86_400)
        let sevenDaysAgo = now.addingTimeInterval(-7 * 86_400)
        let todayStart = calendar.startOfDay(for: now)

        let monthFiles = candidateMonthFileNames(from: thirtyDaysAgo, to: now, calendar: calendar)
        let existingURLs = monthFiles
            .map { directory.appendingPathComponent($0) }
            .filter { FileManager.default.isReadableFile(atPath: $0.path) }

        guard !existingURLs.isEmpty else { return nil }

        let isoFractional = ISO8601DateFormatter()
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoBasic = ISO8601DateFormatter()
        isoBasic.formatOptions = [.withInternetDateTime]

        let decoder = JSONDecoder()

        var todayAcc = Accumulator()
        var sevenDayAcc = Accumulator()
        var fifteenDayAcc = Accumulator()
        var thirtyDayAcc = Accumulator()

        for fileURL in existingURLs {
            guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { continue }
            for line in content.split(whereSeparator: \.isNewline) {
                guard !line.isEmpty,
                      let data = line.data(using: .utf8),
                      let rec = try? decoder.decode(RawRecord.self, from: data),
                      let family = classify(instanceId: rec.instanceId, driverKind: rec.driverKind, model: rec.model)
                else { continue }

                guard let rawTS = rec.endedAt ?? rec.at ?? rec.startedAt,
                      let ts = isoFractional.date(from: rawTS) ?? isoBasic.date(from: rawTS)
                else { continue }

                guard ts >= thirtyDaysAgo, ts <= now.addingTimeInterval(300) else { continue }

                let input = rec.input ?? 0
                let output = rec.output ?? 0
                let cached = rec.cachedInput ?? 0
                guard input > 0 || output > 0 || (rec.costUsd ?? 0) > 0 else { continue }

                let botName = (rec.botName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "未命名 Bot"
                let instanceID = rec.instanceId

                thirtyDayAcc.record(family: family, instanceID: instanceID, botName: botName,
                                    input: input, output: output, cachedInput: cached, costUSD: rec.costUsd)
                if ts >= fifteenDaysAgo {
                    fifteenDayAcc.record(family: family, instanceID: instanceID, botName: botName,
                                         input: input, output: output, cachedInput: cached, costUSD: rec.costUsd)
                }
                if ts >= sevenDaysAgo {
                    sevenDayAcc.record(family: family, instanceID: instanceID, botName: botName,
                                       input: input, output: output, cachedInput: cached, costUSD: rec.costUsd)
                }
                if ts >= todayStart {
                    todayAcc.record(family: family, instanceID: instanceID, botName: botName,
                                    input: input, output: output, cachedInput: cached, costUSD: rec.costUsd)
                }
            }
        }

        return TokenUsageSnapshot(
            today: todayAcc.build(),
            last7Days: sevenDayAcc.build(),
            last15Days: fifteenDayAcc.build(),
            last30Days: thirtyDayAcc.build(),
            updatedAt: now
        )
    }

    private static func candidateMonthFileNames(from start: Date, to end: Date, calendar: Calendar) -> [String] {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        var names: [String] = []
        for cal in [calendar, utcCal] {
            var cursor = cal.date(from: cal.dateComponents([.year, .month], from: start)) ?? start
            let endMonth = cal.date(from: cal.dateComponents([.year, .month], from: end)) ?? end
            while cursor <= endMonth {
                let comps = cal.dateComponents([.year, .month], from: cursor)
                if let y = comps.year, let m = comps.month {
                    let name = String(format: "%04d-%02d.jsonl", y, m)
                    if !names.contains(name) {
                        names.append(name)
                    }
                }
                guard let next = cal.date(byAdding: .month, value: 1, to: cursor) else { break }
                cursor = next
            }
        }
        return names
    }

    private struct Accumulator {
        var combined = TokenUsageTotals()
        var gemini = TokenUsageTotals()
        var codex = TokenUsageTotals()
        var grok = TokenUsageTotals()
        var byInstanceID: [String: TokenUsageTotals] = [:]
        var botGemini: [String: TokenUsageTotals] = [:]
        var botCodex: [String: TokenUsageTotals] = [:]
        var botGrok: [String: TokenUsageTotals] = [:]

        mutating func record(
            family: ProviderFamily,
            instanceID: String?,
            botName: String,
            input: Int,
            output: Int,
            cachedInput: Int,
            costUSD: Double?
        ) {
            combined.record(input: input, output: output, cachedInput: cachedInput, costUSD: costUSD)
            switch family {
            case .gemini:
                gemini.record(input: input, output: output, cachedInput: cachedInput, costUSD: costUSD)
                botGemini[botName, default: TokenUsageTotals()].record(
                    input: input, output: output, cachedInput: cachedInput, costUSD: costUSD
                )
            case .codex:
                codex.record(input: input, output: output, cachedInput: cachedInput, costUSD: costUSD)
                botCodex[botName, default: TokenUsageTotals()].record(
                    input: input, output: output, cachedInput: cachedInput, costUSD: costUSD
                )
            case .grok:
                grok.record(input: input, output: output, cachedInput: cachedInput, costUSD: costUSD)
                botGrok[botName, default: TokenUsageTotals()].record(
                    input: input, output: output, cachedInput: cachedInput, costUSD: costUSD
                )
            }
            if let instanceID, !instanceID.isEmpty {
                byInstanceID[instanceID, default: TokenUsageTotals()].record(
                    input: input, output: output, cachedInput: cachedInput, costUSD: costUSD
                )
            }
        }

        func build() -> TokenUsagePeriodSummary {
            let botNames = Set(botGemini.keys).union(botCodex.keys).union(botGrok.keys)
            let bots = botNames.map { name -> BotTokenUsage in
                let g = botGemini[name] ?? TokenUsageTotals()
                let c = botCodex[name] ?? TokenUsageTotals()
                let k = botGrok[name] ?? TokenUsageTotals()
                var total = g
                total.add(c)
                total.add(k)
                return BotTokenUsage(botName: name, combined: total, gemini: g, codex: c, grok: k)
            }.sorted { lhs, rhs in
                if lhs.combined.totalTokens != rhs.combined.totalTokens {
                    return lhs.combined.totalTokens > rhs.combined.totalTokens
                }
                return lhs.botName.localizedStandardCompare(rhs.botName) == .orderedAscending
            }

            return TokenUsagePeriodSummary(
                combined: combined,
                gemini: gemini,
                codex: codex,
                grok: grok,
                byInstanceID: byInstanceID,
                byBot: bots
            )
        }
    }
}
