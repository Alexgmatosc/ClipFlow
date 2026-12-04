# ClipFlow

**English** | [Español](README.es.md)

Native macOS clipboard history manager (macOS 14.0+ Sonoma / Sequoia), built with **Swift 6**, **SwiftUI**, **SwiftData**, and **AppKit** (`LSUIElement = true`, no Dock icon, ~0% idle CPU).

## Features

- **Two instant views (`Tab`):**
  - **Full View (`360 × 480 pt`):** Stacked cards with tabs (*History*, *Pinned*, *Images*, *Emojis*, *Symbols*), context menu `•••`, pin protection, and *Clear All* (preserves pinned items).
  - **Compact View (`580 pt`):** Spotlight-style centered floating bar with immediate search focus, up to 6 single-line rows, and instant `⌘1`–`⌘6` paste.
- **Rich text & plain text paste:** Preserves RTF/HTML formatting on `Enter` and strips formatting on `⌥ + Enter`.
- **Privacy-first by design:**
  - Automatically ignores concealed/transient pasteboard types and password managers (Apple Passwords, Keychain Access, 1Password, Bitwarden, KeePassXC, Proton Pass, Dashlane, Enpass, NordPass).
  - Ignores macOS Universal Clipboard (`com.apple.is-remote-clipboard`) by default and Finder `.fileURL` copies.
  - Configurable history retention (`24h`, `7 days`, `30 days`, `Forever`) and quick pause from the menu bar.
  - Cryptographically verified updates (**Ed25519** via `CryptoKit`) and optional toggle to run 100% offline.

## Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌥⌘V` | Open / close ClipFlow (customizable in Settings) |
| `Tab` | Switch between Full View and Compact View |
| `↑` / `↓` | Navigate items (auto-scrolls smoothly on keyboard navigation) |
| `Enter` | Paste selected item (preserves RTF/HTML formatting) |
| `⌥ + Enter` | Paste as plain text |
| `⌘1` – `⌘6` | Instant paste in Compact View |
| `⌘ + ⌫` | Delete selected item |
| `Esc` | Clear search or close panel |

## Installation

### Direct Download (`.dmg` — Recommended for most users)

1. Download [**ClipFlow.dmg**](https://github.com/Alexgmatosc/ClipFlow/releases/latest/download/ClipFlow.dmg) (checksum available in `ClipFlow.dmg.sha256`).
2. Open the `.dmg` and drag **ClipFlow.app** into the **Applications** folder.
3. Open **ClipFlow** from Applications (on first launch, if macOS Gatekeeper warns about an unidentified developer, right-click `ClipFlow.app` → **Open**, or allow it in *System Settings → Privacy & Security*).

### One-line installer (Terminal — no Homebrew or Xcode required)

Verifies SHA-256 integrity before installing to `/Applications/ClipFlow.app`:

```bash
curl -fsSL https://raw.githubusercontent.com/Alexgmatosc/ClipFlow/main/Scripts/install.sh | bash
```

### Homebrew Cask

```bash
brew tap alexgmatosc/clipflow
brew trust alexgmatosc/clipflow
brew install --cask clipflow
open /Applications/ClipFlow.app && open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
```

> **Post-install:** Enable **ClipFlow** in *System Settings → Privacy & Security → Accessibility* to allow automatic `⌘V` pasting.

### Uninstall (Homebrew)

```bash
pkill -x ClipFlow || true
brew uninstall --cask --zap clipflow
```

## Privacy & Local Architecture

- **Storage location:** `~/Library/Application Support/ClipFlow/` (`ClipFlow.store` + `Images/`), created with POSIX `0700` permissions (readable only by your macOS user).
- **Zero telemetry:** ClipFlow never sends clipboard data or analytics anywhere.
- **Optional network check:** The only network request is `GET https://api.github.com/repos/Alexgmatosc/ClipFlow/releases/latest` to check for updates. Disable **Check for updates automatically** in *Settings → General* for strictly 0 network traffic.

## About macOS Gatekeeper & Open-Source Distribution

ClipFlow is a free, open-source indie macOS app distributed without a paid Apple Developer ID certificate (\$99/year). Because binaries are ad-hoc signed rather than notarized by Apple:

- Installing via **Homebrew** or **`Scripts/install.sh`** clears the quarantine attribute automatically.
- All official releases are built reproducibly via [GitHub Actions](.github/workflows/release.yml) and signed with **Ed25519** (`ClipFlow.zip.sig` + `ClipFlow.zip.sha256`). See [SECURITY.md](SECURITY.md) for verification commands.
- Prefer to build from source yourself? It takes two commands:

```bash
git clone https://github.com/Alexgmatosc/ClipFlow.git && cd ClipFlow
./Scripts/release.sh 0.8.3 --unsigned-dev && open dist/ClipFlow.app
```

## License

MIT License — see [LICENSE](LICENSE).
