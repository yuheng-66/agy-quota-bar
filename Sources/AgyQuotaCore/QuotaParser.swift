import Foundation

public struct QuotaBucket: Equatable, Codable, Sendable {
    public let remainingPercent: Int
    public let resetTimeRaw: String

    public init(remainingPercent: Int, resetTimeRaw: String) {
        self.remainingPercent = remainingPercent
        self.resetTimeRaw = resetTimeRaw
    }

    public var resetDate: Date? {
        QuotaParser.parseISO8601(resetTimeRaw)
    }
}

public struct QuotaPool: Equatable, Codable, Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    public let family: String // "gemini" or "claude"
    public let isSeparate: Bool
    public let fiveHour: QuotaBucket?
    public let weekly: QuotaBucket?

    public init(
        name: String,
        family: String,
        isSeparate: Bool,
        fiveHour: QuotaBucket?,
        weekly: QuotaBucket?
    ) {
        self.name = name
        self.family = family
        self.isSeparate = isSeparate
        self.fiveHour = fiveHour
        self.weekly = weekly
    }
}

public struct UsageReport: Equatable, Codable, Sendable {
    public let gemini5h: QuotaBucket?
    public let geminiWeekly: QuotaBucket?
    public let claude5h: QuotaBucket?
    public let claudeWeekly: QuotaBucket?
    public let separatePools: [QuotaPool]
    public let fetchedAt: Date

    public init(
        gemini5h: QuotaBucket?,
        geminiWeekly: QuotaBucket?,
        claude5h: QuotaBucket?,
        claudeWeekly: QuotaBucket?,
        separatePools: [QuotaPool] = [],
        fetchedAt: Date = Date()
    ) {
        self.gemini5h = gemini5h
        self.geminiWeekly = geminiWeekly
        self.claude5h = claude5h
        self.claudeWeekly = claudeWeekly
        self.separatePools = separatePools
        self.fetchedAt = fetchedAt
    }

    public var headlinePercent: Int? { geminiWeekly?.remainingPercent }
}

public enum QuotaParser {
    private static let membersPrefix = "Models within this group: "

    /// Rounds a 0...1 fraction to whole percent (half up, matching agy-tools).
    public static func percent(of fraction: Double) -> Int {
        let clamped = max(0.0, min(1.0, fraction))
        return Int((clamped * 100.0 + 0.5).rounded(.down))
    }

    public static func family(of groupName: String) -> String {
        groupName.lowercased().contains("gemini") ? "gemini" : "claude"
    }

