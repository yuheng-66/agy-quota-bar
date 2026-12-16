import SwiftUI
import AppKit
import AgyQuotaCore

enum AccountLoadState {
    case idle
    case loading
    case loaded(UsageReport)
    case notSignedIn
    case duplicate(String)
    case error(String)
}

enum AppLanguage: String, CaseIterable {
    case auto
    case zh
    case en

    var isEnglish: Bool {
        switch self {
        case .en: return true
        case .zh: return false
        case .auto:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return !preferred.hasPrefix("zh")
        }
    }
}

struct Strings {
    let en: Bool

    var title: String { en ? "Quota Monitor" : "剩餘額度" }
    var autoRefreshHint: String { en ? "Auto-refreshes every 5 min" : "每 5 分鐘自動更新" }
    var refreshHelp: String { en ? "Refresh now" : "手動重新整理" }
    var clickForDetails: String { en ? "Click row for details" : "點擊帳號查看詳情" }
    var hostConnecting: String { en ? "connecting" : "連線中" }
    var hostOffline: String { en ? "offline" : "離線" }
    var hostConnected: String { en ? "connected" : "連線中" }
    var weekly: String { en ? "Weekly" : "每週" }
    var bestBadge: String { en ? "Best" : "最充裕" }
    var freeBadge: String { en ? "Free" : "免費版" }
    var tokenUsage: String { en ? "Token Usage" : "Token 用量" }
    var cacheWord: String { en ? "Cache" : "快取" }
    var apiEst: String { en ? "API est." : "API 估算" }
    var apiEquivEst: String { en ? "API equiv. est." : "API 等值估算" }
    var noTokenRecords: String { en ? "No local token usage records yet" : "尚無本機 Token 用量紀錄" }
    var addAccount: String { en ? "Add Account" : "新增帳號" }
    var settings: String { en ? "Settings" : "設定" }
    var quit: String { en ? "Quit" : "離開" }
    var relogin: String { en ? "Re-login" : "重新登入" }
    var removeAccount: String { en ? "Remove" : "移除帳號" }
    var notSignedIn: String { en ? "Not signed in" : "尚未登入" }
    var loading: String { en ? "Checking…" : "查詢中…" }
    var otherModels: String { en ? "Other model quotas" : "其他模型額度" }
    var resetTimes: String { en ? "Reset Times" : "重置時間" }
    var resettingSoon: String { en ? "Resetting soon" : "即將重置" }
    var menuBarDisplay: String { en ? "Menu Bar Display" : "選單列顯示" }
    var geminiMinimum: String { en ? "Gemini Minimum" : "Gemini 最低值" }
    var compactMenuBar: String { en ? "Compact Menu Bar" : "精簡選單列（防瀏海遮擋）" }
    var languageMenu: String { en ? "Language" : "語言" }
    var langAuto: String { en ? "System Default" : "跟隨系統" }
    var enableAlerts: String { en ? "Enable Low Quota Alerts" : "開啟低額度提醒" }
    var disableAlerts: String { en ? "Disable Low Quota Alerts" : "關閉低額度提醒" }
    var tailscaleHost: String { en ? "Tailscale Host…" : "Tailscale 電腦…" }
    var tokenUsageAPI: String { en ? "Token Usage (API est.)" : "Token 用量（API 估值）" }
    var botsUsing: String { en ? "Bots Using This Account" : "正在使用它的 Bot" }
    var noBotsUsing: String { en ? "No bots currently using this" : "目前沒有 Bot 使用" }
    var unlinkedAccount: String { en ? "Not linked to an OpenMausBot account" : "尚未對應 OpenMausBot 帳號" }
    var botStatusUnavailable: String { en ? "Bot status unavailable" : "目前無法取得 Bot 狀態" }
    var noModelInfo: String { en ? "Model unspecified" : "未提供模型" }
    var codexUnavailable: String { en ? "Unable to read Codex quota" : "目前無法讀取 Codex 額度" }
    var grokUnavailable: String { en ? "Unable to read Grok quota" : "目前無法讀取 Grok 額度" }
    var emptyTitle: String { en ? "No Antigravity accounts added" : "尚未加入任何 Antigravity 帳號" }
    var emptyBody: String {
        en
            ? "Click \"Add Account\" below to sign in using an isolated profile without affecting your main agy or Antigravity.app login."
            : "點下方「新增帳號」即可在獨立目錄登入，不影響系統原本的 agy 或 Antigravity.app。"
    }
    var addHint: String { en ? "Add isolated account (runs agy login in Terminal)" : "新增獨立帳號（開啟終端機執行 agy login）" }
    var addPlaceholder: String { en ? "Account name (e.g. Account A)" : "帳號名稱（例如 Account A）" }
    var signIn: String { en ? "Sign In" : "登入" }
    var cancel: String { en ? "Cancel" : "取消" }
    var remove: String { en ? "Remove" : "移除" }
    var save: String { en ? "Save" : "儲存" }
    var tsPlaceholder: String { en ? "Full ts.net hostname" : "電腦的完整 ts.net 名稱" }
    var botSourceFootnote: String {
        en
            ? "Source: OpenMausBot local logs · API price estimate. Hover a bot for breakdown."
            : "來源：OpenMausBot 本機紀錄 · 金額為 API 單價估算，游標移至 Bot 可看分項。"
    }
    var noBotRecords: String {
        en ? "No Gemini, Codex, or Grok records in this period" : "此期間沒有 Gemini、Codex 或 Grok 紀錄"
    }

    func updatedAt(_ time: String) -> String {
        en ? "Updated \(time) · \(clickForDetails)" : "更新於 \(time) · \(clickForDetails)"
    }

    func accountCount(_ n: Int) -> String {
        en ? "\(n) \(n == 1 ? "account" : "accounts")" : "\(n) 個帳號"
    }

