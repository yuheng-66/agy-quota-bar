import Foundation

public struct CodexQuota: Sendable {
    public let fiveHour: QuotaBucket?
    public let weekly: QuotaBucket?
    public let email: String?

    private struct Provider: Decodable {
        let provider: String
        let usage: Usage?
    }

    private struct Usage: Decodable {
        struct Window: Decodable {
            let usedPercent: Double
            let windowMinutes: Int?
            let resetsAt: String?

            var quota: QuotaBucket {
                QuotaBucket(
                    remainingPercent: QuotaParser.percent(of: 1 - usedPercent / 100),
                    resetTimeRaw: resetsAt ?? ""
                )
            }
        }

        struct Identity: Decodable {
            let accountEmail: String?
            let loginMethod: String?
        }

        let primary: Window?
        let secondary: Window?
        let tertiary: Window?
        let identity: Identity?
        let accountEmail: String?
        let loginMethod: String?
    }

    public static func parse(_ output: String) -> CodexQuota? {
        parseProvider("codex", from: output).map {
            CodexQuota(fiveHour: $0.fiveHour, weekly: $0.weekly, email: $0.email)
        }
    }

    public static func fetch() async -> CodexQuota? {
        await fetchProvider("codex", args: ["usage", "--provider", "codex", "--format", "json", "--source", "cli", "--no-credits"]).map {
            CodexQuota(fiveHour: $0.fiveHour, weekly: $0.weekly, email: $0.email)
        }
    }

    static func parseProvider(_ providerName: String, from output: String) -> (fiveHour: QuotaBucket?, weekly: QuotaBucket?, email: String?, plan: String?)? {
        guard let providers = try? JSONDecoder().decode([Provider].self, from: Data(output.utf8)),
              let usage = providers.first(where: { $0.provider == providerName })?.usage else { return nil }
        let windows = [usage.primary, usage.secondary, usage.tertiary].compactMap { $0 }
        let fiveHour = windows.first { $0.windowMinutes == 300 }?.quota
        let weekly = windows.first { $0.windowMinutes == 10_080 }?.quota
        guard fiveHour != nil || weekly != nil else { return nil }
        let email = usage.identity?.accountEmail ?? usage.accountEmail
        let plan = usage.identity?.loginMethod ?? usage.loginMethod
        return (fiveHour, weekly, email, plan)
    }

    static func fetchProvider(_ providerName: String, args: [String]) async -> (fiveHour: QuotaBucket?, weekly: QuotaBucket?, email: String?, plan: String?)? {
        await Task.detached(priority: .utility) {
            let environment = ProcessInfo.processInfo.environment
            let candidates = ["/Applications/CodexBar.app/Contents/Helpers/CodexBarCLI",
                              "/opt/homebrew/bin/codexbar", "/usr/local/bin/codexbar"]
                + (environment["PATH"] ?? "").split(separator: ":").map { "\($0)/codexbar" }
            guard let cli = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }),
                  let response = AgyRunner.run(cli, args, environment, 20),
                  response.exitCode == 0 else { return nil }
            return parseProvider(providerName, from: response.output)
        }.value
    }
}

public struct GrokQuota: Sendable {
    public let fiveHour: QuotaBucket?
    public let weekly: QuotaBucket?
    public let email: String?
    public let plan: String?

    public init(fiveHour: QuotaBucket?, weekly: QuotaBucket?, email: String?, plan: String?) {
        self.fiveHour = fiveHour
        self.weekly = weekly
        self.email = email
        self.plan = plan
    }

    public static func parse(_ output: String) -> GrokQuota? {
        CodexQuota.parseProvider("grok", from: output).map {
            GrokQuota(fiveHour: $0.fiveHour, weekly: $0.weekly, email: $0.email, plan: $0.plan)
        }
    }

    public static func fetch() async -> GrokQuota? {
        await CodexQuota.fetchProvider("grok", args: ["usage", "--provider", "grok", "--format", "json"]).map {
            GrokQuota(fiveHour: $0.fiveHour, weekly: $0.weekly, email: $0.email, plan: $0.plan)
        }
    }
}
