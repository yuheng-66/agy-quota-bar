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
    var devActivity: DevActivitySummary?
    var dailyFocus: DailyFocusState = DailyFocusStore.load()
    var bannerMessage: String?
    var activeBots: [MausActivity.Bot]?
    var remoteBots: [MausActivity.Bot]?
    var checkingRemote = false
    var pinned: String = UserDefaults.standard.string(forKey: "pinnedQuota") ?? "minimum"
    var alertsEnabled = UserDefaults.standard.bool(forKey: "quotaAlertsEnabled")

    private let alerts = QuotaAlerts()
    private let accountLinks: [String: MausActivity.AccountLink]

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
        if pinned == "codex" {
            return "Codex " + menuSummary(codex?.fiveHour?.remainingPercent, codex?.weekly?.remainingPercent)
        }
        if pinned == "grok" {
            if let fiveHour = grok?.fiveHour?.remainingPercent {
                return "Grok " + menuSummary(fiveHour, grok?.weekly?.remainingPercent)
            }
            return "Grok 週 \(grok?.weekly.map { "\($0.remainingPercent)%" } ?? "—")"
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

    private func menuSummary(_ fiveHour: Int?, _ weekly: Int?) -> String {
        "5h \(fiveHour.map { "\($0)%" } ?? "—")  週 \(weekly.map { "\($0)%" } ?? "—")"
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
                bannerMessage = "請到系統設定 → 通知，允許 AgyQuotaBar 發送通知。"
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
            async let activity = DevActivityStore.load()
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
            for account in currentAccounts {
                guard let result = results[account.id] else { continue }
                self.applyResult(id: account.id, result: result)
                guard case .ok(_, let email?) = result else { continue }
                let key = email.lowercased()
                if let first = firstAccountByEmail[key] {
                    self.states[account.id] = .duplicate(first)
                } else {
                    firstAccountByEmail[key] = account.name
                }
            }
            self.codex = await codexQuota
            self.grok = await grokQuota
            self.tokenUsage = await usageSnapshot
            self.devActivity = await activity
            let normalizedFocus = self.dailyFocus.normalized()
            if normalizedFocus != self.dailyFocus {
                self.dailyFocus = normalizedFocus
                DailyFocusStore.save(normalizedFocus)
            }
            for account in self.visibleAccounts {
                guard let report = self.usage(for: account.id) else { continue }
                self.alerts.record(account: self.displayName(for: account),
                                   id: "gemini:\(account.email?.lowercased() ?? account.id)",
                                   fiveHour: report.gemini5h, weekly: report.geminiWeekly, enabled: self.alertsEnabled)
            }
            if let codex = self.codex {
                self.alerts.record(account: "GPT Plus", id: "codex:\(codex.email?.lowercased() ?? "local")",
                                   fiveHour: codex.fiveHour, weekly: codex.weekly, enabled: self.alertsEnabled)
            }
            if let grok = self.grok {
                self.alerts.record(account: grok.plan ?? "Grok", id: "grok:\(grok.email?.lowercased() ?? "local")",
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
            states[id] = .error("找不到 agy CLI")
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
            bannerMessage = "已開啟終端機登入「\(profile.name)」，完成後請點重新整理。"
        } catch {
            bannerMessage = "新增失敗：\(error.localizedDescription)"
        }
    }

    func relogin(account: AccountProfile) {
        do {
            try AgyRunner.launchIsolatedLoginInTerminal(profile: account)
            bannerMessage = "已開啟終端機登入「\(account.name)」，完成後請點重新整理。"
        } catch {
            bannerMessage = "開啟登入失敗：\(error.localizedDescription)"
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
            bannerMessage = "移除失敗：\(error.localizedDescription)"
        }
    }

    func addFocusItem(_ title: String) {
        var next = dailyFocus
        if next.add(title) {
            dailyFocus = next
            DailyFocusStore.save(next)
        }
    }

    func toggleFocusItem(id: String) {
        var next = dailyFocus.normalized()
        next.toggle(id: id)
        dailyFocus = next
        DailyFocusStore.save(next)
    }

    func removeFocusItem(id: String) {
        var next = dailyFocus.normalized()
        next.remove(id: id)
        dailyFocus = next
        DailyFocusStore.save(next)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerView

            if let banner = vm.bannerMessage {
                Text(banner)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
            }

            if showingAddForm {
                addAccountForm
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    DevFocusCard(
                        focus: vm.dailyFocus,
                        activity: vm.devActivity,
                        todayTokens: vm.tokenUsage?.today.combined.formattedTokens,
                        onAdd: { vm.addFocusItem($0) },
                        onToggle: { vm.toggleFocusItem(id: $0) },
                        onRemove: { vm.removeFocusItem(id: $0) }
                    )

                    VStack(alignment: .leading, spacing: 5) {
                        sectionHeading("Gemini", note: "\(vm.visibleAccounts.count) 個帳號")
                        if vm.accounts.isEmpty {
                            emptyStateView
                        } else {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(vm.visibleAccounts.enumerated()), id: \.element.id) { index, account in
                                    if index > 0 {
                                        Divider().padding(.horizontal, 10)
                                    }
                                    accountRow(account)
                                }
                            }
                            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(Color.primary.opacity(0.09))
                                    .allowsHitTesting(false)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        sectionHeading("Codex")
                        codexRow
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        sectionHeading("Grok")
                        grokRow
                    }

                    tokenUsageSection

                    remoteStatusView
                }
                .background(HideScrollIndicatorsView())
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                    if height > 0 { accountListHeight = min(ceil(height), 640) }
                }
            }
            .scrollIndicators(.hidden)
            .frame(height: accountListHeight)

            Divider()
            footerView
        }
        .padding(12)
        .frame(width: 425)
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
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("剩餘額度")
                    .font(.title3.weight(.semibold))
                if let last = vm.lastUpdated {
                    Text("更新於 \(Self.timeFormatter.string(from: last))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                } else {
                    Text("每 5 分鐘自動更新")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                vm.refreshAll()
            } label: {
                if vm.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderless)
            .help("手動重新整理")
            .disabled(vm.isRefreshing)
        }
    }

    private func sectionHeading(_ title: String, note: String? = nil) -> some View {
        HStack {
            Text(title).font(.subheadline.weight(.semibold))
            Spacer()
            if let note { Text(note).font(.caption2).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 2)
    }

    private func accountRow(_ account: AccountProfile) -> some View {
        let state = vm.states[account.id] ?? .idle
        let report: UsageReport?
        if case .loaded(let value) = state { report = value } else { report = nil }
        let expanded = expandedAccounts.contains(account.id)

        return QuotaAccountRow(name: vm.displayName(for: account), subtitle: account.email, fiveHour: report?.gemini5h,
                               weekly: report?.geminiWeekly, expanded: expanded, accentColor: nil, grouped: true) {
            if expanded { expandedAccounts.remove(account.id) } else { expandedAccounts.insert(account.id) }
        } details: {
            AccountDetails(account: account, isRefreshing: vm.isRefreshing, state: state,
                           onLogin: { vm.relogin(account: account) }, onRemove: { vm.remove(account: account) })
            AccountTokenUsageView(snapshot: vm.tokenUsage, instanceIDs: vm.botLink(for: account)?.instanceIDs)
            AccountBotUsage(bots: vm.activeBots, instanceIDs: vm.botLink(for: account)?.instanceIDs)
        }
    }

    private var codexRow: some View {
        QuotaAccountRow(name: "GPT Plus", subtitle: vm.codex?.email ?? "Codex",
                        fiveHour: vm.codex?.fiveHour, weekly: vm.codex?.weekly,
                        expanded: showingCodex, accentColor: .accentColor, grouped: false) {
            showingCodex.toggle()
        } details: {
            if let quota = vm.codex {
                ResetTimesView(fiveHour: quota.fiveHour, weekly: quota.weekly)
            } else {
                Text(vm.isRefreshing ? "查詢中…" : "目前無法讀取 Codex 額度")
                    .font(.caption).foregroundStyle(.secondary)
            }
            AccountTokenUsageView(snapshot: vm.tokenUsage, instanceIDs: ["codex"])
            AccountBotUsage(bots: vm.activeBots, instanceIDs: ["codex"])
        }
    }

    private var grokRow: some View {
        QuotaAccountRow(name: vm.grok?.plan ?? "SuperGrok", subtitle: vm.grok?.email ?? "Grok",
                        fiveHour: vm.grok?.fiveHour, weekly: vm.grok?.weekly,
                        expanded: showingGrok, accentColor: .orange, grouped: false,
                        hideMissingFiveHour: true) {
            showingGrok.toggle()
        } details: {
            if let quota = vm.grok {
                ResetTimesView(fiveHour: quota.fiveHour, weekly: quota.weekly)
            } else {
                Text(vm.isRefreshing ? "查詢中…" : "目前無法讀取 Grok 額度")
                    .font(.caption).foregroundStyle(.secondary)
            }
            AccountTokenUsageView(snapshot: vm.tokenUsage, instanceIDs: ["grok"])
            AccountBotUsage(bots: vm.activeBots, instanceIDs: ["grok"])
        }
    }

    @ViewBuilder
    private var tokenUsageSection: some View {
        let selectedPeriod = TokenUsagePeriod(rawValue: usagePeriodRaw) ?? .last7Days
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Token 用量").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("", selection: $usagePeriodRaw) {
                    ForEach(TokenUsagePeriod.allCases, id: \.rawValue) { period in
                        Text(period.shortLabel).tag(period.rawValue)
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
                periodLabel: selectedPeriod.fullLabel,
                expanded: showingTokenDetails
            ) {
                showingTokenDetails.toggle()
            }
        }
    }

    @ViewBuilder
    private var remoteStatusView: some View {
        if let remoteURL = MausActivity.tailnetStatusURL(host: remoteHost),
           let name = remoteURL.host?.split(separator: ".").first {
            HStack {
                Label(String(name), systemImage: "desktopcomputer")
                Spacer()
                if vm.checkingRemote {
                    Text("連線中")
                } else if let bots = vm.remoteBots {
                    Text(bots.isEmpty ? "沒有執行中的 Bot" : "\(bots.count) 個 Bot 執行中 · 帳號尚未對應")
                } else {
                    Text("離線")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
        }
    }

    private var addAccountForm: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("新增獨立帳號（開啟終端機執行 agy login）")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 6) {
                TextField("帳號名稱（例如 Account A）", text: $newAccountName)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .onSubmit { submitAdd() }
                Button("登入") { submitAdd() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("取消") {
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
            Text("尚未加入任何 Antigravity 帳號")
                .font(.subheadline)
            Text("點下方「新增帳號」即可在獨立目錄登入，不影響系統原本的 agy 或 Antigravity.app。")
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
                Label("新增帳號", systemImage: "plus")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Spacer()

            Menu {
                Menu("選單列顯示") {
                    pinOption("Gemini 最低值", id: "minimum")
                    ForEach(vm.visibleAccounts) { account in
                        pinOption(vm.displayName(for: account), id: "account:\(account.id)")
                    }
                    pinOption("GPT Plus", id: "codex")
                    pinOption(vm.grok?.plan ?? "SuperGrok", id: "grok")
                }
                Button(vm.alertsEnabled ? "關閉低額度提醒" : "開啟低額度提醒") {
                    Task { await vm.toggleAlerts() }
                }
                Button("Tailscale 電腦…") {
                    remoteHostDraft = remoteHost
                    showingRemoteSettings = true
                }
            } label: {
                Image(systemName: "gearshape").accessibilityLabel("設定")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .popover(isPresented: $showingRemoteSettings) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Tailscale 電腦").font(.headline)
                    TextField("電腦的完整 ts.net 名稱", text: $remoteHostDraft)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Button("移除") {
                            remoteHost = ""
                            showingRemoteSettings = false
                        }
                        Spacer()
                        Button("儲存") {
                            remoteHost = remoteHostDraft.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                            showingRemoteSettings = false
                        }
                        .disabled(MausActivity.tailnetStatusURL(host: remoteHostDraft) == nil)
                    }
                }
                .padding(12)
                .frame(width: 265)
            }

            Button("離開") {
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

private struct DevFocusCard: View {
    let focus: DailyFocusState
    let activity: DevActivitySummary?
    let todayTokens: String?
    let onAdd: (String) -> Void
    let onToggle: (String) -> Void
    let onRemove: (String) -> Void

    @State private var isAdding = false
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                if let activity {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(activity.streakDays > 0 ? Color.orange : Color.secondary)
                        Text("連續 \(activity.streakDays) 天")
                            .fontWeight(.semibold)
                    }
                    Text("·").foregroundStyle(.tertiary)
                    Text(commitLabel(activity))
                } else {
                    Text("掃描開發紀錄中…")
                }

                if let todayTokens {
                    Text("·").foregroundStyle(.tertiary)
                    Text("\(todayTokens) tokens")
                }

                Spacer(minLength: 4)

                if !focus.items.isEmpty {
                    Text("\(focus.completedCount)/\(focus.items.count)")
                        .font(.system(size: 10).monospacedDigit().weight(.semibold))
                        .foregroundStyle(focus.completedCount == focus.items.count ? Color.green : Color.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.primary.opacity(0.06), in: Capsule())
                }

                if focus.canAddMore && !isAdding {
                    Button {
                        isAdding = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(.borderless)
                    .help("新增今日焦點（最多 3 項）")
                }
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
            .help(activityTooltip)

            Divider()

            if focus.items.isEmpty && !isAdding {
                Button {
                    isAdding = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "target")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("新增今日焦點（最多 3 項，隔天自動清空）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(focus.items) { item in
                        HStack(spacing: 7) {
                            Button {
                                onToggle(item.id)
                            } label: {
                                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 12))
                                    .foregroundStyle(item.isDone ? Color.green : Color.secondary)
                            }
                            .buttonStyle(.plain)

                            Text(item.title)
                                .font(.caption)
                                .strikethrough(item.isDone, color: .secondary)
                                .foregroundStyle(item.isDone ? .secondary : .primary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Button {
                                onRemove(item.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.borderless)
                            .help("移除")
                        }
                    }

                    if isAdding {
                        HStack(spacing: 6) {
                            TextField("今天要收尾的一件事…", text: $draft)
                                .textFieldStyle(.roundedBorder)
                                .font(.caption)
                                .onSubmit { submit() }
                            Button("加入") { submit() }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.mini)
                                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            Button("取消") {
                                draft = ""
                                isAdding = false
                            }
                            .buttonStyle(.borderless)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.primary.opacity(0.09))
                .allowsHitTesting(false)
        }
    }

    private func submit() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onAdd(trimmed)
        draft = ""
        isAdding = false
    }

    private func commitLabel(_ activity: DevActivitySummary) -> String {
        if activity.todayCommits == 0 {
            return "今日 0 commits"
        }
        let diff = activity.todayLinesAdded + activity.todayLinesDeleted
        if diff > 0 {
            return "今日 \(activity.todayCommits) commits (+\(activity.todayLinesAdded)/-\(activity.todayLinesDeleted))"
        }
        return "今日 \(activity.todayCommits) commits"
    }

    private var activityTooltip: String {
        guard let activity else { return "自動掃描本機 Git 專案與 OpenMausBot 用量紀錄" }
        return "已掃描 \(activity.scannedRepoCount) 個本機 Git 專案；連續天數合併計算本機 Git commit 與 OpenMausBot 開發活動。"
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
    let fiveHour: QuotaBucket?
    let weekly: QuotaBucket?
    let expanded: Bool
    let accentColor: Color?
    let grouped: Bool
    var hideMissingFiveHour: Bool = false
    let toggle: () -> Void
    @ViewBuilder var details: () -> Details

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        if let subtitle {
                            Text(subtitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(subtitle)
                        }
                    }
                    .frame(width: 122, alignment: .leading)

                    if !(hideMissingFiveHour && fiveHour == nil) {
                        QuotaMetric(label: "5h", bucket: fiveHour)
                    }
                    QuotaMetric(label: "每週", bucket: weekly)

                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 10)
                }
                .padding(.vertical, 7)
                .padding(.horizontal, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? "收起帳號資訊" : "查看重置時間及帳號資訊")
            if expanded {
                Divider().padding(.horizontal, grouped ? 10 : 0)
                VStack(alignment: .leading, spacing: 6, content: details)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        if grouped {
            content
        } else {
            content
                .background(
                    (accentColor?.opacity(0.09) ?? Color.primary.opacity(0.035)),
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(accentColor?.opacity(0.20) ?? Color.primary.opacity(0.09))
                        .allowsHitTesting(false)
                }
        }
    }
}

