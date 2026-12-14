import Foundation

public struct DevActivitySummary: Equatable, Sendable {
    public let streakDays: Int
    public let activeToday: Bool
    public let todayCommits: Int
    public let todayRepoCount: Int
    public let todayLinesAdded: Int
    public let todayLinesDeleted: Int
    public let scannedRepoCount: Int

    public init(
        streakDays: Int,
        activeToday: Bool,
        todayCommits: Int,
        todayRepoCount: Int,
        todayLinesAdded: Int,
        todayLinesDeleted: Int,
        scannedRepoCount: Int
    ) {
        self.streakDays = streakDays
        self.activeToday = activeToday
        self.todayCommits = todayCommits
        self.todayRepoCount = todayRepoCount
        self.todayLinesAdded = todayLinesAdded
        self.todayLinesDeleted = todayLinesDeleted
        self.scannedRepoCount = scannedRepoCount
    }
}

public enum DevActivityStore {
    public static var defaultRoots: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent("Dev_AI_Project", isDirectory: true),
            home.appendingPathComponent("projects", isDirectory: true),
            home.appendingPathComponent("Documents", isDirectory: true)
        ].filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    public static func load(
        roots: [URL] = defaultRoots,
        usageDirectory: URL = TokenUsageStore.defaultUsageDirectory,
        now: Date = Date(),
        calendar: Calendar = .current
    ) async -> DevActivitySummary {
        await Task.detached(priority: .utility) {
            loadSync(roots: roots, usageDirectory: usageDirectory, now: now, calendar: calendar)
        }.value
    }

    public static func loadSync(
        roots: [URL] = defaultRoots,
        usageDirectory: URL = TokenUsageStore.defaultUsageDirectory,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> DevActivitySummary {
        let repos = discoverGitRepos(under: roots, maxDepth: 2)
        let authorFilters = localGitAuthorIdentifiers()

        let todayKey = DailyFocusState.key(for: now, calendar: calendar)
        let sixtyDaysAgo = now.addingTimeInterval(-60 * 86_400)
        let sinceArg = DailyFocusState.key(for: sixtyDaysAgo, calendar: calendar)

        var activeDays = usageActiveDays(in: usageDirectory, from: sixtyDaysAgo, to: now, calendar: calendar)
        var todayCommits = 0
        var todayRepos: Set<String> = []
        var todayAdded = 0
        var todayDeleted = 0

        let gitPath = "/usr/bin/git"
        let env = ProcessInfo.processInfo.environment

        if FileManager.default.isExecutableFile(atPath: gitPath) {
            for repo in repos {
                guard let result = AgyRunner.run(
                    gitPath,
                    ["-C", repo.path, "log", "--since=\(sinceArg)", "--date=short",
                     "--format=COMMIT|%ad|%an|%ae", "--numstat"],
                    env,
                    3
                ), result.exitCode == 0, !result.output.isEmpty else { continue }

                var currentCommitIsMine = false
                var currentCommitIsToday = false

                for rawLine in result.output.split(whereSeparator: \.isNewline) {
                    let line = String(rawLine)
                    if line.hasPrefix("COMMIT|") {
                        let parts = line.split(separator: "|", omittingEmptySubsequences: false)
                        guard parts.count >= 4 else {
                            currentCommitIsMine = false
                            currentCommitIsToday = false
                            continue
                        }
                        let dayKey = String(parts[1])
                        let authorName = String(parts[2]).lowercased()
                        let authorEmail = String(parts[3]).lowercased()

                        let isMine = authorFilters.isEmpty
                            || authorFilters.contains(authorName)
                            || authorFilters.contains(authorEmail)
                        currentCommitIsMine = isMine
                        currentCommitIsToday = isMine && (dayKey == todayKey)

                        if isMine {
                            activeDays.insert(dayKey)
                            if currentCommitIsToday {
                                todayCommits += 1
                                todayRepos.insert(repo.path)
                            }
                        }
                    } else if currentCommitIsToday, currentCommitIsMine {
                        let cols = line.split(separator: "\t")
                        if cols.count >= 2, let a = Int(cols[0]), let d = Int(cols[1]) {
                            todayAdded += a
                            todayDeleted += d
                        }
                    }
                }
            }
        }

        let (streak, activeToday) = computeStreak(activeDays: activeDays, now: now, calendar: calendar)
        return DevActivitySummary(
            streakDays: streak,
            activeToday: activeToday,
            todayCommits: todayCommits,
            todayRepoCount: todayRepos.count,
            todayLinesAdded: todayAdded,
            todayLinesDeleted: todayDeleted,
            scannedRepoCount: repos.count
        )
    }

    public static func computeStreak(
        activeDays: Set<String>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> (days: Int, activeToday: Bool) {
        let todayStart = calendar.startOfDay(for: now)
        let todayKey = DailyFocusState.key(for: todayStart, calendar: calendar)
        let activeToday = activeDays.contains(todayKey)

        var cursor = activeToday ? todayStart : (calendar.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart)
        var streak = 0
        for _ in 0..<365 {
            let key = DailyFocusState.key(for: cursor, calendar: calendar)
            if activeDays.contains(key) {
                streak += 1
                guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
                cursor = prev
            } else {
                break
            }
        }
        return (streak, activeToday)
    }

    private static func discoverGitRepos(under roots: [URL], maxDepth: Int) -> [URL] {
        let fm = FileManager.default
        var found: [URL] = []
        var seen = Set<String>()

        func walk(_ dir: URL, depth: Int) {
            let gitDir = dir.appendingPathComponent(".git", isDirectory: true)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: gitDir.path, isDirectory: &isDir) {
                if seen.insert(dir.path).inserted {
                    found.append(dir)
                }
            }
            guard depth < maxDepth else { return }
            guard let children = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else { return }
            for child in children {
                let vals = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if vals?.isDirectory == true, vals?.isSymbolicLink != true {
                    let name = child.lastPathComponent
                    if name == "node_modules" || name == ".build" || name == "venv" || name == ".venv" {
                        continue
                    }
                    walk(child, depth: depth + 1)
                }
            }
        }

        for root in roots {
            walk(root, depth: 0)
        }
        return found
    }

    private static func localGitAuthorIdentifiers() -> Set<String> {
        let gitPath = "/usr/bin/git"
        guard FileManager.default.isExecutableFile(atPath: gitPath) else { return [] }
        let env = ProcessInfo.processInfo.environment
        var ids = Set<String>()
        for key in ["user.name", "user.email"] {
            if let res = AgyRunner.run(gitPath, ["config", "--global", key], env, 2), res.exitCode == 0 {
                let val = res.output.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !val.isEmpty { ids.insert(val) }
            }
        }
        return ids
    }

    private struct MinimalUsageRecord: Decodable {
        let endedAt: String?
        let at: String?
        let startedAt: String?
        let input: Int?
        let output: Int?
    }

    private static func usageActiveDays(
        in directory: URL,
        from start: Date,
        to end: Date,
        calendar: Calendar
    ) -> Set<String> {
        var names: [String] = []
        var cursor = calendar.date(from: calendar.dateComponents([.year, .month], from: start)) ?? start
        let endMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: end)) ?? end
        while cursor <= endMonth {
            let comps = calendar.dateComponents([.year, .month], from: cursor)
            if let y = comps.year, let m = comps.month {
                let name = String(format: "%04d-%02d.jsonl", y, m)
                if !names.contains(name) { names.append(name) }
            }
            guard let next = calendar.date(byAdding: .month, value: 1, to: cursor) else { break }
            cursor = next
        }

        let isoFractional = ISO8601DateFormatter()
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoBasic = ISO8601DateFormatter()
        isoBasic.formatOptions = [.withInternetDateTime]
        let decoder = JSONDecoder()

        var days = Set<String>()
        for name in names {
            let url = directory.appendingPathComponent(name)
            guard let content = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for line in content.split(whereSeparator: \.isNewline) {
                guard !line.isEmpty,
                      let data = line.data(using: .utf8),
                      let rec = try? decoder.decode(MinimalUsageRecord.self, from: data),
                      (rec.input ?? 0) + (rec.output ?? 0) > 0,
                      let rawTS = rec.endedAt ?? rec.at ?? rec.startedAt,
                      let ts = isoFractional.date(from: rawTS) ?? isoBasic.date(from: rawTS),
                      ts >= start, ts <= end.addingTimeInterval(300)
                else { continue }
                days.insert(DailyFocusState.key(for: ts, calendar: calendar))
            }
        }
        return days
    }
}
