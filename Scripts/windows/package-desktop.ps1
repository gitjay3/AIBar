# Builds the Qt desktop app (Integrations/Linux) and the CLI for Windows and stages a portable folder.
#
#   powershell -ExecutionPolicy Bypass -File Scripts\windows\package-desktop.ps1 [-QtDir <Qt>\6.12.1\msvc2022_64]
#       [-Version 0.85.1.1] [-Archive] [-Installer] [-SkipBuild]
#
# Output: .build\windows-dist\AIBar\ with AIBar.exe (tray app), aibar-cli.exe (CLI), Qt and Swift runtime DLLs,
# LICENSE, THIRD-PARTY-NOTICES.txt and VERSION. -Archive also writes .build\windows-dist\AIBar-<Version>-windows-x64.zip,
# and -Installer builds .build\windows-dist\AIBar-<Version>-windows-x64-setup.exe with Inno Setup 6.
# -SkipBuild reuses an already staged folder and only stamps VERSION (and archives/installer): both executables read
# VERSION beside them at runtime, so a release can reuse a folder built before its tag.
# The app resolves `aibar-cli.exe` from its own folder by default.
param(
    [string] $QtDir = (Join-Path $env:USERPROFILE "Qt\6.12.1\msvc2022_64"),
    # Defaults to MARKETING_VERSION from version.env; Windows releases pass MARKETING_VERSION.N from their windows-v tag
    # (docs/windows-release-plan.md).
    [string] $Version,
    [switch] $Archive,
    [switch] $Installer,
    [switch] $SkipBuild,
    [switch] $SkipCli,
    [string] $CliDir
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
if (-not $Version) {
    $versionLine = Select-String -Path (Join-Path $root "version.env") -Pattern "^MARKETING_VERSION=(.+)$" | Select-Object -First 1
    if (-not $versionLine) { throw "MARKETING_VERSION not found in version.env; pass -Version." }
    $Version = $versionLine.Matches[0].Groups[1].Value.Trim()
}
if ($Version -notmatch '^[0-9][0-9A-Za-z._-]{0,79}$') { throw "Invalid version: $Version" }
$dist = Join-Path $root ".build\windows-dist\AIBar"

if ($SkipBuild) {
    if (-not (Test-Path (Join-Path $dist "AIBar.exe") -PathType Leaf)) { throw "No staged package in $dist to reuse." }
} else {
    if (-not (Test-Path (Join-Path $QtDir "bin\qmake.exe"))) { throw "qmake not found under $QtDir; pass -QtDir." }
    # Fallback for --version when VERSION is missing; the packaged app reads VERSION instead.
    $env:CODEXBAR_DESKTOP_VERSION = $Version
    # Swift runtime DLLs: from the toolchain on PATH (a per-user winget install or CI), else the per-user default.
    $swiftRuntime = $env:PATH -split ';' | Where-Object { $_ -and (Test-Path (Join-Path $_ "swiftCore.dll") -PathType Leaf) } |
        Select-Object -First 1
    if (-not $swiftRuntime) {
        $swiftRuntime = Get-ChildItem "$env:LOCALAPPDATA\Programs\Swift\Runtimes\*\usr\bin" -Directory -ErrorAction SilentlyContinue |
            Sort-Object { [version](Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $_.FullName))) } -Descending |
            Select-Object -First 1 -ExpandProperty FullName
    }
    if (-not $swiftRuntime) { throw "Swift runtime DLLs (swiftCore.dll) not found on PATH or under %LOCALAPPDATA%\Programs\Swift\Runtimes." }

    # Release builds carry no debug info (build.ps1), so the CLI needs no stripping.
    if (-not $SkipCli) {
        & (Join-Path $PSScriptRoot "build.ps1") -Configuration release
        if ($LASTEXITCODE) { exit $LASTEXITCODE }
    }
    $cliBin = if ($CliDir) { $CliDir } else { (swift build -c release --show-bin-path).Trim() }
    if (-not (Test-Path (Join-Path $cliBin "CodexBarCLI.exe") -PathType Leaf)) {
        throw "CodexBarCLI.exe not found in $cliBin; run without -SkipCli first."
    }

    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (-not (Test-Path $vswhere)) { throw "vswhere.exe not found; install Visual Studio Build Tools." }
    $vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $vsPath) { throw "Visual Studio C++ x64 build tools not found." }
    $vcvars = Join-Path $vsPath "VC\Auxiliary\Build\vcvars64.bat"
    $buildDir = Join-Path $root ".build\windows-desktop"
    New-Item -ItemType Directory -Force $buildDir | Out-Null
    $pro = Join-Path $root "Integrations\Linux\codexbar-linux.pro"
    cmd /c "call `"$vcvars`" >nul && cd /d `"$buildDir`" && `"$QtDir\bin\qmake.exe`" `"$pro`" CONFIG+=release && nmake /nologo"
    if ($LASTEXITCODE) { exit $LASTEXITCODE }

    # Empty the folder rather than deleting it: it may be open or mapped into Windows Sandbox (sandbox-qa).
    New-Item -ItemType Directory -Force $dist | Out-Null
    Get-ChildItem $dist -Force | Remove-Item -Recurse -Force
    Copy-Item (Join-Path $buildDir "release\AIBar.exe") $dist
    # The app needs no QML debugging, generic input plugins or the software OpenGL fallback (Qt Quick uses Direct3D 11,
    # which falls back to WARP without a GPU).
    & "$QtDir\bin\windeployqt.exe" --release --no-translations --no-opengl-sw --skip-plugin-types qmltooling,generic --qmldir (Join-Path $root "Integrations\Linux\qml") (Join-Path $dist "AIBar.exe")
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    # FluentWinUI3 falls back to Basic and Fusion for some controls; drop the unused style backends windeployqt adds.
    foreach ($style in "Imagine", "Material", "Universal") {
        Remove-Item -Recurse -Force -ErrorAction SilentlyContinue `
            (Join-Path $dist "Qt6QuickControls2$style.dll"),
            (Join-Path $dist "Qt6QuickControls2${style}StyleImpl.dll"),
            (Join-Path $dist "qml\QtQuick\Controls\$style")
    }
    # Drop IDE-only QML type metadata and empty QML module stubs windeployqt leaves behind.
    Get-ChildItem (Join-Path $dist "qml") -Recurse -File -Filter "*.qmltypes" -ErrorAction SilentlyContinue | Remove-Item -Force
    Get-ChildItem (Join-Path $dist "qml") -Recurse -Directory -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } -Descending |
        Where-Object { -not (Get-ChildItem $_.FullName -Force) } |
        Remove-Item -Force

    Copy-Item (Join-Path $cliBin "CodexBarCLI.exe") (Join-Path $dist "aibar-cli.exe")
    Copy-Item (Join-Path $root "LICENSE") $dist
    Copy-Item (Join-Path $PSScriptRoot "THIRD-PARTY-NOTICES.txt") $dist
    Copy-Item (Join-Path $PSScriptRoot "licenses") $dist -Recurse
    Get-ChildItem $cliBin -Directory -Filter "*.bundle" | Copy-Item -Destination $dist -Recurse
    # The Swift runtime is not installed on end-user PCs; ship it beside the CLI.
    Copy-Item (Join-Path $swiftRuntime "*.dll") $dist
    # Drop unreferenced debug/specialized runtime DLLs not imported by the CLI or Qt tray app.
    foreach ($unusedDll in "swiftSwiftOnoneSupport.dll", "swiftRemoteMirror.dll", "swift_Differentiation.dll", "swiftDistributed.dll", "swiftRegexBuilder.dll", "vccorlib140.dll", "concrt140.dll") {
        Remove-Item -Force -ErrorAction SilentlyContinue (Join-Path $dist $unusedDll)
    }
}
Set-Content -Path (Join-Path $dist "VERSION") -Value $Version -Encoding ascii -NoNewline

