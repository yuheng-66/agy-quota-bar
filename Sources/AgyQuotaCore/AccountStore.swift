import Foundation

public enum HankAccount: String, CaseIterable, Codable, Sendable {
    case a, b, c

    var home: URL {
        let userHome = FileManager.default.homeDirectoryForCurrentUser
        return self == .a ? userHome : userHome.appendingPathComponent(".hank/antigravity-\(rawValue)")
    }

    var profileDirectory: URL {
        home.appendingPathComponent(".gemini", isDirectory: true)
    }

    public var isAvailable: Bool {
        let gemini = profileDirectory
        let cli = gemini.appendingPathComponent("antigravity-cli", isDirectory: true)
        guard FileManager.default.fileExists(atPath: cli.path),
              [gemini, cli].allSatisfy({ $0.resolvingSymlinksInPath().path == $0.path })
        else { return false }

        return ["antigravity-oauth-token", "antigravity-oauth-token-unified"].contains { name in
            let token = cli.appendingPathComponent(name)
            return token.resolvingSymlinksInPath().path == token.path
                && (try? token.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
    }
}

public struct AccountProfile: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var name: String
    public var email: String?
    public let createdAt: Date
    public let hankAccount: HankAccount?

    public init(id: String, name: String, email: String? = nil, createdAt: Date = Date(), hankAccount: HankAccount? = nil) {
        self.id = id
        self.name = name
        self.email = email
        self.createdAt = createdAt
        self.hankAccount = hankAccount
    }
}

public enum AccountStore {
    public static var appSupportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("AgyQuotaBar", isDirectory: true)
    }

    public static var profilesDir: URL {
        appSupportDir.appendingPathComponent("profiles", isDirectory: true)
    }

    public static var accountsFile: URL {
        appSupportDir.appendingPathComponent("accounts.json")
    }

    public static func profileDir(for id: String) -> URL {
        profilesDir.appendingPathComponent(id, isDirectory: true)
    }

    public static func ensureDirectories() throws {
        try FileManager.default.createDirectory(at: profilesDir, withIntermediateDirectories: true)
    }

    /// Writes the keyring-unavailable marker inside this isolated profile only,
    /// so `agy` stays strictly on file token storage and never touches OS Keychain.
    public static func prepareIsolatedProfile(id: String) throws -> URL {
        let dir = profileDir(for: id)
        try prepareFileTokenStorage(in: dir)
        return dir
    }

    static func prepareFileTokenStorage(in dir: URL) throws {
        let cacheDir = dir.appendingPathComponent("cache", isDirectory: true)
        guard cacheDir.resolvingSymlinksInPath().path == cacheDir.path else {
            throw CocoaError(.fileWriteNoPermission)
        }
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)

        let marker = cacheDir.appendingPathComponent("antigravity-keyring-unavailable")
        guard marker.resolvingSymlinksInPath().path == marker.path else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let now = Int(Date().timeIntervalSince1970)
        if let raw = try? String(contentsOf: marker, encoding: .utf8),
           let expiration = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)), expiration > now + 3600 {
            return
        }
        let horizon = now + 10 * 365 * 24 * 3600
        try "\(horizon)\n".write(to: marker, atomically: true, encoding: .utf8)
    }

    public static func loadAccounts() -> [AccountProfile] {
        guard let data = try? Data(contentsOf: accountsFile) else {
            return discoverOrphanProfiles()
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([AccountProfile].self, from: data)) ?? []
    }

    public static func linkExistingHankAccounts() throws {
        let linkedKey = "didLinkExistingHankAccounts"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: linkedKey) else { return }

        let available = HankAccount.allCases.filter(\.isAvailable)
        guard available.contains(.b) || available.contains(.c) else { return }

        var accounts = loadAccounts()
        for slot in available where !accounts.contains(where: { $0.hankAccount == slot }) {
            let name = "Gemini \(slot.rawValue.uppercased())"
            let id = makeSafeID(from: name, existing: accounts)
            accounts.append(AccountProfile(id: id, name: name, hankAccount: slot))
        }
        try saveAccounts(accounts)
        defaults.set(true, forKey: linkedKey)
    }

    public static func saveAccounts(_ accounts: [AccountProfile]) throws {
        try ensureDirectories()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(accounts)
        try data.write(to: accountsFile, options: .atomic)
    }

    public static func makeSafeID(from name: String, existing: [AccountProfile]) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = name
            .lowercased()
            .unicodeScalars
            .map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(cleaned)
            .split(separator: "-", omittingEmptySubsequences: true)
            .joined(separator: "-")
        let base = collapsed.isEmpty ? "account" : collapsed
        let used = Set(existing.map(\.id))
        if !used.contains(base) {
            return base
        }
        var n = 2
        while used.contains("\(base)-\(n)") {
            n += 1
        }
        return "\(base)-\(n)"
    }

    public static func addAccount(name: String) throws -> AccountProfile {
        var accounts = loadAccounts()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = trimmed.isEmpty ? "Account \(accounts.count + 1)" : trimmed
        let id = makeSafeID(from: displayName, existing: accounts)
        _ = try prepareIsolatedProfile(id: id)
        let profile = AccountProfile(id: id, name: displayName, email: nil)
        accounts.append(profile)
        try saveAccounts(accounts)
        return profile
    }

    public static func removeAccount(id: String) throws {
        var accounts = loadAccounts()
        guard let account = accounts.first(where: { $0.id == id }) else { return }
        accounts.removeAll { $0.id == id }
        try saveAccounts(accounts)
        guard account.hankAccount == nil else { return }
        let dir = profileDir(for: id)
        if FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.removeItem(at: dir)
        }
    }

    private static func discoverOrphanProfiles() -> [AccountProfile] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: profilesDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return entries.compactMap { url in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { return nil }
            let id = url.lastPathComponent
            return AccountProfile(id: id, name: id)
        }.sorted { $0.id < $1.id }
    }
}
