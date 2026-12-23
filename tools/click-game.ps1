# Human Nature: one left click in the middle of the Project Zomboid window.
# Why: the game's loading screen ends on a real mouse click ("Click to start") and on
# nothing else. tools/autotest.sh calls this while it waits for the world to open.
# It clicks only when the game's own window is the one in front; if another window is
# in front it asks Windows to bring the game forward, and if that does not happen it
# does nothing. It never clicks anywhere else.
$src = @"
using System;
using System.Runtime.InteropServices;
public class HNClick {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    public struct RECT { public int L; public int T; public int R; public int B; }
    public static uint FrontPid() { uint p; GetWindowThreadProcessId(GetForegroundWindow(), out p); return p; }
}
"@
Add-Type -TypeDefinition $src
$p = Get-Process -Name ProjectZomboid64 -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
if ($null -eq $p) { "click: no game window"; exit 0 }
if ([HNClick]::FrontPid() -ne $p.Id) {
    [void][HNClick]::SetForegroundWindow($p.MainWindowHandle)
    Start-Sleep -Milliseconds 500
    if ([HNClick]::FrontPid() -ne $p.Id) { "click: the game is not the window in front; nothing clicked"; exit 0 }
}
$r = New-Object HNClick+RECT
[void][HNClick]::GetWindowRect([HNClick]::GetForegroundWindow(), [ref]$r)
$x = [int](($r.L + $r.R) / 2)
$y = [int](($r.T + $r.B) / 2)
[void][HNClick]::SetCursorPos($x, $y)
[HNClick]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero)
Start-Sleep -Milliseconds 200
[HNClick]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
"click: at $x,$y in the game window"
