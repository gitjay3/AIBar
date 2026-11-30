# AIBar Windows 빌드의 GitHub Releases 배포 계획

다른 프로젝트의 배포 사례는 [windows-github-release-practices.md](windows-github-release-practices.md)에 정리했다. 이 문서는 그 결과를 바탕으로 AIBar에 적용할 파이프라인을 정하고, 각 결정의 근거를 1차 출처(GitHub Docs, Microsoft Learn, Qt·Inno Setup·SignPath 문서, 각 액션 저장소)에 연결한다. 확인 시점은 2026-11-30이다.

## 현재 상태

- **릴리스 워크플로** — `release.yml`은 `v*` 태그 푸시와 수동 실행으로 시작하는 macOS 중심 파이프라인이다. Linux CLI·데스크톱 빌드는 `workflow_call` 재사용 워크플로로 호출되고, 자산 목록과 발행 대상은 `release.json`에 `steipete/CodexBar`로 고정돼 있다. Windows 잡과 Windows 자산은 어느 워크플로에도 없다. [release.yml](../.github/workflows/release.yml#L4) · [release-cli.yml](../.github/workflows/release-cli.yml) · [release-linux-desktop.yml](../.github/workflows/release-linux-desktop.yml) · [release.json](../.github/release.json#L3)
- **워크플로 관례** — 최상위 `permissions: {}`와 잡별 최소 권한, `actions/*`의 커밋 SHA 고정, 플랫폼별 `payload-*` 아티팩트와 `.sha256` 파일을 쓴다. [release-linux-desktop.yml](../.github/workflows/release-linux-desktop.yml)
- **Windows 패키징** — `build.ps1`이 Swift CLI를 빌드하고, `package-desktop.ps1`이 qmake/nmake로 `AIBar.exe`를 빌드한 뒤 `windeployqt`, Swift 런타임 DLL 복사, CLI 디버그 정보 제거를 거쳐 `.build\windows-dist\AIBar\`를 만든다. ZIP 생성과 체크섬은 스크립트 밖에서 했다(로컬 `AIBar-0.85.1-windows-x64.zip`과 `.sha256`). 스크립트는 Qt를 `%USERPROFILE%\Qt\6.12.1\msvc2022_64`, Swift 툴체인·런타임을 `%LOCALAPPDATA%\Programs\Swift`에서 찾으므로, CI 러너의 설치 경로를 받는 인자가 필요하다. [package-desktop.ps1](../Scripts/windows/package-desktop.ps1#L8) · [Swift 런타임 탐색](../Scripts/windows/package-desktop.ps1#L68) · [llvm-strip 탐색](../Scripts/windows/package-desktop.ps1#L57) · [Windows 빌드 문서](windows.md)
- **런타임 구성** — 스테이징 폴더에는 `vcruntime140*.dll`, `msvcp140*.dll`이 앱 폴더에 함께 들어간다(로컬 배포). Microsoft는 로컬 배포한 C++ 런타임은 Windows Update가 갱신하지 못하므로 권장하지 않으며, 쓰는 경우 직접 갱신할 방법을 두라고 안내한다. [Microsoft C++ 배포](https://learn.microsoft.com/en-us/cpp/windows/deployment-in-visual-cpp)
- **버전** — `version.env`의 `MARKETING_VERSION=0.85.1`, `BUILD_NUMBER=179`. 패키징 스크립트가 이를 읽어 `VERSION` 파일로 넣는다. [version.env](../version.env) · [VERSION 기록](../Scripts/windows/package-desktop.ps1#L64)
- **자동 시작** — 현재 사용자 `HKCU\...\CurrentVersion\Run`의 `AIBar` 값에 실행 파일의 절대 경로를 기록한다. 포터블 폴더를 옮기면 이 경로가 깨지며, `--autostart disable` 명령으로 해제할 수 있다. [DesktopController.cpp](../Integrations/Linux/DesktopController.cpp#L544) · [main.cpp](../Integrations/Linux/main.cpp#L76)
- **업데이트 확인** — Qt/QML 코드에 릴리스나 새 버전을 조회하는 코드는 없다. Qt `network` 모듈은 이미 링크돼 있다. [codexbar-linux.pro](../Integrations/Linux/codexbar-linux.pro#L1)
- **공개 저장소** — `gitjay3/AIBar`는 공개 저장소이고, 기본 브랜치는 `main`, Windows 작업 브랜치는 `windows-port`이며 발행된 릴리스는 없다. [AIBar Releases](https://github.com/gitjay3/AIBar/releases)

## 권장 방식

### 1단계: 미서명 포터블 ZIP을 초안 릴리스로 올린다

> 구현(2026-11-30): [release-windows.yml](../.github/workflows/release-windows.yml), [package-desktop.ps1](../Scripts/windows/package-desktop.ps1)의 `-Version`/`-Archive`, [THIRD-PARTY-NOTICES.txt](../Scripts/windows/THIRD-PARTY-NOTICES.txt). 운영 절차는 [windows.md](windows.md#releases). 첫 실행(`windows-v0.85.1.1`)은 약 20분이 걸렸고, 그중 Swift CLI 컴파일이 약 15분이었다.
>
> 빌드 시간 최적화(2026-11-30):
> - **같은 커밋의 빌드 재사용:** `windows-port` 푸시마다 빌드·테스트하고 스테이징 폴더를 30일 아티팩트로 남긴다. 태그 실행은 같은 커밋의 성공한 실행에서 그 폴더를 받아 `VERSION`만 찍고 압축한다. 없으면 직접 빌드한다. meta/idb와 StyleCopAnalyzers의 릴리스 워크플로가 같은 방식(`gh run list --commit` → `gh run download`)이다. 캐시는 태그 실행이 다른 ref의 캐시를 복원할 수 없어 쓰지 않는다. [Dependency caching](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching) · [meta/idb release.yml](https://github.com/meta/idb/blob/main/.github/workflows/release.yml) · [StyleCopAnalyzers release.yml](https://github.com/DotNetAnalyzers/StyleCopAnalyzers/blob/master/.github/workflows/release.yml)
> - **버전을 실행 시점에 읽기:** `AIBar.exe`도 CLI처럼 옆의 `VERSION` 파일을 읽으므로 태그 전에 만든 바이너리를 그대로 쓸 수 있다.
> - **CLI 디버그 정보 생략:** release 빌드에 `-debug-info-format none`을 쓴다. 로컬 측정(각 1회)에서 345초 → 327초, `codexbar.exe`는 strip 후 32 MB → 18.6 MB였고 `llvm-strip` 단계가 없어졌다. SwiftFormat과 compnerd의 Windows 릴리스 워크플로가 같은 플래그를 쓴다. [SwiftFormat windows_release.yml](https://github.com/nicklockwood/SwiftFormat/blob/main/.github/workflows/windows_release.yml) · [compnerd/tcrun release.yml](https://github.com/compnerd/tcrun/blob/main/.github/workflows/release.yml)
> - **기본 브랜치를 `windows-port`로 변경:** `workflow_dispatch`는 기본 브랜치에 파일이 있어야 동작한다. 함께 활성화된 업스트림 `CI`·`Release`·`Monitor Upstream Changes`는 저장소 설정에서 비활성화했다.
> - 제외: NoAsserts 툴체인(swift.org의 Windows용 배포 없음), Swift 컴파일 캐시(SE-0547, SwiftPM 미지원), 더 큰 러너(유료), Defender·Dev Drive(표준 러너에서 효과 없음).
>
> 실측(2026-11-30, `windows-2025`):
>
> | 실행 | 종류 | Swift 설치 | Qt 설치 | 빌드 | 전체 |
> | --- | --- | --- | --- | --- | --- |
> | [46402186292](https://github.com/gitjay3/AIBar/actions/runs/46402186292) | 태그, 최적화 전 | 1분 27초 | 1분 52초 | 15분 56초 | 약 20분 |
> | [46408036782](https://github.com/gitjay3/AIBar/actions/runs/46408036782) | 브랜치, 캐시 없음 | 1분 40초 | 1분 41초 | 14분 39초 | 18분 32초 |
> | [46411067708](https://github.com/gitjay3/AIBar/actions/runs/46411067708) | 태그, 빌드 재사용 | — | — | — | 57초 |
> | [46418853901](https://github.com/gitjay3/AIBar/actions/runs/46418853901) | 브랜치, Swift·Qt 캐시 적중 | 1분 45초 | 1분 11초 | 21분 20초 | 24분 51초 |
>
> - 코드가 사실상 같은데 빌드가 14분 39초와 21분 20초로 갈렸다. 무료 러너마다 CPU 성능이 달라, 브랜치 빌드는 15~25분으로 잡는다. 태그 실행은 컴파일하지 않으므로 영향이 없다.
> - Swift 툴체인 캐시(약 2 GB)는 적중해도 설치 시간이 줄지 않았다. 시간이 다운로드가 아니라 설치 자체에 든다. Qt 캐시는 30초를 줄였다.
> - 추가로 검토하고 쓰지 않은 방법: WMO 끄기(약 20% 단축 사례가 있지만 Swift 6.4 기본 빌드 시스템과 충돌해 되돌린 프로젝트가 있다), `.build` 캐시(체크아웃이 파일 수정 시간을 바꿔 모듈을 다시 컴파일한다), `windows-11-arm`(사양이 같고 기본 디스크가 느리다), 자체 호스팅 러너(GitHub가 공개 저장소에는 거의 쓰지 말라고 한다). [Secure use](https://docs.github.com/en/actions/reference/security/secure-use) · [GitHub 호스팅 러너](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
>
> 보안 점검은 [windows-release-security.md](windows-release-security.md).

| 항목 | 결정 |
| --- | --- |
| 워크플로 파일 | `.github/workflows/release-windows.yml` (기존 `release-*.yml` 이름 규칙을 따른다) |
| 트리거 | `push: tags: ['windows-v*']` + `workflow_dispatch`(입력 `dry_run` 기본값 `true`) |
| 태그 | `windows-v<MARKETING_VERSION>.<N>` 예: `windows-v0.85.1.1`. `N`은 Windows 리비전으로 1부터 시작하고, 같은 앱 버전을 Windows만 다시 낼 때 1씩 올리며, `MARKETING_VERSION`이 바뀌면 1로 돌아간다. 근거는 아래 「태그 규칙」 참고. |
| 빌드 러너 | `windows-2025` 고정(`windows-latest` 대신), x64 1종 |
| 산출물 | `AIBar-<X.Y.Z.N>-windows-x64.zip` 하나. SHA-256은 GitHub가 첨부 파일마다 자동으로 계산해 보여 주므로 `SHA256SUMS`는 만들지 않는다. |
| 릴리스 | `gh release create windows-v<X.Y.Z.N> --draft --verify-tag --title "AIBar <X.Y.Z> for Windows"`로 정식 릴리스 초안 생성 후 파일 첨부, 사람이 확인하고 공개(`N`이 2 이상이면 제목에 `(<N>)`을 붙인다) |
| 서명 | 1단계는 미서명. 릴리스 본문과 README에 SmartScreen 경고(「추가 정보 → 실행」)와 첨부 파일 옆 SHA-256 확인 방법을 적는다. |

잡 구성은 다음과 같다.

1. **`build`** (`windows-2025`, `permissions: contents: read, actions: read`) — 태그 커밋을 checkout하고 태그가 `version.env`와 맞는지 확인한다(별도 검증 잡을 두지 않는다). Swift는 `compnerd/gha-setup-swift`(캐시 꺼짐, 설치 직후 `Get-AuthenticodeSignature`로 Apple Inc. 서명 확인)로, Qt는 `jurplel/install-qt-action@v4`(`cache: true`)로 설치한다. `package-desktop.ps1 -QtDir`을 호출하고, ZIP에 `LICENSE`와 서드파티 고지를 넣는다. ZIP은 Windows 내장 `tar.exe`로 만들고 `payload-windows-x64` 아티팩트로 올린다.
2. **`release`** (`ubuntu-24.04`, `permissions: contents: write, id-token: write, attestations: write`, `dry_run`이면 건너뜀) — 아티팩트를 받아 `actions/attest@v4`로 ZIP의 빌드 출처 증명을 만들고 정식 릴리스 초안을 생성한다. `download-artifact`가 업로드 시 기록된 다이제스트를 자동으로 검증하므로 해시 재확인 단계는 두지 않는다. 쓰기 권한은 이 잡에만 둔다.
3. **공개(수동)** — 초안에서 ZIP을 내려받아 해시를 대조하고, Windows Sandbox에서 트레이·CLI를 확인한 뒤 웹에서 공개한다. 공개 전에 저장소 설정에서 release immutability를 켜 둔다.

스크립트 쪽 준비: `package-desktop.ps1`에 Swift 툴체인·런타임 경로 인자(또는 `SDKROOT`/`PATH`에서 탐색), ZIP 생성 단계, `LICENSE`·Qt 고지 복사를 추가한다. 러너에는 Visual Studio 2026과 Windows SDK 10.0.26100이 설치돼 있어, `build.ps1`의 MSVC STL/Clang 버전 우회 플래그가 그대로 통하는지 첫 드라이런에서 확인해야 한다. [러너 이미지 구성](https://github.com/actions/runner-images/blob/main/images/windows/Windows2025-VS2026-Readme.md) · [build.ps1](../Scripts/windows/build.ps1)

### 2단계: 코드 서명을 추가한다

서명 경로가 정해지면 `build` 잡에서 `AIBar.exe`, `codexbar.exe`를 서명한 **뒤** ZIP을 만든다. 서명 후 파일을 수정하면 서명이 깨질 수 있다. 후보는 SignPath Foundation(무료, 게시자 표시는 SignPath Foundation)과 Azure Artifact Signing(유료, 본인·조직 이름)이며 조건은 [항목별 근거 4](#4-코드-서명과-smartscreen)에 정리했다. 서명은 SmartScreen 경고를 즉시 없애지 않으므로, 릴리스 노트의 "처음 실행 시 경고" 안내는 유지한다. [SmartScreen 평판](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation)

### 3단계: 설치 파일, WinGet, 업데이트 알림

- **설치 파일** — Inno Setup에 `PrivilegesRequired=lowest`를 지정해 항상 현재 사용자 범위로만 설치한다. 산출물 `AIBar-<ver>-windows-x64-setup.exe`를 ZIP과 함께 첨부한다. 제거 시 `AIBar.exe --autostart disable`로 Run 값을 정리하고, 설치 경로가 고정되므로 자동 시작 경로 문제도 줄어든다.
- **WinGet** — 첫 버전은 `wingetcreate new`로 수동 제출하고(`InstallerType: inno`, `Scope: user`), 이후 버전은 릴리스 `published` 이벤트에서 `vedantmgoyal9/winget-releaser`로 자동 PR을 만든다.
- **업데이트 확인** — GitHub REST `GET /repos/gitjay3/AIBar/releases/latest`를 하루 1회 이하로 조회해 새 버전이 있으면 트레이 알림과 릴리스 페이지 링크만 보여 준다. 자동 다운로드·교체는 하지 않는다.

## 항목별 근거

### 1. Windows 러너에서 Qt 6 + Swift 빌드

- 표준 GitHub 호스팅 러너는 공개 저장소에서 무료·무제한이다. x64 레이블은 `windows-latest`, `windows-2025`, `windows-2025-vs2026`, `windows-2022`, ARM64는 `windows-11-arm`이다. `-latest`는 GitHub가 제공하는 최신 안정 이미지를 가리키며 바뀔 수 있으므로 버전을 고정한다. [GitHub 호스팅 러너](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
- `windows-2025` 이미지에는 Swift와 Qt가 없고, Visual Studio Enterprise 2026과 Windows SDK 10.0.26100이 있다. [러너 이미지 구성](https://github.com/actions/runner-images/blob/main/images/windows/Windows2025-VS2026-Readme.md)
- Qt: `jurplel/install-qt-action@v4`는 aqtinstall로 Qt를 설치하며 `host: windows`, `arch: win64_msvc2022_64`(Qt 6.8 이상, x64), `cache: true`로 자동 캐시한다. 기본값은 캐시 꺼짐이다. Qt 6.12.1의 정확한 `arch` 값은 첫 실행에서 확인한다. [install-qt-action](https://github.com/jurplel/install-qt-action)
- Swift: swift.org는 Windows 설치 방법으로 `winget install --id Swift.Toolchain -e`를 안내하고 현재 버전은 6.4.3이다(로컬 툴체인과 같다). GitHub Actions용으로는 Windows 전용인 `compnerd/gha-setup-swift`가 `swift-version`/`swift-build` 입력을 받는다. README에는 캐시와 Swift 6 예시가 없고 릴리스 태그도 없으므로 커밋 SHA로 고정한다. `swift-actions/setup-swift`는 README의 Windows 지원 표기가 서로 엇갈린다. [Swift Windows 설치](https://www.swift.org/install/windows/) · [gha-setup-swift](https://github.com/compnerd/gha-setup-swift) · [setup-swift](https://github.com/swift-actions/setup-swift)
- `windeployqt`는 Qt 라이브러리·플러그인·QML 모듈을 모으지만, Qt bin 밖의 서드파티 DLL(여기서는 Swift 런타임)은 찾지 못하므로 따로 복사해야 한다. MSVC 릴리스 빌드에서는 공식 VC++ 재배포 패키지 사용을 전제로 한다. [Qt Windows 배포](https://doc.qt.io/qt-6/windows-deployment.html)

### 2. 초안 릴리스, 권한, 불변 릴리스, 태그

- `gh release create --draft`는 공개하지 않고 초안으로 저장한다. `--verify-tag`는 원격에 태그가 없으면 중단하고, 이 옵션이 없으면 기본 브랜치에서 태그를 새로 만든다. 파일은 `'path#표시 이름'` 형식으로 레이블을 붙여 첨부할 수 있다. [gh release create](https://cli.github.com/manual/gh_release_create)
- `softprops/action-gh-release@v3`도 쓸 수 있다(`contents: write` 필요). 기존 초안을 재사용할 때 `draft: true`를 생략하면 파일 업로드 후 초안이 공개된다. [action-gh-release](https://github.com/softprops/action-gh-release) 이 저장소는 이미 `gh`와 Python 스크립트로 릴리스를 다루므로 별도 액션 없이 `gh`를 권장한다.
- 릴리스를 만들려면 `GITHUB_TOKEN`에 `contents: write`가 필요하며, `permissions: {}`로 기본 권한을 모두 끌 수 있다. [워크플로 문법 — permissions](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)
- 불변 릴리스는 공개 후 자산과 태그를 바꾸거나 지울 수 없게 한다. 제목·본문·프리릴리스·최신 지정은 계속 수정할 수 있다. 기본값은 꺼져 있고 저장소 Settings → Releases에서 켜며 이후 릴리스에만 적용된다. 불변 릴리스를 지우면 태그는 삭제할 수 있지만 같은 태그 이름은 다시 쓸 수 없다. GitHub는 초안으로 만들고 자산을 모두 첨부한 뒤 공개하라고 권장한다. [불변 릴리스](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases) · [릴리스 변경 방지 설정](https://docs.github.com/en/code-security/how-tos/secure-your-supply-chain/establish-provenance-and-integrity/prevent-release-changes) · [릴리스 관리](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)
- 태그: 같은 `v*` 태그에 Windows 잡을 추가하면 upstream용 macOS 공증·Sparkle·Homebrew 파이프라인과 결합돼 포크에서 실행할 수 없다. 별도 접두사 `windows-v*`가 단순하다. `push` 워크플로는 기본 브랜치에 병합되지 않아도 실행되지만, `workflow_dispatch`는 워크플로 파일이 기본 브랜치에 있어야 동작한다. 초안에서 공개된 프리릴리스는 `prereleased`가 아닌 `published` 이벤트로만 잡힌다. [워크플로를 트리거하는 이벤트](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows)

#### 태그 규칙 (2026-11-30 확인)

- **선례: Git for Windows.** 업스트림(Git) 버전을 따라가는 Windows 전용 포크로 AIBar와 구조가 같다. 태그는 `v<업스트림 버전>.windows.<N>`이고, 같은 업스트림 버전을 Windows만 다시 낼 때 `N`을 올린다(`v2.56.0.windows.1` → `.2` → `.3` → `.4`, 이어서 `v2.56.1.windows.1`). 프리릴리스는 `v2.56.0-rc2.windows.1`처럼 업스트림 쪽에 붙는다. 릴리스 제목은 `Git for Windows 2.56.1`이고 재빌드는 `2.56.0(3)`처럼 괄호로 표시한다. [Git for Windows 릴리스 목록](https://github.com/git-for-windows/git/releases)
- **`v` 접두사는 쓰지 않는다.** macOS `release.yml`은 `push: tags: ['v*']`로 시작하고, `validate`가 `RELEASE_TAG`와 `version.env`의 일치를 확인한다. 이 포크에는 Apple 서명 비밀값도 없으므로 `v0.85.1.windows.1` 같은 태그는 macOS 워크플로를 실행시켜 매번 실패한다. 피하려면 업스트림 파일에 `'!v*.windows.*'` 제외 패턴을 넣어야 하고, 이는 업스트림 동기화 때 충돌 지점이 된다. `windows-v` 접두사는 `v*`에 매칭되지 않으므로 업스트림 파일을 건드리지 않는다. 태그 필터는 `refs/tags/` 아래 이름 전체에 glob을 적용하며 `!` 제외 패턴은 순서대로 평가된다. [release.yml](../.github/workflows/release.yml#L4) · [release.py 태그 검증](../.github/scripts/release.py#L169) · [워크플로 문법: 태그 필터](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)
- **재빌드 표시에 하이픈을 쓰지 않는다.** SemVer에서 `-` 뒤는 프리릴리스 식별자라 `0.85.1-2`는 `0.85.1`보다 **낮은** 버전으로 정렬된다. `+` 빌드 메타데이터는 우선순위 비교에서 무시되므로 재빌드를 구분하지 못한다. 그래서 `.N`을 네 번째 숫자로 붙인다. [SemVer 9–11항](https://semver.org/)
- **네 자리 숫자는 Windows 버전 형식과 맞는다.** `0.85.1.1`은 실행 파일의 `FILEVERSION`(16비트 숫자 4개)과 WinGet `PackageVersion`에 그대로 쓸 수 있어, 3단계 WinGet·업데이트 확인에서 버전 문자열을 변환할 필요가 없다. [VERSIONINFO 리소스](https://learn.microsoft.com/en-us/windows/win32/menurc/versioninfo-resource)
- **불변 릴리스를 켜도 안전하다.** 불변 릴리스는 공개 후 태그와 자산을 잠그고, 릴리스를 지운 뒤에도 같은 태그 이름을 다시 쓸 수 없게 한다. 이 규칙에서는 고칠 일이 생기면 항상 `N`을 올린 새 태그를 내므로 이름을 재사용할 일이 없다. 초안 상태에서는 아직 잠기지 않으므로 초안에서 자산을 모두 확인한 뒤 공개한다. [불변 릴리스](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases)
- **정식 릴리스와 Latest.** `/releases/latest`는 초안·프리릴리스를 뺀 릴리스 중 `created_at`(릴리스 커밋 날짜)이 가장 최근인 것을 돌려주고 SemVer는 보지 않는다. 이 저장소의 릴리스는 Windows 하나뿐이므로 새 태그를 새 커밋에 붙이면 Latest가 자연스럽게 따라온다. 오래된 커밋에 태그를 붙여 재빌드하면 Latest가 바뀌지 않을 수 있으므로 `make_latest`를 확인한다. [최신 릴리스 조회](https://docs.github.com/en/rest/releases/releases#get-the-latest-release)
- **비교 사례.** OBS는 `33.0.3`/`33.0.0-rc3`(접두사 없음), Ollama는 `v0.40.19`/`v0.40.20-rc0`처럼 단일 제품이라 재빌드 카운터가 없다. 플랫폼 하나만 따로 다시 내는 구조에는 Git for Windows 방식이 맞는다. [OBS 릴리스](https://github.com/obsproject/obs-studio/releases) · [Ollama 릴리스](https://github.com/ollama/ollama/releases)

### 3. 무결성: 체크섬과 증명

- GitHub는 2025-06부터 릴리스 첨부 파일마다 SHA-256 다이제스트를 업로드 시점에 계산해 UI·REST·GraphQL·`gh`에 보여 준다. 그래서 별도 `SHA256SUMS` 파일은 두지 않고, 사용자는 `Get-FileHash` 결과를 파일 옆 값과 대조한다. Actions 아티팩트도 `upload-artifact`가 다이제스트를 기록하고 `download-artifact`가 자동으로 검증한다. [릴리스 자산 다이제스트](https://github.blog/changelog/2025-06-03-releases-now-expose-digests-for-release-assets/) · [아티팩트 다이제스트](https://github.blog/changelog/2025-03-18-github-actions-now-supports-a-digest-for-validating-your-artifacts-at-runtime/)
- 아티팩트 증명은 소비자가 검증할 때만 의미가 있다. GitHub는 증명을 만드는 것만으로는 보안상 이점이 없다고 명시한다. AIBar는 서명 전까지 출처를 보여 줄 수단이 이것뿐이고 비용이 한 단계라 유지하며, 릴리스 본문에 `gh attestation verify` 명령을 적는다. [아티팩트 증명 개념](https://docs.github.com/en/actions/concepts/security/artifact-attestations)
- 아티팩트 증명은 현재 모든 GitHub 요금제의 공개 저장소에서 쓸 수 있다(Free·Pro·Team은 공개 저장소 한정). `actions/attest-build-provenance` v4는 `actions/attest`를 감싼 래퍼이고, 새로 만들 때는 `actions/attest`를 쓰라고 안내한다. 필요한 권한은 `id-token: write`, `contents: read`, `attestations: write`이고, 검증은 `gh attestation verify <파일> -R gitjay3/AIBar`이다. 공개 저장소의 증명은 Sigstore 공개 인스턴스의 투명성 로그에 기록된다. [attest-build-provenance](https://github.com/actions/attest-build-provenance) · [아티팩트 증명 사용](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/use-artifact-attestations) · [아티팩트 증명 개념](https://docs.github.com/en/actions/concepts/security/artifact-attestations)
- 불변 릴리스를 공개하면 태그·커밋 SHA·자산에 대한 릴리스 증명이 자동 생성된다. 사용자는 `gh release verify windows-v0.85.1.1`과 `gh release verify-asset windows-v0.85.1.1 <파일>`로 확인한다. [릴리스 무결성 확인](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/verifying-the-integrity-of-a-release)

### 4. 코드 서명과 SmartScreen

- **미서명** — 다운로드한 파일을 실행하면 "Windows protected your PC" 경고가 뜨고 사용자가 "Run anyway"를 눌러야 한다. 기업 정책은 실행 자체를 막을 수 있다. 평판은 버전마다 0에서 다시 쌓인다. Windows 11의 Smart App Control은 평판이 없는 미서명 파일의 실행을 막는다. [SmartScreen 평판](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation)
- **서명** — OV/EV 인증서로 서명해도 처음에는 "인식되지 않은 앱" 경고가 뜨지만 게시자 이름이 표시된다. 같은 게시자 ID로 서명하면 인증서 평판이 다음 버전으로 이어질 수 있다. EV 인증서는 더 이상 SmartScreen을 우회하지 않는다. 경고가 사라지는 기준은 공개되지 않았으며 수 주와 수백 건의 정상 설치가 걸릴 수 있다. [SmartScreen 평판](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation)
- **Azure Artifact Signing**(구 Trusted Signing) — Microsoft가 Store 외부 배포에 권장하는 관리형 서명 서비스로, 가격은 월 $9.99부터다. 무료·체험·후원 Azure 구독은 지원하지 않는다. 공개 신뢰 인증서는 한국을 포함한 국가의 **조직**에 발급되지만, **개인 개발자**는 미국·캐나다 거주자만 가능하다. 인증서 CN은 검증된 법적 이름이며 임의로 바꿀 수 없다. 신원 확인에는 1~30영업일이 걸린다. GitHub Actions용 `azure/artifact-signing-action`이 있다. [SmartScreen 평판(가격)](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation) · [빠른 시작(자격 요건)](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart) · [FAQ](https://learn.microsoft.com/en-us/azure/artifact-signing/faq) · [서명 통합](https://learn.microsoft.com/en-us/azure/artifact-signing/how-to-signing-integrations)
- **SignPath Foundation** — OSS 프로젝트에는 무료다. 조건: 상업적 이중 라이선스가 없는 OSI 승인 라이선스(MIT 해당), 저장소를 소유하고 개발·유지보수하는 팀, 자체 소스에서 검증 가능한 자동 빌드, 모든 구성원의 MFA, 작성자·리뷰어·승인자 역할과 릴리스마다 수동 승인, 홈·다운로드 페이지의 "Code signing policy" 게시, 데이터를 외부로 보내는 경우 개인정보 처리방침. 인증서는 SignPath Foundation 명의로 발급되므로 게시자 이름도 SignPath Foundation으로 표시된다. 약관 페이지는 초안으로 표시돼 있다. [SignPath Foundation 약관](https://signpath.org/terms) · [SignPath Foundation](https://signpath.org/)
- SignPath의 GitHub 연동은 `signpath/github-action-submit-signing-request`로, `actions/upload-artifact` v4 이상으로 올린 아티팩트 ID를 넘긴다. OSS 프로젝트는 서명 요청까지의 모든 잡이 GitHub 호스팅 러너에서 실행돼야 한다. [SignPath GitHub 연동](https://docs.signpath.io/trusted-build-systems/github)
- AIBar는 upstream 포크이므로 "자체 소스" 조건을 SignPath가 어떻게 판단하는지 신청 전에 확인해야 한다. 앱이 각 제공자 API와 통신하므로 개인정보 처리방침도 준비해야 한다.

### 5. 설치 파일과 포터블 ZIP

- **Inno Setup** — `PrivilegesRequired=lowest`이면 관리자가 실행해도 권한 상승을 요청하지 않고 항상 비관리자 모드로 설치한다. 이 모드에서 `auto` 경로 상수는 사용자 경로로, `HKA`와 제거 정보 루트는 `HKEY_CURRENT_USER`로 바뀐다. `SignTool` 지시문으로 설치 파일과 제거 프로그램을 컴파일 시점에 서명한다. [PrivilegesRequired](https://jrsoftware.org/ishelp/topic_setup_privilegesrequired.htm) · [관리자/비관리자 설치 모드](https://jrsoftware.org/ishelp/topic_admininstallmode.htm) · [SignTool](https://jrsoftware.org/ishelp/topic_setup_signtool.htm)
- **MSIX** — 모든 MSIX 패키지는 설치 전에 서명돼야 하므로 2단계 이전에는 쓸 수 없다. 패키지 앱의 레지스트리 쓰기는 사용자별 가상 하이브로 가고 설치 폴더는 읽기 전용이다. 현재의 HKCU Run 자동 시작 방식을 그대로 쓸 수 있는지 다시 설계·검증해야 한다. [MSIX 개요](https://learn.microsoft.com/en-us/windows/msix/overview) · [MSIX 컨테이너화](https://learn.microsoft.com/en-us/windows/msix/msix-containerization-overview)
- **WiX(MSI)** — WinGet은 MSI/WIX를 지원하지만, 이 계획에서는 사용자 범위 설치 파일 하나만 필요하므로 Inno보다 나은 점을 확인하지 못했다. [WinGet 지원 설치 형식](https://learn.microsoft.com/en-us/windows/package-manager/winget/)
- **포터블 ZIP** — 설치 없이 실행할 수 있고 사용자 범위 원칙에도 맞다. 다만 자동 시작이 절대 경로를 기록하므로 폴더를 옮기면 다시 켜야 하고, 앱 폴더의 VC++ 런타임은 직접 갱신해야 한다. [DesktopController.cpp](../Integrations/Linux/DesktopController.cpp#L550) · [Microsoft C++ 배포](https://learn.microsoft.com/en-us/cpp/windows/deployment-in-visual-cpp)

### 6. WinGet

- 제출은 `microsoft/winget-pkgs`에 매니페스트 PR을 올리는 방식이다. 자동 검증(Defender 포함 여러 백신 검사, 설치·제거 테스트) 후 모더레이터가 검토한다. 요구 사항: 관리자·비관리자 모두에서 정상 설치·제거, 무인(silent) 설치 지원, 게시자의 배포 위치에서 직접 받는 HTTPS `InstallerUrl`. 정책 문서에는 코드 서명 요구 사항이 없다. [저장소 제출](https://learn.microsoft.com/en-us/windows/package-manager/package/repository) · [WinGet 정책](https://learn.microsoft.com/en-us/windows/package-manager/package/windows-package-manager-policies) · [매니페스트 작성](https://learn.microsoft.com/en-us/windows/package-manager/package/manifest)
- ZIP도 지원 형식이다. 이 경우 `NestedInstallerType`과 `NestedInstallerFiles`가 필요하고, `portable`이 아니면 중첩 설치 파일은 하나만 둘 수 있다. `Scope`로 user/machine을 구분한다. [installer 매니페스트 스키마 1.12.0](https://github.com/microsoft/winget-pkgs/blob/master/doc/manifest/schema/1.12.0/installer.md) · [WinGet 지원 설치 형식](https://learn.microsoft.com/en-us/windows/package-manager/winget/)
- `wingetcreate`는 `new`/`update`와 `--submit`으로 PR을 만들고, CI에서는 `WINGET_CREATE_GITHUB_TOKEN`으로 클래식 PAT를 넘긴다. [winget-create](https://github.com/microsoft/winget-create)
- `vedantmgoyal9/winget-releaser`는 이미 한 버전 이상 등록된 패키지만 갱신한다. 클래식 PAT(`public_repo`, `workflow`)와 `winget-pkgs` 포크가 필요하며, fine-grained PAT는 지원하지 않는다. 기본 버전은 태그에서 `v`만 뗀 값이므로 `windows-v` 접두사를 쓰면 버전을 직접 넘겨야 한다. README는 `@main` 대신 커밋 SHA 고정을 권장한다. [winget-releaser](https://github.com/vedantmgoyal9/winget-releaser)
- AIBar의 `InstallerUrl`은 `github.com/gitjay3/AIBar/releases/download/...`이므로 게시자 배포 위치 요건에 맞는다.

### 7. 업데이트 확인

- **GitHub Releases API** — `GET /repos/{owner}/{repo}/releases/latest`는 초안과 프리릴리스를 제외한 가장 최근 릴리스를 돌려준다. 프리릴리스로만 배포하는 동안에는 이 엔드포인트가 404를 반환하거나 이전 정식 릴리스를 가리킨다. 비인증 요청은 IP당 시간당 60회로 제한된다. [최신 릴리스](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) · [REST API 속도 제한](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api)
- **WinSparkle** — macOS Sparkle과 같은 appcast 형식을 쓰는 C API 업데이트 프레임워크다. 모든 enclosure에 EdDSA(Ed25519) 서명이 필요하므로 appcast 호스팅과 서명 키 관리가 추가된다. [WinSparkle](https://github.com/vslavik/winsparkle)
- **Velopack** — C++ 라이브러리를 제공하고 GitHub Releases를 업데이트 소스로 쓸 수 있다. 기본 `Setup.exe`는 `%LocalAppData%\{packId}`에 관리자 권한 없이 사용자 범위로 설치한다. `main()` 시작 시 `VelopackApp::Build().Run()` 호출이 필요하고, 패키징은 .NET 도구 `vpk`로 한다. 설치 구조(`current\`, `Update.exe`)가 바뀌므로 자동 시작 경로와 CLI 경로 해석도 다시 확인해야 한다. [Velopack 개요](https://docs.velopack.io/) · [C++ 시작하기](https://docs.velopack.io/getting-started/cpp) · [Windows 패키징](https://docs.velopack.io/packaging/operating-systems/windows)

## 결정이 필요한 것

1. ~~Windows 전용 재빌드의 태그~~ — **결정(2026-11-30): `windows-v<X.Y.Z>.<N>`** (Git for Windows 방식). 위 「태그 규칙」 참고.
2. ~~불변 릴리스와 프리릴리스~~ — **결정(2026-11-30): 정식 릴리스로 낸다.** 태그 이름을 재사용하지 않는 규칙이므로 불변 릴리스는 첫 공개 전에 켜는 것을 권장한다.
3. **워크플로를 `main`에 둘지** — 수동 드라이런 버튼은 `main`에 파일이 있어야 생긴다. `windows-port`에만 두면 태그 푸시로만 실행되고 드라이런은 임시 태그가 필요하다.
4. **서명 경로** — **결정(2026-11-30): 1단계는 미서명으로 시작**하고, 2단계에서 아래 중 고른다. (a) 미서명 유지: 비용은 없지만 버전마다 SmartScreen 경고가 뜨고 Smart App Control 환경에서는 실행되지 않는다. (b) SignPath Foundation: 무료이지만 게시자가 SignPath Foundation으로 표시되고, MFA·역할·릴리스별 승인·정책 페이지가 필요하며, 포크도 승인되는지 미확인이다. (c) Artifact Signing: 본인 또는 조직 이름이 표시되지만 월 $9.99부터의 유료 구독이 필요하고, 한국 거주 개인은 자격이 없어 한국 법인 같은 조직 명의가 필요하다.
5. **설치 파일 도입 시점** — ZIP만 유지하면 단순하지만 WinGet 자동화와 고정 설치 경로를 얻지 못한다. Inno 사용자 범위 설치 파일을 추가하면 제거·자동 시작 정리가 깔끔해지는 대신 빌드 단계와 서명 대상이 늘어난다.
6. **업데이트 확인 방식** — 없음, 알림만(Releases API, 추가 의존성 없음), 자동 업데이트(Velopack 또는 WinSparkle: 설치 구조 변경 또는 서명 키 운영). 알림 방식도 GitHub에 요청을 보내므로 기본값을 켤지, 설정에서 끌 수 있게 할지 정해야 한다.
7. **ARM64 빌드** — `windows-11-arm` 러너와 Qt `windows_arm64` 호스트가 있지만, Swift ARM64 런타임 구성과 테스트 환경을 따로 확인해야 한다. [GitHub 호스팅 러너](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) · [install-qt-action](https://github.com/jurplel/install-qt-action)
8. **Swift 버전 고정** — 로컬 Windows 빌드는 6.4.3이고 Linux CI는 6.3.3 정적 SDK를 쓴다. Windows 릴리스를 어느 버전에 고정할지 정한다. [ci.yml](../.github/workflows/ci.yml) · [Swift Windows 설치](https://www.swift.org/install/windows/)
