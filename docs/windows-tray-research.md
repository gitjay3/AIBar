---
summary: "Research on shipping a Windows tray app by reusing the Linux Qt desktop: Qt version/kit, per-user install, deployment, and Linux-only API replacements."
read_when:
  - Porting Integrations/Linux to Windows
  - Choosing a Windows tray/UI stack for CodexBar
  - Installing Qt or deploying a Qt build on Windows
---

# Windows 트레이 앱 조사 (Qt 리눅스 데스크톱 재사용)

조사일: 2026-11-27. 대상 브랜치: `windows-port`. 아래 내용은 모두 1차 출처(doc.qt.io, code.qt.io Qt 소스,
download.qt.io 저장소 메타데이터, learn.microsoft.com, GitHub 저장소)에서 확인했다. 확인하지 못한 항목은 마지막
"미확인 사항"에 따로 모았다.

> **구현 이후 달라진 점 (2026-11-30).** 이 문서는 구현 전 조사 기록이다. 현재 빌드·실행 방법은
> [windows.md](windows.md)를 따른다. 조사와 달라진 부분은 다음과 같다.
> - Qt는 aqtinstall 대신 공식 설치 프로그램으로 `%USERPROFILE%\Qt`에 설치했다. 스크립트 기본값도 이 경로다.
>   그래서 Python 설치는 필요 없었다.
> - 트레이 앱 실행 파일은 `codexbar-desktop.exe`가 아니라 `CodexBarTray.exe`다(CLI `codexbar.exe`와 대소문자만 다른
>   이름 충돌을 피함).
> - `package-desktop.ps1`이 만든 배포 폴더는 약 254 MB다. `codexbar.exe` 약 100 MB와 ICU 약 37 MB가 크다.
>   쓰지 않는 `opengl32sw.dll`(약 20 MB)과 `qmltooling`/`generic` 플러그인은 배포하지 않는다.
> - VC 런타임 DLL은 Swift 런타임 폴더의 DLL을 복사할 때 함께 들어간다(app-local 배포). windeployqt는
>   `VCINSTALLDIR`이 없어서 런타임을 복사하지 않는다는 경고만 낸다.

## 1. 요약 / 추천

**추천: `Integrations/Linux`의 Qt 6 앱을 그대로 Windows에서 빌드한다. 필요한 곳에만 `win32 { }` / `#ifdef Q_OS_WIN`
분기를 넣는다. 구성은 Qt 6.12.1 + `win64_msvc2022_64` 키트 + 기존 qmake `.pro`이다.**

- 이 앱의 Linux 전용 부분은 6~7곳뿐이다: D-Bus 알림, `getuid()`/`unistd.h`, `setsid`/`kill(-pid)`, XDG autostart
  `.desktop`, `xdg-terminal-exec`, Omarchy 테마 경로. 모두 Qt API나 짧은 Win32 호출로 바꿀 수 있다(3장 표 참고).
  QML과 `Shared/*.js`, `DesktopController`의 CLI 실행·파싱 로직, `QSystemTrayIcon`, `QLocalServer`, `QLockFile`은
  그대로 쓴다.
- 커뮤니티 포트(hinneslung/CodexBar-for-Windows)는 Swift + Win32로 트레이를 새로 작성했다. 그 결과
  `Sources/CodexBarWindows`가 Swift 파일 39개, 약 878 KB에 이르고 CLI는 WSL 안에서 실행한다. "새 코드 최소화,
  기존 앱 재사용"이라는 조건에 맞지 않는다.
- Swift + WinUI 3(swift-winrt)는 WinUI 바인딩 저장소가 아카이브되어 있어 선택지에서 제외한다.
- 설치는 모두 계정 전용으로 할 수 있다. Qt는 aqtinstall로 `%LOCALAPPDATA%\Programs\Qt`에 풀면 되고 관리자 권한도
  Qt 계정도 필요 없다. 다만 aqtinstall을 쓰려면 **Python이 필요한데, 이 PC에는 Microsoft Store 스텁(`WindowsApps\python.exe`)만
  있다.** 따라서 Python(또는 uv)을 계정 전용으로 설치하는 것부터 사용자 확인을 받아야 한다(AGENTS.md:
  "avoid adding dependencies or tooling without confirmation").
- MSVC 14.52의 "Clang 22 필요" STL 검사는 `__clang__`일 때만 동작하고, cl.exe 19.52는 통과한다. 그래서 Qt/qmake를
  cl.exe로 빌드할 때는 `_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH`가 필요 없다(2.1 참고).

## 2. 질문별 결론

### 2.1 Qt 버전과 Windows 키트