    func lowCount(_ n: Int) -> String {
        en ? "\(n) low" : "\(n) 項偏低"
    }

    func periodShort(_ p: TokenUsagePeriod) -> String {
        guard en else { return p.shortLabel }
        switch p {
        case .today: return "Today"
        case .last7Days: return "7d"
        case .last15Days: return "15d"
        case .last30Days: return "30d"
        }
    }

    func periodFull(_ p: TokenUsagePeriod) -> String {
        guard en else { return p.fullLabel }
        switch p {
        case .today: return "Today"
        case .last7Days: return "Last 7 Days"
        case .last15Days: return "Last 15 Days"
        case .last30Days: return "Last 30 Days"
        }
    }

    func botUsageHeader(_ p: TokenUsagePeriod) -> String {
        en ? "\(periodFull(p)) Usage by Bot" : "\(periodFull(p))各 Bot 用量"
    }
}

@MainActor
@Observable
final class QuotaViewModel {
    var accounts: [AccountProfile] = []
    var states: [String: AccountLoadState] = [:]
    var isRefreshing: Bool = false
    var lastUpdated: Date?
    var codex: CodexQuota?
    var grok: GrokQuota?
    var tokenUsage: TokenUsageSnapshot?
    var bannerMessage: String?
    var activeBots: [MausActivity.Bot]?
    var remoteBots: [MausActivity.Bot]?
    var checkingRemote = false
    var pinned: String = UserDefaults.standard.string(forKey: "pinnedQuota") ?? "minimum"
    var alertsEnabled = UserDefaults.standard.bool(forKey: "quotaAlertsEnabled")
    var compactMenuBar: Bool = UserDefaults.standard.object(forKey: "compactMenuBar") as? Bool ?? true
    var languageRaw: String = UserDefaults.standard.string(forKey: "appLanguage") ?? AppLanguage.auto.rawValue

    private let alerts = QuotaAlerts()
    private let accountLinks: [String: MausActivity.AccountLink]

    var language: AppLanguage {
        AppLanguage(rawValue: languageRaw) ?? .auto
    }

    var strings: Strings {
        Strings(en: language.isEnglish)
    }

    func setLanguage(_ lang: AppLanguage) {
        languageRaw = lang.rawValue
        UserDefaults.standard.set(lang.rawValue, forKey: "appLanguage")
    }

    func toggleCompactMenuBar() {
        compactMenuBar.toggle()
        UserDefaults.standard.set(compactMenuBar, forKey: "compactMenuBar")
    }

    func botLink(for account: AccountProfile) -> MausActivity.AccountLink? {
        account.email.flatMap { accountLinks[$0.lowercased()] }
    }

    func displayName(for account: AccountProfile) -> String {
        fixedName(for: account) ?? account.name
    }

    private func fixedName(for account: AccountProfile) -> String? {
        if let name = botLink(for: account)?.name { return name }
        if let slot = account.hankAccount { return "Gemini \(slot.rawValue.uppercased())" }

        // Keep known cards in place while the first account check is running.
        guard account.email == nil else { return nil }
        return accountLinks.values.first(where: { $0.profileID == account.id })?.name
    }

    /// Account ID of the Gemini Pro account with the highest remaining headroom (when >= 2 Pro accounts exist).
    var bestGeminiAccountID: String? {
        let proAccounts: [(id: String, fiveHour: Int, weekly: Int)] = visibleAccounts.compactMap { account in
            guard let report = usage(for: account.id),
                  let fiveHour = report.gemini5h?.remainingPercent,
                  let weekly = report.geminiWeekly?.remainingPercent else { return nil }
            return (account.id, fiveHour, weekly)
        }
        guard proAccounts.count >= 2 else { return nil }
        return proAccounts.max { lhs, rhs in
            if lhs.fiveHour != rhs.fiveHour { return lhs.fiveHour < rhs.fiveHour }
            return lhs.weekly < rhs.weekly
        }?.id
    }

    private var timerTask: Task<Void, Never>?

    init() {
        let links = UserDefaults.standard.string(forKey: "mausQuotaAccountLinks") ?? "{}"
        accountLinks = (try? JSONDecoder().decode([String: MausActivity.AccountLink].self, from: Data(links.utf8))) ?? [:]
        do {
            try AccountStore.linkExistingHankAccounts()
        } catch {
            bannerMessage = "無法連結 Hank 帳號：\(error.localizedDescription)"
        }
        reloadAccountsFromDisk()
        startAutoRefresh()
        refreshAll()
    }

    var menuBarLabelText: String {
        if compactMenuBar {
            return compactMenuBarText
        }
        if pinned == "codex" {
            return "Codex " + menuSummary(codex?.fiveHour?.remainingPercent, codex?.weekly?.remainingPercent)
        }
        if pinned == "grok" {
            if let fiveHour = grok?.fiveHour?.remainingPercent {
                return "Grok " + menuSummary(fiveHour, grok?.weekly?.remainingPercent)
            }
            let wk = strings.en ? "W" : "週"
            return "Grok \(wk) \(grok?.weekly.map { "\($0.remainingPercent)%" } ?? "—")"
        }

        if let account = visibleAccounts.first(where: { "account:\($0.id)" == pinned }) {
            let report = usage(for: account.id)
            return "\(displayName(for: account)) " + menuSummary(report?.gemini5h?.remainingPercent, report?.headlinePercent)
        }

        let reports = visibleAccounts.compactMap { usage(for: $0.id) }
        return menuSummary(
            reports.compactMap { $0.gemini5h?.remainingPercent }.min(),
            reports.compactMap(\.headlinePercent).min()
        )
    }

