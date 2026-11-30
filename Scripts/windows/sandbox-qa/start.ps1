# Starts the Qt desktop app inside Windows Sandbox so UI checks never move the host's mouse or touch the
# host's CodexBar settings, accounts or provider CLIs.
#
#   powershell -ExecutionPolicy Bypass -File Scripts\windows\sandbox-qa\start.ps1 [-AppDir <staged app>] [-Language ko] [-FakeCli]
#
# The sandbox has no network, clipboard, audio or video. The app folder is mapped read-only; only
# .build\sandbox-qa\out is writable. Drive the app with send.ps1, then close the sandbox window to discard it.
# -FakeCli puts no-op codex.cmd and claude.cmd on the sandbox PATH so sign-in buttons take the "started" path.
param(
    [string] $AppDir = "",
    [ValidateSet("system", "en", "ko")] [string] $Language = "system",
    [switch] $FakeCli
)
$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..\..")
if (-not $AppDir) { $AppDir = Join-Path $root ".build\windows-dist\CodexBar" }
$AppDir = (Resolve-Path $AppDir).Path
if (-not (Test-Path (Join-Path $AppDir "CodexBarTray.exe"))) {
    throw "CodexBarTray.exe not found in $AppDir; run Scripts\windows\package-desktop.ps1 or pass -AppDir."
}
if (Get-Process WindowsSandbox, WindowsSandboxRemoteSession -ErrorAction SilentlyContinue) {
    throw "Windows Sandbox is already running; close it first (only one sandbox can run at a time)."
}

$work = Join-Path $root ".build\sandbox-qa"
$qa = Join-Path $work "qa"
$out = Join-Path $work "out"
foreach ($dir in $qa, $out) {
    if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    New-Item -ItemType Directory -Force $dir | Out-Null
}
Copy-Item (Join-Path $PSScriptRoot "agent.ps1") $qa
if ($FakeCli) {
    $bin = New-Item -ItemType Directory -Force (Join-Path $qa "bin")
    foreach ($name in "codex", "claude") {
        Set-Content -Encoding ascii (Join-Path $bin "$name.cmd") "@echo Fake $name CLI: %*"
    }
}
@{ language = $Language } | ConvertTo-Json | Set-Content -Encoding ascii (Join-Path $qa "settings.json")

$config = @"
<Configuration>
  <Networking>Disable</Networking>
  <ClipboardRedirection>Disable</ClipboardRedirection>
  <AudioInput>Disable</AudioInput>
  <VideoInput>Disable</VideoInput>
  <PrinterRedirection>Disable</PrinterRedirection>
  <MemoryInMB>4096</MemoryInMB>
  <MappedFolders>
    <MappedFolder><HostFolder>$AppDir</HostFolder><SandboxFolder>C:\app</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>
    <MappedFolder><HostFolder>$qa</HostFolder><SandboxFolder>C:\qa</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>
    <MappedFolder><HostFolder>$out</HostFolder><SandboxFolder>C:\out</SandboxFolder><ReadOnly>false</ReadOnly></MappedFolder>
  </MappedFolders>
  <LogonCommand>
    <Command>powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File C:\qa\agent.ps1</Command>
  </LogonCommand>
</Configuration>
"@
$wsb = Join-Path $work "codexbar-qa.wsb"
Set-Content -Encoding utf8 $wsb $config
Start-Process $wsb

$ready = Join-Path $out "ready.txt"
$deadline = (Get-Date).AddMinutes(3)
while (-not (Test-Path $ready)) {
    if ((Get-Date) -gt $deadline) { throw "The sandbox did not start the app within 3 minutes; see $out\agent.log." }
    Start-Sleep -Seconds 2
}
Write-Host "Sandbox ready: $(Get-Content $ready). Drive it with send.ps1; screenshots land in $out\shots."
