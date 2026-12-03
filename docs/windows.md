---
summary: "Build, package, run and test the Windows CLI and the Qt tray app (Integrations/Linux on Windows)."
read_when:
  - Building or packaging CodexBar on Windows
  - Changing Windows-only code (Scripts/windows, Sources/CodexBarCore/Platform/Windows*, `Q_OS_WIN` branches)
  - Testing the Windows tray app without touching the host's mouse, settings or provider accounts
---

# Windows

The Windows build reuses two existing pieces: the Swift CLI, built natively with the Swift for Windows
toolchain, and the Qt desktop app from `Integrations/Linux`, built with `win32` / `Q_OS_WIN` branches.
Background research and alternatives are in [windows-tray-research.md](windows-tray-research.md).

## Requirements (per-user installs)

- Swift for Windows toolchain and runtime under `%LOCALAPPDATA%\Programs\Swift`.
- Visual Studio Build Tools with the C++ x64 tools, and the Windows 10/11 SDK (`winsqlite3.lib`, `mt.exe`).
- Qt 6.12.1 for `msvc2022_64`; the scripts default to `%USERPROFILE%\Qt\6.12.1\msvc2022_64` (pass `-QtDir` otherwise).
- Windows 10 1903 or later (the CLI runs with the UTF-8 code page).

## Build and package

```powershell
# CLI only (debug by default): .build\<triple>\<config>\CodexBarCLI.exe
# Pass -Incremental with -Configuration release to disable WMO for faster local rebuilds.
powershell -ExecutionPolicy Bypass -File Scripts\windows\build.ps1 [-Configuration release] [-Incremental]

# CLI + tray app, staged as a portable folder: .build\windows-dist\AIBar\
# Pass -SkipCli to rebuild only the Qt app while reusing the existing release CLI.
powershell -ExecutionPolicy Bypass -File Scripts\windows\package-desktop.ps1 [-QtDir <Qt>\6.12.1\msvc2022_64] [-SkipCli]

# Same, plus .build\windows-dist\AIBar-<version>-windows-x64.zip and -setup.exe (requires Inno Setup 6)
powershell -ExecutionPolicy Bypass -File Scripts\windows\package-desktop.ps1 -Version 1.0.0 -Archive -Installer

# Restamp VERSION in the already staged folder and build the ZIP and installer without rebuilding
powershell -ExecutionPolicy Bypass -File Scripts\windows\package-desktop.ps1 -SkipBuild -Version 1.0.0 -Archive -Installer
```

`-Version` defaults to `MARKETING_VERSION` from `version.env` and is written to `VERSION`; `AIBar.exe` and
`aibar-cli.exe` read their version from that file at runtime. Release builds of the CLI carry no debug info
(`-debug-info-format none`). The Swift runtime DLLs come from the toolchain on `PATH` (falling back to
`%LOCALAPPDATA%\Programs\Swift`), so the same script runs on CI.

`build.ps1` stages the OS `winsqlite3.lib` as `sqlite3.lib`, uses LLVM's `lld-link` (`-Xswiftc -use-ld=lld`) when available on `PATH`, works around the MSVC STL / Clang version check, and
embeds `Scripts\windows\codexbar.manifest`. That manifest sets the UTF-8 process code page; without it, the CRT
and `-A` Win32 calls in `WindowsPOSIXCompat.swift` read UTF-8 paths in the legacy code page (for example CP949),
and files under a user name with non-ASCII characters fail to open. On Windows, `Package.swift` uses
`Sources/WindowsCrypto` (`bcrypt.dll`) instead of `swift-crypto` for SHA-256 and HMAC.