    /// Parses the JSON stdout produced by `agy usage --json`.
    public static func parseUsageJSON(_ rawText: String, now: Date = Date()) -> UsageReport? {
        guard let data = rawText.data(using: .utf8) else { return nil }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if let status = root["status"] as? String, status != "SUCCESS" { return nil }

        // Standard shape: {"status": "SUCCESS", "command": {"name": "usage", "data": {"groups": [...]}}}
        // Also tolerate top-level {"groups": [...]} or {"data": {"groups": [...]}}.
        let groups: [[String: Any]]?
        if let command = root["command"] as? [String: Any],
           let cmdData = command["data"] as? [String: Any],
           let g = cmdData["groups"] as? [[String: Any]] {
            groups = g
        } else if let topData = root["data"] as? [String: Any],
                  let g = topData["groups"] as? [[String: Any]] {
            groups = g
        } else if let g = root["groups"] as? [[String: Any]] {
            groups = g
        } else {
            groups = nil
        }

        guard let groups, !groups.isEmpty else { return nil }

        struct ParsedGroup {
            let name: String
            let family: String
            let listsModels: Bool
            let fiveHour: QuotaBucket?
            let weekly: QuotaBucket?
        }

        var parsedGroups: [ParsedGroup] = []
        var familiesWithListedModels: Set<String> = []

        var namedGemini5h: QuotaBucket?
        var namedGeminiWeekly: QuotaBucket?
        var hasNamedGemini5h = false
        var hasNamedGeminiWeekly = false

        for group in groups {
            guard let name = group["name"] as? String else { continue }
            let description = group["description"] as? String ?? ""
            let listsModels = description.hasPrefix(membersPrefix)
                && !description.dropFirst(membersPrefix.count).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

            let fam = family(of: name)
            if listsModels {
                familiesWithListedModels.insert(fam)
            }

            var b5: QuotaBucket?
            var bw: QuotaBucket?

            if let buckets = group["buckets"] as? [[String: Any]] {
                for bucket in buckets {
                    let id = bucket["id"] as? String
                    if id == "gemini-5h" { hasNamedGemini5h = true }
                    if id == "gemini-weekly" { hasNamedGeminiWeekly = true }
                    guard bucket["disabled"] as? Bool != true else { continue }
                    guard let window = bucket["window"] as? String else { continue }
                    guard let rawFraction = bucket["remaining_fraction"] else { continue }
                    // Guard against Bool bridging to NSNumber in JSONSerialization
                    if let num = rawFraction as? NSNumber, CFGetTypeID(num) == CFBooleanGetTypeID() {
                        continue
                    }
                    guard let fraction = (rawFraction as? NSNumber)?.doubleValue else { continue }
                    let reset = bucket["reset_time"] as? String ?? ""
                    let parsed = QuotaBucket(remainingPercent: percent(of: fraction), resetTimeRaw: reset)
                    if id == "gemini-5h" { namedGemini5h = parsed }
                    if id == "gemini-weekly" { namedGeminiWeekly = parsed }
                    if window == "5h" {
                        b5 = parsed
                    } else if window == "weekly" {
                        bw = parsed
                    }
                }
            }

            if b5 != nil || bw != nil {
                parsedGroups.append(
                    ParsedGroup(
                        name: name,
                        family: fam,
                        listsModels: listsModels,
                        fiveHour: b5,
                        weekly: bw
                    )
                )
            }
        }

        guard !parsedGroups.isEmpty else { return nil }

        var g5: QuotaBucket?
        var gw: QuotaBucket?
        var c5: QuotaBucket?
        var cw: QuotaBucket?
        var separates: [QuotaPool] = []

        for item in parsedGroups {
            let isSeparate = !item.listsModels && familiesWithListedModels.contains(item.family)
            if isSeparate {
                separates.append(
                    QuotaPool(
                        name: item.name,
                        family: item.family,
                        isSeparate: true,
                        fiveHour: item.fiveHour,
                        weekly: item.weekly
                    )
                )
                continue
            }
            if item.family == "gemini" {
                if let v = item.fiveHour { g5 = v }
                if let v = item.weekly { gw = v }
            } else {
                if let v = item.fiveHour { c5 = v }
                if let v = item.weekly { cw = v }
            }
        }

        return UsageReport(
            gemini5h: hasNamedGemini5h ? namedGemini5h : g5,
            geminiWeekly: hasNamedGeminiWeekly ? namedGeminiWeekly : gw,
            claude5h: c5,
            claudeWeekly: cw,
            separatePools: separates,
            fetchedAt: now
        )
    }

    public static func parseISO8601(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFrac.date(from: trimmed) {
            return date
        }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: trimmed)
    }

    public static func formatResetTime(_ raw: String, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        guard let date = parseISO8601(raw) else {
            return raw.isEmpty ? "—" : raw
        }
        let delta = date.timeIntervalSince(now)
        if delta <= 0 {
            return "即將重置"
        }
        let totalMinutes = Int(delta / 60)
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60

        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.locale = Locale(identifier: "zh_TW")

        if days >= 1 {
            formatter.dateFormat = "MM/dd HH:mm"
            return "\(days)d \(hours)h (\(formatter.string(from: date)))"
        } else if hours >= 1 {
            formatter.dateFormat = "HH:mm"
            return "\(hours)h \(minutes)m (\(formatter.string(from: date)))"
        } else {
            formatter.dateFormat = "HH:mm"
            return "\(max(1, minutes))m (\(formatter.string(from: date)))"
        }
    }
}
