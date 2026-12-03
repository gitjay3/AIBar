<div align="center">

<img src="docs/icon.png" alt="AIBar" width="88" height="88" />

# AIBar

**Keep every AI coding quota visible on your Windows taskbar.**

<p>
  <a href="./README.md"><img src="https://img.shields.io/badge/English-0078d4?style=for-the-badge" alt="English" /></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-2b3137?style=for-the-badge" alt="한국어" /></a>
</p>

<p>
  <a href="https://github.com/gitjay3/AIBar/releases/latest"><img src="https://img.shields.io/github/v/release/gitjay3/AIBar?style=flat-square&logo=github&color=0a0a0c" alt="Latest release" /></a>
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078d4?style=flat-square" alt="Windows 10/11 x64" />
  <img src="https://img.shields.io/badge/Stack-Qt%206%20%2B%20Swift-1793d1?style=flat-square&logo=qt&logoColor=white" alt="Qt 6 + Swift" />
  <a href="./LICENSE"><img src="https://img.shields.io/badge/License-MIT-6e5aff?style=flat-square" alt="MIT License" /></a>
</p>

<p>
  <a href="#install">Download</a> ·
  <a href="#features">Features</a> ·
  <a href="#providers">Providers</a> ·
  <a href="#verify-releases">Verify</a> ·
  <a href="./docs/windows.md">Build Docs</a> ·
  <a href="./SECURITY.md">Security</a>
</p>

</div>

> [!NOTE]
> **Fork Notice:** **AIBar** is a Windows 10/11 port and fork of [CodexBar](https://github.com/steipete/CodexBar) by [steipete](https://github.com/steipete).
> Looking for macOS or Linux? Visit the [upstream CodexBar repository](https://github.com/steipete/CodexBar).
> Please report Windows-specific issues in [gitjay3/AIBar Issues](https://github.com/gitjay3/AIBar/issues).

---

## Features

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>Taskbar Usage Widget</h3>
      Always-on compact quota meters docked beside the Windows 11 system tray without stealing focus. Scroll to switch providers, auto-matches dark/light taskbar themes, and auto-hides in fullscreen apps.
    </td>
    <td width="50%" valign="top">
      <h3>Quick View &amp; Pinned HUD</h3>
      FluentWinUI3 dropdown anchored to the notification corner with smooth transitions, collapsible Credits / Extra usage / Balance details, 30-day local cost summary, and a floating pinned HUD.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>In-App OAuth &amp; CLI Sign-In</h3>
      Connect accounts directly from Settings without pasting tokens or cookies: browser OAuth PKCE for Codex, Claude, and OpenRouter, device flow for GitHub Copilot, and one-click <code>agy</code> CLI setup for Antigravity.
    </td>
    <td width="50%" valign="top">
      <h3>Native Windows Experience</h3>
      Windows 10/11 toast notifications, login autostart, automatic update checks with direct download, High-DPI Inno Setup 6 installer with in-place upgrades, native <code>bcrypt.dll</code> crypto, and English/Korean UI.
    </td>
  </tr>
</table>

---

## Install

Requires **Windows 10 (1903+)** or **Windows 11 x64**.

| Package | File | Notes |
| --- | --- | --- |
| **Installer (recommended)** | [`AIBar-*-windows-x64-setup.exe`](https://github.com/gitjay3/AIBar/releases/latest) | Per-user install (`%LOCALAPPDATA%\Programs\AIBar`). Upgrading automatically closes the running app and keeps your settings and accounts. |
| **Portable ZIP** | [`AIBar-*-windows-x64.zip`](https://github.com/gitjay3/AIBar/releases/latest) | Extract and run `AIBar\AIBar.exe` with no installation required. |

> [!TIP]
> Open-source builds are currently unsigned. If Windows SmartScreen warns on first run, click **More info** -> **Run anyway**.

<details id="verify-releases">
<summary><strong>Verify Releases (GitHub Artifact Attestations)</strong></summary>

Every release includes cryptographic build provenance via `actions/attest`:

```powershell
gh release verify windows-v1.0.0 -R gitjay3/AIBar
gh release verify-asset windows-v1.0.0 AIBar-1.0.0-windows-x64-setup.exe -R gitjay3/AIBar
```

</details>

---

## Providers

| Provider | Sign-In / Data Source |
| --- | --- |
| ![Codex](https://img.shields.io/badge/Codex-10a37f?style=flat-square&logo=openai&logoColor=white) | In-app browser OAuth PKCE (or local Codex CLI session) |
| ![Claude](https://img.shields.io/badge/Claude-d97757?style=flat-square&logo=anthropic&logoColor=white) | In-app browser OAuth PKCE (or local Claude Code session) |
| ![GitHub Copilot](https://img.shields.io/badge/Copilot-24292f?style=flat-square&logo=githubcopilot&logoColor=white) | In-app GitHub device-code OAuth |
| ![OpenRouter](https://img.shields.io/badge/OpenRouter-6467f2?style=flat-square) | In-app browser OAuth PKCE |
| ![Antigravity](https://img.shields.io/badge/Antigravity-4285f4?style=flat-square&logo=google&logoColor=white) | Official `agy` CLI (install & sign in from Settings) |
| ![Gemini](https://img.shields.io/badge/Gemini-8e75b2?style=flat-square&logo=googlegemini&logoColor=white) | `gemini` CLI (for eligible organization accounts; personal accounts should use Antigravity) |
| **More providers** | Click **Show more providers** in **Settings -> Providers** |

---

## Credits & License

- **Upstream project:** [CodexBar](https://github.com/steipete/CodexBar) by [steipete](https://github.com/steipete)
- **Windows build & architecture docs:** [docs/windows.md](docs/windows.md)
- **Security policy:** [SECURITY.md](SECURITY.md)
- **License:** [MIT License](LICENSE) (original copyright and license notice preserved)
