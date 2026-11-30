# Builds the Qt desktop app (Integrations/Linux) and the CLI for Windows and stages a portable folder.
#
#   powershell -ExecutionPolicy Bypass -File Scripts\windows\package-desktop.ps1 [-QtDir <Qt>\6.12.1\msvc2022_64]
#
# Output: .build\windows-dist\AIBar\ with AIBar.exe (tray app), codexbar.exe (CLI), Qt and Swift runtime DLLs.
# The app launches `codexbar` by name; Windows resolves it from the app's own folder first.
param(
    [string] $QtDir = (Join-Path $env:USERPROFILE "Qt\6.12.1\msvc2022_64")
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
if (-not (Test-Path (Join-Path $QtDir "bin\qmake.exe"))) { throw "qmake not found under $QtDir; pass -QtDir." }

& (Join-Path $PSScriptRoot "build.ps1") -Configuration release
if ($LASTEXITCODE) { exit $LASTEXITCODE }
$cliBin = (swift build -c release --show-bin-path).Trim()

$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $vswhere)) { throw "vswhere.exe not found; install Visual Studio Build Tools." }
$vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vsPath) { throw "Visual Studio C++ x64 build tools not found." }
$vcvars = Join-Path $vsPath "VC\Auxiliary\Build\vcvars64.bat"
$versionLine = Select-String -Path (Join-Path $root "version.env") -Pattern "^MARKETING_VERSION=(.+)$" | Select-Object -First 1
if ($versionLine) { $env:CODEXBAR_DESKTOP_VERSION = $versionLine.Matches[0].Groups[1].Value.Trim() }
$buildDir = Join-Path $root ".build\windows-desktop"
New-Item -ItemType Directory -Force $buildDir | Out-Null
$pro = Join-Path $root "Integrations\Linux\codexbar-linux.pro"
cmd /c "call `"$vcvars`" >nul && cd /d `"$buildDir`" && `"$QtDir\bin\qmake.exe`" `"$pro`" CONFIG+=release && nmake /nologo"
if ($LASTEXITCODE) { exit $LASTEXITCODE }

$dist = Join-Path $root ".build\windows-dist\AIBar"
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

$stagedCli = Join-Path $dist "codexbar.exe"
Copy-Item (Join-Path $cliBin "CodexBarCLI.exe") $stagedCli
# Swift for Windows emits DWARF debug sections into release binaries (~80+ MB); strip debug info from the staged CLI.
$llvmStrip = Get-ChildItem "$env:LOCALAPPDATA\Programs\Swift\Toolchains\*\usr\bin\llvm-strip.exe" -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1
if ($llvmStrip) {
    & $llvmStrip.FullName --strip-debug $stagedCli
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}
if ($env:CODEXBAR_DESKTOP_VERSION) {
    Set-Content -Path (Join-Path $dist "VERSION") -Value $env:CODEXBAR_DESKTOP_VERSION -Encoding ascii -NoNewline
}
Get-ChildItem $cliBin -Directory -Filter "*.bundle" | Copy-Item -Destination $dist -Recurse
# The Swift runtime is not installed on end-user PCs; ship it beside the CLI.
$swiftRuntime = Get-ChildItem "$env:LOCALAPPDATA\Programs\Swift\Runtimes\*\usr\bin" -Directory -ErrorAction SilentlyContinue |
    Sort-Object { [version](Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent $_.FullName))) } -Descending |
    Select-Object -First 1
if (-not $swiftRuntime) { throw "Swift runtime DLLs not found under %LOCALAPPDATA%\Programs\Swift\Runtimes." }
Copy-Item (Join-Path $swiftRuntime.FullName "*.dll") $dist
# Drop unreferenced debug/specialized runtime DLLs not imported by the CLI or Qt tray app.
foreach ($unusedDll in "swiftSwiftOnoneSupport.dll", "swiftRemoteMirror.dll", "swift_Differentiation.dll", "swiftDistributed.dll", "swiftRegexBuilder.dll", "vccorlib140.dll", "concrt140.dll") {
    Remove-Item -Force -ErrorAction SilentlyContinue (Join-Path $dist $unusedDll)
}

$size = "{0:N0} MB" -f ((Get-ChildItem $dist -Recurse | Measure-Object Length -Sum).Sum / 1MB)
Write-Host "Staged $dist ($size)"
