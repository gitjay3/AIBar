# AIBar for Windows

> Keep every AI coding quota visible on your Windows taskbar.
>
> **AIBar** is a Windows 10/11 port and fork of [CodexBar](https://github.com/steipete/CodexBar) by [steipete](https://github.com/steipete). Looking for macOS or Linux? Visit the [upstream CodexBar repository](https://github.com/steipete/CodexBar).

[![Latest release](https://img.shields.io/github/v/release/gitjay3/AIBar?style=flat-square&color=0a0a0c)](https://github.com/gitjay3/AIBar/releases/latest)
[![Windows 10/11 x64](https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078d4?style=flat-square)](https://github.com/gitjay3/AIBar/releases/latest)
[![Qt 6 + Swift](https://img.shields.io/badge/Stack-Qt%206%20%2B%20Swift-1793d1?style=flat-square)](docs/windows.md)
[![License: MIT](https://img.shields.io/badge/License-MIT-6e5aff?style=flat-square)](LICENSE)

English | [한국어 안내](#한국어-안내)

---

## What's Different from Upstream (`steipete/CodexBar`)

AIBar keeps the upstream Swift core while adding a native Windows desktop experience:

- **Windows 11 Taskbar Usage Widget**: Compact usage meters docked directly next to the system tray without stealing focus, with mouse-wheel provider switching, Windows 11 dark/light taskbar theme sync, and automatic hiding in fullscreen apps or auto-hide taskbars.
- **Quick View & Pinned Compact HUD**: FluentWinUI3 dropdown anchored to the notification corner with smooth transitions, collapsible **Credits / Extra usage / Balance** drawer, local 30-day cost summary, and a floating pinned HUD.
- **In-App OAuth & CLI Sign-In**: Browser OAuth PKCE sign-in/sign-out for **Codex (ChatGPT)**, **Claude**, and **OpenRouter**, device-code OAuth for **GitHub Copilot**, and lightweight **`agy` CLI** integration for **Antigravity** (plus **Gemini CLI** support), with no manual token or cookie pasting required.
- **In-App Update Check**: Automatic GitHub Releases check on startup and every 24 hours, with one-click direct browser download (`setup.exe` for installed copies, `.zip` for portable copies) in **Settings -> General** and **Quick View**.
- **Native Windows Build & Packaging**: Native Windows toast notifications, login autostart, High-DPI Inno Setup 6 per-user installer with automatic in-place upgrades, native Windows CNG (`bcrypt.dll`) replacing `CCryptoBoringSSL`, and full English/Korean UI.

## Install

Requires **Windows 10 (1903+)** or **Windows 11 x64**.

- **Installer (recommended)**: Download and run `AIBar-*-windows-x64-setup.exe` from [Releases](https://github.com/gitjay3/AIBar/releases/latest). Upgrading over an older version automatically closes the running app and preserves your settings and accounts.
- **Portable**: Download `AIBar-*-windows-x64.zip`, extract it, and run `AIBar\AIBar.exe`.

> [!NOTE]
> Open-source builds are currently unsigned. If Windows SmartScreen warns on first run, click **More info** then **Run anyway**.

### Verify Official Releases

Every release includes GitHub Artifact Attestations (`actions/attest`). You can verify downloads with the GitHub CLI:

```powershell
gh release verify windows-v1.0.0 -R gitjay3/AIBar
gh release verify-asset windows-v1.0.0 AIBar-1.0.0-windows-x64-setup.exe -R gitjay3/AIBar
```

## Main Supported Providers on Windows

| Provider | Sign-In / Data Source |
| --- | --- |
| **Codex (ChatGPT)** | In-app browser OAuth PKCE (or local Codex CLI session) |
| **Claude** | In-app browser OAuth PKCE (or local Claude Code session) |
| **GitHub Copilot** | In-app GitHub device-code OAuth |
| **OpenRouter** | In-app browser OAuth PKCE |
| **Antigravity** | Official `agy` CLI (one-click install & sign-in from Settings) |
| **Gemini** | `gemini` CLI (for eligible organization accounts; personal Google accounts should use Antigravity) |
| **Additional providers** | Click **Show more providers** in **Settings -> Providers** (API key / CLI providers) |

## Documentation & Building

- Windows build, packaging, and architecture guide: [docs/windows.md](docs/windows.md)
- Security policy & private vulnerability reporting: [SECURITY.md](SECURITY.md)
- Please report Windows-specific bugs in [this repository's Issues](https://github.com/gitjay3/AIBar/issues), not upstream.

---

## 한국어 안내

**AIBar**는 [steipete/CodexBar](https://github.com/steipete/CodexBar)를 Windows 10/11 환경에 맞게 포팅하고 확장한 오픈소스 프로젝트입니다. (macOS/Linux 버전은 [원본 CodexBar 저장소](https://github.com/steipete/CodexBar)를 이용해 주세요.)

### 주요 기능 (원본 대비 Windows 전용 개선 사항)
- **Windows 11 작업표시줄 상시 위젯**: 시스템 트레이 옆에 포커스를 뺏지 않고 도킹되며, 마우스 휠로 AI 공급자를 즉시 전환하고 작업표시줄 다크/라이트 테마와 전체화면 자동 숨김을 지원합니다.
- **Quick View 및 고정 미니 HUD**: 알림 영역 모서리에 열리는 FluentWinUI3 팝업, 접기/펼치기 가능한 **크레딧 / 추가 사용량 / 잔액** 섹션, 최근 30일 로컬 비용 요약, 화면에 띄워두는 고정(Pin) HUD를 제공합니다.
- **인앱 OAuth 및 CLI 로그인**: 토큰을 직접 복사해 넣을 필요 없이 설정에서 바로 **Codex(ChatGPT)**, **Claude**, **OpenRouter**, **GitHub Copilot** OAuth 로그인과 **Antigravity (`agy` CLI)**, **Gemini CLI** 연동을 할 수 있습니다.
- **앱 내 업데이트 확인**: GitHub Releases 최신 버전을 자동 확인해 **설정 -> 일반** 및 **Quick View**에서 브라우저 직링크로 바로 다운로드할 수 있습니다.
- **네이티브 Windows 통합**: Windows 10/11 토스트 알림, 로그인 시 자동 실행, 고해상도(High-DPI) Inno Setup 설치 파일(자동 종료 및 덮어쓰기 업그레이드), 완전한 한국어/영어 UI를 지원합니다.

### 설치 방법
1. [최신 릴리스](https://github.com/gitjay3/AIBar/releases/latest)에서 **`AIBar-*-windows-x64-setup.exe`**(설치 파일, 권장) 또는 **`AIBar-*-windows-x64.zip`**(포터블)을 다운로드합니다.
2. 설치 파일을 실행하면 기존 버전이 있을 경우 자동으로 종료 후 덮어쓰기 업그레이드되며 설정과 로그인 정보가 유지됩니다.
3. 코드 서명이 없는 오픈소스 빌드이므로 처음 실행 시 Windows SmartScreen 경고가 뜨면 **추가 정보** -> **실행**을 눌러 주세요.

### 버그 제보 및 보안
- Windows 버전 관련 버그나 제안은 원본 저장소가 아닌 [gitjay3/AIBar Issues](https://github.com/gitjay3/AIBar/issues)에 등록해 주세요.
- 보안 취약점은 공개 Issue 대신 [SECURITY.md](SECURITY.md)의 비공개 제보 채널을 이용해 주세요.

---

## Credits & License

- Original project: [CodexBar](https://github.com/steipete/CodexBar) by [steipete](https://github.com/steipete)
- License: [MIT License](LICENSE) (original copyright and license notice preserved)
