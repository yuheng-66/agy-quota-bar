import Foundation

public enum QuotaFetchResult: Sendable {
    case ok(UsageReport, email: String?)
    case notSignedIn
    case cliNotFound
    case error(String)
}

public enum AgyRunner {
    public static func findAgyBinary() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "/usr/bin/agy"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            for dir in envPath.split(separator: ":") {
                let candidate = "\(dir)/agy"
                if FileManager.default.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        return nil
    }

    public static func fetchUsage(account: AccountProfile, timeoutSeconds: TimeInterval = 20) async -> QuotaFetchResult {
        guard let agyPath = findAgyBinary() else { return .cliNotFound }
        return await Task.detached(priority: .utility) {
            var environment = ProcessInfo.processInfo.environment
            environment.removeValue(forKey: "GEMINI_CLI_HOME")
            environment["TERM"] = "dumb"

            environment["AGY_CLI_FORCE_FILE_TOKEN_STORAGE"] = "1"
            let profile: URL
            do {
                if let hank = account.hankAccount {
                    guard hank.isAvailable else { return .notSignedIn }
                    environment["HOME"] = hank.home.path
                    profile = hank.profileDirectory
                    try AccountStore.prepareFileTokenStorage(in: profile)
                } else {
                    profile = try AccountStore.prepareIsolatedProfile(id: account.id)
                }
            } catch {
                return .error("無法設定 agy 的檔案登入")
            }
            let arguments = ["--gemini_dir", profile.path]

            guard let loginStatus = run(
                agyPath, arguments + ["login", "--status"], environment, timeoutSeconds, includeStandardError: true
            ) else { return .error("無法確認 agy 登入狀態") }
            if loginStatus.exitCode != 0 {
                return loginStatus.output.localizedCaseInsensitiveContains("not signed in")
                    ? .notSignedIn
                    : .error("無法確認 agy 登入狀態")
            }
            guard let email = parseAccountEmail(loginStatus.output) else {
                return .error("agy 未提供登入帳號")
            }
            guard let output = run(
                agyPath, arguments + ["usage", "--json"], environment, timeoutSeconds
            ), output.exitCode == 0 else { return .error("agy 查詢失敗或逾時") }
            guard let report = QuotaParser.parseUsageJSON(output.output) else {
                return .error("無法解析 agy 額度輸出")
            }
            return .ok(report, email: email)
        }.value
    }

    public static func parseAccountEmail(_ status: String) -> String? {
        let prefix = "Signed in as "
        guard let line = status.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix(prefix) }),
              let email = line.dropFirst(prefix.count).split(whereSeparator: \.isWhitespace).first,
              email.contains("@")
        else { return nil }
        return String(email)
    }

    static func run(
        _ executable: String,
        _ arguments: [String],
        _ environment: [String: String],
        _ timeout: TimeInterval,
        includeStandardError: Bool = false
    ) -> (output: String, exitCode: Int32)? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = includeStandardError ? pipe : FileHandle.nullDevice
        do { try process.run() } catch { return nil }

        let stop = DispatchWorkItem {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: stop)
        defer { stop.cancel() }

        // Drain while the process runs so a large response cannot block on a full pipe.
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason == .exit, let output = String(data: data, encoding: .utf8) else {
            return nil
        }
        return (output, process.terminationStatus)
    }

    /// Launches Terminal.app with an isolated `.command` script that runs `agy --gemini_dir <dir> login`.
    /// Uses macOS `open -a Terminal` so no AppleScript Automation permission is required.
    public static func launchIsolatedLoginInTerminal(profile: AccountProfile) throws {
        guard profile.hankAccount == nil else { return }
        guard let agyPath = findAgyBinary() else {
            throw NSError(
                domain: "AgyQuotaBar",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "找不到本機 agy CLI（預期於 ~/.local/bin/agy）"]
            )
        }
        let profileDir = try AccountStore.prepareIsolatedProfile(id: profile.id)
        let scriptURL = profileDir.appendingPathComponent("login.command")

        let escapedAgy = shellEscape(agyPath)
        let escapedDir = shellEscape(profileDir.path)
        let escapedName = shellEscape(profile.name)

        let script = """
        #!/bin/zsh
        clear
        echo "=========================================="
        echo " AgyQuotaBar 獨立帳號登入："\(escapedName)
        echo " Profile 目錄："\(escapedDir)
        echo "（不會影響系統原本的 agy 或 Antigravity.app 登入）"
        echo "=========================================="
        echo ""
        unset GEMINI_CLI_HOME
        AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1 \(escapedAgy) --gemini_dir \(escapedDir) login
        EXIT_CODE=$?
        echo ""
        if [ $EXIT_CODE -eq 0 ]; then
          echo "✅ 登入完成！請回到右上角選單列點「重新整理」。"
        else
          echo "⚠️ 登入未完成（exit=$EXIT_CODE）。"
        fi
        echo ""
        read -k 1 "?按任意鍵關閉此視窗..."
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        let launcher = Process()
        launcher.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        launcher.arguments = ["-a", "Terminal", scriptURL.path]
        try launcher.run()
    }

    private static func shellEscape(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