    private var compactMenuBarText: String {
        if pinned == "codex" {
            let pct = codex?.fiveHour?.remainingPercent ?? codex?.weekly?.remainingPercent
            return "C " + (pct.map { "\($0)%" } ?? "—")
        }
        if pinned == "grok" {
            let pct = grok?.fiveHour?.remainingPercent ?? grok?.weekly?.remainingPercent
            return "G " + (pct.map { "\($0)%" } ?? "—")
        }
        if let account = visibleAccounts.first(where: { "account:\($0.id)" == pinned }) {
            let report = usage(for: account.id)
            let pct = report?.gemini5h?.remainingPercent ?? report?.headlinePercent
            return pct.map { "\($0)%" } ?? "—"
        }
        let reports = visibleAccounts.compactMap { usage(for: $0.id) }
        let pct = reports.compactMap { $0.gemini5h?.remainingPercent }.min()
            ?? reports.compactMap(\.headlinePercent).min()
        return pct.map { "\($0)%" } ?? "—"
    }

    private func menuSummary(_ fiveHour: Int?, _ weekly: Int?) -> String {
        let wk = strings.en ? "W" : "週"
        return "5h \(fiveHour.map { "\($0)%" } ?? "—")  \(wk) \(weekly.map { "\($0)%" } ?? "—")"
    }

    func pin(_ id: String) {
        pinned = id
        UserDefaults.standard.set(id, forKey: "pinnedQuota")
    }

    func usage(for id: String) -> UsageReport? {
        if case .loaded(let report) = states[id] { return report }
        return nil
    }

    func toggleAlerts() async {
        if alertsEnabled {
            alertsEnabled = false
        } else {
            alertsEnabled = await alerts.enable()
            if !alertsEnabled {
                bannerMessage = strings.en
                    ? "Enable notifications for AgyQuotaBar in System Settings → Notifications."
                    : "請到系統設定 → 通知，允許 AgyQuotaBar 發送通知。"
            }
        }
        UserDefaults.standard.set(alertsEnabled, forKey: "quotaAlertsEnabled")
    }

    var visibleAccounts: [AccountProfile] {
        let order = ["Gemini A", "Gemini B", "Gemini C"]
        return accounts.filter { account in
            if case .duplicate = states[account.id] { return false }
            return true
        }.sorted { first, second in
            let firstPosition = order.firstIndex(of: fixedName(for: first) ?? "") ?? order.count
            let secondPosition = order.firstIndex(of: fixedName(for: second) ?? "") ?? order.count
            return firstPosition < secondPosition
        }
    }

    func reloadAccountsFromDisk() {
        let previousEmails = Dictionary(uniqueKeysWithValues: accounts.compactMap { account in
            account.email.map { (account.id, $0) }
        })
        let saved = AccountStore.loadAccounts()
        let linked = saved.filter { $0.hankAccount?.isAvailable == true }
        let independent = saved.filter { $0.hankAccount == nil }
        accounts = (linked + independent).map { account in
            var updated = account
            updated.email = previousEmails[account.id] ?? account.email
            return updated
        }
    }

    func startAutoRefresh() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard !Task.isCancelled else { break }
                self?.refreshAll()
            }
        }
    }

    func refreshIfStale(now: Date = Date()) {
        if let lastUpdated, now.timeIntervalSince(lastUpdated) < 60 { return }
        refreshAll()
    }

    func refreshAll() {
        guard !isRefreshing else { return }
        reloadAccountsFromDisk()

        isRefreshing = true
        let currentAccounts = accounts
        for account in currentAccounts {
            if states[account.id] == nil {
                states[account.id] = .loading
            }
        }

        Task { [weak self] in
            guard let self else { return }
            async let codexQuota = CodexQuota.fetch()
            async let grokQuota = GrokQuota.fetch()
            async let usageSnapshot = TokenUsageStore.load()
            let results = await withTaskGroup(of: (String, QuotaFetchResult).self) { group in
                for account in currentAccounts {
                    group.addTask {
                        let result = await AgyRunner.fetchUsage(account: account)
                        return (account.id, result)
                    }
                }
                var results: [String: QuotaFetchResult] = [:]
                for await (id, result) in group {
                    results[id] = result
                }
                return results
            }
            var firstAccountByEmail: [String: String] = [:]
            var anySucceeded = false
            for account in currentAccounts {
                guard let result = results[account.id] else { continue }
                self.applyResult(id: account.id, result: result)
                guard case .ok(_, let email?) = result else { continue }
                anySucceeded = true
                let key = email.lowercased()
                if let first = firstAccountByEmail[key] {
                    self.states[account.id] = .duplicate(first)
                } else {
                    firstAccountByEmail[key] = account.name
                }
            }
            if anySucceeded, let msg = self.bannerMessage,
               msg.contains("終端機") || msg.localizedCaseInsensitiveContains("terminal") {
                self.bannerMessage = nil
            }
            self.codex = await codexQuota
            self.grok = await grokQuota
            self.tokenUsage = await usageSnapshot
            for account in self.visibleAccounts {
                guard let report = self.usage(for: account.id) else { continue }
                self.alerts.record(account: self.displayName(for: account),
                                   id: "gemini:\(account.email?.lowercased() ?? account.id)",
                                   fiveHour: report.gemini5h, weekly: report.geminiWeekly, enabled: self.alertsEnabled)
            }
            if let codex = self.codex {
                self.alerts.record(account: "Codex Plus", id: "codex:\(codex.email?.lowercased() ?? "local")",
                                   fiveHour: codex.fiveHour, weekly: codex.weekly, enabled: self.alertsEnabled)
            }
            if let grok = self.grok {
                self.alerts.record(account: grok.plan ?? "SuperGrok", id: "grok:\(grok.email?.lowercased() ?? "local")",
                                   fiveHour: grok.fiveHour, weekly: grok.weekly, enabled: self.alertsEnabled)
            }
            self.lastUpdated = Date()
            self.isRefreshing = false
        }
    }

    private func applyResult(id: String, result: QuotaFetchResult) {
        switch result {
        case .ok(let report, let email):
            states[id] = .loaded(report)
            if let email, let idx = accounts.firstIndex(where: { $0.id == id }) {
                accounts[idx].email = email
            }
        case .notSignedIn:
            states[id] = .notSignedIn
        case .cliNotFound:
            states[id] = .error(strings.en ? "agy CLI not found" : "找不到 agy CLI")
        case .error(let msg):
            states[id] = .error(msg)
        }
    }

    func addAndLoginAccount(name: String) {
        do {
            let profile = try AccountStore.addAccount(name: name)
            reloadAccountsFromDisk()
            states[profile.id] = .notSignedIn
            try AgyRunner.launchIsolatedLoginInTerminal(profile: profile)
            bannerMessage = strings.en
                ? "Opened Terminal to sign in \"\(profile.name)\". Click Refresh when done."
                : "已開啟終端機登入「\(profile.name)」，完成後請點重新整理。"
        } catch {
            bannerMessage = strings.en ? "Failed to add: \(error.localizedDescription)" : "新增失敗：\(error.localizedDescription)"
        }
    }

    func relogin(account: AccountProfile) {
        do {
            try AgyRunner.launchIsolatedLoginInTerminal(profile: account)
            bannerMessage = strings.en
                ? "Opened Terminal to sign in \"\(account.name)\". Click Refresh when done."
                : "已開啟終端機登入「\(account.name)」，完成後請點重新整理。"
        } catch {
            bannerMessage = strings.en ? "Failed to open login: \(error.localizedDescription)" : "開啟登入失敗：\(error.localizedDescription)"
        }
    }

    func remove(account: AccountProfile) {
        do {
            try AccountStore.removeAccount(id: account.id)
            states.removeValue(forKey: account.id)
            if pinned == "account:\(account.id)" { pin("minimum") }
            reloadAccountsFromDisk()
            bannerMessage = nil
        } catch {
            bannerMessage = strings.en ? "Failed to remove: \(error.localizedDescription)" : "移除失敗：\(error.localizedDescription)"
        }
    }
}

