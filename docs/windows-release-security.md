# AIBar Windows 릴리스 파이프라인 보안 점검

대상은 [release-windows.yml](../.github/workflows/release-windows.yml)과 `gitjay3/AIBar` 저장소 설정이다. 설정 값은 2026-11-30에 GitHub REST API로 직접 읽었고, 판단 근거는 GitHub 공식 문서와 공개된 사고 분석에 연결했다. 배포 방식과 빌드 최적화는 [windows-release-plan.md](windows-release-plan.md)에 있다.

## 요약

기본 통제(최소 권한 토큰, 커밋 SHA 고정, 자격 증명 비보존 체크아웃, 초안 후 공개, 변경 불가 릴리스, 출처 증명)는 갖춰져 있다. 남은 위험은 **외부 빌드 도구가 도는 잡이 출처 증명 권한을 함께 가진 점**, **Swift 설치 파일을 검증 없이 실행하는 점**, **브랜치·태그 보호 규칙이 없는 점**이다. 모두 워크플로 몇 줄이나 저장소 설정으로 줄일 수 있다.

## 확인한 저장소 설정

| 항목 | 값 | 출처 |
| --- | --- | --- |
| 저장소 공개 여부 | public | `GET /repos/{repo}` |
| 쓰기 권한자 | `gitjay3`(admin) 1명 | `GET /repos/{repo}/collaborators` |
| `GITHUB_TOKEN` 기본 권한 | `read`, PR 승인 불가 | `GET /repos/{repo}/actions/permissions/workflow` |
| 허용 액션 | 전체 허용, `sha_pinning_required: false` | `GET /repos/{repo}/actions/permissions` |
| 포크 PR 실행 승인 | 처음 기여하는 사람만 승인 필요 | `GET /repos/{repo}/actions/permissions/fork-pr-contributor-approval` |
| 저장소 비밀값 | 없음 | `gh secret list` |
| 비밀값 스캔 / 푸시 차단 | 켜짐 / 켜짐 | `security_and_analysis` |
| Dependabot 보안 업데이트 | 꺼짐 | `security_and_analysis` |
| 변경 불가 릴리스 | 켜짐 | `GET /repos/{repo}/immutable-releases` |
| 브랜치 보호 / 규칙(ruleset) | 없음 / 없음 | `GET /repos/{repo}/branches/windows-port/protection`, `GET /repos/{repo}/rulesets` |
| 활성 워크플로 | Release Windows, Release policy, Linux desktop and Omarchy, Release CLI·Release Linux desktop(호출 전용). 업스트림 `CI`·`Release`·`Monitor Upstream Changes`는 비활성 | `GET /repos/{repo}/actions/workflows` |

## 항목별 점검

### 1. 액션 공급망 — 양호

