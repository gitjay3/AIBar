# Sends one command to the agent running inside Windows Sandbox (see start.ps1) and prints its result.
#
#   powershell -File Scripts\windows\sandbox-qa\send.ps1 "click 130 307"   # window-relative physical pixels
#   ... "wheel 1000 800 -1200"   # scroll at a point; negative scrolls down
#   ... "key 27"                 # press a virtual-key code (27 = Escape)
#   ... "shot providers"         # save .build\sandbox-qa\out\shots\providers.png
#   ... "state"                  # windows, sandbox settings file and sign-in related processes
#   ... "quit"                   # stop the app and the agent
param([Parameter(Mandatory = $true)] [string] $Command)
$ErrorActionPreference = "Stop"
$out = Join-Path (Resolve-Path (Join-Path $PSScriptRoot "..\..\..")) ".build\sandbox-qa\out"
if (-not (Test-Path (Join-Path $out "ready.txt"))) { throw "No sandbox session; run start.ps1 first." }

# Commands are numbered; the agent runs them strictly in order.
$seqFile = Join-Path $out ".seq"
$seq = 1 + [int](Get-Content $seqFile -ErrorAction SilentlyContinue)
Set-Content $seqFile $seq
New-Item -ItemType Directory -Force (Join-Path $out "cmd") | Out-Null
$temporary = Join-Path $out "cmd\$seq.tmp"
[System.IO.File]::WriteAllText($temporary, $Command)
Move-Item $temporary (Join-Path $out "cmd\$seq.txt")

$result = Join-Path $out "res\$seq.txt"
$deadline = (Get-Date).AddSeconds(30)
while (-not (Test-Path $result)) {
    if ((Get-Date) -gt $deadline) { throw "No result for command $seq; see $out\agent.log." }
    Start-Sleep -Milliseconds 200
}
Get-Content -Encoding utf8 $result