struct QuotaPopoverView: View {
    @Bindable var vm: QuotaViewModel
    @State private var showingAddForm = false
    @State private var newAccountName = ""
    @State private var accountListHeight: CGFloat = 390
    @State private var expandedAccounts: Set<String> = []
    @State private var showingCodex = false
    @State private var showingGrok = false
    @State private var showingTokenDetails = false
    @State private var showingRemoteSettings = false
    @State private var remoteHostDraft = ""
    @AppStorage("mausRemoteHost") private var remoteHost = ""
    @AppStorage("usagePeriod") private var usagePeriodRaw = "7d"

    private var s: Strings { vm.strings }

    private var codexGrokLowCount: Int {
        var count = 0
        if let p = vm.codex?.fiveHour?.remainingPercent, p <= 30 { count += 1 }
        if let p = vm.codex?.weekly?.remainingPercent, p <= 30 { count += 1 }
        if let p = vm.grok?.weekly?.remainingPercent, p <= 30 { count += 1 }
        return count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerView

            if let banner = vm.bannerMessage {
                HStack(spacing: 8) {
                    Text(banner)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        vm.bannerMessage = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            }

            if showingAddForm {
                addAccountForm
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    VStack(alignment: .leading, spacing: 6) {
                        sectionHeading(
                            "Gemini AI Pro",
                            dotColor: .teal,
                            badgeText: s.accountCount(vm.visibleAccounts.count),
                            badgeColor: .teal
                        )
                        if vm.accounts.isEmpty {
                            emptyStateView
                        } else {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(vm.visibleAccounts.enumerated()), id: \.element.id) { index, account in
                                    if index > 0 {
                                        Divider().padding(.horizontal, 11)
                                    }
                                    accountRow(account)
                                }
                            }
                            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Color.primary.opacity(0.09))
                                    .allowsHitTesting(false)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        sectionHeading(
                            "Codex & Grok",
                            dotColor: .accentColor,
                            note: codexGrokLowCount > 0 ? s.lowCount(codexGrokLowCount) : nil
                        )
                        codexRow
                        grokRow
                    }

                    tokenUsageSection
                }
                .background(HideScrollIndicatorsView())
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                    if height > 0 { accountListHeight = min(ceil(height), 620) }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: accountListHeight)

            Divider()
            footerView
        }
        .padding(14)
        .frame(width: 420)
        .onAppear { vm.refreshIfStale() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            vm.refreshIfStale()
        }
        .task(id: remoteHost) {
            let remoteURL = MausActivity.tailnetStatusURL(host: remoteHost)
            vm.remoteBots = nil
            vm.checkingRemote = remoteURL != nil
            while !Task.isCancelled {
                async let local = MausActivity.fetch()
                if let remoteURL {
                    let remote = await MausActivity.fetch(from: remoteURL)
                    guard !Task.isCancelled else { return }
                    vm.remoteBots = remote
                    vm.checkingRemote = false
                }
                let localBots = await local
                guard !Task.isCancelled else { return }
                vm.activeBots = localBots
                do { try await Task.sleep(for: .seconds(10)) } catch { break }
            }
        }
    }

    private var headerView: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 7) {
                    Text(s.title)
                        .font(.system(size: 15, weight: .bold))
                    remoteStatusPill
                }
                if let last = vm.lastUpdated {
                    Text(s.updatedAt(Self.timeFormatter.string(from: last)))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text(s.autoRefreshHint)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                vm.refreshAll()
            } label: {
                Group {
                    if vm.isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                    }
                }
                .frame(width: 28, height: 28)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.primary.opacity(0.09))
                }
            }
            .buttonStyle(.plain)
            .help(s.refreshHelp)
            .disabled(vm.isRefreshing)
        }
    }

    @ViewBuilder
    private var remoteStatusPill: some View {
        if let remoteURL = MausActivity.tailnetStatusURL(host: remoteHost),
           let name = remoteURL.host?.split(separator: ".").first {
            let dotColor: Color = vm.checkingRemote ? .orange : (vm.remoteBots != nil ? .green : .secondary)
            let statusText: String = {
                if vm.checkingRemote { return "\(name) \(s.hostConnecting)" }
                if let bots = vm.remoteBots {
                    return bots.isEmpty ? "\(name) \(s.hostConnected)" : "\(name) · \(bots.count) bots"
                }
                return "\(name) \(s.hostOffline)"
            }()
            HStack(spacing: 4) {
                Circle().fill(dotColor).frame(width: 6, height: 6)
                Text(statusText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }
    }

    private func sectionHeading(
        _ title: String,
        dotColor: Color? = nil,
        note: String? = nil,
        badgeText: String? = nil,
        badgeColor: Color = .secondary
    ) -> some View {
        HStack(spacing: 6) {
            if let dotColor {
                Circle().fill(dotColor).frame(width: 7, height: 7)
            }
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if let badgeText {
                PlanBadge(text: badgeText, color: badgeColor)
            } else if let note {
                Text(note)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 2)
    }

    private func accountRow(_ account: AccountProfile) -> some View {
        let state = vm.states[account.id] ?? .idle
        let report: UsageReport?
        if case .loaded(let value) = state { report = value } else { report = nil }
        let expanded = expandedAccounts.contains(account.id)
        let isFreeTier = (report != nil && report?.gemini5h == nil)
        let isBest = (vm.bestGeminiAccountID == account.id)

        var badges: [(String, Color)] = []
        if isFreeTier {
            badges.append((s.freeBadge, .orange))
        } else {
            badges.append(("Gemini Pro", .teal))
        }
        if isBest {
            badges.append((s.bestBadge, .green))
        }

        return QuotaAccountRow(
            name: vm.displayName(for: account),
            subtitle: account.email,
            badges: badges,
            fiveHour: report?.gemini5h,
            weekly: report?.geminiWeekly,
            expanded: expanded,
            accentColor: nil,
            grouped: true,
            strings: s
        ) {
            if expanded { expandedAccounts.remove(account.id) } else { expandedAccounts.insert(account.id) }
        } details: {
            AccountDetails(
                account: account,
                isRefreshing: vm.isRefreshing,
                state: state,
                strings: s,
                onLogin: { vm.relogin(account: account) },
                onRemove: { vm.remove(account: account) }
            )
            AccountTokenUsageView(snapshot: vm.tokenUsage, instanceIDs: vm.botLink(for: account)?.instanceIDs, strings: s)
            AccountBotUsage(bots: vm.activeBots, instanceIDs: vm.botLink(for: account)?.instanceIDs, strings: s)
        }
    }

    private var codexRow: some View {
        QuotaAccountRow(
            name: "Codex",
            subtitle: vm.codex?.email ?? "OpenAI Codex",
            badges: [("Codex Plus", .accentColor)],
            fiveHour: vm.codex?.fiveHour,
            weekly: vm.codex?.weekly,
            expanded: showingCodex,
            accentColor: .accentColor,
            grouped: false,
            strings: s
        ) {
            showingCodex.toggle()
        } details: {
            if let quota = vm.codex {
                ResetTimesView(fiveHour: quota.fiveHour, weekly: quota.weekly, strings: s)
            } else {
                Text(vm.isRefreshing ? s.loading : s.codexUnavailable)
                    .font(.caption).foregroundStyle(.secondary)
            }
            AccountTokenUsageView(snapshot: vm.tokenUsage, instanceIDs: ["codex"], strings: s)
            AccountBotUsage(bots: vm.activeBots, instanceIDs: ["codex"], strings: s)
        }
    }

    private var grokRow: some View {
        let planLabel = vm.grok?.plan ?? "SuperGrok"
        return QuotaAccountRow(
            name: "Grok",
            subtitle: vm.grok?.email ?? "xAI Grok",
            badges: [(planLabel, .orange)],
            fiveHour: vm.grok?.fiveHour,
            weekly: vm.grok?.weekly,
            expanded: showingGrok,
            accentColor: .orange,
            grouped: false,
            hideMissingFiveHour: true,
            strings: s
        ) {
            showingGrok.toggle()
        } details: {
            if let quota = vm.grok {
                ResetTimesView(fiveHour: quota.fiveHour, weekly: quota.weekly, strings: s)
            } else {
                Text(vm.isRefreshing ? s.loading : s.grokUnavailable)
                    .font(.caption).foregroundStyle(.secondary)
            }
            AccountTokenUsageView(snapshot: vm.tokenUsage, instanceIDs: ["grok"], strings: s)
            AccountBotUsage(bots: vm.activeBots, instanceIDs: ["grok"], strings: s)
        }
    }

    @ViewBuilder
    private var tokenUsageSection: some View {
        let selectedPeriod = TokenUsagePeriod(rawValue: usagePeriodRaw) ?? .last7Days
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(s.tokenUsage)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("", selection: $usagePeriodRaw) {
                    ForEach(TokenUsagePeriod.allCases, id: \.rawValue) { period in
                        Text(s.periodShort(period)).tag(period.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .controlSize(.mini)
                .labelsHidden()
                .frame(width: 196)
            }
            .padding(.horizontal, 2)

            TokenUsageSummaryCard(
                summary: vm.tokenUsage?.summary(for: selectedPeriod),
                period: selectedPeriod,
                expanded: showingTokenDetails,
                strings: s
            ) {
                showingTokenDetails.toggle()
            }
        }
    }

    private var addAccountForm: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.addHint)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                TextField(s.addPlaceholder, text: $newAccountName)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .onSubmit { submitAdd() }
                Button(s.signIn) { submitAdd() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button(s.cancel) {
                    showingAddForm = false
                    newAccountName = ""
                }
                .controlSize(.small)
            }
        }
        .padding(8)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
    }

    private var emptyStateView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.emptyTitle)
                .font(.subheadline)
            Text(s.emptyBody)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }

    private var footerView: some View {
        HStack {
            Button {
                showingAddForm.toggle()
            } label: {
                Label(s.addAccount, systemImage: "plus")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Menu {
                Menu(s.menuBarDisplay) {
                    pinOption(s.geminiMinimum, id: "minimum")
                    ForEach(vm.visibleAccounts) { account in
                        pinOption(vm.displayName(for: account), id: "account:\(account.id)")
                    }
                    pinOption("Codex Plus", id: "codex")
                    pinOption(vm.grok?.plan ?? "SuperGrok", id: "grok")
                    Divider()
                    Button {
                        vm.toggleCompactMenuBar()
                    } label: {
                        if vm.compactMenuBar {
                            Label(s.compactMenuBar, systemImage: "checkmark")
                        } else {
                            Text(s.compactMenuBar)
                        }
                    }
                }
                Menu(s.languageMenu) {
                    langOption(s.langAuto, lang: .auto)
                    langOption("繁體中文", lang: .zh)
                    langOption("English", lang: .en)
                }
                Button(vm.alertsEnabled ? s.disableAlerts : s.enableAlerts) {
                    Task { await vm.toggleAlerts() }
                }
                Button(s.tailscaleHost) {
                    remoteHostDraft = remoteHost
                    showingRemoteSettings = true
                }
            } label: {
                Image(systemName: "gearshape").accessibilityLabel(s.settings)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .popover(isPresented: $showingRemoteSettings) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tailscale Host").font(.headline)
                    TextField(s.tsPlaceholder, text: $remoteHostDraft)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Button(s.remove) {
                            remoteHost = ""
                            showingRemoteSettings = false
                        }
                        Spacer()
                        Button(s.save) {
                            remoteHost = remoteHostDraft.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                            showingRemoteSettings = false
                        }
                        .disabled(MausActivity.tailnetStatusURL(host: remoteHostDraft) == nil)
                    }
                }
                .padding(12)
                .frame(width: 265)
            }

            Button(s.quit) {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func pinOption(_ title: String, id: String) -> some View {
        Button {
            vm.pin(id)
        } label: {
            if vm.pinned == id { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    private func langOption(_ title: String, lang: AppLanguage) -> some View {
        Button {
            vm.setLanguage(lang)
        } label: {
            if vm.language == lang { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    private func submitAdd() {
        let name = newAccountName
        newAccountName = ""
        showingAddForm = false
        vm.addAndLoginAccount(name: name)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

private struct PlanBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 9.2, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
            .lineLimit(1)
            .fixedSize()
    }
}

private struct HideScrollIndicatorsView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { hide(from: view) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { hide(from: nsView) }
    }

    private func hide(from view: NSView) {
        var current: NSView? = view
        while let parent = current?.superview {
            if let scrollView = parent as? NSScrollView {
                scrollView.hasVerticalScroller = false
                scrollView.hasHorizontalScroller = false
                scrollView.scrollerStyle = .overlay
                scrollView.autohidesScrollers = true
                break
            }
            current = parent
        }
    }
}

private struct QuotaAccountRow<Details: View>: View {
    let name: String
    let subtitle: String?
    let badges: [(String, Color)]
    let fiveHour: QuotaBucket?
    let weekly: QuotaBucket?
    let expanded: Bool
    let accentColor: Color?
    let grouped: Bool
    var hideMissingFiveHour: Bool = false
    let strings: Strings
    let toggle: () -> Void
    @ViewBuilder var details: () -> Details

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 4) {
                            Text(name)
                                .font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(1)
                            ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                                PlanBadge(text: badge.0, color: badge.1)
                            }
                        }
                        if let subtitle {
                            Text(subtitle)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(subtitle)
                        }
                    }
                    .frame(width: 146, alignment: .leading)

                    if !(hideMissingFiveHour && fiveHour == nil) {
                        QuotaMetric(label: "5h", bucket: fiveHour, strings: strings)
                    }
                    QuotaMetric(label: strings.weekly, bucket: weekly, strings: strings)

                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 10)
                }
                .padding(.vertical, 9)
                .padding(.horizontal, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                Divider().padding(.horizontal, grouped ? 11 : 0)
                VStack(alignment: .leading, spacing: 6, content: details)
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        if grouped {
            content
        } else {
            content
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .leading) {
                    if let accentColor {
                        UnevenRoundedRectangle(
                            topLeadingRadius: 12,
                            bottomLeadingRadius: 12,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 0
                        )
                        .fill(accentColor)
                        .frame(width: 3)
                        .allowsHitTesting(false)
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.primary.opacity(0.09))
                        .allowsHitTesting(false)
                }
        }
    }
}