$size = "{0:N0} MB" -f ((Get-ChildItem $dist -Recurse | Measure-Object Length -Sum).Sum / 1MB)
Write-Host "Staged $dist ($size, version $Version)"

if ($Archive) {
    $distRoot = Split-Path $dist -Parent
    $zip = Join-Path $distRoot "AIBar-$Version-windows-x64.zip"
    Remove-Item -Force -ErrorAction SilentlyContinue $zip
    # Windows' own bsdtar writes "/" entry names; Windows PowerShell's Compress-Archive and ZipFile write "\".
    # The archive keeps the top-level AIBar/ folder so extracting it never scatters files.
    & "$env:SystemRoot\System32\tar.exe" -a -c -f $zip -C $distRoot (Split-Path -Leaf $dist)
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    Write-Host "Archived $zip (SHA-256 $((Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()))"
}

if ($Installer) {
    $distRoot = Split-Path $dist -Parent
    $isccCmd = Get-Command iscc.exe -ErrorAction SilentlyContinue
    $iscc = if ($isccCmd) {
        $isccCmd.Source
    } else {
        @(
            "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
            "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
            "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
        ) | Where-Object { Test-Path $_ -PathType Leaf } | Select-Object -First 1
    }
    if (-not $iscc) { throw "Inno Setup 6 (ISCC.exe) not found on PATH or standard install directories." }
    $setup = Join-Path $distRoot "AIBar-$Version-windows-x64-setup.exe"
    Remove-Item -Force -ErrorAction SilentlyContinue $setup
    & $iscc /Q "/DMyAppVersion=$Version" "/DSourceDir=$dist" "/DOutputDir=$distRoot" "/DRepoRoot=$root" (Join-Path $PSScriptRoot "installer.iss")
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    if (-not (Test-Path $setup -PathType Leaf)) { throw "Expected installer not created: $setup" }
    $setupSize = "{0:N1} MB" -f ((Get-Item $setup).Length / 1MB)
    Write-Host "Built installer $setup ($setupSize, SHA-256 $((Get-FileHash -Algorithm SHA256 $setup).Hash.ToLowerInvariant()))"
}
