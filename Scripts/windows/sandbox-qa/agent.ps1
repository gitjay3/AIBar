# Runs inside Windows Sandbox at logon (start.ps1 maps it to C:\qa). Starts CodexBar on its settings window and
# executes the commands send.ps1 drops into C:\out\cmd, writing each result to C:\out\res.
$ErrorActionPreference = "Continue"
$out = "C:\out"
New-Item -ItemType Directory -Force "$out\cmd", "$out\res", "$out\shots" | Out-Null
Start-Transcript -Path "$out\agent.log" -Append | Out-Null
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Text; using System.Runtime.InteropServices; using System.Collections.Generic;
public class SandboxInput {
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern void mouse_event(int f, int x, int y, int d, int e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, int f, int e);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  public delegate bool EnumProc(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr p);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  // Visible top-level windows of a process as "handle|title|left,top,right,bottom".
  public static List<string> Windows(uint pid) {
    var list = new List<string>();
    EnumWindows((h, p) => {
      uint owner; GetWindowThreadProcessId(h, out owner);
      if (owner == pid && IsWindowVisible(h)) {
        var title = new StringBuilder(256); GetWindowText(h, title, 256); RECT r; GetWindowRect(h, out r);
        list.Add(h.ToInt64() + "|" + title + "|" + r.L + "," + r.T + "," + r.R + "," + r.B);
      }
      return true; }, IntPtr.Zero);
    return list;
  }
}
"@
# Coordinates and screenshots use physical pixels, matching the window rectangle.
[SandboxInput]::SetProcessDPIAware() | Out-Null

$language = "system"
if (Test-Path "C:\qa\settings.json") { $language = (Get-Content "C:\qa\settings.json" -Raw | ConvertFrom-Json).language }
$config = "$env:LOCALAPPDATA\codexbar"
New-Item -ItemType Directory -Force $config | Out-Null
@{ language = $language } | ConvertTo-Json | Set-Content -Encoding ascii "$config\linux.json"
# start.ps1 -FakeCli stages stand-in provider CLIs here.
if (Test-Path "C:\qa\bin") { $env:PATH = "C:\qa\bin;$env:PATH" }
$app = Start-Process -FilePath "C:\app\AIBar.exe" -ArgumentList "--settings" -WorkingDirectory "C:\app" -PassThru `
    -RedirectStandardError "$out\tray-stderr.log" -RedirectStandardOutput "$out\tray-stdout.log"
"pid=$($app.Id) language=$language" | Set-Content "$out\ready.txt"

function Get-AppWindow {
    foreach ($window in [SandboxInput]::Windows([uint32]$app.Id)) {
        $parts = $window.Split("|")
        if ($parts[1] -match "AIBar|CodexBar|Settings|설정|Usage|Spending") {
            $edges = $parts[2].Split(",") | ForEach-Object { [int]$_ }
            return @{ Handle = [IntPtr][long]$parts[0]; X = $edges[0]; Y = $edges[1]
                      W = $edges[2] - $edges[0]; H = $edges[3] - $edges[1] }
        }
    }
    throw "No AIBar window is visible."
}

$seq = 1
while ($true) {
    $file = "$out\cmd\$seq.txt"
    if (-not (Test-Path $file)) { Start-Sleep -Milliseconds 200; continue }
    $words = (Get-Content $file -Raw).Trim() -split "\s+"
    $result = "ok"
    try {
        switch ($words[0]) {
            "click" {
                $w = Get-AppWindow; [SandboxInput]::SetForegroundWindow($w.Handle) | Out-Null; Start-Sleep -Milliseconds 150
                [SandboxInput]::SetCursorPos($w.X + [int]$words[1], $w.Y + [int]$words[2]) | Out-Null; Start-Sleep -Milliseconds 150
                [SandboxInput]::mouse_event(2, 0, 0, 0, 0); Start-Sleep -Milliseconds 60; [SandboxInput]::mouse_event(4, 0, 0, 0, 0)
            }
            "wheel" {
                $w = Get-AppWindow; [SandboxInput]::SetForegroundWindow($w.Handle) | Out-Null
                [SandboxInput]::SetCursorPos($w.X + [int]$words[1], $w.Y + [int]$words[2]) | Out-Null; Start-Sleep -Milliseconds 100
                [SandboxInput]::mouse_event(0x800, 0, 0, [int]$words[3], 0)
            }
            "key" {
                $w = Get-AppWindow; [SandboxInput]::SetForegroundWindow($w.Handle) | Out-Null; Start-Sleep -Milliseconds 100
                $key = [byte][int]$words[1]
                [SandboxInput]::keybd_event($key, 0, 0, 0); Start-Sleep -Milliseconds 50; [SandboxInput]::keybd_event($key, 0, 2, 0)
            }
            "shot" {
                Start-Sleep -Milliseconds 700  # let transitions settle
                $w = Get-AppWindow
                $bitmap = New-Object System.Drawing.Bitmap($w.W, $w.H)
                $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
                $graphics.CopyFromScreen($w.X, $w.Y, 0, 0, $bitmap.Size)
                $bitmap.Save("$out\shots\$($words[1]).png"); $graphics.Dispose(); $bitmap.Dispose()
            }
            "state" {
                $processes = Get-CimInstance Win32_Process |
                    Where-Object { $_.Name -match "^(cmd|gemini|agy|conhost|WindowsTerminal)" } |
                    ForEach-Object { "$($_.ProcessId) $($_.Name) $($_.CommandLine)" }
                $result = "windows:`n" + ([SandboxInput]::Windows([uint32]$app.Id) -join "`n") +
                    "`nalive: $(-not $app.HasExited)`nsettings:`n" + (Get-Content "$config\linux.json" -Raw) +
                    "`nprocesses:`n" + ($processes -join "`n")
            }
            "quit" { Stop-Process -Id $app.Id -Force -ErrorAction SilentlyContinue }
            default { $result = "unknown command: $($words -join ' ')" }
        }
    } catch { $result = "error: $_" }
    Set-Content -Encoding utf8 "$out\res\$seq.txt" $result
    if ($words[0] -eq "quit") { break }
    $seq++
}