워크플로의 모든 액션은 40자 커밋 SHA로 고정돼 있다. GitHub는 SHA 고정을 권하며, 공격자가 고정된 코드를 바꾸려면 SHA-1 충돌을 만들어야 한다고 설명한다. 2025년 3월 `tj-actions/changed-files` 사고(CVE-2025-30066)에서는 탈취된 토큰으로 기존 버전 태그가 악성 커밋을 가리키게 바뀌었고, 태그로 참조한 워크플로가 러너 메모리의 비밀값을 로그에 출력했다. SHA로 고정한 워크플로는 영향을 받지 않았다. [Secure use](https://docs.github.com/en/actions/reference/security/secure-use) · [Wiz 분석](https://www.wiz.io/blog/github-action-tj-actions-changed-files-supply-chain-attack-cve-2025-30066) · [Semgrep 분석](https://semgrep.dev/blog/2025/popular-github-action-tj-actionschanged-files-is-compromised/)

남은 점: 저장소가 SHA 고정을 강제하지 않아, 나중에 태그로 참조하는 액션이 들어와도 막지 못한다. GitHub는 2025-08부터 허용 액션 정책에서 SHA 고정을 강제할 수 있고, 고정되지 않은 액션을 쓰는 워크플로는 실패한다. 또 Dependabot은 SHA로 고정한 액션에 대해 취약점 알림을 만들지 않으므로, 버전 업데이트 PR로 SHA를 갱신해야 한다. [SHA 고정 정책](https://github.blog/changelog/2025-08-15-github-actions-policy-now-supports-blocking-and-sha-pinning-actions/) · [Secure use: Dependabot](https://docs.github.com/en/actions/reference/security/secure-use)

### 2. 토큰 권한 — 양호, 한 곳 보완

워크플로 최상위는 `permissions: {}`이고 잡마다 필요한 권한만 준다. 저장소 기본값도 읽기 전용이다. 쓰기 권한(`contents: write`)은 외부 빌드 코드를 실행하지 않는 `release` 잡에만 있다. GitHub는 기본 권한을 읽기로 두고 잡별로 올리라고 권한다. [Secure use](https://docs.github.com/en/actions/reference/security/secure-use)

**보완 필요:** `build` 잡에 `id-token: write`와 `attestations: write`가 있는데, 같은 잡에서 Swift 설치 액션, Qt 설치 액션, aqtinstall과 그 Python 의존성이 실행된다. 이 중 하나가 오염되면 변조된 ZIP에도 이 저장소 이름의 정상 출처 증명이 붙을 수 있다. GitHub는 출처 증명이 "보안을 보장하지 않으며" 빌드와 소스를 연결할 뿐이라고 설명한다. 증명 단계를 ZIP만 받아 업로드하는 `release` 잡으로 옮기면 `build` 잡에서 두 권한을 뺄 수 있다. GitHub 문서가 SLSA Build Level 3에 권하는 방식은 빌드와 증명을 재사용 워크플로로 묶는 것이고, 잡 분리는 최소 권한 원칙에 따른 이 문서의 판단이다. [Artifact attestations](https://docs.github.com/en/actions/concepts/security/artifact-attestations) · [SLSA Build Level 3](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/increase-security-rating)

### 3. 아티팩트를 통한 토큰 유출(ArtiPACKED) — 해당 없음

Unit 42는 `actions/checkout`의 기본값이 `.git/config`에 `GITHUB_TOKEN`을 남기고, 워크스페이스 전체를 아티팩트로 올리면 누구나 그 토큰을 받을 수 있음을 보였다. Google, Microsoft 등 14개 프로젝트에서 실제 유출이 확인됐다. 이 워크플로는 모든 체크아웃에 `persist-credentials: false`를 쓰고, `.build/windows-dist` 아래의 빌드 결과물만 올린다. [Unit 42: ArtiPACKED](https://unit42.paloaltonetworks.com/github-repo-artifacts-leak-tokens/)

### 4. 스크립트 주입 — 양호

태그 이름과 `workflow_dispatch` 입력은 `${{ }}`로 스크립트에 넣지 않고 환경변수로 넘긴다. 태그는 `^windows-v(.+)\.([1-9][0-9]{0,3})$`에 맞고 앞부분이 그 커밋의 `MARKETING_VERSION`과 같아야 하며, 릴리스 제목과 버전은 검증된 값으로만 만든다. GitHub는 신뢰할 수 없는 입력을 중간 환경변수로 처리하라고 권한다. [Secure use](https://docs.github.com/en/actions/reference/security/secure-use)

### 5. 포크 PR과 캐시 — 양호

`pull_request_target`·`workflow_run`처럼 기본 브랜치 권한과 캐시를 공유하는 트리거를 쓰지 않는다. GitHub는 이런 트리거가 기본 브랜치 캐시를 공유하므로 신뢰할 수 없는 코드를 체크아웃하지 말라고 경고한다. 캐시는 현재 브랜치나 기본 브랜치의 것만 복원되고, 다른 태그 이름의 캐시는 쓸 수 없다. 따라서 Qt·Swift 캐시를 쓸 수 있는 실행은 쓰기 권한자가 만든 `windows-port` 푸시나 수동 실행뿐이다. 포크 PR이 트리거하는 워크플로(Linux desktop and Omarchy, Release policy)는 읽기 토큰으로 돌고, 처음 기여하는 사람은 승인을 받아야 실행된다. [Secure use](https://docs.github.com/en/actions/reference/security/secure-use) · [Dependency caching](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching)

### 6. 빌드 재사용 — 양호, 조건 강화 권장

태그 실행은 `gh run list --workflow release-windows.yml --commit <SHA> --status success`로 같은 커밋의 성공한 실행을 찾아 그 스테이징 폴더를 받는다. 이 워크플로는 `push`(`windows-port`, `windows-v*`)와 `workflow_dispatch`로만 시작되므로 후보 실행은 쓰기 권한자가 시작한 것뿐이고, 커밋 SHA가 같으므로 워크플로 파일도 같다. meta/idb와 StyleCopAnalyzers가 같은 방식을 쓴다. 다만 나중에 이 워크플로에 다른 트리거가 추가될 경우를 대비해, 후보를 `event`가 `push`·`workflow_dispatch`인 실행으로 한정하면 가정이 코드에 드러난다. [meta/idb release.yml](https://github.com/meta/idb/blob/main/.github/workflows/release.yml) · [StyleCopAnalyzers release.yml](https://github.com/DotNetAnalyzers/StyleCopAnalyzers/blob/master/.github/workflows/release.yml)

### 7. 외부에서 받는 실행 코드 — 일부 미검증

| 대상 | 받는 곳 | 현재 검증 | 확인 내용 |
| --- | --- | --- | --- |
| Qt 6.12.1 바이너리 | download.qt.io (aqtinstall) | 파일마다 SHA-256을 Qt 신뢰 미러의 값과 대조 | aqtinstall `get_hash`/`downloadBinaryFile`. 검증은 명시적인 unsafe 옵션으로만 꺼진다. [aqt/helper.py](https://github.com/miurahr/aqtinstall/blob/073e34d7c2ab4ae6961ed7cca690b3abd5ba5a7e/aqt/helper.py) |
| aqtinstall | GitHub 커밋 `073e34d` | 커밋 SHA 고정 | 정식 3.3.0이 Qt 6.11+ 저장소 구조를 읽지 못해 쓰는 우회책. 정식 버전이 나오면 되돌린다. [install-qt-action#374](https://github.com/jurplel/install-qt-action/issues/374) |
| aqtinstall의 Python 의존성 | PyPI | `py7zr`만 버전 고정, 나머지(bs4, requests 등)는 실행 시 최신 | Qt 설치 액션 내부라 이 워크플로에서 고정하기 어렵다. |
| Swift 6.4.3 설치 파일 | download.swift.org (gha-setup-swift) | **없음** — HTTPS로 받아 관리자 권한으로 바로 실행 | gha-setup-swift v0.5.1의 `action.yml`. swift.org는 Windows 설치 파일용 `.sig`·`.sha256`을 제공하지 않는다(둘 다 404). 설치 파일 자체는 **Apple Inc. Authenticode 서명이 유효**함을 2026-11-30에 확인했다. 설치된 `swift.exe`는 서명돼 있지 않다. |

보완: Swift 설치 파일을 워크플로가 먼저 받아 `Get-AuthenticodeSignature`로 상태 `Valid`와 서명자 `O=Apple Inc.`를 확인한 뒤 설치하거나, 설치 액션이 캐시한 설치 파일을 같은 방식으로 확인해 불일치 시 잡을 실패시킨다. 앞쪽이 실행 전에 막으므로 더 강하다.

### 8. 릴리스 무결성 — 양호

릴리스는 초안으로 만들어 사람이 확인한 뒤 공개한다. 변경 불가 릴리스가 켜져 있어 공개 후에는 태그와 첨부 파일을 바꾸거나 지울 수 없고, 지운 뒤에도 같은 태그 이름을 다시 쓸 수 없다. GitHub는 첨부 파일마다 업로드 시점의 SHA-256을 보여 주며, ZIP에는 빌드 출처 증명이 붙는다. 출처 증명에는 ZIP을 묶은 태그 실행이 기록되므로, 실제로 컴파일한 실행의 링크를 릴리스 본문에 함께 적는다. [불변 릴리스](https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases) · [릴리스 자산 다이제스트](https://github.blog/changelog/2025-06-03-releases-now-expose-digests-for-release-assets/)

### 9. 브랜치·태그 보호 — 없음

`windows-port`는 강제 푸시와 삭제가 가능하고, `windows-v*` 태그에도 제한이 없다. 쓰기 권한자가 한 명이라 위험은 계정 탈취나 실수에 한정되지만, 규칙으로 쉽게 막을 수 있다. 저장소 규칙은 브랜치와 태그 이름 패턴을 대상으로 생성·갱신·삭제 제한과 강제 푸시 차단을 걸 수 있다. 공개된 릴리스의 태그는 변경 불가 릴리스가 이미 잠근다. [Available rules for rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets)

### 10. 코드 서명 부재 — 받아들인 위험

1단계는 미서명이다. 사용자가 SHA-256이나 출처 증명을 확인하지 않으면 변조를 알아채기 어렵고, Smart App Control이 켜진 Windows 11에서는 실행이 차단된다. README와 릴리스 본문에 확인 방법을 적었고, 서명은 [windows-release-plan.md](windows-release-plan.md)의 2단계에서 다룬다.

## 권장 조치

| 순위 | 조치 | 위험 | 변경 범위 |
| --- | --- | --- | --- |
| 1 | 출처 증명을 `release` 잡으로 옮기고 `build` 잡의 `id-token`·`attestations` 권한 제거 | 중간 | 워크플로 |
| 2 | Swift 설치 파일의 Authenticode 서명(Apple Inc.) 확인 | 중간 | 워크플로 |
| 3 | 저장소 규칙: `windows-port` 강제 푸시·삭제 차단, `windows-v*` 태그 갱신·삭제 제한 | 낮음~중간 | 저장소 설정 |
| 4 | 허용 액션 정책에서 SHA 고정 강제 | 낮음 | 저장소 설정 |
| 5 | 빌드 재사용 후보를 `push`·`workflow_dispatch` 실행으로 한정 | 낮음 | 워크플로 |
| 6 | Dependabot 버전 업데이트(`github-actions`)로 고정 SHA 갱신 | 낮음 | `.github/dependabot.yml` |
| 7 | aqtinstall 정식 버전 출시 시 커밋 고정 해제 | 낮음 | 워크플로 |