private struct AccountDetails: View {
    let account: AccountProfile
    let isRefreshing: Bool
    let state: AccountLoadState
    let strings: Strings
    let onLogin: () -> Void
    let onRemove: () -> Void

    var body: some View {
        switch state {
        case .loaded(let report):
            ResetTimesView(fiveHour: report.gemini5h, weekly: report.geminiWeekly, strings: strings)
            if report.claude5h != nil || report.claudeWeekly != nil || !report.separatePools.isEmpty {
                DisclosureGroup(strings.otherModels) {
                    if report.claude5h != nil || report.claudeWeekly != nil {
                        pool("Claude / GPT", fiveHour: report.claude5h, weekly: report.claudeWeekly)
                    }
                    ForEach(report.separatePools) { entry in
                        pool(entry.name, fiveHour: entry.fiveHour, weekly: entry.weekly)
                    }
                }
                .font(.caption)
            }
        case .notSignedIn:
            Text(strings.notSignedIn).font(.caption).foregroundStyle(.secondary)
        case .error(let message):
            Text(message).font(.caption).foregroundStyle(.red)
        case .loading, .idle:
            Text(strings.loading).font(.caption).foregroundStyle(.secondary)
        case .duplicate:
            EmptyView()
        }

        HStack {
            if account.hankAccount == nil {
                Button(strings.relogin, action: onLogin)
            }
            Spacer()
            Button(strings.removeAccount, role: .destructive, action: onRemove)
                .disabled(isRefreshing)
        }
        .controlSize(.small)
    }

