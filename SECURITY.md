# Security Policy / 보안 정책

## Supported Versions

Only the latest published Windows release (`windows-v*`) on the `windows-port` branch receives security updates.

최신 게시된 Windows 릴리스(`windows-v*`, `windows-port` 브랜치)만 보안 업데이트를 지원합니다.

## Reporting a Vulnerability / 취약점 제보

Please **do not** report security vulnerabilities through public GitHub issues.

보안 취약점은 공개 GitHub Issue로 등록하지 마세요.

Instead, use GitHub's **Private Vulnerability Reporting** on this repository:

- https://github.com/gitjay3/AIBar/security/advisories/new

Please include:
- A clear description of the issue and affected component (Qt desktop UI, Swift CLI, installer, or provider integration)
- Steps to reproduce or proof of concept
- Potential impact (e.g. credential exposure, local privilege escalation, arbitrary code execution)

## Verifying Official Releases / 공식 릴리스 검증

All official Windows releases are built on GitHub Actions from pinned action commits and include GitHub Artifact Attestations (`actions/attest`) along with GitHub's per-asset SHA-256 digests.

You can verify a downloaded release using the GitHub CLI:

```powershell
gh release verify <tag> -R gitjay3/AIBar
gh release verify-asset <tag> <downloaded-file> -R gitjay3/AIBar
```
