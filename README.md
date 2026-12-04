<div align="center">

<img src="docs/icon.png" alt="AIBar" width="88" height="88" />

# AIBar

**AI coding quota monitor for the Windows taskbar.**

<p>
  <a href="./README.md"><img src="https://badgen.net/badge/x/English/0078d4?label=&scale=1.2" alt="English" /></a>
  &nbsp;
  <a href="./README.ko.md"><img src="https://badgen.net/badge/x/%ED%95%9C%EA%B5%AD%EC%96%B4/2b3137?label=&scale=1.2" alt="한국어" /></a>
</p>

<p>
  <a href="https://github.com/gitjay3/AIBar/releases/download/windows-v1.0.1/AIBar-1.0.1-windows-x64-setup.exe"><img src="docs/badges/download-windows-installer.svg" alt="Download for Windows (Installer)" height="32" /></a>&nbsp;
  <a href="https://github.com/gitjay3/AIBar/releases/download/windows-v1.0.1/AIBar-1.0.1-windows-x64.zip"><img src="docs/badges/download-windows-portable.svg" alt="Download for Windows (Portable ZIP)" height="32" /></a>&nbsp;
  <a href="./docs/windows.md"><img src="docs/badges/docs-en.svg" alt="Build Docs" height="32" /></a>
</p>

<p>
  <a href="https://github.com/gitjay3/AIBar/releases/latest"><img src="https://badgen.net/github/release/gitjay3/AIBar?icon=github&color=black" alt="Latest release" /></a>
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
> **Fork Notice:** **AIBar** is a Windows 10/11 port and fork of [CodexBar](https://github.com/steipete/CodexBar) by [steipete](https://github.com/steipete).<br>
> Looking for macOS or Linux? Visit the [upstream CodexBar repository](https://github.com/steipete/CodexBar).<br>
> Please report Windows issues in [gitjay3/AIBar Issues](https://github.com/gitjay3/AIBar/issues).

---

## Features

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>Taskbar Widget</h3>
      <ul>
        <li>Sits beside the Windows 11 tray without stealing window focus</li>
        <li>Shows remaining session/weekly quota and reset countdowns</li>
        <li>Mouse wheel to switch providers; follows dark/light theme and hides in fullscreen</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Quick View &amp; Pinned HUD</h3>
      <ul>
        <li>Click the tray icon for per-provider usage, credits, extra usage, and balances</li>
        <li>Local 30-day cost summary across connected tools</li>
        <li>Pin a compact multi-provider HUD to stay on top while coding</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Simple Sign-In</h3>
      <ul>
        <li>Connect accounts from Settings — no manual token or cookie pasting</li>
        <li>In-app browser sign-in for Codex, Claude, and OpenRouter</li>
        <li>GitHub device code for Copilot and one-click <code>agy</code> CLI setup for Antigravity</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Desktop Basics</h3>
      <ul>
        <li>Background refresh with Windows toast alerts when quotas reset or run low</li>
        <li>Launch at sign-in and in-app GitHub update checks</li>
        <li>English and Korean UI</li>
      </ul>
    </td>
  </tr>
</table>

---

## Install

Requires **Windows 10 (1903+)** or **Windows 11 x64**.

| Package | File | Notes |
| --- | --- | --- |
| **Installer (recommended)** | [`AIBar-*-windows-x64-setup.exe`](https://github.com/gitjay3/AIBar/releases/latest) | Per-user install (`%LOCALAPPDATA%\Programs\AIBar`).<br>Upgrading closes the running app automatically and keeps your settings and accounts. |
| **Portable ZIP** | [`AIBar-*-windows-x64.zip`](https://github.com/gitjay3/AIBar/releases/latest) | Extract and run `AIBar\AIBar.exe`.<br>No installation required. |

> [!TIP]
> Open-source builds are currently unsigned.<br>
> If Windows SmartScreen warns on first run, click **More info** -> **Run anyway**.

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
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/openai.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/openai.png" width="20" height="20" align="absmiddle" alt="Codex" /></picture>&nbsp; **Codex** | Browser sign-in (or existing Codex CLI session) |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/claude-color.png" width="20" height="20" align="absmiddle" alt="Claude" />&nbsp; **Claude** | Browser sign-in (or existing Claude Code session) |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/githubcopilot.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/githubcopilot.png" width="20" height="20" align="absmiddle" alt="GitHub Copilot" /></picture>&nbsp; **GitHub Copilot** | GitHub device-code sign-in |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/openrouter.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/openrouter.png" width="20" height="20" align="absmiddle" alt="OpenRouter" /></picture>&nbsp; **OpenRouter** | Browser sign-in |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/antigravity-color.png" width="20" height="20" align="absmiddle" alt="Antigravity" />&nbsp; **Antigravity** | `agy` CLI (install & sign in from Settings) |
| <img src="docs/logos/jetbrains-ai.svg" width="20" height="20" align="absmiddle" alt="JetBrains AI" />&nbsp; **JetBrains AI** | Local JetBrains IDE quota cache |
| <img src="docs/logos/coderabbit.svg" width="20" height="20" align="absmiddle" alt="CodeRabbit" />&nbsp; **CodeRabbit** | Local CodeRabbit CLI session |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/gemini-color.png" width="20" height="20" align="absmiddle" alt="Gemini" />&nbsp; **Gemini** | `gemini` CLI (for organization accounts; personal accounts should use Antigravity) |
| **More providers** | Click **Show more providers** in **Settings -> Providers** |

---

## Credits & License

- **Upstream project:** [CodexBar](https://github.com/steipete/CodexBar) by [steipete](https://github.com/steipete)
- **Windows build & architecture docs:** [docs/windows.md](docs/windows.md)
- **Security policy:** [SECURITY.md](SECURITY.md)
- **License:** [MIT License](LICENSE) (original copyright and license notice preserved)