    private func pool(_ name: String, fiveHour: QuotaBucket?, weekly: QuotaBucket?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.caption)
            HStack(spacing: 12) {
                QuotaMetric(label: "5h", bucket: fiveHour, strings: strings)
                QuotaMetric(label: strings.weekly, bucket: weekly, strings: strings)
            }
        }
        .padding(.top, 5)
    }
}

private struct TokenUsageSummaryCard: View {
    let summary: TokenUsagePeriodSummary?
    let period: TokenUsagePeriod
    let expanded: Bool
    let strings: Strings
    let toggle: () -> Void

    private static let geminiColor = Color.teal
    private static let codexColor = Color.accentColor
    private static let grokColor = Color.orange

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                VStack(alignment: .leading, spacing: 9) {
                    if let summary {
                        HStack(alignment: .center, spacing: 10) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(summary.combined.formattedTokens)
                                    .font(.system(size: 18, weight: .bold).monospacedDigit())
                                Text("tokens")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1.5) {
                                Text(summary.combined.formattedCost)
                                    .font(.subheadline.monospacedDigit().weight(.bold))
                                if let cachePct = summary.combined.cachePercent {
                                    Text("\(strings.cacheWord) \(cachePct)% · \(strings.apiEst)")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text(strings.apiEquivEst)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 10)
                        }

                        stackedRatioBar(
                            geminiTokens: summary.gemini.totalTokens,
                            codexTokens: summary.codex.totalTokens,
                            grokTokens: summary.grok.totalTokens,
                            height: 6
                        )

                        HStack(spacing: 7) {
                            providerColumn(title: "Gemini", totals: summary.gemini, color: Self.geminiColor)
                            providerColumn(title: "Codex", totals: summary.codex, color: Self.codexColor)
                            providerColumn(title: "Grok", totals: summary.grok, color: Self.grokColor)
                        }
                    } else {
                        HStack {
                            Text(strings.noTokenRecords)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded, let summary {
                Divider().padding(.horizontal, 11)
                VStack(alignment: .leading, spacing: 6) {
                    Text(strings.botUsageHeader(period))
                        .font(.caption.weight(.semibold))
                    if summary.byBot.isEmpty {
                        Text(strings.noBotRecords)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        let maxTokens = max(1, summary.byBot.first?.combined.totalTokens ?? 1)
                        ForEach(summary.byBot.prefix(5)) { bot in
                            HStack(spacing: 8) {
                                Text(bot.botName)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(1)
                                    .frame(width: 72, alignment: .leading)

                                botRatioBar(bot: bot, maxTokens: maxTokens)

                                Text("\(bot.combined.formattedTokens) · \(shortCost(bot.combined))")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 110, alignment: .trailing)
                            }
                            .help(botTooltip(bot))
                        }
                    }
                    Text(strings.botSourceFootnote)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .padding(.top, 1)
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.primary.opacity(0.09))
                .allowsHitTesting(false)
        }
    }