The staged folder holds `AIBar.exe` (the tray app), `aibar-cli.exe`, the Qt runtime from `windeployqt`, the Swift
runtime DLLs, `LICENSE`, and from `Scripts\windows` the `THIRD-PARTY-NOTICES.txt` file and `licenses\` (Qt's
LGPL-3.0/GPL-3.0 texts).

## Releases

`.github/workflows/release-windows.yml` (on `windows-2025`) builds and tests the package on every `windows-port` push
that touches the app, CLI, packaging or the workflow, and keeps the staged folder as a 30-day artifact. A
`windows-v<MARKETING_VERSION>` (or `windows-v<MARKETING_VERSION>.<N>` for Windows-only rebuilds) tag drafts a GitHub
release. Rationale and next steps (signing, installer, WinGet) are in
[windows-release-plan.md](windows-release-plan.md).

1. Push `windows-port` and wait for its **Release Windows (build only)** run to pass (~4–5 minutes with CLI cache; ~15 minutes on a cold Swift CLI build). **Actions → Release Windows → Run workflow** builds any branch on demand.
2. `git tag windows-v1.0.0 && git push origin windows-v1.0.0`. The tag run checks the tag against `version.env`,
   downloads the package that successful run built for the same commit, stamps `VERSION`, builds the Inno Setup
   installer (`AIBar-<version>-windows-x64-setup.exe`) and portable ZIP, attests both files, and creates a **draft**
   release in about two minutes. Without such a run it builds the commit itself.
   GitHub shows each asset's SHA-256 next to it, so there is no separate checksum file.
3. Download the draft's installer/ZIP, check them in Windows Sandbox, then publish the draft. Never reuse a tag; to fix
   a release, tag the next version or revision `N`.

The repository's default branch is `windows-port`, and `release-windows.yml` is the only active workflow in `.github/workflows/` (unused upstream macOS/Linux workflows were removed).

## Behavior differences from Linux

- A plain launch only adds the tray icon. Clicking it opens Quick View anchored to the notification-area corner of the
  active monitor (consistent whether the icon is pinned on the taskbar or inside the hidden overflow flyout); it hides
  on focus loss unless pinned. Quick View includes collapsible Credits / Extra usage details, and the pinned compact HUD
  supports top-edge dragging, prev/next & mouse-wheel provider switching, a multi-provider stack toggle (`▾`/`▴`), and
  explicit expand (`⤢`). `--settings`, `--quick-view` and the other launcher options work as on Linux.
- Taskbar widget: `TaskbarWidget.qml` docks beside the Windows 11 system tray without stealing focus, supports mouse-wheel provider switching, matches the taskbar dark/light theme, and auto-hides in fullscreen apps.
- Style: FluentWinUI3 (Linux keeps Fusion).
- Login startup: the current user's `HKCU\...\CurrentVersion\Run` value `AIBar`.
- Notifications: native Windows toast notifications (`WindowsToast.cpp`) with tray message fallback instead of the freedesktop service.
- Updates: in-app GitHub Releases update check (`DesktopController.cpp`) with direct browser download.
- Sign in / Sign out: Codex (`auth.openai.com` loopback PKCE), Claude (`claude.ai` loopback PKCE), GitHub Copilot
  (OAuth device flow), and OpenRouter (loopback OAuth PKCE) sign in through the default browser directly from Settings
  without requiring external provider CLIs. Sign out removes saved local credentials in-app and is only shown when a
  provider is signed in or has saved credentials. Antigravity (`agy` CLI) and Gemini (`gemini` CLI) provide one-click
  terminal install and terminal sign-in buttons directly in Settings. Live status and feedback appear in each enabled
  provider card.
- **Add providers** starts with Codex, Claude, Copilot, OpenRouter, Antigravity, JetBrains AI, and CodeRabbit.
  **Show more providers** displays additional integrations, including some that require manual setup.
  Providers with unsupported usage paths or retired services stay out of
  new additions. Already enabled providers remain manageable in Settings. See the [provider audit](windows-provider-retention-audit.md).
- Antigravity (`agy`) tracks personal Google account usage on Windows. Gemini CLI setup is available for eligible
  organization accounts. The Gemini card offers a shortcut to add Antigravity for personal accounts.
- The default CLI setting resolves to the `aibar-cli.exe` next to the tray app (and falls back to `codexbar.exe` for legacy configs).
- IPC: a named pipe `codexbar-desktop-<user name>`; the instance lock lives under `%LOCALAPPDATA%\codexbar-desktop`.
- The CLI puts itself in a kill-on-close job object, so provider CLIs it starts end with it, including when the
  tray app stops it at the refresh deadline.

## Tests

- Shared JS (Omarchy/Linux models): `node --test` in `Integrations/Omarchy`.
- QML: run `qmltestrunner` offscreen with the style the app uses. The default Windows style lays the settings
  scroll view out at zero size, and two switch tests then fail for reasons the app never hits.

  ```powershell
  $env:QT_QPA_PLATFORM = "offscreen"; $env:QT_QUICK_BACKEND = "software"; $env:QT_QUICK_CONTROLS_STYLE = "FluentWinUI3"
  & "$env:USERPROFILE\Qt\6.12.1\msvc2022_64\bin\qmltestrunner.exe" -input Integrations\Linux\tests\qml -o results.txt,txt
  ```

  Console output is lost on Windows; read the `-o` file.
- `Integrations/Linux/tests/tst_accounts.cpp` and `test_desktop.py` are Linux-only and run in CI.

### UI checks in Windows Sandbox

`Scripts\windows\sandbox-qa` drives the packaged app inside Windows Sandbox, so checks never move the host's mouse
or read the host's CodexBar settings, accounts or provider CLIs. The sandbox has no network, clipboard, audio or
video; the app folder is mapped read-only and only `.build\sandbox-qa\out` is writable.

```powershell
powershell -ExecutionPolicy Bypass -File Scripts\windows\sandbox-qa\start.ps1 [-AppDir <staged app>] [-Language ko] [-FakeCli]
powershell -File Scripts\windows\sandbox-qa\send.ps1 "shot settings"      # .build\sandbox-qa\out\shots\settings.png
powershell -File Scripts\windows\sandbox-qa\send.ps1 "click 130 307"      # window-relative physical pixels
powershell -File Scripts\windows\sandbox-qa\send.ps1 "wheel 1000 800 -1200"
powershell -File Scripts\windows\sandbox-qa\send.ps1 "key 27"
powershell -File Scripts\windows\sandbox-qa\send.ps1 "state"              # windows, settings file, sign-in processes
powershell -File Scripts\windows\sandbox-qa\send.ps1 "quit"
```

`-FakeCli` puts no-op `gemini.cmd` and `agy.cmd` on the sandbox PATH so the CLI sign-in buttons take the success path.
Only one sandbox runs at a time. Windows 11 24H2 also ships the `wsb` CLI (`wsb list`, `wsb stop --id <id>`,
`wsb exec`, `wsb share`); `wsb exec` returns only the exit code, so write output to the mapped `out` folder.

## Known gaps

- No code signing yet: both the per-user Inno Setup installer (`-setup.exe`) and portable ZIP are unsigned, so SmartScreen warns on first run.
- Kimi desktop session discovery, Cursor local app auth (`%APPDATA%\Cursor`), and Kiro CLI local state (`%APPDATA%\kiro-cli`)
  are POSIX-only and do not read Windows installs yet.
