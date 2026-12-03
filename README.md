<div align="center">

<img src="docs/icon.png" alt="AIBar" width="88" height="88" />

# AIBar

**Keep every AI coding quota visible on your Windows taskbar.**

<p>
  <a href="./README.md"><img src="https://badgen.net/badge/x/English/0078d4?label=&scale=1.2" alt="English" /></a>
  &nbsp;
  <a href="./README.ko.md"><img src="https://badgen.net/badge/x/%ED%95%9C%EA%B5%AD%EC%96%B4/2b3137?label=&scale=1.2" alt="한국어" /></a>
</p>

<p>
  <a href="https://github.com/gitjay3/AIBar/releases/latest"><img src="https://badgen.net/github/release/gitjay3/AIBar?icon=github&color=black" alt="Latest release" /></a>
  <img src="https://badgen.net/badge/Windows/10%20%2F%2011%20x64/0078d4" alt="Windows 10/11 x64" />
  <img src="https://badgen.net/badge/Stack/Qt%206%20%2B%20Swift/1793d1" alt="Qt 6 + Swift" />
  <a href="./LICENSE"><img src="https://badgen.net/badge/License/MIT/6e5aff" alt="MIT License" /></a>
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
      <ul>
        <li>Always-on compact quota meters docked beside the Windows 11 system tray without stealing focus</li>
        <li>Scroll to switch providers instantly</li>
        <li>Auto-matches dark/light taskbar themes and auto-hides in fullscreen apps</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Quick View &amp; Pinned HUD</h3>
      <ul>
        <li>FluentWinUI3 dropdown anchored to the notification corner with smooth transitions</li>
        <li>Collapsible Credits, Extra usage, and Balance details</li>
        <li>30-day local cost summary and floating pinned HUD</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>In-App OAuth &amp; CLI Sign-In</h3>
      <ul>
        <li>Connect accounts directly from Settings without pasting tokens or cookies</li>
        <li>Browser OAuth PKCE for Codex, Claude, and OpenRouter</li>
        <li>Device flow for GitHub Copilot and one-click <code>agy</code> CLI setup for Antigravity</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Native Windows Experience</h3>
      <ul>
        <li>Windows 10/11 toast notifications, login autostart, and in-app update checks</li>
        <li>High-DPI Inno Setup 6 installer with in-place upgrades</li>
        <li>Native <code>bcrypt.dll</code> crypto and English/Korean UI</li>
      </ul>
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
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/openai.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/openai.png" width="20" height="20" align="absmiddle" alt="Codex" /></picture>&nbsp; **Codex** | In-app browser OAuth PKCE (or local Codex CLI session) |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/claude-color.png" width="20" height="20" align="absmiddle" alt="Claude" />&nbsp; **Claude** | In-app browser OAuth PKCE (or local Claude Code session) |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/githubcopilot.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/githubcopilot.png" width="20" height="20" align="absmiddle" alt="GitHub Copilot" /></picture>&nbsp; **GitHub Copilot** | In-app GitHub device-code OAuth |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/openrouter.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/openrouter.png" width="20" height="20" align="absmiddle" alt="OpenRouter" /></picture>&nbsp; **OpenRouter** | In-app browser OAuth PKCE |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/antigravity-color.png" width="20" height="20" align="absmiddle" alt="Antigravity" />&nbsp; **Antigravity** | Official `agy` CLI (install & sign in from Settings) |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/gemini-color.png" width="20" height="20" align="absmiddle" alt="Gemini" />&nbsp; **Gemini** | `gemini` CLI (for eligible organization accounts; personal accounts should use Antigravity) |
| **More providers** | Click **Show more providers** in **Settings -> Providers** |

---

## Credits & License

- **Upstream project:** [CodexBar](https://github.com/steipete/CodexBar) by [steipete](https://github.com/steipete)
- **Windows build & architecture docs:** [docs/windows.md](docs/windows.md)
- **Security policy:** [SECURITY.md](SECURITY.md)
- **License:** [MIT License](LICENSE) (original copyright and license notice preserved)