    private func stackedRatioBar(geminiTokens: Int, codexTokens: Int, grokTokens: Int, height: CGFloat) -> some View {
        let segments: [(Int, Color)] = [
            (geminiTokens, Self.geminiColor),
            (codexTokens, Self.codexColor),
            (grokTokens, Self.grokColor)
        ].filter { $0.0 > 0 }
        let total = segments.reduce(0) { $0 + $1.0 }
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                if total > 0 {
                    let gap: CGFloat = segments.count > 1 ? 1.5 : 0
                    let usable = max(0, geo.size.width - gap * CGFloat(max(0, segments.count - 1)))
                    HStack(spacing: gap) {
                        ForEach(Array(segments.enumerated()), id: \.offset) { _, seg in
                            Rectangle()
                                .fill(seg.1)
                                .frame(width: max(2, usable * CGFloat(seg.0) / CGFloat(total)))
                        }
                    }
                    .clipShape(Capsule())
                }
            }
        }
        .frame(height: height)
    }

    private func botRatioBar(bot: BotTokenUsage, maxTokens: Int) -> some View {
        let fraction = CGFloat(bot.combined.totalTokens) / CGFloat(maxTokens)
        let botTotal = max(1, bot.combined.totalTokens)
        let gShare = CGFloat(bot.gemini.totalTokens) / CGFloat(botTotal)
        let cShare = CGFloat(bot.codex.totalTokens) / CGFloat(botTotal)
        let kShare = CGFloat(bot.grok.totalTokens) / CGFloat(botTotal)
        return GeometryReader { geo in
            let activeWidth = max(4, geo.size.width * fraction)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.07))
                HStack(spacing: 0) {
                    if gShare > 0 {
                        Rectangle().fill(Self.geminiColor).frame(width: activeWidth * gShare)
                    }
                    if cShare > 0 {
                        Rectangle().fill(Self.codexColor).frame(width: activeWidth * cShare)
                    }
                    if kShare > 0 {
                        Rectangle().fill(Self.grokColor).frame(width: activeWidth * kShare)
                    }
                }
                .frame(width: activeWidth)
                .clipShape(Capsule())
            }
        }
        .frame(height: 5)
    }

    private func providerColumn(title: String, totals: TokenUsageTotals, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(totals.formattedTokens)
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .lineLimit(1)
            if let cachePct = totals.cachePercent {
                Text("\(totals.formattedCost) · \(strings.cacheWord) \(cachePct)%")
                    .font(.system(size: 9.2).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text(totals.formattedCost)
                    .font(.system(size: 9.2).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
    }

    private func shortCost(_ totals: TokenUsageTotals) -> String {
        guard totals.hasCostEstimate else { return totals.totalTokens > 0 ? "—" : "$0" }
        return String(format: "$%.1f", totals.costUSD)
    }

    private func botTooltip(_ bot: BotTokenUsage) -> String {
        var parts: [String] = []
        if bot.gemini.totalTokens > 0 {
            parts.append("Gemini \(bot.gemini.formattedTokens) (\(bot.gemini.formattedCost))")
        }
        if bot.codex.totalTokens > 0 {
            parts.append("Codex \(bot.codex.formattedTokens) (\(bot.codex.formattedCost))")
        }
        if bot.grok.totalTokens > 0 {
            parts.append("Grok \(bot.grok.formattedTokens) (\(bot.grok.formattedCost))")
        }
        return "\(bot.botName)：" + parts.joined(separator: " · ")
    }
}

private struct AccountTokenUsageView: View {
    let snapshot: TokenUsageSnapshot?
    let instanceIDs: Set<String>?
    let strings: Strings

    var body: some View {
        if let snapshot, let instanceIDs, !instanceIDs.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text(strings.tokenUsageAPI).font(.caption.weight(.semibold))
                ForEach(TokenUsagePeriod.allCases, id: \.rawValue) { period in
                    usageLine(
                        label: strings.periodFull(period),
                        totals: snapshot.summary(for: period).totals(for: instanceIDs) ?? TokenUsageTotals()
                    )
                }
            }
            .font(.caption)
        }
    }

    private func usageLine(label: String, totals: TokenUsageTotals) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            if totals.totalTokens == 0 {
                Text("0").foregroundStyle(.secondary)
            } else {
                Text("\(totals.formattedTokens) · \(totals.formattedCost)")
                    .monospacedDigit()
            }
        }
    }
}