private struct AccountDetails: View {
    let account: AccountProfile
    let isRefreshing: Bool
    let state: AccountLoadState
    let onLogin: () -> Void
    let onRemove: () -> Void

    var body: some View {
        switch state {
        case .loaded(let report):
            ResetTimesView(fiveHour: report.gemini5h, weekly: report.geminiWeekly)
            if report.claude5h != nil || report.claudeWeekly != nil || !report.separatePools.isEmpty {
                DisclosureGroup("其他模型額度") {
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
            Text("尚未登入").font(.caption).foregroundStyle(.secondary)
        case .error(let message):
            Text(message).font(.caption).foregroundStyle(.red)
        case .loading, .idle:
            Text("查詢中…").font(.caption).foregroundStyle(.secondary)
        case .duplicate:
            EmptyView()
        }

        HStack {
            if account.hankAccount == nil {
                Button("重新登入", action: onLogin)
            }
            Spacer()
            Button("移除帳號", role: .destructive, action: onRemove)
                .disabled(isRefreshing)
        }
        .controlSize(.small)
    }

    private func pool(_ name: String, fiveHour: QuotaBucket?, weekly: QuotaBucket?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.caption)
            HStack(spacing: 12) {
                QuotaMetric(label: "5h", bucket: fiveHour)
                QuotaMetric(label: "每週", bucket: weekly)
            }
        }
        .padding(.top, 5)
    }
}

