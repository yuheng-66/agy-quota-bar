# AgyQuotaBar

> **Native macOS menu bar app to monitor multiple Antigravity (AGY / Gemini) accounts alongside OpenAI Codex (GPT Plus) and xAI Grok (SuperGrok) — all in one unified dashboard.**

![CI](https://github.com/yuheng-66/agy-quota-bar/actions/workflows/ci.yml/badge.svg)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)

<p align="center">
  <img src="assets/demo.png" alt="AgyQuotaBar Demo — Multi-AGY, Codex, Grok & Token Usage" width="420" />
</p>

## Try the v0.2.0 menu bar

1. Open the menu bar panel and select English or Traditional Chinese.
2. Pin an account and enable **Compact Menu Bar**. Compare the percentage with the account’s short usage window. A dash means the reading is unavailable.
3. Open the full panel to check the plan badge and reset time before switching accounts. A plan badge describes the account tier. The percentage tells you how much quota remains.

## How to read the dashboard

I built this Swift app to answer one question before starting a coding session: which account has room for the next task? The app keeps Antigravity accounts separate, parses provider-specific usage reports, and shows the next reset alongside remaining quota.

[Download the Apple Silicon build](https://github.com/yuheng-66/agy-quota-bar/releases/latest) or [preview the dashboard](assets/demo.png). Start with one account and compare its reset time with the provider's own view before adding more.

Token-based cost estimates represent equivalent API usage. Your subscription bill may differ. The offline self-test covers parsing and aggregation. Live sign-in and notifications require separate checks on your Mac.

## Why AgyQuotaBar?

When running multiple AI coding & agent subscriptions in parallel, checking quotas across different CLIs and accounts is tedious. **AgyQuotaBar** puts every quota bar, reset countdown, and token breakdown one click away in your macOS menu bar:

- **Multi-Account Antigravity (AGY / Gemini)** — Monitor **multiple isolated Antigravity accounts simultaneously** (e.g. `Gemini A`, `Gemini B`, `Gemini C`, or add more via in-app login or `./add-account.sh`). Each account runs in an isolated `--gemini_dir` with `AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1` so accounts never collide or spam macOS Keychain prompts.
- **OpenAI Codex (GPT Plus)** — Displays both **5-hour** and **weekly** remaining quota + exact reset countdowns via local `codexbar` CLI (`--provider codex --source cli`).
- **xAI Grok (SuperGrok)** — Displays **weekly** (and 5-hour when available) remaining quota + reset countdowns alongside your Gemini and Codex accounts.
- **Unified Token Usage & API Cost Breakdown** — Aggregates `Today / 7d / 15d / 30d` token consumption, cache hit rate, and estimated API value across **Gemini + Codex + Grok**.
- **Smart Menu Bar Summary & Pinning** — Shows the tightest `5h` and `Weekly` quota across your accounts directly in the menu bar, or pin any specific Gemini account, Codex, or Grok.
- **Low-Quota macOS Notifications** — Optional native alerts when any 5-hour or weekly bucket drops below `20%` or `5%` (notifies once per threshold until recovery).
- **Daily Focus & Dev Streak** — Lightweight 3-item daily focus checklist with coding streak and today's commit/token summary.
- **Multi-Machine Bot Activity (Optional)** — Reads local OpenMausBot running status and optionally monitors a second machine over Tailscale HTTPS (`scripts/maus-status-relay.py`).

## Comparison

| Feature | **AgyQuotaBar** | CodexBar | Raw CLI (`agy` / `codex`) |
|---|:---:|:---:|:---:|
| **Multiple isolated Antigravity (AGY / Gemini) accounts** | ✅ Unlimited (`--gemini_dir`) | ❌ | Manual env switching |
| **Zero macOS Keychain popup spam** | ✅ File-backed token storage | — | ❌ |
| **Codex (GPT Plus) 5h & Weekly quota** | ✅ | ✅ | Manual CLI check |
| **Grok (SuperGrok) Weekly quota** | ✅ | ✅ | Manual CLI check |
| **Combined Gemini + Codex + Grok Token & API Cost** | ✅ (Today / 7d / 15d / 30d) | ❌ | ❌ |
| **Low-quota macOS alerts (20% / 5%)** | ✅ | ✅ | ❌ |
| **Native macOS SwiftUI (zero Electron)** | ✅ | ✅ | CLI only |
| **Tailscale remote machine agent monitor** | ✅ | ❌ | ❌ |

---

## Requirements

- **macOS 14 (Sonoma)** or later
- **Swift 6.0+** (Xcode 16+ or Command Line Tools)
- [`agy` CLI](https://antigravity.google/) installed locally (for Antigravity / Gemini accounts)
- Optional: [`CodexBar`](https://github.com/steipete/CodexBar) CLI (`codexbar`) installed for **Codex** and **Grok** quota cards

---

## Quick Start

### Option A: Download Prebuilt `.app` (Fastest)

1. Download the latest `AgyQuotaBar-v*.zip` from [**GitHub Releases**](https://github.com/yuheng-66/agy-quota-bar/releases/latest).
2. Unzip and drag `AgyQuotaBar.app` into `/Applications`.
3. Launch `AgyQuotaBar.app` (on first run of an unsigned build, right-click → **Open**, or run `xattr -cr /Applications/AgyQuotaBar.app`).

### Option B: Build from Source

```bash
git clone https://github.com/yuheng-66/agy-quota-bar.git
cd agy-quota-bar

# Run unit tests
swift run AgyQuotaSelfTest

# Build release binary and package into /Applications/AgyQuotaBar.app
./scripts/package-app.sh

# Launch in background
open -g /Applications/AgyQuotaBar.app
```

### 2. Add Multiple Antigravity (AGY) Accounts

You can add as many isolated AGY accounts as you want:

- **From the Menu Bar App**: Click the AgyQuotaBar icon → **`+ Add Account`** → enter a label → complete Google OAuth in the opened terminal/browser → click **Refresh**.
- **From Terminal**:
  ```bash
  ./add-account.sh "Gemini Work"
  ```

Each profile is stored in `~/Library/Application Support/AgyQuotaBar/profiles/<id>` using `agy --gemini_dir` with file-based token storage (`AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1`), keeping credentials cleanly isolated per account.

### 3. Optional: Monitor a Remote Machine via Tailscale

To view running OpenMausBot agents on another computer (e.g. a home Windows/Linux desktop) inside AgyQuotaBar:

1. On the remote machine, start the lightweight stdlib-only Python relay:
   ```bash
   python3 scripts/maus-status-relay.py
   ```
2. Expose it privately inside your tailnet via Tailscale Serve:
   ```bash
   tailscale serve --bg --https=8443 --set-path=/agy-bot-status http://127.0.0.1:18799
   ```
3. In AgyQuotaBar's gear menu → **Tailscale Machine**, enter the remote host's `.ts.net` hostname.

---

## Project Structure

```text
Sources/
├── AgyQuotaCore/          # Reusable Swift library
│   ├── AgyRunner.swift        # Isolated `agy usage --json` runner & login helper
│   ├── AccountStore.swift     # Multi-account profile storage & deduplication
│   ├── QuotaParser.swift      # 5h / weekly quota & reset time parser
│   ├── CodexQuota.swift       # Codex (GPT Plus) & Grok (SuperGrok) CLI integration
│   ├── TokenUsageStore.swift  # Multi-provider (Gemini + Codex + Grok) token aggregation
│   ├── DevActivityStore.swift # Daily streak & git commit summary
│   ├── DailyFocusStore.swift  # 3-item daily focus persistence
│   └── MausActivity.swift     # Local + Tailscale remote bot status reader
├── AgyQuotaBar/           # Native SwiftUI MenuBarExtra app
│   ├── AgyQuotaBarApp.swift   # Popover UI, pinning, refresh loop & settings
│   └── QuotaAlerts.swift      # Native macOS low-quota threshold notifications
└── AgyQuotaSelfTest/      # Unit & live verification test suite
scripts/
├── package-app.sh         # Builds release binary and installs .app bundle
└── maus-status-relay.py   # Zero-dependency remote status relay for Tailscale
add-account.sh             # CLI helper to add an isolated AGY account
```

---

## Testing

```bash
# Offline unit tests (13 checks: parsers, alerts, Tailscale URL validation, token aggregation)
swift run AgyQuotaSelfTest

# Live verification against local signed-in accounts
swift run AgyQuotaSelfTest --live-isolated --live-codex --live-maus
```

## License

MIT © [Yu-Heng Huang](https://github.com/yuheng-66)