private struct AccountBotUsage: View {
    let bots: [MausActivity.Bot]?
    let instanceIDs: Set<String>?
    let strings: Strings

    var body: some View {
        Divider()
        VStack(alignment: .leading, spacing: 5) {
            Text(strings.botsUsing).font(.caption.weight(.semibold))
            if let instanceIDs, let bots {
                let matching = bots.filter { !$0.models(using: instanceIDs).isEmpty }
                if matching.isEmpty {
                    Text(strings.noBotsUsing).foregroundStyle(.secondary)
                }
                ForEach(matching) { bot in
                    HStack(alignment: .top) {
                        Text(bot.name).fontWeight(.medium)
                        Spacer(minLength: 8)
                        let names = bot.models(using: instanceIDs).compactMap(\.model).sorted()
                        Text(names.isEmpty ? strings.noModelInfo : names.joined(separator: strings.en ? ", " : "、"))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
            } else {
                Text(instanceIDs == nil ? strings.unlinkedAccount : strings.botStatusUnavailable)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
    }
}

private struct ResetTimesView: View {
    let fiveHour: QuotaBucket?
    let weekly: QuotaBucket?
    let strings: Strings

    var body: some View {
        Text(strings.resetTimes).font(.caption.weight(.semibold))
        HStack {
            Text("5h \(format(fiveHour))")
            Spacer()
            Text("\(strings.weekly) \(format(weekly))")
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }

    private func format(_ bucket: QuotaBucket?) -> String {
        guard let date = bucket?.resetDate else { return "—" }
        return date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
    }
}

private struct QuotaMetric: View {
    let label: String
    let bucket: QuotaBucket?
    let strings: Strings

    var body: some View {
        VStack(alignment: .leading, spacing: 2.5) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(label).font(.system(size: 10.5)).foregroundStyle(.secondary)
                Spacer(minLength: 3)
                Text(bucket.map { "\($0.remainingPercent)%" } ?? "—")
                    .font(.system(size: 12.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(valueColor)
            }
            GeometryReader { geometry in
                Capsule().fill(Color.primary.opacity(0.09))
                if let bucket {
                    Capsule().fill(barColor(bucket.remainingPercent))
                        .frame(width: geometry.size.width * CGFloat(bucket.remainingPercent) / 100)
                }
            }
            .frame(height: 4.5)
            Text(countdown)
                .font(.system(size: 9.5).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var valueColor: Color {
        guard let percent = bucket?.remainingPercent else { return .secondary }
        if percent <= 15 { return .red }
        if percent <= 30 { return .orange }
        return .primary
    }

    private var countdown: String {
        guard let remaining = bucket?.resetDate?.timeIntervalSinceNow else { return "—" }
        guard remaining > 0 else { return strings.resettingSoon }
        let minutes = max(1, Int(remaining / 60))
        if strings.en {
            if minutes >= 1440 { return "\(minutes / 1440)d \(minutes % 1440 / 60)h" }
            if minutes >= 60 { return "\(minutes / 60)h \(minutes % 60)m" }
            return "\(minutes)m"
        }
        if minutes >= 1440 { return "\(minutes / 1440)天 \(minutes % 1440 / 60)小時" }
        if minutes >= 60 { return "\(minutes / 60)小時 \(minutes % 60)分" }
        return "\(minutes)分"
    }

    private func barColor(_ percent: Int) -> Color {
        if percent <= 15 { return .red }
        if percent <= 40 { return .orange }
        return .green
    }
}

@main
struct AgyQuotaBarApp: App {
    @State private var vm = QuotaViewModel()

    var body: some Scene {
        MenuBarExtra {
            QuotaPopoverView(vm: vm)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "gauge.with.dots.needle.67percent")
                Text(vm.menuBarLabelText)
                    .monospacedDigit()
                    .help(vm.strings.en ? "5h & weekly quota remaining" : "5h 與每週剩餘額度")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