private struct TokenUsageSummaryCard: View {
    let summary: TokenUsagePeriodSummary?
    let periodLabel: String
    let expanded: Bool
    let toggle: () -> Void

    private static let geminiColor = Color.teal
    private static let codexColor = Color.accentColor
    private static let grokColor = Color.orange

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                VStack(alignment: .leading, spacing: 8) {
                    if let summary {
                        HStack(alignment: .center, spacing: 10) {
                            VStack(alignment: .leading, spacing: 1.5) {
                                Text("Gemini + Codex + Grok")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text("\(summary.combined.formattedTokens) tokens")
                                    .font(.headline.monospacedDigit().weight(.semibold))
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1.5) {
                                Text(summary.combined.formattedCost)
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                if let cachePct = summary.combined.cachePercent {
                                    Text("快取 \(cachePct)% · API 估算")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("API 等值估算")
                                        .font(.system(size: 9))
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
                            height: 5
                        )

                        HStack(spacing: 10) {
                            providerColumn(title: "Gemini", totals: summary.gemini, color: Self.geminiColor)
                            providerColumn(title: "Codex", totals: summary.codex, color: Self.codexColor)
                            providerColumn(title: "Grok", totals: summary.grok, color: Self.grokColor)
                        }
                    } else {
                        HStack {
                            Text("尚無本機 Token 用量紀錄")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                    }
                }
                .padding(.vertical, 9)
                .padding(.horizontal, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(expanded ? "收起各 Bot 用量" : "展開各 Bot 用量明細")

            if expanded, let summary {
                Divider().padding(.horizontal, 10)
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(periodLabel)各 Bot 用量")
                        .font(.caption.weight(.semibold))
                    if summary.byBot.isEmpty {
                        Text("此期間沒有 Gemini、Codex 或 Grok 紀錄")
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
                    Text("來源：OpenMausBot 本機紀錄 · 金額為 API 單價估算，游標移至 Bot 可看分項。")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .padding(.top, 1)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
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
                    let gap: CGFloat = segments.count > 1 ? 1 : 0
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
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(totals.formattedTokens)
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .lineLimit(1)
            }
            HStack {
                Text(totals.formattedCost)
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                if let cachePct = totals.cachePercent {
                    Text("\(cachePct)%")
                        .font(.system(size: 9).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .help("快取比例 \(cachePct)%")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    var body: some View {
        if let snapshot, let instanceIDs, !instanceIDs.isEmpty {
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text("Token 用量（API 估值）").font(.caption.weight(.semibold))
                ForEach(TokenUsagePeriod.allCases, id: \.rawValue) { period in
                    usageLine(
                        label: period.fullLabel,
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

    var body: some View {
        Divider()
        VStack(alignment: .leading, spacing: 5) {
            Text("正在使用它的 Bot").font(.caption.weight(.semibold))
            if let instanceIDs, let bots {
                let matching = bots.filter { !$0.models(using: instanceIDs).isEmpty }
                if matching.isEmpty {
                    Text("目前沒有 Bot 使用").foregroundStyle(.secondary)
                }
                ForEach(matching) { bot in
                    HStack(alignment: .top) {
                        Text(bot.name).fontWeight(.medium)
                        Spacer(minLength: 8)
                        let names = bot.models(using: instanceIDs).compactMap(\.model).sorted()
                        Text(names.isEmpty ? "未提供模型" : names.joined(separator: "、"))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
            } else {
                Text(instanceIDs == nil ? "尚未對應 OpenMausBot 帳號" : "目前無法取得 Bot 狀態")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
    }
}

private struct ResetTimesView: View {
    let fiveHour: QuotaBucket?
    let weekly: QuotaBucket?

    var body: some View {
        Text("重置時間").font(.caption.weight(.semibold))
        HStack {
            Text("5h \(format(fiveHour))")
            Spacer()
            Text("每週 \(format(weekly))")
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

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(label).font(.caption2).foregroundStyle(.secondary)
                Spacer(minLength: 3)
                Text(bucket.map { "\($0.remainingPercent)%" } ?? "—")
                    .font(.callout.monospacedDigit().weight(.semibold))
            }
            GeometryReader { geometry in
                Capsule().fill(Color.primary.opacity(0.08))
                if let bucket {
                    Capsule().fill(color(bucket.remainingPercent))
                        .frame(width: geometry.size.width * CGFloat(bucket.remainingPercent) / 100)
                }
            }
            .frame(height: 4)
            Text(countdown)
                .font(.system(size: 9).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var countdown: String {
        guard let remaining = bucket?.resetDate?.timeIntervalSinceNow else { return "—" }
        guard remaining > 0 else { return "即將重置" }
        let minutes = max(1, Int(remaining / 60))
        if minutes >= 1440 { return "\(minutes / 1440)天 \(minutes % 1440 / 60)小時" }
        if minutes >= 60 { return "\(minutes / 60)小時 \(minutes % 60)分" }
        return "\(minutes)分"
    }

    private func color(_ percent: Int) -> Color {
        if percent <= 15 { return .red }
        if percent <= 40 { return .yellow }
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
                    .help("5h 與每週剩餘額度")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
