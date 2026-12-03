<div align="center">

<img src="docs/icon.png" alt="AIBar" width="88" height="88" />

# AIBar

**Windows 작업표시줄에서 모든 AI 코딩 사용량을 한눈에 확인하세요.**

<p>
  <a href="./README.md"><img src="https://img.shields.io/badge/English-2b3137?style=for-the-badge" alt="English" /></a>
  <a href="./README.ko.md"><img src="https://img.shields.io/badge/%ED%95%9C%EA%B5%AD%EC%96%B4-0078d4?style=for-the-badge" alt="한국어" /></a>
</p>

<p>
  <a href="https://github.com/gitjay3/AIBar/releases/latest"><img src="https://img.shields.io/github/v/release/gitjay3/AIBar?style=flat-square&logo=github&color=0a0a0c" alt="최신 릴리스" /></a>
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078d4?style=flat-square" alt="Windows 10/11 x64" />
  <img src="https://img.shields.io/badge/Stack-Qt%206%20%2B%20Swift-1793d1?style=flat-square&logo=qt&logoColor=white" alt="Qt 6 + Swift" />
  <a href="./LICENSE"><img src="https://img.shields.io/badge/License-MIT-6e5aff?style=flat-square" alt="MIT License" /></a>
</p>

<p>
  <a href="#설치">다운로드</a> ·
  <a href="#주요-기능">주요 기능</a> ·
  <a href="#지원-공급자">지원 공급자</a> ·
  <a href="#릴리스-검증">릴리스 검증</a> ·
  <a href="./docs/windows.md">빌드 문서</a> ·
  <a href="./SECURITY.md">보안 정책</a>
</p>

</div>

> [!NOTE]
> **포크 안내:** **AIBar**는 [steipete](https://github.com/steipete)의 [CodexBar](https://github.com/steipete/CodexBar)를 Windows 10/11 환경에 맞게 포팅하고 확장한 오픈소스 포크입니다.
> macOS 또는 Linux 버전은 [원본 CodexBar 저장소](https://github.com/steipete/CodexBar)를 이용해 주세요.
> Windows 버전 버그나 제안은 [gitjay3/AIBar Issues](https://github.com/gitjay3/AIBar/issues)에 등록해 주세요.

---

## 주요 기능

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>작업표시줄 상시 위젯</h3>
      Windows 11 시스템 트레이 옆에 포커스를 뺏지 않고 도킹됩니다. 마우스 휠로 AI 공급자를 즉시 전환하며, 작업표시줄 다크/라이트 테마 동기화와 전체화면 자동 숨김을 지원합니다.
    </td>
    <td width="50%" valign="top">
      <h3>Quick View &amp; 고정 미니 HUD</h3>
      알림 영역 모서리에 부드럽게 열리는 FluentWinUI3 팝업, 접기/펼치기 가능한 크레딧·추가 사용량·잔액 섹션, 최근 30일 로컬 비용 요약, 화면에 띄워두는 고정(Pin) HUD를 제공합니다.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>인앱 OAuth &amp; CLI 로그인</h3>
      토큰이나 쿠키를 수동으로 붙여넣을 필요 없이 설정에서 바로 연결합니다. Codex·Claude·OpenRouter 브라우저 OAuth PKCE, GitHub Copilot 디바이스 코드, Antigravity 공식 <code>agy</code> CLI 원클릭 연동을 지원합니다.
    </td>
    <td width="50%" valign="top">
      <h3>네이티브 Windows 통합</h3>
      Windows 10/11 토스트 알림, 로그인 시 자동 실행, 앱 내 자동 업데이트 확인 및 직링크 다운로드, 덮어쓰기 업그레이드 지원 Inno Setup 6 설치 파일, 네이티브 <code>bcrypt.dll</code> 암호화, 한국어/영어 UI를 지원합니다.
    </td>
  </tr>
</table>

---

## 설치

**Windows 10 (1903 이상)** 또는 **Windows 11 x64**가 필요합니다.

| 배포 형태 | 파일 | 설명 |
| --- | --- | --- |
| **설치 파일 (권장)** | [`AIBar-*-windows-x64-setup.exe`](https://github.com/gitjay3/AIBar/releases/latest) | 사용자 영역 설치(`%LOCALAPPDATA%\Programs\AIBar`). 기존 버전 위에 실행하면 자동 종료 후 덮어쓰기 업그레이드되며 설정과 로그인이 유지됩니다. |
| **포터블 ZIP** | [`AIBar-*-windows-x64.zip`](https://github.com/gitjay3/AIBar/releases/latest) | 압축 해제 후 `AIBar\AIBar.exe`를 바로 실행할 수 있습니다. |

> [!TIP]
> 현재 코드 서명이 없는 오픈소스 빌드입니다. 처음 실행 시 Windows SmartScreen 경고가 뜨면 **추가 정보** -> **실행**을 눌러 주세요.

<details id="릴리스-검증">
<summary><strong>공식 릴리스 검증 (GitHub Artifact Attestations)</strong></summary>

모든 공식 릴리스는 `actions/attest` 빌드 출처 증명을 포함합니다. GitHub CLI로 무결성을 검증할 수 있습니다:

```powershell
gh release verify windows-v1.0.0 -R gitjay3/AIBar
gh release verify-asset windows-v1.0.0 AIBar-1.0.0-windows-x64-setup.exe -R gitjay3/AIBar
```

</details>

---

## 지원 공급자

| 공급자 | 로그인 / 데이터 소스 |
| --- | --- |
| ![Codex](https://img.shields.io/badge/Codex-10a37f?style=flat-square&logo=openai&logoColor=white) | 인앱 브라우저 OAuth PKCE (또는 로컬 Codex CLI 세션) |
| ![Claude](https://img.shields.io/badge/Claude-d97757?style=flat-square&logo=anthropic&logoColor=white) | 인앱 브라우저 OAuth PKCE (또는 로컬 Claude Code 세션) |
| ![GitHub Copilot](https://img.shields.io/badge/Copilot-24292f?style=flat-square&logo=githubcopilot&logoColor=white) | 인앱 GitHub 디바이스 코드 OAuth |
| ![OpenRouter](https://img.shields.io/badge/OpenRouter-6467f2?style=flat-square) | 인앱 브라우저 OAuth PKCE |
| ![Antigravity](https://img.shields.io/badge/Antigravity-4285f4?style=flat-square&logo=google&logoColor=white) | 공식 `agy` CLI (설정에서 원클릭 설치 및 로그인) |
| ![Gemini](https://img.shields.io/badge/Gemini-8e75b2?style=flat-square&logo=googlegemini&logoColor=white) | `gemini` CLI (조직 계정용; 개인 Google 계정은 Antigravity 사용 권장) |
| **기타 공급자** | **설정 -> 공급자**의 **공급자 더 보기**에서 추가 가능 |

---

## 출처 및 라이선스

- **원본 프로젝트:** [steipete](https://github.com/steipete)의 [CodexBar](https://github.com/steipete/CodexBar)
- **Windows 빌드 및 아키텍처 문서:** [docs/windows.md](docs/windows.md)
- **보안 정책 및 취약점 비공개 제보:** [SECURITY.md](SECURITY.md)
- **라이선스:** [MIT License](LICENSE) (원본 저작권 및 라이선스 조항 유지)
