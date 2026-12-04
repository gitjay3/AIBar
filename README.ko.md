<div align="center">

<img src="docs/icon.png" alt="AIBar" width="88" height="88" />

# AIBar

**Windows 작업표시줄용 AI 코딩 사용량 모니터**

<p>
  <a href="./README.md"><img src="https://badgen.net/badge/x/English/2b3137?label=&scale=1.2" alt="English" /></a>
  &nbsp;
  <a href="./README.ko.md"><img src="https://badgen.net/badge/x/%ED%95%9C%EA%B5%AD%EC%96%B4/0078d4?label=&scale=1.2" alt="한국어" /></a>
</p>

<p>
  <a href="https://github.com/gitjay3/AIBar/releases/download/windows-v1.0.1/AIBar-1.0.1-windows-x64-setup.exe"><img src="docs/badges/download-windows-installer.svg" alt="Windows 설치 프로그램 다운로드" height="32" /></a>&nbsp;
  <a href="https://github.com/gitjay3/AIBar/releases/download/windows-v1.0.1/AIBar-1.0.1-windows-x64.zip"><img src="docs/badges/download-windows-portable.svg" alt="Windows 포터블 ZIP 다운로드" height="32" /></a>&nbsp;
  <a href="./docs/windows.md"><img src="docs/badges/docs-ko.svg" alt="빌드 문서" height="32" /></a>
</p>

<p>
  <a href="https://github.com/gitjay3/AIBar/releases/latest"><img src="https://badgen.net/github/release/gitjay3/AIBar?icon=github&color=black" alt="최신 릴리스" /></a>
  <a href="./LICENSE"><img src="https://badgen.net/badge/License/MIT/6e5aff" alt="MIT License" /></a>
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
> **포크 안내:** **AIBar**는 [steipete](https://github.com/steipete)의 [CodexBar](https://github.com/steipete/CodexBar)를 Windows 10/11용으로 포팅한 오픈소스 포크입니다.<br>
> macOS·Linux 버전은 [원본 CodexBar 저장소](https://github.com/steipete/CodexBar)를 이용해 주세요.<br>
> Windows 버전 버그나 제안은 [gitjay3/AIBar Issues](https://github.com/gitjay3/AIBar/issues)에 등록해 주세요.

---

## 주요 기능

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>작업표시줄 위젯</h3>
      <ul>
        <li>Windows 11 트레이 옆에 창 포커스를 뺏지 않고 표시</li>
        <li>세션·주간 잔여 한도와 리셋 카운트다운 표시</li>
        <li>휠 스크롤로 공급자 전환, 다크/라이트 테마 연동, 전체화면 자동 숨김</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>Quick View &amp; 고정 HUD</h3>
      <ul>
        <li>트레이 클릭으로 공급자별 사용량·크레딧·추가 사용량·잔액 확인</li>
        <li>최근 30일 로컬 비용 요약</li>
        <li>여러 AI 상태를 화면 위에 띄워두는 고정(Pin) 미니 HUD</li>
      </ul>
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>간편 로그인</h3>
      <ul>
        <li>토큰·쿠키 복사 없이 설정에서 바로 계정 연결</li>
        <li>Codex·Claude·OpenRouter 브라우저 로그인</li>
        <li>GitHub Copilot 코드 인증 및 Antigravity <code>agy</code> CLI 원클릭 설정</li>
      </ul>
    </td>
    <td width="50%" valign="top">
      <h3>편의 기능</h3>
      <ul>
        <li>주기적 자동 새로고침 및 한도 리셋·임박 시 Windows 토스트 알림</li>
        <li>로그인 시 자동 실행 및 앱 내 업데이트 확인</li>
        <li>한국어·영어 UI 지원</li>
      </ul>
    </td>
  </tr>
</table>

---

## 설치

**Windows 10 (1903 이상)** 또는 **Windows 11 x64**가 필요합니다.

| 배포 형태 | 파일 | 설명 |
| --- | --- | --- |
| **설치 파일 (권장)** | [`AIBar-*-windows-x64-setup.exe`](https://github.com/gitjay3/AIBar/releases/latest) | 사용자 영역 설치 (`%LOCALAPPDATA%\Programs\AIBar`).<br>기존 버전 위에 실행하면 자동 종료 후 덮어쓰기 업그레이드되며 설정과 로그인이 유지됩니다. |
| **포터블 ZIP** | [`AIBar-*-windows-x64.zip`](https://github.com/gitjay3/AIBar/releases/latest) | 압축 해제 후 `AIBar\AIBar.exe` 바로 실행.<br>별도 설치가 필요 없습니다. |

> [!TIP]
> 현재 코드 서명이 없는 오픈소스 빌드입니다.<br>
> 처음 실행 시 Windows SmartScreen 경고가 뜨면 **추가 정보** -> **실행**을 눌러 주세요.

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
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/openai.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/openai.png" width="20" height="20" align="absmiddle" alt="Codex" /></picture>&nbsp; **Codex** | 브라우저 로그인 (또는 기존 Codex CLI 세션) |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/claude-color.png" width="20" height="20" align="absmiddle" alt="Claude" />&nbsp; **Claude** | 브라우저 로그인 (또는 기존 Claude Code 세션) |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/githubcopilot.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/githubcopilot.png" width="20" height="20" align="absmiddle" alt="GitHub Copilot" /></picture>&nbsp; **GitHub Copilot** | GitHub 디바이스 코드 로그인 |
| <picture><source media="(prefers-color-scheme: dark)" srcset="https://unpkg.com/@lobehub/icons-static-png@latest/dark/openrouter.png"><img src="https://unpkg.com/@lobehub/icons-static-png@latest/light/openrouter.png" width="20" height="20" align="absmiddle" alt="OpenRouter" /></picture>&nbsp; **OpenRouter** | 브라우저 로그인 |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/antigravity-color.png" width="20" height="20" align="absmiddle" alt="Antigravity" />&nbsp; **Antigravity** | `agy` CLI (설정에서 설치 및 로그인) |
| <img src="docs/logos/jetbrains-ai.svg" width="20" height="20" align="absmiddle" alt="JetBrains AI" />&nbsp; **JetBrains AI** | 로컬 JetBrains IDE 사용량 캐시 |
| <img src="docs/logos/coderabbit.svg" width="20" height="20" align="absmiddle" alt="CodeRabbit" />&nbsp; **CodeRabbit** | 로컬 CodeRabbit CLI 세션 |
| <img src="https://unpkg.com/@lobehub/icons-static-png@latest/dark/gemini-color.png" width="20" height="20" align="absmiddle" alt="Gemini" />&nbsp; **Gemini** | `gemini` CLI (조직 계정용 · 개인 계정은 Antigravity 권장) |
| **기타 공급자** | **설정 -> 공급자**의 **공급자 더 보기**에서 추가 |

---

## 출처 및 라이선스

- **원본 프로젝트:** [steipete](https://github.com/steipete)의 [CodexBar](https://github.com/steipete/CodexBar)
- **Windows 빌드 및 아키텍처 문서:** [docs/windows.md](docs/windows.md)
- **보안 정책 및 취약점 비공개 제보:** [SECURITY.md](SECURITY.md)
- **라이선스:** [MIT License](LICENSE) (원본 저작권 및 라이선스 조항 유지)
