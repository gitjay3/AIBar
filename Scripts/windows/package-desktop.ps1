# Builds the Qt desktop app (Integrations/Linux) and the CLI for Windows and stages a portable folder.
#
#   powershell -ExecutionPolicy Bypass -File Scripts\windows\package-desktop.ps1 [-QtDir <Qt>\6.12.1\msvc2022_64]
#
# Output: .build\windows-dist\CodexBar\ with CodexBarTray.exe (tray app), codexbar.exe (CLI), Qt and Swift runtime DLLs.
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
$vsPath = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$vcvars = Join-Path $vsPath "VC\Auxiliary\Build\vcvars64.bat"
$buildDir = Join-Path $root ".build\windows-desktop"
New-Item -ItemType Directory -Force $buildDir | Out-Null
$pro = Join-Path $root "Integrations\Linux\codexbar-linux.pro"
cmd /c "call `"$vcvars`" >nul && cd /d `"$buildDir`" && `"$QtDir\bin\qmake.exe`" `"$pro`" CONFIG+=release && nmake /nologo"
if ($LASTEXITCODE) { exit $LASTEXITCODE }

$dist = Join-Path $root ".build\windows-dist\CodexBar"
# Empty the folder rather than deleting it: it may be open or mapped into Windows Sandbox (sandbox-qa).
New-Item -ItemType Directory -Force $dist | Out-Null
Get-ChildItem $dist -Force | Remove-Item -Recurse -Force
Copy-Item (Join-Path $buildDir "release\CodexBarTray.exe") $dist
# The app needs no QML debugging, generic input plugins or the software OpenGL fallback (Qt Quick uses Direct3D 11,
# which falls back to WARP without a GPU).
& "$QtDir\bin\windeployqt.exe" --release --no-translations --no-opengl-sw --skip-plugin-types qmltooling,generic --qmldir (Join-Path $root "Integrations\Linux\qml") (Join-Path $dist "CodexBarTray.exe")
if ($LASTEXITCODE) { exit $LASTEXITCODE }

Copy-Item (Join-Path $cliBin "CodexBarCLI.exe") (Join-Path $dist "codexbar.exe")
Get-ChildItem $cliBin -Directory -Filter "*.bundle" | Copy-Item -Destination $dist -Recurse
# The Swift runtime is not installed on end-user PCs; ship it beside the CLI.
$swiftRuntime = Get-ChildItem "$env:LOCALAPPDATA\Programs\Swift\Runtimes\*\usr\bin" -Directory | Sort-Object FullName -Descending | Select-Object -First 1
Copy-Item (Join-Path $swiftRuntime.FullName "*.dll") $dist

$size = "{0:N0} MB" -f ((Get-ChildItem $dist -Recurse | Measure-Object Length -Sum).Sum / 1MB)
Write-Host "Staged $dist ($size)"
