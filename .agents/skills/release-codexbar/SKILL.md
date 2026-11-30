---
name: release-codexbar
description: "CodexBar release: versioning, signed tag, CI release pipeline, appcast/Homebrew verification, post-release bump."
---

# CodexBar Release

Use for releasing CodexBar. Publication is owned by the GitHub Actions pipeline (`.github/workflows/release.yml`);
`docs/RELEASING.md` is the source of truth and wins over this skill if they disagree.

## Start

1. Work from the app repo unless asked otherwise. Only release when explicitly requested.
2. Check repo state, current version (`version.env`), latest tag/release, and `docs/RELEASING.md`.
3. Confirm `CHANGELOG.md` is complete, user-facing, deduped, and has a dated `## X.Y.Z — YYYY-MM-DD` section
   on top (the date must not be in the future).
4. Never publish locally. `Scripts/release.sh` and `Scripts/make_appcast.sh` are retired; `Scripts/mac-release`
   refuses publishing commands. Fix pipeline blockers in the workflow or scripts instead of bypassing CI.
5. Never print key material.

## Key Material

Signing, notarization, Sparkle and tap credentials live in repository secrets and are used only by CI:
`MACOS_SIGNING_P12`, `MACOS_SIGNING_P12_PASSWORD`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY_P8`,
`SPARKLE_PRIVATE_KEY`, `HOMEBREW_TAP_TOKEN`. The Sparkle key must match the existing `SUPublicEDKey`
(see `.github/release.json`); never substitute another app's key.

Locally you only need an SSH key listed in `.github/release-allowed-signers` to create the signed annotated tag.
Load `$release-private` if it exists before resolving Peter-owned signing-key locators.

## CodexBar

Paths:

- pipeline: `.github/workflows/release.yml` (calls `release-cli.yml` and `release-linux-desktop.yml`)
- publish/appcast: `.github/scripts/release.py`; Homebrew: `.github/scripts/homebrew.py`
- app signing/notarization (run by CI): `Scripts/sign-and-notarize.sh`
- local read-only helpers: `Scripts/mac-release status|notes|changelog-html|verify-appcast|check-assets`,
  `Scripts/check-release-assets.sh`, `Scripts/verify_appcast.sh` (they need the shared `agent-scripts` checkout
  or `MAC_RELEASE_TOOL`)
- release assets: `CodexBar-macos-universal-<version>.zip`, `CodexBar-macos-universal-<version>.dSYM.zip`
- version file: `version.env`; changelog: `CHANGELOG.md`; feed: `appcast.xml` (updated on `main` by CI)
- Homebrew tap: `steipete/homebrew-tap` (`Casks/codexbar.rb`, `Formula/codexbar.rb`)

Rehearse (no tag, release, appcast or tap changes):

```bash
gh workflow run release.yml --ref main -f dry_run=true
```

Normal release:

1. Set `version.env` (marketing version, build number above every published appcast entry) and finalize the
   changelog section. Merge to `main` and wait for green **push** CI on that exact commit.
2. Create an SSH-signed, annotated tag on that commit and push it:

   ```bash
   git tag -s -a v<VERSION> -m "CodexBar <VERSION>"
   git push origin v<VERSION>
   ```

   Or dispatch `release.yml` from `main` with `tag=v<VERSION>` and `dry_run=false`. The pipeline never creates,
   moves or overwrites tags, and refuses an existing GitHub Release (drafts included).
3. Watch the run: `gh run watch` on the `release.yml` run for that tag.

The pipeline builds every artifact before publishing: the universal app and dSYM, the CLI tarballs
(`CodexBarCLI-v<VERSION>-<platform>-<arch>.tar.gz` plus `.sha256` for `macos-arm64`, `macos-x86_64`,
`linux-x86_64`, `linux-aarch64`, `linux-musl-x86_64`, `linux-musl-aarch64`) and the Linux desktop archives.
It then publishes the GitHub Release, updates `appcast.xml`, and (stable versions only) updates the tap.
Prereleases (`alpha.N`, `beta.N`, `rc.N`) use the Sparkle `beta` channel and never touch Homebrew.

If a step fails after publication, repair that handoff from the retained, verified payload; do not rerun
packaging or recreate the tag. A failed draft stays as a version reservation.

## Verify

Release is not done until assets, live appcast and tap agree:

```bash
gh release view v<VERSION> --json tagName,name,isDraft,isPrerelease,url,assets,body
Scripts/check-release-assets.sh v<VERSION>   # downloads the zip, checks signature/requirement/notarization
Scripts/verify_appcast.sh <VERSION>          # enclosure length + EdDSA signature, codesign, Gatekeeper, staple
brew fetch --cask --force --retry codexbar
brew fetch --formula --force --retry steipete/tap/codexbar
```

Tap audit can be noisy from unrelated formulae; keep evidence specific to the app cask and CLI formula.

## Closeout

1. Confirm the release, appcast and tap checks above.
2. Open the next `## <next> — Unreleased` section at the top of `CHANGELOG.md`; commit, push, then pull `--ff-only`.
3. Optionally install the released zip locally (`ditto -x -k` or Finder, not `unzip`) and check the running version:

   ```bash
   /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' /Applications/CodexBar.app/Contents/Info.plist
   /usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' /Applications/CodexBar.app/Contents/Info.plist
   ```
