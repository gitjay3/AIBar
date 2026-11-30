# AIBar Windows 릴리스와 GitHub 배포 사례

## 현재 AIBar에서 릴리스하는 방식

`gitjay3/AIBar`는 공개 CodexBar 포크이며, 기본 브랜치는 `main`이다. Windows 개발 브랜치는 `windows-port`이고, 현재 공개 Releases에는 발행된 릴리스가 없다. 기본 README의 다운로드 배지와 macOS 설치 링크는 upstream `steipete/CodexBar`를 가리키고, Windows 항목은 빌드 문서로 연결된다. [AIBar 저장소](https://github.com/gitjay3/AIBar) · [공개 Releases](https://github.com/gitjay3/AIBar/releases) · [README](../README.md#looking-for-a-windows-version)

### 기존 CodexBar 파이프라인

1. `release.yml`은 `v*` 태그 푸시 또는 수동 실행으로 시작한다. 수동 실행의 기본 모드는 드라이런이다. 검증 코드는 버전·변경 이력과 정확한 커밋의 `main` 푸시 CI를 확인하고, 실제 공개 시에는 허용된 서명자가 만든 SSH 서명 annotated 태그와 증가한 빌드 번호를 확인한다. 공개 전 기존 릴리스와 초안의 중복도 검사한다. [워크플로](../.github/workflows/release.yml#L4) · [검증 코드](../.github/scripts/release.py#L133) · [릴리스 운영 문서](RELEASING.md)
2. macOS 범용 앱과 dSYM을 빌드하고 앱 서명·공증과 Sparkle 검증을 수행한다. 별도 재사용 워크플로는 macOS CLI 2종, Linux CLI 4종, Linux 데스크톱 2종을 빌드한다. 조립 단계가 자산 목록과 개별 SHA-256을 검증하고 `SHA256SUMS`, 릴리스 노트, Sparkle 피드를 포함한 묶음을 만든다. [릴리스 워크플로](../.github/workflows/release.yml#L73) · [CLI 빌드](../.github/workflows/release-cli.yml) · [Linux 데스크톱 빌드](../.github/workflows/release-linux-desktop.yml) · [자산 목록](../.github/release.json)
3. 발행 작업이 정확한 태그를 다시 확인하고 초안을 만든다. 첨부 파일을 다시 다운로드해 원본과 바이트 단위로 대조한 뒤 공개하고, Sparkle 피드와 Homebrew 탭까지 갱신한다. 이 로직의 대상 저장소는 설정 파일에 `steipete/CodexBar`로 지정돼 있다. [발행 코드](../.github/scripts/release.py#L274) · [배포 설정](../.github/release.json#L3) · [업스트림 공개 릴리스](https://github.com/steipete/CodexBar/releases)

### Windows 빌드의 현재 범위

- `Scripts/windows/build.ps1`이 네이티브 Swift CLI를 만들고, `package-desktop.ps1`이 Qt 앱을 qmake/MSVC로 빌드한다. `windeployqt`로 Qt DLL·QML을 배치하고 Swift 런타임과 CLI 자원을 함께 묶어 포터블 폴더를 준비한다. Windows 전용 GitHub 릴리스 워크플로와 자산 등록은 현재 소스에 없다. [Windows 빌드 문서](windows.md) · [패키징 스크립트](../Scripts/windows/package-desktop.ps1) · [기존 릴리스 자산 목록](../.github/release.json)
- 로컬 `AIBar-0.85.1-windows-x64.zip`의 체크섬과 Qt SDK 없는 샌드박스에서의 트레이·CLI 실행을 확인했다. 이 후보는 아직 커밋되지 않은 Windows UI 변경을 반영한다. 검토한 ZIP에는 프로젝트 MIT 라이선스와 Qt 배포 고지가 없고, 실행 파일은 서명되지 않았다. 발행용 소스와 ZIP의 대응을 기록하고 적용되는 라이선스 의무를 확인해야 한다. [프로젝트 라이선스](../LICENSE) · [Qt 배포 고지 안내](https://www.qt.io/development/open-source-lgpl-obligations) · [Microsoft SmartScreen 문서](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation)

## 다른 프로젝트가 GitHub에 올리는 방식

OBS Studio `33.0.3`, ShareX `v22.5.0`, LocalSend `v1.19.0`의 공개 릴리스와 해당 태그의 워크플로를 대조했다.

### 사용자에게 제공하는 파일

| 프로젝트 | Windows GUI 설치 파일 | 압축을 풀어 실행하는 빌드 |
| --- | --- | --- |
| OBS Studio (Qt) | x64 `-Windows-x64-Installer.exe` | x64·ARM64 `-Windows-<arch>.zip` [릴리스 첨부 파일](https://github.com/obsproject/obs-studio/releases/expanded_assets/33.0.3) |
| ShareX | x64 `-setup-x64.exe` | x64 `-portable-x64.zip` [릴리스 첨부 파일](https://github.com/ShareX/ShareX/releases/expanded_assets/v22.5.0) |
| LocalSend | x64 `-windows-x86-64.exe` | x64 `-windows-x86-64.zip` 및 ARM64 `-windows-arm-64.zip` [릴리스 첨부 파일](https://github.com/localsend/localsend/releases/expanded_assets/v1.19.0) |
| CodexBar for Windows | x64·ARM64 `-setup.exe` | x64·ARM64 ZIP과 파일별 `.sha256` [릴리스 첨부 파일](https://github.com/hinneslung/CodexBar-for-Windows/releases/expanded_assets/v0.78.0-windows.11) |
| PowerToys | x64·ARM64, 사용자별·시스템 전체 설치 EXE | 이 릴리스의 ZIP 자산은 그룹 정책 파일과 디버깅 심볼이다. [릴리스 본문과 설치 파일 해시](https://github.com/microsoft/PowerToys/releases/tag/v0.102.3101) · [첨부 파일](https://github.com/microsoft/PowerToys/releases/expanded_assets/v0.102.3101) |

세 릴리스에 표시되는 `Source code (zip)`과 `Source code (tar.gz)`는 GitHub가 태그 기준으로 제공하는 소스 아카이브다. 실행용 ZIP은 빌드 후 별도로 첨부한다. OBS는 PDB 심볼 ZIP과 자체 `-Sources.tar.gz`도 첨부하고, LocalSend는 Windows CLI 실행 파일도 별도로 첨부한다. [OBS 첨부 파일](https://github.com/obsproject/obs-studio/releases/expanded_assets/33.0.3) · [ShareX 첨부 파일](https://github.com/ShareX/ShareX/releases/expanded_assets/v22.5.0) · [LocalSend 첨부 파일](https://github.com/localsend/localsend/releases/expanded_assets/v1.19.0)

### 빌드, 서명 및 공개

- **OBS Studio** — 태그 푸시로 빌드가 시작된다. Windows 빌드는 별도 서명 작업으로 넘어가며, `bouf` 패키징 단계가 서명된 빌드 ZIP과 x64 설치 파일을 만든다. 릴리스 작업은 빌드와 서명이 완료된 후 태그 형식(`X.Y.Z`, `-beta` 또는 `-rc` 포함)을 검사하고 파일을 초안에 첨부한다. 워크플로는 최종 파일의 SHA-256을 `CHECKSUMS.txt`에 기록해 초안 본문에 넣으며, 공개 첨부 목록에도 각 파일의 SHA-256이 표시된다. [태그의 릴리스 워크플로](https://github.com/obsproject/obs-studio/blob/33.0.3/.github/workflows/push.yaml) · [호출된 Windows 서명 워크플로](https://github.com/obsproject/obs-studio/blob/04a973a1d9c585bed7292eb11234c397e606dd02/.github/workflows/sign-windows.yaml) · [공개 릴리스](https://github.com/obsproject/obs-studio/releases/tag/33.0.3) · [첨부 파일](https://github.com/obsproject/obs-studio/releases/expanded_assets/33.0.3)
- **ShareX** — `v*` 태그 푸시에서 Windows용 .NET 앱을 빌드하고, Azure Artifact Signing으로 앱 바이너리와 생성된 설치 EXE를 서명한다. 릴리스 작업은 x64 설치 EXE와 포터블 ZIP을 내려받아 SHA-256 표를 본문에 넣고, `draft: true`, `prerelease: true`로 초안을 생성한다. 공개된 `v22.5.0` 본문에서 같은 두 파일의 SHA-256을 확인할 수 있다. `develop` 푸시에는 별도 `DevBuilds` 저장소로 공개하는 경로가 있다. [태그의 빌드 및 릴리스 워크플로](https://github.com/ShareX/ShareX/blob/v22.5.0/.github/workflows/build.yml) · [공개 릴리스](https://github.com/ShareX/ShareX/releases/tag/v22.5.0)
- **LocalSend** — `workflow_dispatch`로 `Release Draft`를 수동 시작한다. CI가 Flutter 앱의 아키텍처별 ZIP과 x64 Inno Setup 설치 EXE를 빌드하고, `app/pubspec.yaml`의 버전으로 `vX.Y.Z` 초안을 만들어 파일을 첨부한다. `v1.19.0`의 코드에서는 Azure Trusted Signing으로 ZIP 내부 앱 바이너리를 서명한 뒤 ZIP을 만들고, 설치용 앱 바이너리와 MSIX 헬퍼도 서명한다. Inno Setup은 설치 파일과 내장 제거 프로그램을 컴파일 시점에 서명한다. 저장소의 서명 정책 문서는 SignPath와 수동 승인 절차를 설명하지만, 이 버전의 서명 방식은 태그에 고정된 빌드 코드를 기준으로 확인했다. SHA-256은 공개 첨부 목록의 파일별 값으로 확인했다. [릴리스 워크플로](https://github.com/localsend/localsend/blob/v1.19.0/.github/workflows/release.yml) · [x64 ZIP 빌드](https://github.com/localsend/localsend/blob/v1.19.0/.github/workflows/build_windows_zip_x64.yml) · [ARM64 ZIP 빌드](https://github.com/localsend/localsend/blob/v1.19.0/.github/workflows/build_windows_zip_arm64.yml) · [설치 EXE 빌드](https://github.com/localsend/localsend/blob/v1.19.0/.github/workflows/build_windows_exe.yml) · [서명 정책 문서](https://github.com/localsend/localsend/blob/main/CODE_SIGNING.md) · [첨부 파일](https://github.com/localsend/localsend/releases/expanded_assets/v1.19.0)

세 프로젝트의 공식 버전 워크플로에서 공통으로 확인되는 자동화 범위는 빌드, 서명, 릴리스 초안 생성 및 파일 첨부까지다. OBS와 ShareX는 태그 푸시로 시작하고, LocalSend는 수동 실행 후 CI가 릴리스에 사용할 태그명을 정한다. 초안을 최종 공개한 주체나 조작은 이 워크플로와 릴리스 페이지에서 확인되지 않는다. [OBS 워크플로](https://github.com/obsproject/obs-studio/blob/33.0.3/.github/workflows/push.yaml) · [ShareX 워크플로](https://github.com/ShareX/ShareX/blob/v22.5.0/.github/workflows/build.yml) · [LocalSend 워크플로](https://github.com/localsend/localsend/blob/v1.19.0/.github/workflows/release.yml)

별도 포크인 **CodexBar for Windows**는 Windows 개발 브랜치를 기본 브랜치로 운영하고, 수동 패키징으로 먼저 연습한다. 검증된 커밋에 포크 전용 태그를 붙인 뒤 공개 릴리스 이벤트로 빌드를 시작해 ZIP·설치 파일·체크섬을 첨부한다. README에 WSL2 요구 사항과 미서명 상태를 명시한다. AIBar의 CLI는 Windows 네이티브이므로 WSL2 요구 사항을 다운로드 안내에 옮길 이유는 없다. [포크 릴리스 운영](https://github.com/hinneslung/CodexBar-for-Windows/blob/windows-native-app/docs/windows-fork.md#builds-and-releases) · [사용자 설치 안내](https://github.com/hinneslung/CodexBar-for-Windows#for-users) · [AIBar Windows 빌드](windows.md)

## AIBar의 첫 Windows 릴리스에 맞는 구성

1. **Windows x64 포터블 ZIP과 SHA-256부터 제공한다.** Qt·Swift 런타임을 포함한 ZIP, MIT 라이선스, 적용되는 Qt 고지와 소스 안내를 함께 준비한다. 설치 EXE, ARM64, WinGet과 자동 업데이트는 각 형식에 맞는 빌드·배포 경로를 갖춘 뒤 추가할 수 있다. 릴리스 노트에는 지원하는 아키텍처, 압축 해제 후 실행 방법, 트레이 위치, 미서명 여부와 확인한 테스트 범위를 적는다. [Qt Windows 배포](https://doc.qt.io/qt-6.12/windows-deployment.html) · [Microsoft 서명 안내](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options)
2. **Windows 릴리스 워크플로를 따로 둔다.** `windows-v0.85.1` 같은 태그로 기존 `v*` 트리거와 겹치지 않게 한다. 수동 실행을 원하면 워크플로 파일은 기본 브랜치에도 있어야 하며, 빌드의 checkout은 Windows 소스의 정확한 커밋 또는 태그를 지정한다. Windows 러너에서 Swift·Qt·MSVC 버전을 맞추고 기존 패키징 스크립트를 재사용한다. 기본 드라이런은 릴리스 쓰기 권한 없이 테스트와 ZIP·해시 생성, Actions 아티팩트 보관까지 실행한다. [기존 태그 트리거](../.github/workflows/release.yml#L4) · [GitHub 수동 실행 조건](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow) · [Actions 아티팩트](https://docs.github.com/en/actions/tutorials/store-and-share-data)
3. **검증한 파일 그대로 공개한다.** CI에서 빌드한 ZIP을 Qt SDK 없는 환경에서 풀어 트레이와 CLI를 확인하고, 같은 파일을 `gitjay3/AIBar`의 초안에 첨부한다. 초안에서 다운로드한 파일의 해시가 CI 산출물의 해시와 일치하면 공개한다. Actions 아티팩트는 검토용으로 두고 사용자는 Releases에서 실행용 ZIP을 받는다. 첫 공개를 프리릴리스로 지정하면 `/releases/latest`를 가리키는 대신 Releases 목록이나 해당 태그 링크를 안내한다. [GitHub 릴리스 관리](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository) · [릴리스 자산 API](https://docs.github.com/en/rest/releases/assets) · [최신 정식 릴리스 규칙](https://docs.github.com/en/rest/releases/releases#get-the-latest-release)

이 구성을 AIBar 파이프라인으로 구체화한 계획과 서명·설치 파일·WinGet·업데이트 확인의 근거는 [windows-release-plan.md](windows-release-plan.md)에 있다.
