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
powershell -ExecutionPolicy Bypass -File Scripts\windows\build.ps1 [-Configuration release]

# CLI + tray app, staged as a portable folder: .build\windows-dist\CodexBar\
powershell -ExecutionPolicy Bypass -File Scripts\windows\package-desktop.ps1 [-QtDir <Qt>\6.12.1\msvc2022_64]
```

`build.ps1` stages the OS `winsqlite3.lib` as `sqlite3.lib`, works around the MSVC STL / Clang version check, and
embeds `Scripts\windows\codexbar.manifest`. That manifest sets the UTF-8 process code page; without it, the CRT
and `-A` Win32 calls in `WindowsPOSIXCompat.swift` read UTF-8 paths in the legacy code page (for example CP949),
and files under a user name with non-ASCII characters fail to open.

The staged folder holds `CodexBarTray.exe` (the tray app; the name avoids a case-insensitive clash with the CLI),
`codexbar.exe`, the Qt runtime from `windeployqt`, and the Swift runtime DLLs.

## Behavior differences from Linux

- A plain launch only adds the tray icon. Clicking it opens Quick View as a dropdown anchored to the icon; it hides
  on focus loss unless pinned. `--settings`, `--quick-view` and the other launcher options work as on Linux.
- Style: FluentWinUI3 (Linux keeps Fusion).
- Login startup: the current user's `HKCU\...\CurrentVersion\Run` value `CodexBar`.
- Notifications: tray balloon/toast messages instead of the freedesktop service.
- Sign in / Sign out: opens `codex` or `claude` (`.cmd` npm shims included) in Windows Terminal, or `cmd.exe`
  when Windows Terminal is missing. The result shows in that provider's settings row.
- The default `codexbar` CLI setting resolves to the `codexbar.exe` next to the tray app.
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

`-FakeCli` puts no-op `codex.cmd` and `claude.cmd` on the sandbox PATH so the sign-in buttons take the success path.
Only one sandbox runs at a time. Windows 11 24H2 also ships the `wsb` CLI (`wsb list`, `wsb stop --id <id>`,
`wsb exec`, `wsb share`); `wsb exec` returns only the exit code, so write output to the mapped `out` folder.

## Known gaps

- No installer or signing: the staged folder is portable and per-user.
- The Usage & Spend window (`--usage`, `--spending`) is not translated; the Windows tray never opens it.
- Kimi desktop session discovery, Cursor local app auth (`%APPDATA%\Cursor`), Kiro CLI local state (`%APPDATA%\kiro-cli`),
  and Antigravity local port discovery (`lsof`/`/proc`) are POSIX-only and do not read Windows installs yet.
