# Builds the CodexBar CLI natively on Windows (Swift for Windows toolchain).
#
#   powershell -ExecutionPolicy Bypass -File Scripts\windows\build.ps1 [-Configuration release] [-Product CodexBarCLI]
#
# - Stages the OS-provided winsqlite3 import library as sqlite3.lib: SweetCookieKit links `sqlite3`
#   unconditionally, and Windows ships SQLite as winsqlite3.dll.
# - Passes _ALLOW_COMPILER_AND_STL_VERSION_MISMATCH: MSVC STL 14.52+ requires Clang 22, while current Swift
#   toolchains bundle Clang 21. Drop it once the Swift toolchain catches up.
# - Uses the checked-in Package.resolved as-is so the macOS-only pins are not rewritten on Windows.
# - Embeds codexbar.manifest so the CLI runs with the UTF-8 code page (non-ASCII paths such as Korean user names).
param(
    [ValidateSet("debug", "release")] [string] $Configuration = "debug",
    [string] $Product = "CodexBarCLI",
    [switch] $Incremental
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")

$kitLib = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\Lib\*\um\x64\winsqlite3.lib" |
    Sort-Object FullName -Descending | Select-Object -First 1
if (-not $kitLib) { throw "winsqlite3.lib not found; install the Windows 10/11 SDK." }
$libDir = Join-Path $root ".build\windows-lib"
New-Item -ItemType Directory -Force $libDir | Out-Null
Copy-Item $kitLib.FullName (Join-Path $libDir "sqlite3.lib") -Force
$env:CODEXBAR_SQLITE3_LIB_DIR = $libDir

$stlOptOut = "-D_ALLOW_COMPILER_AND_STL_VERSION_MISMATCH"
# Embed codexbar.manifest (UTF-8 process code page). link.exe runs mt.exe for this, so put the SDK's on PATH.
$kitVersion = Split-Path -Leaf (Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $kitLib.FullName)))
$mtDir = "${env:ProgramFiles(x86)}\Windows Kits\10\bin\$kitVersion\x64"
if (-not (Test-Path (Join-Path $mtDir "mt.exe"))) { throw "mt.exe not found in $mtDir; install the Windows SDK." }
$env:PATH = "$mtDir;$env:PATH"
$manifest = Join-Path $PSScriptRoot "codexbar.manifest"
# Release builds carry no debug info: Swift for Windows otherwise embeds ~80 MB of DWARF that packaging stripped anyway,
# and skipping it shortens the build. SwiftFormat's and compnerd's Windows release workflows do the same.
$extraFlags = @()
if ($Configuration -eq "release") {
    $extraFlags += @("-debug-info-format", "none")
    if ($Incremental) { $extraFlags += @("-Xswiftc", "-no-whole-module-optimization") }
}
# LLVM's multithreaded lld-link is bundled with the Swift for Windows toolchain and links CodexBarCore much faster than MSVC link.exe.
if (Get-Command lld-link -ErrorAction SilentlyContinue) {
    $extraFlags += @("-Xswiftc", "-use-ld=lld")
}
Push-Location $root
try {
    swift build -c $Configuration --product $Product --only-use-versions-from-resolved-file @extraFlags `
        -Xcc $stlOptOut -Xcxx $stlOptOut -Xlinker /MANIFEST:EMBED -Xlinker "/MANIFESTINPUT:$manifest"
    $buildExit = $LASTEXITCODE
    # Swift Build on Windows also copies resource bundles into the package root (rayo-lang/rayo#220).
    # Remove only root files that are byte-identical to a resource, plus the bundle's generated Info.plist.
    $resources = Join-Path $root "Sources\CodexBarCore\Resources"
    Get-ChildItem $resources -Recurse -File | ForEach-Object {
        $stray = Join-Path $root $_.Name
        if ((Test-Path $stray -PathType Leaf) -and
            (Get-FileHash $stray).Hash -eq (Get-FileHash $_.FullName).Hash) { Remove-Item $stray }
    }
    $plist = Join-Path $root "Info.plist"
    if ((Test-Path $plist) -and (Select-String -Path $plist -Pattern "CodexBarCore.resources" -Quiet)) { Remove-Item $plist }
    if ($buildExit -ne 0) { exit $buildExit }
    $bin = (swift build -c $Configuration --show-bin-path).Trim()
    Write-Host "Built $Product -> $bin"
} finally {
    Pop-Location
}
