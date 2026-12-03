---
summary: "AIBar Windows 공급자 115개의 유지 여부, 사용량 조회 근거와 정리 우선순위."
read_when:
  - Windows 공급자 추가 목록을 정리할 때
  - 공급자 연동의 퇴역이나 대체를 검토할 때
---

# AIBar 공급자 115개 유지 검토

2026-12-03 기준. Windows 배포용 `aibar-cli.exe config providers --format json`에서 얻은 115개 ID를 현재 Qt 필터에 대입하고, 저장소의 연동 구현과 공급자 공식 문서·소스·종료 공지를 대조했다. 기존에 추가된 공급자와 검색어를 제외하기 전에는 Windows에서 81개가 추가 가능하고 34개가 숨겨진다. 제품 운영이 확인돼도 동일한 비공개 사용량 API까지 검증된 것은 아니므로 행에 범위를 표시했다. 공급자별 활성 설치 통계와 실제 계정의 갱신 성공률은 확인할 수 없었다. 설치, 로그인, 모델 호출, 실계정 조회는 하지 않았다. [Windows 필터](../Integrations/Linux/qml/SettingsWindow.qml#L57), [카탈로그 로더](../Integrations/Linux/DesktopController.cpp#L644)

## 권고

| 판정 | 개수 | Windows 신규 추가에서의 처리 |
| --- | ---: | --- |
| 유지 | 30 | 고유한 사용량·비용 지표와 비교적 명확한 설정 경로가 있어 일반 목록에서 검색 가능하게 둔다. Windows 앱의 로그인·키 입력이 준비된 항목을 먼저 보여준다. |
| 고급 목록 | 48 | 수동 자격 증명, 관리자 권한, 자체 호스팅 환경 또는 호환성 확인이 필요한 항목이다. 현재 숨겨진 Pi는 Windows 세션 파일 탐색을 검증한 뒤 노출한다. |
| Windows 숨김 | 35 | 이미 숨겨진 33개에 Kiro와 Vertex AI를 더한다. 기존 설정, 다른 플랫폼의 연동, 명시적 CLI 경로는 보존한다. |
| 퇴역 검토 | 2 | Codebuff는 서비스 종료에 따른 퇴역 후보다. Azure OpenAI는 사용량 항목의 목적이 맞지 않아 이동 또는 대체 후 퇴역을 검토한다. |

### 먼저 정리할 항목

- **Codebuff**는 공급자가 2026년 12월 1일 서비스 종료를 공지했고 기존 가격 페이지가 Freebuff로 연결된다. 새 추가에서 숨기고, 기존 설정을 읽을 수 있게 호환성을 두면서 Codebuff 크레딧 조회의 퇴역을 검토한다. Freebuff의 한도는 별도로 검증해야 한다. [Codebuff 종료 공지](https://www.codebuff.com/pricing?refer=similarlabs_coding-assistants_codebuff), [공식 Freebuff 저장소](https://github.com/CodebuffAI/freebuff)
- **Azure OpenAI**는 현재 조회가 실제 추론 요청을 전송해 배포 연결만 확인하며 사용량·비용·한도는 읽지 않는다. 신규 사용량 목록에서 제외하고, 기존 접속 점검의 필요성과 Azure Monitor 사용량 연동을 따로 판단한다. [AIBar 조회 동작](azure-openai.md#data-source), [Azure Monitor](https://learn.microsoft.com/en-us/azure/ai-services/openai/how-to/monitoring)
- **Gemini**의 개인용 CLI 로그인 안내는 Antigravity로 전환한다. 기존 조직용 경로와 Gemini 웹 사용량은 각각 유지할 이유가 있다. **Antigravity**는 Windows에서 이미 사용 중인 `agy`와 공식 JSON 보고를 유지한다. [Google 개인용 종료 공지](https://developers.google.com/gemini-code-assist/docs/deprecations/code-assist-individuals), [조직용 일정](https://docs.cloud.google.com/gemini/docs/codeassist/sunset), [Antigravity 변경 이력](https://antigravity.google/docs/changelog)
- **Kiro와 Vertex AI**는 Windows 신규 추가에서 숨긴다. Kiro의 경우 업스트림 Windows 지원은 확인되지만 AIBar가 네이티브 로그인 상태와 현행 사용량 보고를 안정적으로 읽는지는 미확인이다. Vertex AI는 표준 Windows ADC 탐색과 사용량 표시를 보완할 때 다시 노출할 근거가 생긴다. [Windows 연동 조사](windows-provider-auth-research.md)
- **브랜드나 이름이 비슷한 항목**은 계정과 청구 경계부터 확인한다. Codex·OpenAI API, Kimi Code·Moonshot API, OpenCode Zen·Go, Grok·xAI API, Muse Code·Muse는 서로 다른 지표를 추적한다. Cursor·Grok Build와 Windsurf·Devin은 제품 이동이 있지만, 현재 AIBar 조회가 같은 계정·사용량을 반환한다는 증거가 없어 기존 항목을 일괄 통합할 근거가 부족하다. [Grok Build 기존 플랜](https://docs.grok.com/build/agents-window/account/pricing/legacy-cursor-plans), [Windsurf 제품 페이지](https://windsurf.com/editor), [AIBar 개별 지표](providers.md)

## 후속 검토 · Windows에서 설정을 완료할 수 있는 공급자

앞의 30개는 사용량을 추적할 가치가 있는 초기 일반 목록이었다. 현재 Windows UI의 기본 목록은 앱에서 연결을 시작하거나 기존 제품 로그인을 재사용할 수 있는 7개다. 나머지 23개는 고급 목록에서 검색할 수 있고, 기존에 활성화된 공급자에는 이 필터를 적용하지 않는다. [Windows 설정 UI](../Integrations/Linux/qml/SettingsWindow.qml#L65), [현재 로그인 처리](../Integrations/Linux/DesktopController.cpp#L917)

- 앱에서 로그인 또는 CLI 설치를 시작할 수 있는 공급자는 **Codex, Claude, Copilot, OpenRouter, Antigravity**다. Antigravity는 기존 `agy` 세션을 사용한다. **JetBrains AI, CodeRabbit**은 해당 IDE나 CLI에 이미 로그인했다면 연결할 수 있다. CodeRabbit은 공식 Windows CLI 문서를 안내하고 JetBrains는 IDE의 AI Assistant 설정을 안내하는 편이 정확하다. [JetBrains 설정](https://www.jetbrains.com/help/ai-assistant/installation-guide-ai-assistant.html), [CodeRabbit Windows 설정](https://docs.coderabbit.ai/cli/windows), [AIBar CodeRabbit](coderabbit.md)
- 나머지 23개는 **Ollama, Synthetic, ElevenLabs, MiMo, DeepSeek, Venice, Deepgram, Soniox, Poe, Chutes, ClawRouter, ZenMux, ai&, xAI, Hugging Face, v0, DevPass, Atlas Cloud, Vercel, Tavily, Linkup, fal, SiliconFlow**다. Windows 카드에는 공통 키 입력 기능이 없다. 카탈로그상 22개는 CLI의 공통 키 설정을 지원하고, DeepSeek은 API 키 환경 변수 또는 토큰 계정 경로를 쓴다. [카탈로그 필드](../Sources/CodexBarCLI/CLIConfigCommand.swift#L468), [Windows 카드 안내](../Integrations/Linux/qml/SettingsWindow.qml#L597), [DeepSeek 설정](deepseek.md)
- **DeepSeek**은 공식 잔액 API의 표준 키가 `DEEPSEEK_API_KEY`인데 Windows 카드에는 일반 토큰 계정 문구가 표시되고, 이 문구가 빠졌을 때 쓰는 카탈로그 환경 변수 목록에는 웹 세션용 `DEEPSEEK_PLATFORM_TOKEN`이 들어온다. 잔액용 키와 웹 지출용 세션 안내를 분리할 근거가 있다. [공식 잔액 API](https://api-docs.deepseek.com/api/get-user-balance/), [Windows 카드 안내](../Integrations/Linux/qml/SettingsWindow.qml#L597), [DeepSeek 설정](deepseek.md)
- **xAI** Windows 카드에는 관리 키만 표시되고, 현재 코드에 필요한 `XAI_TEAM_ID`는 자격 증명 이름 필터에서 빠진다. 공식 관리 키 검증 응답은 `scope`와 `scopeId`를 제공하므로, 팀 범위 키에 한해 팀 ID 자동 확인을 검토할 수 있다. 조직 범위 키의 ID를 팀 ID로 해석하면 안 된다. **Soniox**는 조직 키의 청구 조회 권한이 필요하므로 보통의 프로젝트 키를 안내하면 연결이 실패한다. [Windows 힌트 필터](../Integrations/Linux/DesktopController.cpp#L646), [xAI 설정 검사](../Sources/CodexBarCore/Providers/XAI/XAISettingsReader.swift#L19), [xAI 키 검증](https://docs.grok.com/developers/rest-api-reference/management/auth#validate-management-key), [Soniox Organization API](https://docs.soniox.com/console/organization-api)
- **Ollama**의 현행 크레딧은 Cloud 사용량이다. 로컬 추론은 이 지표의 범위 밖이므로 카드에서 Cloud 연결임을 명시할 수 있다. **SiliconFlow**는 국제 잔액 API를 유지하고 중국 계정은 별도 웹 경로로 안내한다. 중국 API는 2026-08-14에 종료됐다. [Ollama 공식 요금](https://ollama.com/pricing), [Ollama 연동](ollama.md), [SiliconFlow 중국 종료 공지](https://docs.siliconflow.cn/docs/release-notes/overview?release=api-service-adjustment-userinfo-endpoint-deprecation), [SiliconFlow 국제 API](https://docs.siliconflow.com/en/api-reference/userinfo/get-user-info)
- **Cursor와 Grok**은 The X Subscription으로 통합된 좌석에서 적격 자사 모델의 주간 한도를 공유한다. 이 좌석의 동일 한도는 이중 합산을 막을 근거가 생겼다. 기존 Grok Build 플랜은 다른 풀을 유지하므로 계정과 플랜 확인 후에만 중복 표시를 줄인다. **Windsurf**의 현 제품명은 Devin Desktop이다. AIBar의 Windsurf 항목과 Devin 항목은 현재 서로 다른 엔드포인트와 지표를 읽으므로, 이름 안내를 수정할 근거는 있지만 연동 통합은 미확인이다. [X 구독 사용량](https://docs.grok.com/x-subscription/usage-limits), [기존 플랜](https://docs.grok.com/build/agents-window/account/pricing/legacy-cursor-plans), [Devin Desktop 발표](https://windsurf.com/editor), [Windsurf 연동](windsurf.md), [Devin 연동](devin.md)

별도 실계정 확인 없이 배포할 수 있는 변경은 목록과 설정 안내다. 키를 입력해야 하는 공급자를 일반 목록에 다시 올리기 전에는 올바른 키로 연결, 잘못된 권한 안내, 추가 정보 누락 안내, 저장한 키와 기존 활성 공급자 보존을 테스트하는 편이 좋다. 공급자별 사용률과 실제 자격 증명 동작은 이번 후속 검토에서도 측정하지 않았다.

## 공급자별 판정

| 공급자 ID | 현재 Windows 추가 | 권고 | 근거 |
| --- | --- | --- | --- |
| `codex` | 표시 | 유지 | ChatGPT 구독과 CLI 사용량의 핵심 연결이다. 공식 App Server에 계정 한도 조회가 있다. [공식 소스](https://github.com/openai/codex/blob/main/codex-rs/app-server/README.md), [AIBar](codex.md) |
| `openai` | 표시 | 고급 목록 | OpenAI API 조직의 비용·사용량을 관리자 키로 읽는다. Codex 구독과 별도 청구다. [공식 Usage API](https://developers.openai.com/api/reference/resources/admin/subresources/organization/subresources/usage), [AIBar](openai.md) |
| `azureopenai` | 표시 | 퇴역 검토 | 현재 갱신마다 과금 가능한 실제 추론 요청을 보내 배포만 확인한다. Azure Monitor에는 사용량 지표가 있으므로 사용량 목록에서는 노출을 줄이고, 지표 연동 또는 연결 점검으로의 이동을 검토한다. [Microsoft Monitor](https://learn.microsoft.com/en-us/azure/ai-services/openai/how-to/monitoring), [AIBar](azure-openai.md#data-source) |
| `claude` | 표시 | 유지 | 구독 사용량과 로컬 Claude Code 기록에 유지 가치가 있다. 앱 직접 로그인과 공급자가 문서화한 Claude Code 구독 인증의 지원 범위는 별도로 본다. [Claude 사용량 문서](https://support.claude.com/en/articles/14552983-models-usage-and-limits-in-claude-code), [AIBar](claude.md) |
| `clinepass` | 표시 | 고급 목록 | 별도 구독의 5시간·주간·월간 한도를 추적한다. 플랜은 공식 확인했고 현재 AIBar가 호출하는 한도 API의 공개 지원 범위는 미확인이다. [Cline 공식 문서 소스](https://github.com/cline/cline/blob/main/docs/getting-started/clinepass.mdx), [AIBar](clinepass.md) |
| `cursor` | 숨김 | Windows 숨김 | 기존 Cursor 계정의 사용량과 Grok Build의 과금 호환성은 별개로 확인해야 한다. AIBar Windows 수집 제약이 있고 공급자가 기존 플랜 문서를 유지하므로 Windows 숨김을 유지한다. [공식 레거시 플랜](https://docs.grok.com/build/agents-window/account/pricing/legacy-cursor-plans), [AIBar](cursor.md) |
| `opencode` | 숨김 | Windows 숨김 | Zen 선불 잔액의 브라우저 경로다. Go 구독 항목과 보는 값이 다르며 Windows 웹 소스는 기본 지원 범위 밖이다. [공식 Billing](https://opencode.ai/docs/console/billing), [AIBar](opencode.md) |
| `opencodego` | 표시 | 고급 목록 | Go 구독에 별도 사용량 API와 복수 한도 창이 있어 Zen 항목에 합칠 근거가 없다. [공식 Go 문서](https://opencode.ai/docs/console/go/), [AIBar](opencodego.md) |
| `alibaba` | 표시 | 고급 목록 | Coding Plan은 호출 횟수 기준이다. 별도 Token Plan과 통합하면 서로 다른 한도가 섞인다. [공식 Coding Plan FAQ](https://www.alibabacloud.com/help/en/model-studio/coding-plan-faq), [AIBar](alibaba-coding-plan.md) |
| `alibabatokenplan` | 표시 | 고급 목록 | 팀별 좌석과 개인별 크레딧이 별도이며 Bailian CLI에 공식 조회가 있다. Windows 기존 프로필 재사용은 확인이 필요하다. [공식 Usage & Quota](https://www.alibabacloud.com/help/en/model-studio/cli/usage-quota), [AIBar](alibaba-token-plan.md) |
| `qwencloud` | 숨김 | Windows 숨김 | Qwen Cloud 자체 콘솔과 웹 세션을 쓴다. Alibaba Token Plan과 동일 계정·동일 할당량이라는 근거가 없어 Windows 숨김을 유지한다. [공식 사용량 문서](https://docs.qwencloud.com/token-plan/token-plan-usage-quota), [AIBar](qwen-cloud.md) |
| `factory` | 표시 | 고급 목록 | Droid 구독은 별도 포함 사용량을 제공한다. Factory의 공식 플랜은 확인했고 AIBar 키·브라우저 경로의 실계정 호환성은 미확인이다. [Factory 플랜](https://docs.factory.ai/pricing/individuals), [AIBar](factory.md) |
| `fireworks` | 표시 | 고급 목록 | AIBar는 계정별 30일 추론 지출을 보여준다. 공급자는 활성 상태이며 이 특정 요약 호출의 공개 지원 범위는 미확인이다. [공식 문서](https://docs.fireworks.ai/), [AIBar](fireworks.md) |
| `gemini` | 표시 | 고급 목록 | 개인 Gemini CLI 로그인은 종료됐다. 조직용 경로는 별도 종료 일정이 있고 Gemini 앱의 웹 한도도 독립적이다. 개인용 기본 연결은 Antigravity로 안내한다. [개인용 종료](https://developers.google.com/gemini-code-assist/docs/deprecations/code-assist-individuals), [조직용 일정](https://docs.cloud.google.com/gemini/docs/codeassist/sunset), [AIBar](gemini.md) |
| `antigravity` | 표시 | 유지 | 사용자에게 이미 작동하는 Windows `agy` 연결이며 공식 JSON 사용량 보고가 있다. 데스크톱 앱 설치 없이 사용한다. [공식 변경 이력](https://antigravity.google/docs/changelog), [AIBar](antigravity.md) |
| `copilot` | 표시 | 유지 | Windows 기기 로그인과 독립 Copilot 청구를 유지한다. 현재 내부 조회의 변경 가능성이 있으므로 공식 Billing API가 제공하는 지표를 별도로 비교할 가치가 있다. [GitHub Billing API](https://docs.github.com/en/rest/billing/usage), [AIBar](copilot.md) |
| `devin` | 숨김 | Windows 숨김 | 공식 ACU 청구는 확인된다. AIBar의 일·주 한도는 세션과 내부 조직 ID가 필요한 별도 웹 조회라서 Windows 숨김을 유지한다. [Devin 공식 청구 문서](https://docs.devin.ai/admin/billing), [AIBar](devin.md) |
| `zai` | 표시 | 고급 목록 | GLM Coding Plan 팀·개인 사용량이 독립적이다. AIBar의 지역, 조직, 워크스페이스에 맞는 토큰 설정이 필요하다. [Z.AI 공식 문서](https://docs.z.ai/), [AIBar](zai.md) |
| `minimax` | 표시 | 고급 목록 | MiniMax 플랜이 운영 중이고 AIBar에 구독 토큰과 웹 조회가 있다. 발급된 키 종류와 계정 플랜에 맞춰 안내한다. [공식 구독 페이지](https://platform.minimax.io/subscribe), [AIBar](minimax.md) |
| `manus` | 숨김 | Windows 숨김 | 공식 크레딧 제도가 운영 중이며 AIBar는 웹 세션으로 잔액·갱신을 읽는다. Windows에서는 기본 숨김을 유지한다. [공식 크레딧 도움말](https://help.manus.im/en/articles/11711097-what-are-the-rules-for-credits-consumption-and-how-can-i-obtain-them), [AIBar](manus.md) |
| `kimi` | 표시 | 고급 목록 | Kimi Code 구독 한도에 별도 가치가 있고 공급자가 CLI `/usage`를 문서화한다. Windows 온보딩 단순화 후보이며 Moonshot과 통합하지 않는다. [Kimi Code FAQ](https://www.kimi.com/code/docs/en/kimi-code/faq.html), [AIBar](kimi.md) |
| `kilo` | 표시 | 고급 목록 | Kilo의 크레딧과 사용량을 별도 운영한다. AIBar의 저장 토큰 또는 CLI 로그인 경로를 유지하되 Windows 실계정은 미확인이다. [공식 크레딧 문서](https://kilo.ai/docs/getting-started/faq/credits-and-billing), [AIBar](kilo.md) |
| `kiro` | 표시 | Windows 숨김 | 공급자 CLI 자체는 Windows를 지원한다. AIBar의 기본 자격 증명 경로 누락과 V2 보고서 호환성 때문에 사용량이 검증될 때까지 신규 추가에서 숨긴다. [공식 Windows 설치](https://kiro.dev/docs/cli/installation/), [AIBar](windows-provider-auth-research.md#kiro-kiro) |
| `vertexai` | 표시 | Windows 숨김 | Windows 표준 ADC 경로가 자동 탐색되지 않고 현재 카드에 한도 창을 내보내지 않는다. 기존 고급 설정은 보존하고 ADC 탐색과 표시를 함께 고친 뒤 다시 노출한다. [Google ADC](https://docs.cloud.google.com/docs/authentication/application-default-credentials), [AIBar](windows-provider-auth-research.md#vertex-ai-vertexai) |
| `augment` | 숨김 | Windows 숨김 | 제품과 별도 조직 사용량은 존재한다. AIBar의 세션·클라이언트 의존 경로는 Windows 기본 지원 밖이다. [공식 관리 문서](https://docs.augmentcode.com/codereview/enterprise-features), [AIBar](augment.md) |
| `jetbrains` | 표시 | 유지 | IDE가 보고하는 JetBrains AI 크레딧을 Windows 로컬 설정과 로그에서 읽는다. 별도 AIBar 로그인 없이 IDE 세션을 활용한다. [공식 플랜·사용량](https://www.jetbrains.com/help/ai-assistant/licensing-and-subscriptions.html), [AIBar](windows-provider-auth-research.md#jetbrains-ai-jetbrains) |
| `moonshot` | 표시 | 고급 목록 | 개발자 API 선불 잔액이다. Kimi Code 회원 한도와 청구 경계가 다르고 독립된 잔액 API를 읽는다. [공식 플랫폼](https://platform.moonshot.ai/), [AIBar](moonshot.md) |
| `amp` | 표시 | 고급 목록 | Amp에 자체 무료·유료 크레딧이 있다. AIBar는 CLI 보고 또는 토큰을 재사용하므로 수동 설정 목록에서 유지한다. [공식 Amp 요금](https://ampcode.com/docs/pricing), [AIBar](amp.md) |
| `t3chat` | 숨김 | Windows 숨김 | 공급자 FAQ에 별도 한도가 있으며 AIBar는 브라우저 세션·tRPC를 사용한다. Windows 기본 숨김을 유지한다. [공식 T3 Chat FAQ](https://t3.chat/faq), [AIBar](t3chat.md) |
| `langdock` | 숨김 | Windows 숨김 | Langdock 계정의 개인 포함량을 브라우저 프로필과 세션으로 읽는다. 조직 단위 비용 리포트와 다른 지표이며 Windows 자동 연결은 확인되지 않았다. [공식 Langdock 문서](https://docs.langdock.com/), [AIBar](langdock.md) |
| `ollama` | 표시 | 유지 | 클라우드 월간 사용량과 충전 잔액을 API 키로 읽는다. Windows에서는 클라우드 계정용으로 안내하고, `/api/balance`의 공개 계약은 미확인이다. [Ollama 요금](https://ollama.com/pricing), [로컬](ollama.md) |
| `synthetic` | 표시 | 유지 | 공식 `/v2/quotas`에서 API 키로 주간 크레딧과 검색 한도를 읽으므로 Windows에 유지. [Synthetic 쿼터 API](https://dev.synthetic.new/docs/synthetic/quotas), [로컬](synthetic.md) |
| `openrouter` | 표시 | 유지 | Windows 브라우저 로그인과 공식 키별 사용량 API를 제공한다. 전체 크레딧은 관리 키 권한이 필요하다. [키별 사용량](https://openrouter.ai/docs/api/api-reference/api-keys/get-current-key), [크레딧 API](https://openrouter.ai/docs/api/api-reference/credits/get-credits), [로컬](openrouter.md), [Windows 로그인](windows.md#behavior-differences-from-linux) |
| `elevenlabs` | 표시 | 유지 | 공식 구독 API에서 문자 사용량과 한도를 키로 읽는다. 신규 ElevenAPI의 달러 과금 사용량은 별도 범위다. [구독 API](https://elevenlabs.io/docs/api-reference/user/subscription/get/), [ElevenAPI 요금](https://elevenlabs.io/pricing/api), [로컬](elevenlabs.md) |
| `warp` | 표시 | 고급 목록 | Windows에서 계정 단위 사용량을 제공한다. AIBar는 Warp 키로 GraphQL 크레딧을 조회하며 해당 쿼리의 공개 계약은 미확인이다. [Warp 요금 FAQ](https://docs.warp.dev/support-and-community/plans-and-billing/pricing-faqs), [로컬](warp.md) |
| `windsurf` | 숨김 | Windows 숨김 | 제품 페이지가 Devin Desktop으로 연결되고 AIBar는 Devin 웹 세션이나 로컬 SQLite에 의존한다. Windows 추가 목록은 이미 숨김 상태이며 기존 통합은 유지. [제품 페이지](https://windsurf.com/editor), [로컬](windsurf.md), [Windows 필터](windows.md#behavior-differences-from-linux) |
| `zed` | 숨김 | Windows 숨김 | Zed는 Windows와 AI 과금을 지원한다. AIBar의 편집기 인증은 macOS Keychain을 사용하며 수동 웹 조회는 비공개 경로다. [Windows](https://zed.dev/windows), [과금](https://zed.dev/docs/account/billing), [로컬](zed.md) |
| `perplexity` | 숨김 | Windows 숨김 | Computer 크레딧은 유효하다. AIBar는 비공개 과금 경로와 브라우저 쿠키를 사용하므로 기존 통합과 수동 경로는 유지. [Perplexity Pro](https://www.perplexity.ai/pro), [로컬](perplexity.md) |
| `mimo` | 표시 | 유지 | 전용 Token Plan 키로 공식 리전별 API의 잔여 크레딧을 조회한다. Windows에서는 API 설정을 우선 노출할 근거가 있다. [Xiaomi 크레딧 API](https://mimo.mi.com/docs/en-US/api/asset/credits-get), [로컬](mimo.md) |
| `doubao` | 표시 | 고급 목록 | Ark Coding·Agent Plan 쿼터는 `arkcli`로 읽고, 키 경로는 별도 요청 한도를 제공한다. 현재 Windows CLI 연동은 미검증이다. [Volcengine Ark CLI](https://docs.volcengine.com/docs/ark/coding-plan-personal-ark-cli?lang=en), [로컬](doubao.md) |
| `sakana` | 숨김 | Windows 숨김 | 공식 API 플랫폼은 운영 중이다. AIBar는 수동 쿠키로 결제 HTML을 읽으며 구독 쿼터의 공식 조회 계약은 미확인이다. [Sakana API 플랫폼](https://sakana.ai/api-platform/), [로컬](sakana.md) |
| `abacus` | 숨김 | Windows 숨김 | ChatLLM의 컴퓨팅 크레딧은 유효하나 AIBar의 잔액과 청구일 조회에는 브라우저 세션과 내부 API가 필요하다. [Abacus 과금 FAQ](https://abacus.ai/help/chatllm-ai-super-assistant/faqs/billing), [로컬](abacus.md) |
| `mistral` | 숨김 | Windows 숨김 | Mistral은 Vibe 및 API 사용량을 공식 제공한다. AIBar는 `admin.mistral.ai` 웹 세션으로 과금과 구독량을 읽으므로 Windows 일반 추가에서는 숨김 유지. [Mistral 과금·사용량](https://docs.mistral.ai/admin/billing-usage), [로컬](mistral.md) |
| `deepseek` | 표시 | 유지 | 공식 API 키로 잔액을 읽을 수 있다. 상세 지출은 별도 웹 세션이 필요하므로 Windows 기본 설정은 잔액 조회에 맞춘다. [DeepSeek 잔액 API](https://api-docs.deepseek.com/api/get-user-balance/), [로컬](deepseek.md) |
| `deepinfra` | 표시 | 고급 목록 | 운영 중인 서비스이며 API 키로 월 지출과 선불 잔액을 읽는다. AIBar가 쓰는 결제 경로의 공개 원문은 미확인이다. [요금](https://deepinfra.com/pricing), [서비스 상태](https://status.deepinfra.com/), [로컬](deepinfra.md) |
| `codebuff` | 표시 | 퇴역 검토 | 공식적으로 2026-12-01 종료 및 신규 구매 중단을 공지했다. 기존 크레딧·구독 API 통합은 전체 플랫폼 제거 후보다. [종료 공지](https://www.codebuff.com/pricing?refer=similarlabs_coding-assistants_codebuff), [후속 제품 Freebuff](https://freebuff.com/), [로컬](codebuff.md) |
| `venice` | 표시 | 유지 | 공식 키 기반 API 한도와 잔액 조회 경로가 있다. Windows에서는 API를 우선하고 웹 구독 크레딧은 별도 소스로 취급. [Venice API 한도](https://docs.venice.ai/api-reference/endpoint/api_keys/rate_limits), [로컬](venice.md) |
| `commandcode` | 표시 | 고급 목록 | 공식 문서에 구독 사용량 창이 있고 AIBar는 키로 한도와 월 크레딧을 읽는다. AIBar 결제 경로의 공개 계약은 미확인이다. [Command Code 한도](https://commandcode.ai/docs/resources/pricing-limits), [로컬](command-code.md) |
| `qoder` | 숨김 | Windows 숨김 | Qoder는 Windows 설치 및 공식 CLI 사용량 조회를 지원한다. AIBar는 현재 웹 세션을 읽으므로 CLI 연동 전까지 Windows 일반 추가에서 숨김 유지. [Windows 설치](https://docs.qoder.com/qoder/install-windows), [CLI 사용량](https://docs.qoder.com/cli/usage), [로컬](qoder.md) |
| `stepfun` | 숨김 | Windows 숨김 | Step Plan과 공식 사용량 페이지가 있다. AIBar는 웹 로그인이나 수동 토큰으로 비공개 쿼터 경로를 호출하므로 Windows 일반 추가에서 숨김 유지. [공식 Step Plan](https://platform.stepfun.com/step-plan), [로컬](stepfun.md) |
| `bedrock` | 표시 | 고급 목록 | AWS IAM 권한으로 Cost Explorer 지출과 선택적 CloudWatch Claude 활동을 읽는다. Windows에서는 권한과 조회 비용을 안내하는 고급 설정이 적합하다. [Cost Explorer API](https://docs.aws.amazon.com/aws-cost-management/latest/APIReference/API_GetCostAndUsage.html), [CloudWatch 지표](https://docs.aws.amazon.com/bedrock/latest/userguide/monitoring-runtime-metrics.html), [로컬](bedrock.md) |
| `grok` | 표시 | 고급 목록 | 공식 Windows TUI와 ACP 전송은 제공되지만 AIBar가 구독량을 읽는 `_x.ai/billing` 확장의 현재 계약은 미확인이다. [공식 CLI 참조](https://docs.grok.com/build/cli/reference), [Windows 조사](windows-provider-auth-research.md#grok-grok-and-xai-xai), [로컬](grok.md) |
| `groq` | 표시 | 고급 목록 | 실제 조직 사용량은 콘솔 세션으로 읽으며 Windows에서 설정할 수 있는 키 기반 Prometheus 조회는 Enterprise 전용이다. [Groq Prometheus](https://console.groq.com/docs/prometheus-metrics), [Groq 과금](https://console.groq.com/docs/billing-faqs), [로컬](groq.md) |
| `llmproxy` | 표시 | 고급 목록 | 자체 호스팅 프록시의 키와 URL로 `/v1/quota-stats` 집계를 읽는다. 유지보수자가 Windows 바이너리와 쿼터 집계 변경을 공개했다. [프로젝트 릴리스](https://github.com/Mirrowel/LLM-API-Key-Proxy/releases), [로컬](llm-proxy.md) |
| `litellm` | 표시 | 고급 목록 | 자체 호스팅 게이트웨이의 가상 키와 URL로 키별 지출 및 예산을 읽는다. Windows에서는 해당 게이트웨이 사용자에게 제공. [LiteLLM 가상 키](https://docs.litellm.ai/docs/proxy/virtual_keys), [지출 추적](https://docs.litellm.ai/docs/proxy/cost_tracking), [로컬](litellm.md) |
| `bifrost` | 표시 | 고급 목록 | 자체 호스팅 게이트웨이의 가상 키로 자체 예산과 속도 한도를 조회하는 운영자용 통합이다. [공식 쿼터 응답 스키마](https://github.com/maximhq/bifrost/blob/main/docs/openapi/schemas/management/governance.yaml#L703), [로컬](bifrost.md) |
| `aixy` | 표시 | 고급 목록 | Aixy는 키별 비용과 예산을 공개 안내한다. AIBar는 프로젝트 키로 `/v1/usage`를 읽으며 공개 API 문서의 해당 계약은 확인되지 않았다. [Aixy 사용량·예산](https://aixy-gateway.com/docs/limits), [로컬](aixy.md) |
| `deepgram` | 표시 | 유지 | 공식 프로젝트 사용량 API를 `usage:read` 권한 키로 조회해 음성 처리 사용량을 읽는다. Windows에서도 프로젝트 범위를 지정할 수 있다. [Deepgram 사용량 API](https://developers.deepgram.com/reference/manage/usage/get), [로컬](deepgram.md) |
| `soniox` | 표시 | 유지 | 조직 관리 키로 선불 잔액과 월 지출을 읽는 공식 API가 있어 Windows에서도 같은 인증 방식을 쓸 수 있다. [Soniox 조직 잔액 API](https://docs.soniox.com/api-reference/organization/get_organization_balance) · [저장소](soniox.md) |
| `poe` | 표시 | 유지 | 사용자 API 키로 계산 포인트 잔액과 최근 사용 내역을 읽는 공식 API가 있다. [Poe Usage API](https://creator.poe.com/docs/resources/usage-api) · [저장소](poe.md) |
| `chutes` | 표시 | 유지 | API 키로 구독 사용량과 쿼터를 읽는 구현이다. 공급사는 API와 구독을 공개 문서화하지만 개별 관리 경로의 응답 계약은 공개 자료에서 확인하지 못했다. [Chutes 시작 가이드](https://chutes.ai/docs/guides/starter-guide) · [공식 API 탐색기](https://api.chutes.ai/docs) · [저장소](chutes.md) |
| `neuralwatt` | 표시 | 고급 목록 | API 키로 선불 USD 잔액과 구독 kWh 사용량을 구분한다. 공급사는 두 과금 방식을 안내하지만 쿼터 응답 스키마는 공개 자료에서 확인하지 못했다. [Neuralwatt 과금 FAQ](https://portal.neuralwatt.com/faq) · [저장소](neuralwatt.md) |
| `helmcode` | 숨김 | Windows 숨김 | Helmcode와 NaN의 크레딧 상품은 확인되며 AIBar의 두 테넌트 조회는 비공개 대시보드 세션에 의존한다. [Helmcode 크레딧](https://helmcode.com/docs/credits) · [NaN Builders](https://nan.builders/) · [저장소](helmcode.md) |
| `clawrouter` | 표시 | 유지 | OpenClaw가 정책별 키의 월 예산과 사용량을 반환하는 `/v1/usage`를 문서화한다. [OpenClaw ClawRouter 문서](https://docs.openclaw.ai/providers/clawrouter) · [저장소](clawrouter.md) |
| `longcat` | 숨김 | Windows 숨김 | 공식 콘솔이 API 사용량을 제공하며 AIBar의 토큰팩·잔여 쿼터 조회는 비공개 웹 세션에 의존한다. [LongCat API FAQ](https://longcat.com/platform/docs/faq) · [저장소](longcat.md) |
| `sub2api` | 표시 | 고급 목록 | 자체 호스팅 주소와 키가 필요한 경로로, upstream 소스가 `/v1/usage`를 구현하며 AIBar는 쿼터와 지갑을 조회한다. [upstream 게이트웨이 소스](https://github.com/Wei-Shaw/sub2api/blob/main/backend/internal/server/routes/gateway.go) · [저장소](sub2api.md) |
| `wayfinder` | 표시 | 고급 목록 | 별도로 가동한 로컬 또는 자체 호스팅 라우터의 상태와 경로별 절감 통계를 읽는다. [Wayfinder 게이트웨이 설정](https://github.com/asdecided/WayfinderRouter/blob/main/docs/gateway-config.md) · [저장소](wayfinder.md) |
| `zenmux` | 표시 | 유지 | Management API 키로 구독 쿼터와 종량제 크레딧 잔액을 읽는 공식 관리 경로가 있다. [ZenMux 관리 API 안내](https://zenmux.ai/docs/guide/quickstart.html) · [저장소](zenmux.md) |
| `aiand` | 표시 | 유지 | 공식 요청 로그 API를 키로 읽어 최근 30일 지출을 집계한다. 1,000건을 넘으면 부분 합계로 표시한다. [ai& 요청 로그 API](https://docs.aiand.com/analytics/logs/) · [저장소](aiand.md) |
| `zoommate` | 숨김 | Windows 숨김 | Zoom은 AI 크레딧을 공식 안내한다. AIBar는 내부 웹 경로와 SSO 쿠키 또는 수명이 짧은 수동 토큰에 의존한다. [Zoom AI 크레딧 안내](https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0085614) · [저장소](zoommate.md) |
| `xai` | 표시 | 유지 | 관리 키와 팀 ID로 개발자 플랫폼의 선불 잔액과 지출을 읽는 공식 API가 있다. [xAI Management Billing API](https://docs.grok.com/developers/rest-api-reference/management/billing) · [저장소](xai.md) |
| `xapi` | 숨김 | Windows 숨김 | X 개발자 콘솔의 유료·무료 크레딧이 대상이며 AIBar 조회에는 콘솔 세션이 필요하다. [X API 크레딧 문서](https://docs.x.com/x-api/getting-started/pricing) · [저장소](xapi.md) |
| `notion` | 숨김 | Windows 숨김 | Notion은 AI·워크스페이스 크레딧 대시보드를 제공하며 AIBar는 세션 쿠키가 필요한 내부 API를 사용한다. [Notion 크레딧 대시보드](https://www.notion.com/help/track-notion-credits-usage) · [저장소](notion.md) |
| `ibmbob` | 표시 | 고급 목록 | IBM이 월별 Bobcoin을 문서화한다. AIBar는 포털 키로 팀 예산을 읽지만 해당 프로필·예산 API 계약은 공개 자료에서 확인하지 못했다. [IBM Bobcoins](https://bob.ibm.com/docs/ide/account/bobcoins) · [저장소](ibm-bob.md) |
| `nous` | 표시 | 고급 목록 | Nous Portal의 크레딧 조회에 Hermes 로그인 파일 또는 OAuth 토큰이 필요하다. 공개 잔액 API 계약은 확인하지 못했다. [Nous Portal](https://portal.nousresearch.com/) · [저장소](nous.md) |
| `muse` | 표시 | 고급 목록 | Meta는 Windows CLI와 `muse usage`를 문서화한다. 현재 AIBar 구독 조회는 인라인 로그인 토큰과 macOS Keychain 경로를 지원하며 Windows 기본 저장 방식은 미검증이다. [Meta Muse Code 구독](https://dev.meta.ai/docs/muse-code/subscriptions) · [저장소](muse.md) |
| `coderabbit` | 표시 | 유지 | 공식 Windows CLI의 `usage`를 AIBar가 실행해 리뷰 수와 갱신 정보를 읽는다. 공급사는 구조화된 출력도 제공한다. [Windows 설치](https://docs.coderabbit.ai/cli/windows) · [CLI 사용량](https://docs.coderabbit.ai/cli/reference#usage) · [저장소](coderabbit.md) |
| `replicate` | 숨김 | Windows 숨김 | 공급사가 선불 크레딧을 제공하며 AIBar 잔액 조회에는 청구 페이지 세션 쿠키가 필요하다. [Replicate 선불 크레딧](https://replicate.com/docs/topics/billing/prepaid-credit) · [저장소](replicate.md) |
| `huggingface` | 표시 | 유지 | 세분화된 권한의 토큰으로 Inference Providers 사용량을 읽을 수 있다. 선택적 지갑 정보만 브라우저 세션에 의존한다. [Hugging Face Inference 과금](https://huggingface.co/docs/inference-providers/en/pricing) · [저장소](huggingface.md) |
| `raycast` | 숨김 | Windows 숨김 | Raycast는 Windows 앱과 AI 크레딧을 제공한다. AIBar 크레딧 조회는 웹사이트 세션과 비공개 경로에 의존한다. [Raycast AI 크레딧](https://manual.raycast.com/ai/ai-credits) · [Windows 변경 기록](https://www.raycast.com/changelog/windows) · [저장소](raycast.md) |
| `pi` | 숨김 | 고급 목록 | 로그인 없이 Pi·OMP 로컬 세션 토큰을 집계한다. Windows 추가 필터는 현재 `auto` 전용인 Pi를 제외하므로 세션 경로 검증 후 고급 목록 노출을 평가한다. [Pi 세션 형식](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/sessions.md) · [저장소](pi.md) · [Windows 필터](../Integrations/Linux/qml/SettingsWindow.qml#L57) |
| `v0` | 표시 | 유지 | Platform API 키로 청구와 요청 제한을 읽는 공식 API가 있으며 프로젝트 범위도 지정할 수 있다. [v0 청구 API](https://v0.app/docs/api/v1/reference/user/get-billing) · [저장소](v0.md) |
| `typesafe` | 숨김 | Windows 숨김 | TypeSafe 크레딧은 공식 도움말로 확인되며 AIBar의 청구 요약 조회는 콘솔 쿠키가 필요한 내부 경로를 사용한다. [TypeSafe 크레딧 도움말](https://help.typesafe.ai/articles/7771619341-how-do-i-add-credits) · [저장소](typesafe.md) |
| `hyper` | 표시 | 고급 목록 | Charm은 Hypercredit 잔액과 갱신 주기를 문서화한다. AIBar가 제공하는 키 기반 `/v1/credits` 경로의 현행 공개 계약은 재확인하지 못했다. [Charm Hyper 요금 및 크레딧](https://hyper-docs.charm.land/docs/plans-billing/) · [저장소](hyper.md) |
| `gitkraken` | 표시 | 고급 목록 | 공식 주간 AI 크레딧 화면과 GitLens 사용량 구현이 있다. AIBar 설정에는 웹 세션에서 얻은 별도 인증 토큰이 필요하다. [GitKraken 계정 안내](https://help.gitkraken.com/gk-dev/gk-dev-account/) · [GitLens 구현](https://github.com/gitkraken/vscode-gitlens/blob/9761f154e3b7ad4b51c510c830ef770628fb43c7/src/plus/ai/aiProviderService.ts) · [저장소](gitkraken.md) |
| `futureagi` | 표시 | 고급 목록 | 공식 Usage Summary와 대응하는 청구 기간별 사용량·예상 비용을 API 키와 비밀 키의 한 쌍으로 조회한다. [Future AGI 사용량 문서](https://docs.futureagi.com/docs/billing/guides/control-spend) · [공식 OpenAPI](https://api.futureagi.com/docs/?format=openapi) · [저장소](futureagi.md) |
| `devpass` | 표시 | 유지 | 공식 키 조회 API로 플랜 크레딧과 프리미엄 주간 사용량을 읽는다. [DevPass Usage API](https://docs.llmgateway.io/developers/devpass-usage) · [저장소](devpass.md) |
| `atlascloud` | 표시 | 유지 | 표준 키로 계정 전체의 가용 USD 잔액을 읽는 공개 결제 API가 있어 Windows 키 온보딩에 적합합니다. [공식 잔액 API](https://www.atlascloud.ai/docs/public-api/balance), [AIBar](atlascloud.md) |
| `vercel` | 표시 | 유지 | 공개 AI Gateway API에서 팀 잔액과 누적 지출을 읽을 수 있고, 개인 예산에는 별도 토큰과 팀 ID가 필요합니다. [공식 크레딧 API](https://vercel.com/docs/ai-gateway/sdks-and-apis/rest-api#check-credit-balance), [AIBar](vercel.md) |
| `llmman` | 표시 | 고급 목록 | 공식 Windows 설치가 있고 `/llmman/node`로 모델 메모리를 읽습니다. 실행 중인 로컬 또는 원격 데몬이 필요합니다. [설치 및 노드 API](https://github.com/llmmanorg/llmman/blob/main/docs/api.md), [공식 Windows 설치](https://github.com/llmmanorg/llmman#installation), [AIBar](llmman.md) |
| `xkiro` | 표시 | 고급 목록 | 문서화된 키 API로 일일 무료 토큰을 읽으며, 현재 통합이 제공하는 범위는 무료 토큰 카운터입니다. [공식 사용량 API](https://docs.xkiro.com/api/usage/), [AIBar](xkiro.md) |
| `museai` | 숨김 | Windows 숨김 | Meta 개인 에이전트의 주간 토큰은 비공개 사이트 액션과 웹 세션이 필요합니다. 공식 제품은 확인했으며 조회 계약은 공개 자료에서 미확인입니다. [Meta Muse](https://muse.ai/), [AIBar](museai.md) |
| `lithosai` | 숨김 | Windows 숨김 | 공식 추론 서비스는 확인했으며, 조직별 잔액을 읽는 콘솔 쿠키 및 CSRF 계약은 공개 자료에서 미확인입니다. [공식 요금표](https://www.lithosai.com/pricing), [AIBar](lithosai.md) |
| `workbuddy` | 숨김 | Windows 숨김 | Tencent가 사용량 페이지를 안내하며, AIBar는 웹 세션과 브라우저에 맞는 User-Agent를 요구합니다. 조회 계약은 공개 자료에서 미확인입니다. [공식 사용량 안내](https://www.workbuddy.cn/docs/workbuddy/Usage), [AIBar](workbuddy.md) |
| `tavily` | 표시 | 유지 | 공개 `/usage`가 요금제·키·종량제 크레딧을 직접 제공하며 표준 API 키 하나로 설정할 수 있습니다. [공식 사용량 API](https://docs.tavily.com/documentation/api-reference/endpoint/usage), [AIBar](tavily.md) |
| `linkup` | 표시 | 유지 | 공개 조회 API가 표준 키로 현재 선불 USD 잔액을 제공합니다. [공식 잔액 API](https://docs.linkup.so/pages/documentation/endpoints/account/balance), [AIBar](linkup.md) |
| `tinyapi` | 숨김 | Windows 숨김 | 공식 요금표로 크레딧은 확인되며, 합산 잔액 조회는 자동 가져오기가 없는 Windows에서 수동 세션을 요구합니다. 조회 계약은 공개 자료에서 미확인입니다. [공식 요금표](https://tinyapi.rest/pricing), [AIBar](tinyapi.md) |
| `exa` | 표시 | 고급 목록 | 문서화된 월간 키별 지출 조회에는 팀 관리용 서비스 키와 조회 대상 키 ID가 필요합니다. [공식 키 사용량 API](https://exa.ai/docs/reference/team-management/get-api-key-usage), [AIBar](exa.md) |
| `cosmic` | 표시 | 고급 목록 | 공식 CLI 소스에 프로젝트 토큰 사용량 조회가 있으며, 별도 개인 액세스 토큰과 프로젝트 ID가 필요합니다. [공식 CLI 조회 코드](https://github.com/cosmicjs/cli/blob/main/src/api/dashboard/billing.ts), [AIBar](cosmic.md) |
| `aerostack` | 표시 | 고급 목록 | 공식 결제 API가 월간 AI 토큰을 제공하며, 설정에는 만료 시 교체해야 하는 계정 JWT가 필요합니다. [공식 결제 API](https://docs.aerostack.dev/billing/), [AIBar](aerostack.md) |
| `sailresearch` | 표시 | 고급 목록 | 공개 Usage API가 조직 잔액과 추론·Sailbox 지출을 제공해 해당 플랫폼 운영자에게 유용합니다. [공식 사용량 API](https://docs.sailresearch.com/usage-endpoints), [AIBar](sailresearch.md) |
| `sofya` | 표시 | 고급 목록 | 공개 계정 API로 요금제 및 구매 크레딧을 따로 읽으며, 월간 갱신은 자격이 있는 계정에 적용됩니다. [공식 계정 API](https://sofya.co/docs), [AIBar](sofya.md) |
| `fal` | 표시 | 유지 | 문서화된 계정 결제 API가 `billing:usage:read` 권한의 키로 현재 크레딧을 제공합니다. [공식 결제 API](https://fal.ai/docs/platform-apis/v1/account/billing), [AIBar](fal.md) |
| `flora` | 표시 | 고급 목록 | 공식 사용량 API에서 잔액과 월간 지출을 읽으려면 결제 권한이 있는 키와 워크스페이스 ID가 필요합니다. [공식 워크스페이스 API](https://developer.flora.ai/reference/operations/getworkspaceusage/), [AIBar](flora.md) |
| `parallel` | 숨김 | Windows 숨김 | 공식 선불 크레딧은 확인되며, AIBar의 잔액 조회는 로그인한 대시보드 세션을 요구합니다. 내부 조회 계약은 공개 자료에서 미확인입니다. [공식 가격 및 크레딧](https://parallel.ai/pricing), [AIBar](parallel.md) |
| `claudeplatform` | 숨김 | Windows 숨김 | Claude API 크레딧은 별도 추적 가치가 있지만, 현재 잔액과 지급 내역 조회는 Console 세션에 의존합니다. 공개 Admin API는 사용량과 비용을 제공합니다. [Anthropic 사용량·비용 API](https://platform.claude.com/docs/en/manage-claude/usage-cost-api), [Anthropic API 크레딧 안내](https://platform.claude.com/docs/en/about-claude/api-credits-for-subscribers), [AIBar](claudeplatform.md) |
| `munito` | 표시 | 고급 목록 | 공식 Admin API에서 조직의 일간·월간 지출 한도를 읽으려면 계정 데이터 읽기 권한이 있는 관리자 키가 필요합니다. [공식 지출 한도 API](https://docs.munito.ai/api/getSpendLimits), [AIBar](munito.md) |
| `traecn` | 숨김 | Windows 숨김 | TRAE 중국판 구독은 공식 문서에서 확인했으며, AIBar는 웹 세션을 토큰으로 교환합니다. 개인 한도 조회 계약은 공개 자료에서 미확인입니다. [TRAE CN 구독 관리](https://docs.trae.cn/ide_subscription-management), [AIBar](traecn.md) |
| `chatbox` | 표시 | 고급 목록 | Windows 앱의 유료 라이선스 키로 잔여량을 읽는 경로는 공개 클라이언트 소스로 확인되며, 별도 공개 API 계약은 미확인입니다. [공식 클라이언트 소스](https://github.com/chatboxai/chatbox/blob/0ac6385ae1ff5bf778777826da3c5edcd55b61b8/src/renderer/packages/remote.ts#L368), [AIBar](chatbox.md) |
| `abliteration` | 표시 | 고급 목록 | 공식 서비스와 선불 결제는 확인되며, 로컬 플러그인이 쓰는 `/v1/credits` 응답 계약은 공개 문서에서 미확인입니다. [공식 요금표](https://abliteration.ai/pricing/), [AIBar](abliteration.md) |
| `opendesign` | 숨김 | Windows 숨김 | 공식 구독은 확인되며, 워크스페이스 구독 한도는 웹 세션을 요구합니다. 내부 조회 계약과 실계정 재현은 미확인입니다. [공식 구독·결제 안내](https://open-design.ai/help/billing/), [AIBar](opendesign.md) |
| `siliconflow` | 표시 | 유지 | 국제 계정은 공식 키 API로 USD 잔액을 읽습니다. 중국 잔액 API는 종료되어 콘솔 세션 경로를 별도 취급해야 합니다. [국제 잔액 API](https://docs.siliconflow.com/en/api-reference/userinfo/get-user-info), [중국 릴리스 노트](https://docs.siliconflow.cn/docs/release-notes/overview), [AIBar](siliconflow.md) |
| `tripo` | 표시 | 고급 목록 | 3D 생성 계정의 가용·예약 크레딧을 공식 키 API로 읽는 전문 통합입니다. [공식 계정 API](https://developers.tripo3d.ai/en/docs/account), [AIBar](tripo.md) |
| `googledeveloper` | 숨김 | Windows 숨김 | Google의 월별 지급 크레딧은 공식 혜택이며, 남은 금액의 조회는 로그인한 혜택 페이지에 의존합니다. 내부 조회 계약은 공개 자료에서 미확인입니다. [Google 공식 혜택 FAQ](https://developers.google.com/profile/help/benefits), [AIBar](googledeveloper.md) |
| `trustedrouter` | 표시 | 고급 목록 | 공식 `GET /v1/key`로 선택한 키의 지출과 한도를 읽습니다. 조직 전체 잔액에는 별도 관리 키가 필요합니다. [공개 응답 코드](https://github.com/Lore-Hex/quill-router/blob/main/src/trusted_router/serialization.py), [공식 키 조회 가이드](https://aws.trustedrouter.com/docs/spend-controls), [AIBar](trustedrouter.md) |