| 항목 | 결론 | 출처 |
| --- | --- | --- |
| 현재 지원 버전 | Qt 6.12(최신 6.12.1, 표준 지원 2031-09-30), 6.11(6.11.3, 2027-03-17), 6.8 LTS(6.8.9, "LTS, commercial only", 2029-10-08) | [Qt Releases](https://doc.qt.io/qt-6/qt-releases.html) |
| LTS 정책 | "Since Qt 6.8 LTS, every fourth minor Qt version gets additional LTS releases." 즉 6.8 다음 LTS는 6.12가 된다. 다만 표에는 6.12에 LTS 표기가 아직 없다. LTS 패치 릴리스는 "immediate access … limited to commercial customers"라서, 오픈소스 사용자에게 6.8.x 최신 패치는 내려오지 않는다 | 같은 페이지 |
| 최신 오픈소스 바이너리 | 저장소에 `qt6_6121`(2026-11-18)이 있다. 하위 키트는 `msvc2022_64`, `msvc2022_arm64_cross_compiled`, `mingw`, `llvm_mingw` 네 가지이고, **`msvc2026` 키트는 없다** | [download.qt.io …/qt6_6121/](https://download.qt.io/online/qtsdkrepository/windows_x86/desktop/qt6_6121/) |
| 지원 컴파일러 | x86_64는 "MSVC 2026, MSVC 2022, Mingw-w64 15.1", ARM64는 MSVC 2026/2022다. "Qt 6.12 will be the last version to support Windows 10." | [Supported Platforms](https://doc.qt.io/qt-6/supported-platforms.html), [Qt for Windows](https://doc.qt.io/qt-6/windows.html) |
| MSVC 2022 키트를 VS 2026(v145, 14.52) 링커로 쓰는 경우 | Microsoft는 v140~v145 사이의 바이너리 호환을 보장한다. 단 "the linker should only work with inputs built by build tools that are the same version (or earlier) as itself"라는 조건이 있다. v143으로 빌드된 Qt를 v145 링커로 링크하는 경우가 이 방향이므로 지원된다. 같은 문서에 따르면 런타임(Redistributable)은 "at least as new as the latest build tools used by any app component"여야 하고, `/GL`·`/LTCG` 객체끼리는 호환되지 않는다 | [C++ binary compatibility 2015-2026](https://learn.microsoft.com/en-us/cpp/porting/binary-compat-2015-2017) |
| STL 14.52와 Clang 22 문제 | 로컬 `VC/Tools/MSVC/14.52.37025/include/yvals_core.h:921-928`에서 `__clang__`이면 `__clang_major__ < 22`일 때 STL1000 오류를 내고, `_MSC_VER`면 `< 1952`일 때만 STL1001 오류를 낸다. cl.exe 14.52는 19.52이므로 **Qt+cl.exe 빌드에는 영향이 없다.** Swift(clang 21)에만 해당하는 문제다 | 로컬 헤더(설치된 Build Tools) |

**결론:** Qt **6.12.1 `win64_msvc2022_64`**를 쓴다. 이 PC는 x64이고 ARM64 빌드는 필요 없다. mingw/llvm-mingw 키트도 받을
수 있지만, 이미 설치된 MSVC Build Tools와 Swift CLI(MSVC 런타임)를 생각하면 MSVC 키트 하나로 맞추는 편이 단순하다.
6.12가 Windows 10을 지원하는 마지막 버전이라는 점도 기록해 둔다.

### 2.2 계정 전용 Qt 설치와 빌드 시스템

**aqtinstall(권장).** 명령 형식은 `aqt install-qt <host> <target> <version> [<arch>]`이고, `-O/--outputdir`로 설치 위치를
바꿀 수 있다. `aqt list-qt windows desktop --arch <ver>`로 어떤 arch가 있는지 미리 확인할 수 있다
([aqtinstall Getting Started](https://aqtinstall.readthedocs.io/en/stable/getting_started.html)). 설치는
`pip install aqtinstall`로 하고, 최신 릴리스는 3.3.0(2025-06-02)이며 Python 3.9 이상이 필요하다
([PyPI](https://pypi.org/project/aqtinstall/)).

```powershell
# 사전: 계정 전용 Python 필요 (현재 PC에는 Store 스텁만 있음 → 사용자 확인 후 설치)
python -m pip install --user aqtinstall
python -m aqt list-qt windows desktop --arch 6.12.1          # win64_msvc2022_64 존재 확인
python -m aqt install-qt windows desktop 6.12.1 win64_msvc2022_64 `
    --outputdir "$env:LOCALAPPDATA\Programs\Qt"
# 결과: %LOCALAPPDATA%\Programs\Qt\6.12.1\msvc2022_64\bin\qmake.exe, windeployqt.exe
```

- **추가 모듈(`-m`)은 필요 없다.** 6.12.1 MSVC 기본 패키지 `qt.qt6.6121.win64_msvc2022_64`의 `DownloadableArchives`에는
  `qtbase`, `qtsvg`, `qtdeclarative`, `qtdoc`, `qttools`, `qttranslations`, `opengl32sw`가 들어 있다. 앱이 쓰는 `core gui widgets
  network`(qtbase), `qml quick quickcontrols2`(qtdeclarative), `svg`(qtsvg)가 모두 기본에 포함된다. 압축 크기는
  277,553,802 B, 해제 후 크기는 2,586,581,976 B다
  ([Updates.xml](https://download.qt.io/online/qtsdkrepository/windows_x86/desktop/qt6_6121/qt6_6121_msvc2022_64/Updates.xml)).
- aqtinstall에는 6.12에서 바뀐 저장소 구조 관련 이슈 [#1047](https://github.com/miurahr/aqtinstall/issues/1047)이 있었고
  2026-11-22에 닫혔다. 이 이슈는 qtwebengine 같은 **extensions**에 관한 것이라 base 키트만 쓰는 이 앱과는 관계가 없어
  보인다. 그래도 3.3.0으로 6.12.1을 실제로 설치해 본 사람은 없으므로(미확인) `list-qt`를 먼저 돌려 확인한다.
- **공식 온라인 설치 프로그램:** Qt 문서는 패키지 매니저 경로를 "without requiring a Qt account"라고 설명한다. 온라인
  설치 프로그램에 계정이 필요하다는 명시적 문구는 찾지 못했다
  ([Get and Install Qt](https://doc.qt.io/qt-6/get-and-install-qt.html)). 계정이 필요 없고 스크립트로 돌릴 수 있다는 점에서
  aqtinstall이 이 조건에 더 맞는다.

**qmake와 CMake.** "You can still use qmake as a build tool for your applications."
([Build System Changes in Qt 6](https://doc.qt.io/qt-6/qt6-buildsystem.html)). Qt 자체는 CMake로 옮겨 갔지만 앱 빌드에는
qmake도 계속 지원된다. 현재 `.pro`는 18줄이고 CMake로 바꾸면 툴링 변경이 생기므로 **qmake를 유지한다.** 빌드는 MSVC
환경(`vcvars64.bat` 또는 VS Developer PowerShell)에서 `qmake` 다음 `nmake`를 실행한다
([MSVC 명령줄 빌드](https://learn.microsoft.com/en-us/cpp/build/building-on-the-command-line)).

### 2.3 배포 (windeployqt, VC 런타임)

- 권장 방법은 "The recommended and easiest way to deploy a Qt application on Windows is to use the windeployqt tool."이다.
  QML 앱이면 `--qmldir`을 넘긴다. 그러면 windeployqt가 qmlimportscanner로 import를 찾아 실행 파일 폴더에 복사한다. 예:
  `windeployqt.exe --qmldir .\qml .\build\MyApp.exe`
  ([Qt for Windows - Deployment](https://doc.qt.io/qt-6/windows-deployment.html)). 이 앱에 적용하면 다음과 같다.

  ```powershell
  & "$env:LOCALAPPDATA\Programs\Qt\6.12.1\msvc2022_64\bin\windeployqt.exe" `
      --release --qmldir Integrations\Linux\qml <out>\codexbar-desktop.exe
  ```
- **VC 런타임:** windeployqt는 기본적으로 컴파일러 런타임을 함께 복사한다(`--no-compiler-runtime`으로 끌 수 있다).
  Qt 문서는 "Only the official Microsoft Redistributable installer should be used for deployment on end-user systems"라고
  안내한다(같은 페이지).
  - 문제는 `vc_redist.x64.exe`가 **머신 전역 설치**라는 점이다. 비관리자 프롬프트에서 실행하면 UAC가 뜬다
    ([Redistributing Visual C++ Files](https://learn.microsoft.com/en-us/cpp/windows/redistributing-visual-cpp-files)).
    계정 전용 조건에 어긋난다.
  - 계정 전용으로 배포하는 방법은 Microsoft가 문서화한 **로컬(app-local) 배포**다. 런타임 DLL을 실행 파일 폴더에 둔다.
    Windows Update로 갱신되지 않아서 권장되지는 않는다
    ([Deployment in Microsoft C++](https://learn.microsoft.com/en-us/cpp/windows/deployment-in-visual-cpp)). 로컬 원본은
    `…\BuildTools\VC\Redist\MSVC\14.52.37025\x64\Microsoft.VC145.CRT`에 있다.
  - **이 PC에는** 이미 `C:\Windows\System32\vcruntime140.dll`, `msvcp140.dll` 14.52.37029.0이 있다. 툴셋이 14.52.37025라서
    "런타임 ≥ 최신 툴셋" 조건을 만족하므로, 개인 사용이라면 아무것도 추가로 설치할 필요가 없다.
- **배포 크기:** 실제로 측정하지 않았다(미확인). Qt를 설치하지 않는다는 조건 때문이다.

### 2.4 Linux 전용 기능의 Windows 대체

**알림.**
- `QSystemTrayIcon::showMessage`는 Windows에서 `Shell_NotifyIcon(NIM_MODIFY)`에 `NIF_INFO`를 넣어 호출하고, 타임아웃
  기본값은 10초다(Qt 소스 [qwindowssystemtrayicon.cpp:222-244](https://code.qt.io/cgit/qt/qtbase.git/tree/src/plugins/platforms/windows/qwindowssystemtrayicon.cpp?h=6.12)).
  Qt 문서에 따르면 Windows는 앱에 포커스가 있을 때 타임아웃 힌트를 대개 무시하고, 메시지 표시는 시스템 설정을 따르며
  "may not appear at all"이다([QSystemTrayIcon](https://doc.qt.io/qt-6/qsystemtrayicon.html)). Microsoft 문서에서는
  `NIF_INFO`를 balloon notification으로 정의하고, `uTimeout`은 Vista부터 쓰이지 않으며, 알림은 한 번에 하나씩 큐로 처리된다
  ([NOTIFYICONDATAW](https://learn.microsoft.com/en-us/windows/win32/api/shellapi/ns-shellapi-notifyicondataw)).
  - 이 앱에는 이것으로 충분하다. 현재 D-Bus 호출(`app_name`, 제목, 본문, 8000 ms)을 `tray.showMessage(title, body,
    QSystemTrayIcon::Information, 8000)` 한 줄로 바꾸면 된다. 트레이 아이콘이 화면에 떠 있어야 하므로, `showTray=false`이면
    알림도 나가지 않는다는 점은 감안해야 한다.
  - "진짜" 토스트(WinRT `ToastNotificationManager`)는 Microsoft 문서 기준으로 "Without a valid shortcut installed in the
    Start screen or in All Programs, you cannot raise a toast notification from a desktop app."이다. AppUserModelID를 넣은
    시작 메뉴 바로가기가 필요하다. 이 바로가기는 `%APPDATA%\Microsoft\Windows\Start Menu\Programs\`에 만들 수 있어서
    계정 전용으로도 가능하다
    ([Enable desktop toast with AppUserModelID](https://learn.microsoft.com/en-us/windows/win32/shell/enable-desktop-toast-with-appusermodelid)).
    C++/WinRT 헤더는 Windows SDK에 포함되어 있다
    ([Intro to C++/WinRT](https://learn.microsoft.com/en-us/windows/uwp/cpp-and-winrt-apis/intro-to-using-cpp-with-winrt)).
    로컬 SDK 10.0.26100에도 `cppwinrt\winrt\windows.ui.notifications.h`가 있다. 하지만 코드와 설치 단계가 늘어나므로
    **1단계에서는 `showMessage`만 쓰고 토스트는 보류한다.**

**QLocalServer.**
- Windows에서는 named pipe로 동작한다. 이름이 `\\.\pipe\`로 시작하지 않으면 Qt가 앞에 붙인다. `CreateNamedPipe`는
  `PIPE_REJECT_REMOTE_CLIENTS`, `PIPE_UNLIMITED_INSTANCES`로 호출되며 **`FILE_FLAG_FIRST_PIPE_INSTANCE`는 쓰지 않는다**
  (Qt 소스 [qlocalserver_win.cpp:148-159, 213-221](https://code.qt.io/cgit/qt/qtbase.git/tree/src/network/socket/qlocalserver_win.cpp?h=6.12)).
- `UserAccessOption`의 의미는 "Access is restricted to the same user as the process that created the socket."이다. Windows에서는
  같은 사용자라면 권한이 상승된 서버에 비상승 프로세스가 접속하는 것도 허용된다. `removeServer`는 Windows에서 아무 일도
  하지 않는다([QLocalServer](https://doc.qt.io/qt-6/qlocalserver.html)). 소스를 보면 이 옵션은 사용자 SID에
  `FILE_ALL_ACCESS`를 주는 DACL을 만든다(qlocalserver_win.cpp:116-117). 옵션 없이 기본 보안 설명자를 쓰면 Everyone에게 읽기
  권한이 생기므로([CreateNamedPipeW](https://learn.microsoft.com/en-us/windows/win32/api/namedpipeapi/nf-namedpipeapi-createnamedpipew))
  **지금 코드처럼 `UserAccessOption`을 유지해야 한다.**
- pipe 이름은 백슬래시를 제외한 어떤 문자든 쓸 수 있고 전체 길이는 최대 256자다(같은 MS 문서). 지금처럼 파일 경로
  (`…/desktop.sock`)를 넘기면 `\\.\pipe\C:/Users/...`가 되는데, 길이 제한을 생각하면 짧은 이름이 낫다. 예:
  `codexbar-desktop-<사용자 이름 해시>`.
- `FILE_FLAG_FIRST_PIPE_INSTANCE`가 없으므로 단일 인스턴스 보장은 지금처럼 `QLockFile`에 맡긴다. Windows 구현은
  `CreateFile` + `FILE_FLAG_DELETE_ON_CLOSE`를 쓰고, `OpenProcess`로 기존 PID가 살아 있는지 확인한다
  ([qlockfile_win.cpp](https://code.qt.io/cgit/qt/qtbase.git/tree/src/corelib/io/qlockfile_win.cpp?h=6.12)).

**로그인 시 자동 시작(계정 전용).**
- 방법은 `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run`에 "description-string=commandline" 값을 하나
  쓰는 것이다. 명령줄은 최대 260자이고, 시스템이 실행을 지연할 수 있다
  ([Run and RunOnce Registry Keys](https://learn.microsoft.com/en-us/windows/win32/setupapi/run-and-runonce-registry-keys)).
- Qt에서는 `QSettings("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run", QSettings::NativeFormat)`로
  읽고 쓸 수 있다([QSettings](https://doc.qt.io/qt-6/qsettings.html)). 값은 `"\"C:\...\codexbar-desktop.exe\" --background"`
  형태로 넣는다.
- Startup 폴더 바로가기(.lnk)는 COM `IShellLink`가 필요하다. Run 키 방식이 코드가 더 적다.
- 참고로 커뮤니티 포트는 PowerShell로 예약 작업("CodexBar Autostart")을 등록한다
  ([WindowsStartupTask.swift](https://github.com/hinneslung/CodexBar-for-Windows/blob/windows-native-app/Sources/CodexBarWindows/WindowsStartupTask.swift)).

**로그인용 터미널 열기.**
- `wt.exe`는 `%LOCALAPPDATA%\Microsoft\WindowsApps`에 있는 실행 별칭이고, `wt new-tab <commandline>` 형식으로 쓴다. 예:
  `wt new-tab cmd /k dir`
  ([Windows Terminal command line arguments](https://learn.microsoft.com/en-us/windows/terminal/command-line-arguments)).
  창을 유지하려면 `cmd /k`를 쓴다("keeps the command processor running")
  ([cmd](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/cmd)).
- 주의 1: Qt의 Windows `startDetached`는 부모에 콘솔이 없으면 `CREATE_NO_WINDOW`를 붙인다
  ([qprocess_win.cpp:927](https://code.qt.io/cgit/qt/qtbase.git/tree/src/corelib/io/qprocess_win.cpp?h=6.12)).
  - GUI 앱에서 `cmd.exe /k ...`를 그냥 `startDetached`하면 **창이 보이지 않는다.**
  - 해결책 하나는 `wt.exe`를 띄우는 것이다. wt는 GUI 앱이라 이 문제가 없다.
  - wt가 없을 때의 대안은 `QProcess` 인스턴스에 `setCreateProcessArgumentsModifier`로 `CREATE_NEW_CONSOLE`을 넣고 멤버
    `startDetached()`를 호출하는 것이다. 이 modifier는 Windows 전용이며 `callCreateProcess`에서 적용된다
    ([QProcess](https://doc.qt.io/qt-6/qprocess.html), qprocess_win.cpp:505-508).
- 주의 2: npm으로 설치한 `codex`/`claude`는 `.cmd` 배치 래퍼다. `QStandardPaths::findExecutable`은 PATHEXT를 붙여 찾으므로
  `.cmd`도 찾는다([QStandardPaths::findExecutable](https://doc.qt.io/qt-6/qstandardpaths.html#findExecutable)). 그런데
  QProcess 문서는 cmd.exe가 인자를 다르게 파싱하므로 배치 파일에 신뢰할 수 없는 인자를 넘기지 말라고 경고한다. 이 앱의
  인자는 provider(`codex`|`claude`)와 action(`login`|`logout`) 화이트리스트로 고정되어 있어(`DesktopController.cpp:495`) 위험이
  낮다.

**설정/상태 경로(QStandardPaths, Windows).**
- 경로표: `GenericConfigLocation`는 `C:/Users/<USER>/AppData/Local`, `AppLocalDataLocation`는 `…/AppData/Local/<APPNAME>`,
  `AppDataLocation`는 `…/AppData/Roaming/<APPNAME>`, `TempLocation`는 `…/AppData/Local/Temp`이다. 특히 **`RuntimeLocation`이
  `C:/Users/<USER>`(홈 디렉터리)다**([QStandardPaths](https://doc.qt.io/qt-6/qstandardpaths.html)).
- 지금 코드(main.cpp:78-80)를 그대로 쓰면 홈 바로 아래에 `codexbar-linux` 폴더가 생긴다. Windows에서는 lock 파일 위치로
  `AppLocalDataLocation`을 쓰고, 소켓은 pipe 이름을 쓴다.
- `GenericConfigLocation + "/codexbar/linux.json"`(DesktopController.cpp:133)은 `%LOCALAPPDATA%\codexbar\linux.json`이 되어
  그대로도 동작한다. 파일 이름은 그대로 두어도 되고 `desktop.json`으로 바꿔도 된다.

**다크 모드와 트레이 아이콘 테마.**
- `QStyleHints::colorScheme`은 Qt 6.5부터 있고 `colorSchemeChanged` 시그널을 낸다. `setColorScheme`은 6.8부터다
  ([QStyleHints](https://doc.qt.io/qt-6/qstylehints.html)).
- Windows 플랫폼 플러그인의 `darkmode` 기본값은 Qt 6.5부터 2다(다크 팔레트 적용)
  ([QGuiApplication](https://doc.qt.io/qt-6/qguiapplication.html)). Qt는 이 값을 레지스트리 `AppsUseLightTheme`에서 읽는다
  ([qwindowstheme.cpp:1277](https://code.qt.io/cgit/qt/qtbase.git/tree/src/plugins/platforms/windows/qwindowstheme.cpp?h=6.12)).
- Qt Quick Controls에는 Windows 11용 `FluentWinUI3` 스타일이 있다(Qt 6.8부터, 라이트/다크, Windows 테마 색 반영).
  Windows의 기본 스타일은 "Windows" 스타일이다
  ([FluentWinUI3](https://doc.qt.io/qt-6/qtquickcontrols-fluentwinui3.html),
  [Styles](https://doc.qt.io/qt-6/qtquickcontrols-styles.html)).
- 이 앱은 `QQuickStyle::setStyle("Fusion")`(main.cpp:108)을 쓴다. Fusion도 라이트/다크를 지원하므로 1단계에서는 그대로 두고,
  원한다면 `#ifdef Q_OS_WIN`에서만 `"FluentWinUI3"`를 쓴다.
- 트레이 아이콘은 Windows에서 16x16이고, 필요하면 Qt가 스케일한다(QSystemTrayIcon 문서). 이 앱은 64x64 pixmap을 그리므로
  문제가 없다.
- 작업 표시줄 테마(앱 테마와 별개)를 감지해 아이콘 색을 바꾸는 방법은 1차 문서로 확인하지 못했다(미확인 사항 참고).

**단일 인스턴스와 `getuid()` 대체.**
- Windows에는 `getuid()`가 없고 `QFileInfo::ownerId()`는 항상 `(uint)-2`를 돌려준다
  ([QFileInfo](https://doc.qt.io/qt-6/qfileinfo.html)). 그래서 main.cpp:79-84의 소유자 검사는 Windows에서 무의미하고 항상
  실패한다. 그 이유는 다음과 같다.
  - `%LOCALAPPDATA%`는 사용자 프로필 아래에 있어서 다른 사용자의 접근이 기본적으로 막혀 있다.
  - IPC 접근 제어는 pipe의 DACL(`UserAccessOption`)이 맡는다.
- 따라서 `#ifdef Q_OS_WIN`에서는 소유자·권한 검사를 건너뛰고, 단일 인스턴스는 `QLockFile`로 보장한다.
- `usleep(100000)`(main.cpp:96)은 `QThread::msleep(100)`으로 바꾸면 양쪽 플랫폼에서 공통으로 쓸 수 있다.

**자식 프로세스 정리(`setsid` / `kill(-pid)`).**
- `setChildProcessModifier`는 Unix 전용이다. Windows에서 `QProcess::kill()`은 `TerminateProcess`이고 자식 트리는 종료하지
  않는다([QProcess](https://doc.qt.io/qt-6/qprocess.html)).
- 트리 전체를 정리하려면 Job Object를 쓴다. job에 연결된 프로세스의 자식은 기본적으로 같은 job에 들어가고,
  `TerminateJobObject` 또는 `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`로 한꺼번에 종료할 수 있다
  ([Job Objects](https://learn.microsoft.com/en-us/windows/win32/procthread/job-objects)).
- 1단계에서는 `kill()`만 써도 동작은 한다. 다만 CLI가 띄운 provider 프로세스가 남을 수 있다.

**빌드 플래그와 서브시스템.**
- `.pro`의 `-Wall -Wextra`는 GCC/Clang용이다. MSVC의 `/Wall`은 기본으로 꺼진 경고까지 모두 켠다
  ([MSVC warning level](https://learn.microsoft.com/en-us/cpp/build/reference/compiler-option-warning-level)). Windows에서는
  `win32-msvc: QMAKE_CXXFLAGS += /W4`로 나누는 편이 맞다.
- `CONFIG += console`은 Win32 콘솔 앱을 만들고, `windows`는 GUI 앱을 만든다
  ([qmake Variable Reference](https://doc.qt.io/qt-6/qmake-variable-reference.html)). 콘솔 앱으로 두면 Run 키로 시작할 때
  콘솔 창이 뜬다.
- `windows` 서브시스템으로 바꾸면 `--snapshot` 같은 IPC 클라이언트 출력이 터미널에 보이지 않는다. 이때는
  `AttachConsole(ATTACH_PARENT_PROCESS)`로 부모 콘솔에 붙을 수 있다
  ([AttachConsole](https://learn.microsoft.com/en-us/windows/console/attachconsole)).

### 2.5 대안 비교

| 대안 | 상태(1차 출처) | 이 저장소 기준 평가 |
| --- | --- | --- |
| **Qt 6 재사용(추천)** | 위와 같음 | 기존 QML/JS/C++ 약 2,500줄을 재사용하고 플랫폼 분기만 추가한다. 툴링은 Qt 키트(계정 전용)와 Python(aqt 실행용)이 새로 필요하다 |
| Swift + WinUI 3 (swift-winrt) | `swift-winrt`는 활성 상태다(최근 push 2026-11-23, 태그 v0.1.396, README 기준 CI는 Swift 6.2). 하지만 **`swift-winui`와 `swift-windowsappsdk`는 archived**다(마지막 push 2025-10-16) ([swift-winrt](https://github.com/thebrowsercompany/swift-winrt), [swift-winui](https://github.com/thebrowsercompany/swift-winui), [swift-windowsappsdk](https://github.com/thebrowsercompany/swift-windowsappsdk)) | WinUI 바인딩이 유지보수되지 않는다. UI를 처음부터 다시 만들어야 하고, Windows App SDK 런타임 배포 문제도 따라온다. 제외 |
| Swift + Win32 직접(`Shell_NotifyIconW`) | 커뮤니티 포트가 이 방식이다. `import WinSDK`에 `Shell_NotifyIconW(NIM_ADD/NIM_SETVERSION/NIM_MODIFY)`를 쓴다 ([WindowsTrayApplication.swift:405-426](https://github.com/hinneslung/CodexBar-for-Windows/blob/windows-native-app/Sources/CodexBarWindows/WindowsTrayApplication.swift)). `Sources/CodexBarWindows`는 Swift 파일 39개, 878,492 B이고 그중 `WindowsPopupWindow.swift` 하나가 167 KB다. CLI는 WSL 안에서 실행한다. MIT 라이선스이고 최근 push는 2026-11-25다 ([repo](https://github.com/hinneslung/CodexBar-for-Windows)) | 추가 툴링은 없다(Swift만 쓴다). 대신 팝업 UI·설정·차트를 Win32로 새로 그려야 해서 코드량이 가장 많다. 이 포크는 네이티브 Windows CLI를 쓰므로 WSL 의존 구조도 맞지 않는다 |

**추천 근거:** 사용자 조건은 "새 코드 최소화, 기존 앱 재사용"이다. Qt 경로에서 새로 쓸 코드는 3장 표의 분기들(추정
100~200줄)과 빌드·배포 스크립트 하나뿐이다. 다른 두 경로는 UI 전체를 다시 구현해야 한다.

## 3. Linux 전용 코드와 Windows 대체 매핑

경로 기준: `Integrations/Linux/`.

| 위치 | 현재(Linux) | Windows 대체 |
| --- | --- | --- |
| `codexbar-linux.pro:1` | `QT += … dbus …` | `unix: QT += dbus`. Windows에서는 D-Bus를 빼고 알림을 `showMessage`로 대체한다 |
| `codexbar-linux.pro:2` | `CONFIG += c++17 console` | `win32: CONFIG -= console` + `CONFIG += windows`, 필요하면 `AttachConsole`(2.4) |
| `codexbar-linux.pro:11` | `QMAKE_CXXFLAGS += -Wall -Wextra` | `!win32-msvc: …` / `win32-msvc: QMAKE_CXXFLAGS += /W4` |
| `codexbar-linux.pro:12-14` | `/usr/local/bin` 설치 경로 | Windows는 `INSTALLS`를 쓰지 않는다. windeployqt 결과물을 `%LOCALAPPDATA%\Programs\CodexBar`에 복사한다(계정 전용) |
| `main.cpp:25`, `DesktopController.cpp:25` | `#include <unistd.h>` | `#ifndef Q_OS_WIN`으로 감싼다 |
| `main.cpp:78-84` | `RuntimeLocation`, `getuid()`, `ownerId()`, `0700` 권한 | Windows: `AppLocalDataLocation`에 lock 폴더를 두고 소유자 검사는 건너뛴다(`ownerId()`가 -2이기 때문, 2.4) |
| `main.cpp:85`, `DesktopController.cpp:389-391` | `desktop.sock` 경로, `UserAccessOption`, `removeServer` | 짧은 pipe 이름(예: `codexbar-desktop-<user>`)을 쓴다. `UserAccessOption`은 유지하고, `removeServer`는 Windows에서 no-op이라 그대로 둬도 무해하다 |
| `main.cpp:96` | `usleep(100000)` | `QThread::msleep(100)`(공통) |
| `main.cpp:105` | `setDesktopFileName(...)` | Windows에서는 의미가 없다. 그대로 둬도 무해하지만 동작은 확인하지 않았다(미확인) |
| `main.cpp:108` | `QQuickStyle::setStyle("Fusion")` | 유지한다. 선택적으로 Windows에서 `FluentWinUI3`를 쓴다 |
| `main.cpp:117-119` | Omarchy 테마(`XDG_STATE_HOME/omarchy/...`) | Windows에서는 해당 기능이 없다. 파일이 없으면 자동으로 건너뛰므로 그대로 둬도 되지만, 설정 UI의 "Follow Omarchy theme"(`qml/SettingsWindow.qml:168`)는 Windows에서 숨긴다 |
| `DesktopController.cpp:7-9`, `297-311` | `QDBusMessage` → `org.freedesktop.Notifications.Notify` | `QSystemTrayIcon::showMessage(title, body, Information, 8000)`. 트레이 객체를 controller에 넘기거나 시그널로 main에 전달한다. 실제 토스트는 AUMID와 바로가기가 필요해서 보류한다(2.4) |
| `DesktopController.cpp:23`, `36-42` | `<csignal>`, `::kill(-pid, SIGKILL)` | `#ifdef Q_OS_WIN`에서는 `process.kill()`만 쓴다(선택: Job Object) |
| `DesktopController.cpp:291`, `464` | `setChildProcessModifier([]{ ::setsid(); })` | Windows에서는 생략한다. 선택적으로 `setCreateProcessArgumentsModifier`와 Job Object를 쓴다 |
| `DesktopController.cpp:469-490` | `~/.config/autostart/com.steipete.CodexBar.desktop` 작성/`Hidden=` | `QSettings("HKEY_CURRENT_USER\\…\\CurrentVersion\\Run", NativeFormat)`에서 `CodexBar` 값을 `"\"<exe>\" --background"`로 쓰거나 지운다 |
| `DesktopController.cpp:494-509` | `xdg-terminal-exec --hold -- <cli> [auth] login` | `wt.exe new-tab cmd /k "<cli> [auth] login"`. wt가 없으면 `cmd.exe /k`에 `CREATE_NEW_CONSOLE` modifier를 쓴다. 오류 문구 "Install xdg-terminal-exec…"도 플랫폼별로 바꾼다 |
| `DesktopController.cpp:133` | `GenericConfigLocation/codexbar/linux.json` | 그대로 두면 `%LOCALAPPDATA%\codexbar\linux.json`이 되어 동작한다(이름 변경은 선택) |
| `install.py`, `package.py` | XDG `.desktop`, `~/.local/bin` 설치 | Windows용 PowerShell 스크립트를 별도로 둔다. 하는 일은 qmake, nmake, windeployqt 실행과 `%LOCALAPPDATA%\Programs\CodexBar` 복사다(`Scripts/windows/build.ps1` 패턴을 따른다) |

## 4. 미확인 사항

- **aqtinstall 3.3.0의 Qt 6.12.1 base 키트 설치 성공 여부:** 관련 이슈는 extensions에 관한 것이었다. 실제 설치는 해 보지
  않았다.
- **Qt 6.12가 LTS인지:** 정책 문구상으로는 6.12가 LTS 대상이지만, qt-releases 표에는 LTS 표기가 없다.
- **windeployqt 결과물 크기:** Qt를 설치하지 않았으므로 측정하지 못했다.
- **Windows 10/11이 `NIF_INFO` balloon을 토스트 형태로 보여 주는지, 알림 센터에 남는지, 발신자 이름이 어떻게 표시되는지:**
  Microsoft 1차 문서에서 명시적 설명을 찾지 못했다. 실기기에서 확인이 필요하다.
- **작업 표시줄의 라이트/다크(`SystemUsesLightTheme` 레지스트리 값):** Microsoft 공식 문서에서 이 값을 찾지 못했다. Qt는
  `AppsUseLightTheme`(앱 테마)만 읽는다. 트레이 아이콘 대비는 실기기에서 확인해야 한다.
- **Fusion 스타일이 Windows 다크 모드 팔레트를 그대로 따르는지:** 문서에 명시가 없다(`darkmode=2` 기본값만 확인했다).
- **Windows에서 `QGuiApplication::setDesktopFileName`의 부작용 유무:** 확인하지 않았다.
- **qmake의 MSVC 2026(`_MSC_VER` 1952) 인식:** 문서상 MSVC 2026 지원은 확인했지만, qmake win32-msvc mkspec과 nmake 빌드를
  이 PC에서 직접 돌려 보지는 않았다.
- **Qt 공식 온라인 설치 프로그램의 계정 요구 여부:** 문서에 명시가 없다.
