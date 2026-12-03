param(
    [string]$Mode = "Daemon", # Daemon | LaunchNow | CheckOnce | Install | Uninstall | RegisterTask
    [switch]$HotReload,
    [switch]$NoCloud,
    [string]$PresetSecret = "",
    [switch]$CliMode,
    [switch]$SkipElevate
)

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Net.Http

$ScriptDir     = Split-Path -Parent $MyInvocation.MyCommand.Definition
$HtmlPath      = Join-Path $ScriptDir "地理课前通关大屏.html"
$CfgPath       = Join-Path $ScriptDir "schedule_config.json"
$StatePath     = Join-Path $ScriptDir "runtime_state.json"
$DiagLogPath   = Join-Path $ScriptDir "guard_diag.log"
$SyncPath      = Join-Path $ScriptDir "sync_updater.ps1"
$VbsPath       = Join-Path $ScriptDir "guard_launcher.vbs"
$GuardTaskName = "GeoPreClassGuard"

$HbTopic      = "qy_geo_hb_9f4a2c8e71b6d305"
$CtlTopic     = "qy_geo_ctl_7d3e91a5c84b20f6"
$LocalApiPort = 18768
$Utf8NoBom    = New-Object System.Text.UTF8Encoding($false)

if (Test-Path $SyncPath) {
    . $SyncPath -LibraryOnly
}

Add-Type @"
using System;
using System.Text;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class IdleWin32 {
    [StructLayout(LayoutKind.Sequential)]
    struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
    [StructLayout(LayoutKind.Sequential)]
    struct MONITORINFO { public int cbSize; public RECT rcMonitor; public RECT rcWork; public uint dwFlags; }

    delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    static readonly IntPtr HWND_TOPMOST   = new IntPtr(-1);
    static readonly IntPtr HWND_NOTOPMOST = new IntPtr(-2);
    const uint GW_HWNDPREV  = 3;
    const uint GW_OWNER     = 4;
    const uint GA_ROOTOWNER = 3;
    const int  GWL_EXSTYLE  = -20;
    const int  WS_EX_TOPMOST = 0x00000008;
    const int  SW_SHOW      = 5;
    const int  SW_MINIMIZE  = 6;
    const int  SW_RESTORE   = 9;
    const uint SWP_NOSIZE         = 0x0001;
    const uint SWP_NOMOVE         = 0x0002;
    const uint SWP_NOACTIVATE     = 0x0010;
    const uint SWP_SHOWWINDOW     = 0x0040;
    const uint SWP_NOSENDCHANGING = 0x0400;
    const int  DWMWA_CLOAKED      = 14;

    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
    [DllImport("user32.dll", CharSet = CharSet.Auto)] static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);
    [DllImport("user32.dll", CharSet = CharSet.Auto)] static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);
    [DllImport("user32.dll")] static extern int GetSystemMetrics(int nIndex);
    [DllImport("kernel32.dll")] static extern uint SetThreadExecutionState(uint esFlags);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] static extern IntPtr PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr hWnd, uint uCmd);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr hWnd, uint gaFlags);
    [DllImport("user32.dll", SetLastError = true)] static extern int GetWindowLong(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] static extern void SwitchToThisWindow(IntPtr hWnd, bool fAltTab);
    [DllImport("user32.dll")] static extern bool AllowSetForegroundWindow(int dwProcessId);
    [DllImport("user32.dll")] static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr hwnd, uint dwFlags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFO lpmi);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out int pvAttribute, int cbAttribute);

    public static double GetIdleSeconds() {
        LASTINPUTINFO lii = new LASTINPUTINFO();
        lii.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
        if (!GetLastInputInfo(ref lii)) return 0;
        uint diff = unchecked((uint)Environment.TickCount - lii.dwTime);
        return diff / 1000.0;
    }
    public static string GetWindowClassName(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return "";
        StringBuilder sb = new StringBuilder(128);
        GetClassName(hwnd, sb, sb.Capacity);
        return sb.ToString();
    }
    public static string GetWindowTitle(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return "";
        StringBuilder sb = new StringBuilder(256);
        GetWindowText(hwnd, sb, sb.Capacity);
        return sb.ToString();
    }
    public static uint GetWindowPid(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return 0;
        uint pid = 0;
        GetWindowThreadProcessId(hwnd, out pid);
        return pid;
    }
    public static string GetForegroundClassName() {
        return GetWindowClassName(GetForegroundWindow());
    }
    public static bool IsForegroundFullscreen() {
        IntPtr hwnd = GetForegroundWindow();
        if (hwnd == IntPtr.Zero || !IsWindowVisible(hwnd) || IsIconic(hwnd) || IsWindowCloaked(hwnd)) return false;
        string cls = GetWindowClassName(hwnd);
        if (IsProtectedShellClass(cls) || cls == "ApplicationManager_DesktopShellWindow") return false;
        RECT r;
        if (!GetWindowRect(hwnd, out r)) return false;
        IntPtr hMon = MonitorFromWindow(hwnd, 2);
        if (hMon != IntPtr.Zero) {
            MONITORINFO mi = new MONITORINFO();
            mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
            if (GetMonitorInfo(hMon, ref mi)) {
                return (r.Left <= mi.rcMonitor.Left + 2 && r.Top <= mi.rcMonitor.Top + 2 &&
                        r.Right >= mi.rcMonitor.Right - 2 && r.Bottom >= mi.rcMonitor.Bottom - 2);
            }
        }
        int sw = GetSystemMetrics(0), sh = GetSystemMetrics(1);
        return (r.Left <= 0 && r.Top <= 0 && (r.Right - r.Left) >= sw && (r.Bottom - r.Top) >= sh);
    }
    public static void KeepSystemAwake() {
        SetThreadExecutionState(0x80000001);
    }
    public static void WakeDisplayNow() {
        SetThreadExecutionState(0x80000003);
        PostMessage((IntPtr)0xFFFF, 0x0112, (IntPtr)0xF170, (IntPtr)(-1));
    }
    public static bool IsWindowValid(IntPtr hWnd) {
        return (hWnd != IntPtr.Zero && IsWindow(hWnd));
    }
    public static bool IsWindowMinimized(IntPtr hWnd) {
        return (hWnd != IntPtr.Zero && IsWindow(hWnd) && IsIconic(hWnd));
    }
    public static bool IsTopMost(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero || !IsWindow(hWnd)) return false;
        return (GetWindowLong(hWnd, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
    }
    public static bool IsWindowCloaked(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return false;
        try {
            int cloaked = 0;
            int hr = DwmGetWindowAttribute(hWnd, DWMWA_CLOAKED, out cloaked, 4);
            return (hr == 0 && cloaked != 0);
        } catch { return false; }
    }
    public static IntPtr FindBrowserWindow(int[] pids) {
        if (pids == null || pids.Length == 0) return IntPtr.Zero;
        HashSet<int> pidSet = new HashSet<int>(pids);
        IntPtr best = IntPtr.Zero;
        long bestArea = -1;
        EnumWindows(delegate(IntPtr h, IntPtr lp) {
            if (!IsWindowVisible(h)) return true;
            if (GetWindow(h, GW_OWNER) != IntPtr.Zero) return true;
            uint pid = 0;
            GetWindowThreadProcessId(h, out pid);
            if (!pidSet.Contains((int)pid)) return true;
            string cls = GetWindowClassName(h);
            if (cls != "Chrome_WidgetWin_1") return true;
            if (IsIconic(h)) {
                if (best == IntPtr.Zero) best = h;
                return true;
            }
            RECT r;
            if (!GetWindowRect(h, out r)) return true;
            long w = (long)r.Right - r.Left;
            long hgt = (long)r.Bottom - r.Top;
            if (w < 200 || hgt < 150) return true;
            long area = w * hgt;
            if (area > bestArea) {
                bestArea = area;
                best = h;
            }
            return true;
        }, IntPtr.Zero);
        return best;
    }
    static bool IsProtectedShellClass(string cls) {
        return (
            cls == "Progman" ||
            cls == "WorkerW" ||
            cls == "Shell_TrayWnd" ||
            cls == "Shell_SecondaryTrayWnd" ||
            cls == "NotifyIconOverflowWindow" ||
            cls == "TaskListThumbnailWnd" ||
            cls == "ForegroundStaging" ||
            cls == "MultitaskingViewFrame" ||
            cls == "IPTip_Main_Window" ||
            cls == "OSKMainClass" ||
            cls == "IME" ||
            cls == "MSCTFIME UI" ||
            cls == "EdgeUiInputTopWndClass" ||
            cls == "EdgeUiInputWndClass"
        );
    }
    public static IntPtr[] GetBlockingWindowsAbove(IntPtr targetHwnd, int[] allowPids, int selfPid, string[] allowProcNames) {
        List<IntPtr> result = new List<IntPtr>();
        if (targetHwnd == IntPtr.Zero || !IsWindow(targetHwnd)) return result.ToArray();
        HashSet<int> allowPidSet = new HashSet<int>();
        if (allowPids != null) {
            for (int i = 0; i < allowPids.Length; i++) allowPidSet.Add(allowPids[i]);
        }
        uint targetPid = GetWindowPid(targetHwnd);
        if (targetPid != 0) allowPidSet.Add((int)targetPid);
        allowPidSet.Add(selfPid);

        HashSet<string> allowProcs = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (allowProcNames != null) {
            for (int i = 0; i < allowProcNames.Length; i++) {
                if (!string.IsNullOrEmpty(allowProcNames[i])) allowProcs.Add(allowProcNames[i]);
            }
        }

        RECT targetRect = new RECT();
        bool hasTargetRect = (!IsIconic(targetHwnd)) && GetWindowRect(targetHwnd, out targetRect);

        IntPtr cur = GetWindow(targetHwnd, GW_HWNDPREV);
        int guard = 0;
        while (cur != IntPtr.Zero && guard < 500) {
            guard++;
            if (IsWindowVisible(cur) && !IsIconic(cur) && !IsWindowCloaked(cur)) {
                if (GetWindow(cur, GW_OWNER) != targetHwnd) {
                    uint pid = GetWindowPid(cur);
                    if (pid != 0 && !allowPidSet.Contains((int)pid)) {
                        string cls = GetWindowClassName(cur);
                        if (!IsProtectedShellClass(cls)) {
                            bool skipByProc = false;
                            try {
                                using (Process proc = Process.GetProcessById((int)pid)) {
                                    if (allowProcs.Contains(proc.ProcessName)) skipByProc = true;
                                }
                            } catch { }
                            if (!skipByProc) {
                                RECT r;
                                if (GetWindowRect(cur, out r)) {
                                    long w = (long)r.Right - r.Left;
                                    long hgt = (long)r.Bottom - r.Top;
                                    if (w >= 24 && hgt >= 24 && (w >= 120 || hgt >= 120) && (w * hgt >= 12000)) {
                                        bool overlaps = true;
                                        if (hasTargetRect) {
                                            long ix1 = Math.Max(r.Left, targetRect.Left);
                                            long iy1 = Math.Max(r.Top, targetRect.Top);
                                            long ix2 = Math.Min(r.Right, targetRect.Right);
                                            long iy2 = Math.Min(r.Bottom, targetRect.Bottom);
                                            long iw = ix2 - ix1;
                                            long ih = iy2 - iy1;
                                            overlaps = (iw > 0 && ih > 0 && (iw * ih >= 10000));
                                        }
                                        if (overlaps) result.Add(cur);
                                    }
                                }
                            }
                        }
                    }
                }
            }
            cur = GetWindow(cur, GW_HWNDPREV);
        }
        return result.ToArray();
    }
    public static bool ForceTopMostAndActivate(IntPtr hWnd, bool bounceTopMost) {
        if (hWnd == IntPtr.Zero || !IsWindow(hWnd)) return false;
        if (IsIconic(hWnd)) {
            ShowWindow(hWnd, SW_RESTORE);
        } else {
            ShowWindow(hWnd, SW_SHOW);
        }
        AllowSetForegroundWindow(-1);
        if (bounceTopMost) {
            SetWindowPos(hWnd, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
        }
        SetWindowPos(hWnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);

        IntPtr fg = GetForegroundWindow();
        uint curTid = GetCurrentThreadId();
        uint tPid = 0;
        uint targetTid = GetWindowThreadProcessId(hWnd, out tPid);
        uint fgPid = 0;
        uint fgTid = (fg != IntPtr.Zero) ? GetWindowThreadProcessId(fg, out fgPid) : 0;

        bool attFg = false;
        bool attTgt = false;
        try {
            if (fgTid != 0 && fgTid != curTid) attFg = AttachThreadInput(curTid, fgTid, true);
            if (targetTid != 0 && targetTid != curTid && targetTid != fgTid) attTgt = AttachThreadInput(curTid, targetTid, true);
            BringWindowToTop(hWnd);
            SetForegroundWindow(hWnd);
            SwitchToThisWindow(hWnd, true);
        } finally {
            if (attTgt) AttachThreadInput(curTid, targetTid, false);
            if (attFg) AttachThreadInput(curTid, fgTid, false);
        }
        SetWindowPos(hWnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
        return IsTopMost(hWnd);
    }
    public static bool DemoteTopMost(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero || !IsWindow(hWnd)) return false;
        if (!IsTopMost(hWnd)) return false;
        return SetWindowPos(hWnd, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOSENDCHANGING);
    }
    public static IntPtr MinimizeWindowSafe(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero || !IsWindow(hWnd)) return IntPtr.Zero;
        IntPtr root = GetAncestor(hWnd, GA_ROOTOWNER);
        IntPtr target = (root != IntPtr.Zero && IsWindow(root)) ? root : hWnd;
        if (IsTopMost(target)) {
            SetWindowPos(target, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOSENDCHANGING);
        }
        if (target != hWnd && IsTopMost(hWnd)) {
            SetWindowPos(hWnd, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOSENDCHANGING);
        }
        ShowWindowAsync(target, SW_MINIMIZE);
        if (target != hWnd) ShowWindowAsync(hWnd, SW_MINIMIZE);
        return target;
    }
    public static void RestoreWindowSafe(IntPtr hWnd) {
        if (hWnd != IntPtr.Zero && IsWindow(hWnd) && IsIconic(hWnd)) {
            ShowWindowAsync(hWnd, SW_RESTORE);
        }
    }
}
"@

function Get-NowMs { return [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }

function Read-JsonSafe([string]$Path) {
    if (-not (Test-Path $Path)) { return $null }
    try { return ([System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json) } catch { return $null }
}

function Write-JsonSafe([string]$Path, $Obj) {
    try { [System.IO.File]::WriteAllText($Path, ($Obj | ConvertTo-Json -Depth 8), $Utf8NoBom) } catch {}
}

$script:LastDiagSummary = ""
$script:DiagThrottleMap = @{}
$script:MissedLoggedSlots = @{}

function Write-GuardDiagLog([string]$Tag, [string]$Msg, [string]$ThrottleKey = "", [int]$ThrottleSec = 0) {
    try {
        if ($ThrottleKey -and $ThrottleSec -gt 0) {
            $nowDt = Get-Date
            if ($script:DiagThrottleMap.ContainsKey($ThrottleKey) -and (($nowDt - $script:DiagThrottleMap[$ThrottleKey]).TotalSeconds -lt $ThrottleSec)) {
                return
            }
            $script:DiagThrottleMap[$ThrottleKey] = $nowDt
        }
        $line = "[{0}] [{1}] {2}`r`n" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $Tag, $Msg
        if ((Test-Path $DiagLogPath) -and ((Get-Item -LiteralPath $DiagLogPath).Length -gt 131072)) {
            $tail = @(Get-Content -LiteralPath $DiagLogPath -Tail 200 -Encoding UTF8 -ErrorAction SilentlyContinue)
            [System.IO.File]::WriteAllText($DiagLogPath, (($tail -join "`r`n") + "`r`n"), $Utf8NoBom)
        }
        [System.IO.File]::AppendAllText($DiagLogPath, $line, $Utf8NoBom)
    } catch {}
}

function Set-LastDiagSummary([string]$Text) {
    if ($Text.Length -gt 110) { $Text = $Text.Substring(0, 110) }
    $script:LastDiagSummary = $Text
}

function Get-ConfiguredClasses($curCfg) {
    $res = @()
    if ($curCfg -and $curCfg.PSObject.Properties['classes'] -and $curCfg.classes) {
        foreach ($c in @($curCfg.classes)) {
            if ($c -and $c.PSObject.Properties['code'] -and ([string]$c.code).Trim()) {
                $code = ([string]$c.code).Trim()
                $short = if ($c.PSObject.Properties['short'] -and $c.short) { [string]$c.short } else { "${code}班" }
                $name  = if ($c.PSObject.Properties['name'] -and $c.name) { [string]$c.name } else { "高三 ${short}" }
                $bank  = if ($c.PSObject.Properties['bank_id'] -and $c.bank_id) { [string]$c.bank_id } else { "g3_geo_nat" }
                $res += [PSCustomObject]@{
                    code              = $code
                    name              = $name
                    short             = $short
                    bank_id           = $bank
                    tracker_enabled   = if ($c.PSObject.Properties['tracker_enabled']) { [bool]$c.tracker_enabled } else { $true }
                    board_ctl_enabled = if ($c.PSObject.Properties['board_ctl_enabled']) { [bool]$c.board_ctl_enabled } else { $true }
                }
            }
        }
    }
    if ($res.Count -eq 0 -and $curCfg -and $curCfg.PSObject.Properties['schedules'] -and $curCfg.schedules) {
        foreach ($p in $curCfg.schedules.PSObject.Properties) {
            $code = [string]$p.Name
            $res += [PSCustomObject]@{
                code = $code; name = "高三 ${code}班"; short = "${code}班"; bank_id = "g3_geo_nat"; tracker_enabled = $true; board_ctl_enabled = $true
            }
        }
    }
    if ($res.Count -eq 0) {
        $res = @(
            [PSCustomObject]@{ code = "10"; name = "高三 10班"; short = "10班"; bank_id = "g3_geo_nat"; tracker_enabled = $true; board_ctl_enabled = $true },
            [PSCustomObject]@{ code = "11"; name = "高三 11班"; short = "11班"; bank_id = "g3_geo_nat"; tracker_enabled = $true; board_ctl_enabled = $true }
        )
    }
    return $res
}

function Get-ValidClassCodes($curCfg) {
    $list = @(Get-ConfiguredClasses $curCfg)
    return @($list | ForEach-Object { [string]$_.code })
}

function Get-RuntimeState {
    $st = Read-JsonSafe $StatePath
    $cfgHint = Read-JsonSafe $CfgPath
    $allCodes = Get-ValidClassCodes $cfgHint
    if (-not $st) {
        $epMap = [PSCustomObject]@{}
        $recMap = [PSCustomObject]@{}
        foreach ($cc in $allCodes) {
            $epMap  | Add-Member -NotePropertyName $cc -NotePropertyValue 1 -Force
            $recMap | Add-Member -NotePropertyName $cc -NotePropertyValue @() -Force
        }
        $st = [PSCustomObject]@{
            last_triggered_slot = ""
            last_triggered_ms   = [int64]0
            snooze_slot         = ""
            snooze_until_ms     = [int64]0
            pause_until_ms      = [int64]0
            pause_label         = ""
            applied_remote_ts   = [int64]0
            current_ep          = 1
            board_open_ping_ms  = [int64]0
            class_ep            = $epMap
            recent_old          = $recMap
            vcnt_map            = [PSCustomObject]@{}
            ui_prefs            = $null
        }
    } else {
        if (-not $st.PSObject.Properties['class_ep'] -or -not $st.class_ep) {
            $seedEp = if ([int]$st.current_ep -ge 1) { [int]$st.current_ep } else { 1 }
            $epMap = [PSCustomObject]@{}
            foreach ($cc in $allCodes) { $epMap | Add-Member -NotePropertyName $cc -NotePropertyValue $seedEp -Force }
            $st | Add-Member -NotePropertyName "class_ep" -NotePropertyValue $epMap -Force
        } else {
            foreach ($cc in $allCodes) {
                if (-not $st.class_ep.PSObject.Properties[$cc]) {
                    $st.class_ep | Add-Member -NotePropertyName $cc -NotePropertyValue 1 -Force
                }
            }
        }
        if (-not $st.PSObject.Properties['recent_old'] -or -not $st.recent_old) {
            $recMap = [PSCustomObject]@{}
            foreach ($cc in $allCodes) { $recMap | Add-Member -NotePropertyName $cc -NotePropertyValue @() -Force }
            $st | Add-Member -NotePropertyName "recent_old" -NotePropertyValue $recMap -Force
        } else {
            foreach ($cc in $allCodes) {
                if (-not $st.recent_old.PSObject.Properties[$cc]) {
                    $st.recent_old | Add-Member -NotePropertyName $cc -NotePropertyValue @() -Force
                }
            }
        }
        if (-not $st.PSObject.Properties['vcnt_map'] -or -not $st.vcnt_map) {
            $st | Add-Member -NotePropertyName "vcnt_map" -NotePropertyValue ([PSCustomObject]@{}) -Force
        }
        if (-not $st.PSObject.Properties['ui_prefs']) {
            $st | Add-Member -NotePropertyName "ui_prefs" -NotePropertyValue $null -Force
        }
    }
    return $st
}

function Get-SavedClassEp($st, [string]$ClsCode) {
    if ($st -and $st.PSObject.Properties['class_ep'] -and $st.class_ep -and $st.class_ep.PSObject.Properties[$ClsCode]) {
        $v = [int]$st.class_ep.$ClsCode
        if ($v -ge 1) { return $v }
    }
    if ($st -and [int]$st.current_ep -ge 1) { return [int]$st.current_ep }
    return 1
}

function Test-IsAdministrator {
    try {
        $id = [Security.Principal.WindowsIdentity]::GetCurrent()
        $pr = New-Object Security.Principal.WindowsPrincipal($id)
        return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Test-GuardScheduledTaskExists {
    try {
        $null = & schtasks.exe /Query /TN $GuardTaskName 2>$null
        return ($LASTEXITCODE -eq 0)
    } catch { return $false }
}

function Test-HasGuardAutoStart {
    if (Test-GuardScheduledTaskExists) { return $true }
    try {
        $stDir = [Environment]::GetFolderPath("Startup")
        return (@(Get-ChildItem -Path $stDir -Filter "GeoPreClassGuard*.lnk" -ErrorAction SilentlyContinue).Count -gt 0)
    } catch { return $false }
}

function Remove-LegacyStartupShortcuts {
    try {
        $stDir = [Environment]::GetFolderPath("Startup")
        Get-ChildItem -Path $stDir -Filter "GeoPreClassGuard*.lnk" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    } catch {}
}

function Register-GuardScheduledTask {
    if (-not (Test-IsAdministrator)) { return $false }
    try {
        $curUser = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        if (Test-Path $VbsPath) {
            $execCmd = "wscript.exe"
            $execArgs = "//B //NoLogo `"$VbsPath`" Daemon"
        } else {
            $execCmd = "powershell.exe"
            $execArgs = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode Daemon"
        }
        $uEsc = [System.Security.SecurityElement]::Escape($curUser)
        $cEsc = [System.Security.SecurityElement]::Escape($execCmd)
        $aEsc = [System.Security.SecurityElement]::Escape($execArgs)
        $wEsc = [System.Security.SecurityElement]::Escape($ScriptDir)

        $taskXml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Description>GeoPreClassGuard Elevated Auto-Start Daemon</Description>
  </RegistrationInfo>
  <Triggers>
    <LogonTrigger>
      <Enabled>true</Enabled>
      <UserId>$uEsc</UserId>
    </LogonTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>$uEsc</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>HighestAvailable</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <IdleSettings>
      <StopOnIdleEnd>false</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>true</Hidden>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <WakeToRun>false</WakeToRun>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <Priority>7</Priority>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>$cEsc</Command>
      <Arguments>$aEsc</Arguments>
      <WorkingDirectory>$wEsc</WorkingDirectory>
    </Exec>
  </Actions>
</Task>
"@
        $tmpXml = Join-Path $env:TEMP ("geo_guard_task_{0}.xml" -f $PID)
        [System.IO.File]::WriteAllText($tmpXml, $taskXml, [System.Text.Encoding]::Unicode)
        try {
            $null = & schtasks.exe /Create /TN $GuardTaskName /XML $tmpXml /F 2>$null
            $ok = ($LASTEXITCODE -eq 0)
        } finally {
            if (Test-Path $tmpXml) { Remove-Item -LiteralPath $tmpXml -Force -ErrorAction SilentlyContinue }
        }
        if ($ok) {
            Remove-LegacyStartupShortcuts
            return $true
        }
    } catch {}
    return $false
}

function Unregister-GuardScheduledTask {
    try {
        $null = & schtasks.exe /Delete /TN $GuardTaskName /F 2>$null
        return ($LASTEXITCODE -eq 0)
    } catch { return $false }
}

function Send-LocalDaemonAction([hashtable]$Payload, [int]$TimeoutMs = 1500) {
    $hc = $null
    try {
        $hc = New-Object System.Net.Http.HttpClient
        $hc.Timeout = [TimeSpan]::FromMilliseconds($TimeoutMs)
        $json = $Payload | ConvertTo-Json -Compress
        $content = New-Object System.Net.Http.StringContent($json, [System.Text.Encoding]::UTF8, "application/json")
        $resp = $hc.PostAsync("http://127.0.0.1:$LocalApiPort/action", $content).GetAwaiter().GetResult()
        if ($resp -and $resp.IsSuccessStatusCode) {
            $body = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            if ($body) { return ($body | ConvertFrom-Json) }
            return [PSCustomObject]@{ ok = $true }
        }
    } catch {} finally {
        if ($hc) { try { $hc.Dispose() } catch {} }
    }
    return $null
}

function Start-GuardDaemonHidden([bool]$UseHotReload = $false) {
    $modeWord = if ($UseHotReload) { "HotReload" } else { "Daemon" }
    if (Test-Path $VbsPath) {
        Start-Process -FilePath "wscript.exe" -ArgumentList "//B //NoLogo `"$VbsPath`" $modeWord" -WindowStyle Hidden
    } else {
        $extra = if ($UseHotReload) { " -HotReload" } else { "" }
        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode Daemon$extra" -WindowStyle Hidden
    }
}

function Stop-AllOtherDaemons {
    $killed = 0
    $failed = 0
    Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessId -ne $PID -and $_.CommandLine -match '-File\s+"?[^"]*guard_daemon\.ps1"?\s+-Mode\s+Daemon'
    } | ForEach-Object {
        try {
            Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop
            $killed++
        } catch {
            $failed++
        }
    }
    if ($failed -gt 0) {
        $res = Send-LocalDaemonAction @{ type = "stop_daemon" } 1200
        if ($res -and $res.ok) {
            Start-Sleep -Milliseconds 350
            $killed += $failed
        }
    }
    return $killed
}

function Repair-Shortcuts([string]$ClsCode, [bool]$UpdateStartup = $true) {
    if (Get-Command Remove-ObsoleteSyncShortcuts -ErrorAction SilentlyContinue) { Remove-ObsoleteSyncShortcuts }
    try {
        $Wsh = New-Object -ComObject WScript.Shell
        $DesktopDir = [Environment]::GetFolderPath("Desktop")
        Get-ChildItem -Path $DesktopDir -Filter "地理课前通关(*班).lnk" -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -ne "地理课前通关(${ClsCode}班).lnk"
        } | Remove-Item -Force -ErrorAction SilentlyContinue

        $hasWscript = (Test-Path (Join-Path $env:SystemRoot "System32\wscript.exe"))
        $ScLaunch = $Wsh.CreateShortcut((Join-Path $DesktopDir "地理课前通关(${ClsCode}班).lnk"))
        if ($hasWscript -and (Test-Path $VbsPath)) {
            $ScLaunch.TargetPath = "wscript.exe"
            $ScLaunch.Arguments = "//B //NoLogo `"$VbsPath`" LaunchNow"
            $ScLaunch.IconLocation = "msedge.exe,0"
        } else {
            $ScLaunch.TargetPath = "powershell.exe"
            $ScLaunch.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode LaunchNow"
            $ScLaunch.IconLocation = "msedge.exe,0"
        }
        $ScLaunch.WorkingDirectory = $ScriptDir
        $ScLaunch.Save()

        if ($UpdateStartup) {
            $StartupDir = [Environment]::GetFolderPath("Startup")
            Get-ChildItem -Path $StartupDir -Filter "GeoPreClassGuard*.lnk" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
            $ScDaemon = $Wsh.CreateShortcut((Join-Path $StartupDir "GeoPreClassGuard_${ClsCode}.lnk"))
            if ($hasWscript -and (Test-Path $VbsPath)) {
                $ScDaemon.TargetPath = "wscript.exe"
                $ScDaemon.Arguments = "//B //NoLogo `"$VbsPath`" Daemon"
            } else {
                $ScDaemon.TargetPath = "powershell.exe"
                $ScDaemon.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode Daemon"
            }
            $ScDaemon.WorkingDirectory = $ScriptDir
            $ScDaemon.Save()
        }
    } catch {}
}

function Ensure-BoardNeverSleeps {
    try {
        [IdleWin32]::KeepSystemAwake()
        & powercfg.exe /change standby-timeout-ac 0 *> $null
        & powercfg.exe /change hibernate-timeout-ac 0 *> $null
    } catch {}
}

function Get-BrowserExe {
    $candidates = @(
        "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
        "C:\Program Files\Microsoft\Edge\Application\msedge.exe",
        "C:\Program Files\Google\Chrome\Application\chrome.exe",
        "C:\Program Files (x86)\Google\Chrome\Application\chrome.exe"
    )
    foreach ($p in $candidates) { if (Test-Path $p) { return $p } }
    return "msedge.exe"
}

function Get-ForegroundAppName {
    try {
        $hwnd = [IdleWin32]::GetForegroundWindow()
        $pidOut = [uint32]0
        [IdleWin32]::GetWindowThreadProcessId($hwnd, [ref]$pidOut) | Out-Null
        if ($pidOut -gt 0) { return (Get-Process -Id $pidOut -ErrorAction SilentlyContinue).ProcessName }
    } catch {}
    return ""
}

function Get-WeekParity([datetime]$dt, $cfg) {
    try {
        $curMon = $dt.Date.AddDays(-(([int]$dt.DayOfWeek + 6) % 7))
        $ancMon = [datetime]::ParseExact([string]$cfg.anchor_monday, "yyyy-MM-dd", $null).Date
        $wDiff  = [math]::Round(($curMon - $ancMon).TotalDays / 7.0)
        $isSame = ([math]::Abs($wDiff) % 2 -eq 0)
        if ($cfg.anchor_week_parity -eq "odd") { return $(if ($isSame) { "odd" } else { "even" }) }
        return $(if ($isSame) { "even" } else { "odd" })
    } catch { return "odd" }
}

function Get-SlotDateTime([datetime]$BaseNow, [string]$HmStr) {
    $ts = [TimeSpan]::ParseExact($HmStr, "hh\:mm", $null)
    return $BaseNow.Date.Add($ts)
}

function Get-TodayActiveSlotTimes($cfg, [string]$ClsCode) {
    $res = @()
    if (-not $cfg) { return $res }
    $offNow = [int]$cfg.clock_offset_minutes
    $nowCal = (Get-Date).AddMinutes($offNow)
    $wpNow  = Get-WeekParity $nowCal $cfg
    $dowNow = [int]$nowCal.DayOfWeek; if ($dowNow -eq 0) { $dowNow = 7 }
    $slotsNow = $cfg.schedules.$ClsCode."$dowNow"
    if ($slotsNow) {
        foreach ($s in $slotsNow) {
            if ($s.week -ne "all" -and $s.week -ne $wpNow) { continue }
            $res += [string]$s.time
        }
    }
    return $res
}

function Find-UpcomingSlot($cfg, [string]$ClsCode, [double]$MinFrom = -2.0, [double]$MaxTo = 20.0) {
    $offNow = [int]$cfg.clock_offset_minutes
    $nowCal = (Get-Date).AddMinutes($offNow)
    $wpNow  = Get-WeekParity $nowCal $cfg
    $dowNow = [int]$nowCal.DayOfWeek; if ($dowNow -eq 0) { $dowNow = 7 }
    $slotsNow = $cfg.schedules.$ClsCode."$dowNow"
    if ($slotsNow) {
        foreach ($s in $slotsNow) {
            if ($s.week -ne "all" -and $s.week -ne $wpNow) { continue }
            $tObj = Get-SlotDateTime $nowCal ([string]$s.time)
            $diffM = ($tObj - $nowCal).TotalMinutes
            if ($diffM -ge $MinFrom -and $diffM -le $MaxTo) {
                return [PSCustomObject]@{
                    timeStr = [string]$s.time
                    slotKey = "$($nowCal.ToString('yyyyMMdd'))_${ClsCode}_$($s.time)"
                    diffMin = $diffM
                }
            }
        }
    }
    return $null
}

$script:TopMostAllowProcs = @(
    "TabTip", "TextInputHost", "WindowsInputExperience", "osk",
    "ctfmon", "ChsIME", "LockApp", "LogonUI", "Taskmgr",
    "dwm", "csrss", "winlogon", "SearchHost",
    "StartMenuExperienceHost", "ShellExperienceHost",
    "sogoucloud", "SGTool", "SogouIme", "QQPYUser", "BaiduIME"
)
$script:KioskGuardActive  = $false
$script:KioskWindowHwnd   = [IntPtr]::Zero
$script:KioskPids         = @()
$script:KioskLaunchedAt   = [datetime]::MinValue
$script:LastPidRefreshAt  = [datetime]::MinValue
$script:LastGuardTickAt   = [datetime]::MinValue
$script:OskGraceUntil     = [datetime]::MinValue
$script:MinimizedBlockers = New-Object System.Collections.Generic.List[Int64]
$script:BlockerStrikes    = @{}
$script:InOpenBoardApp    = $false

function Get-BoardKioskProcesses {
    try {
        $profMark = ".board_kiosk_profile"
        return @(Get-CimInstance Win32_Process -Filter "Name = 'msedge.exe' OR Name = 'chrome.exe'" -ErrorAction SilentlyContinue | Where-Object {
            $_.CommandLine -and ($_.CommandLine -like "*$profMark*")
        })
    } catch { return @() }
}

function Get-BoardKioskPids([bool]$ForceRefresh = $false) {
    $nowDt = Get-Date
    if ($ForceRefresh -or $script:KioskPids.Count -eq 0 -or (($nowDt - $script:LastPidRefreshAt).TotalSeconds -ge 10)) {
        $procs = Get-BoardKioskProcesses
        $script:KioskPids = @($procs | ForEach-Object { [int]$_.ProcessId })
        $script:LastPidRefreshAt = $nowDt
    }
    return $script:KioskPids
}

function Get-BoardKioskWindowHandle([bool]$ForceRefresh = $false) {
    if (-not $ForceRefresh -and [IdleWin32]::IsWindowValid($script:KioskWindowHwnd)) {
        return $script:KioskWindowHwnd
    }
    $pids = @(Get-BoardKioskPids $true)
    if ($pids.Count -eq 0) {
        $script:KioskWindowHwnd = [IntPtr]::Zero
        return [IntPtr]::Zero
    }
    $h = [IdleWin32]::FindBrowserWindow([int[]]$pids)
    if ([IdleWin32]::IsWindowValid($h)) {
        $script:KioskWindowHwnd = $h
        $ownerPid = [int][IdleWin32]::GetWindowPid($h)
        if ($ownerPid -gt 0 -and -not ($script:KioskPids -contains $ownerPid)) {
            $script:KioskPids = @($script:KioskPids) + $ownerPid
        }
        return $h
    }
    return [IntPtr]::Zero
}

function Restore-MinimizedBlockers {
    try {
        foreach ($hVal in @($script:MinimizedBlockers)) {
            $hPtr = New-Object System.IntPtr($hVal)
            [IdleWin32]::RestoreWindowSafe($hPtr)
        }
    } catch {}
    $script:MinimizedBlockers.Clear()
}

function Invoke-EnsureKioskTopMost([IntPtr]$KioskHwnd, [bool]$AllowMinimize = $true, [bool]$ForceInitial = $false) {
    if (-not [IdleWin32]::IsWindowValid($KioskHwnd)) { return $false }
    $pids = @(Get-BoardKioskPids $false)
    $isMin = [IdleWin32]::IsWindowMinimized($KioskHwnd)
    $isTop = [IdleWin32]::IsTopMost($KioskHwnd)
    $blockers = @([IdleWin32]::GetBlockingWindowsAbove($KioskHwnd, [int[]]$pids, $PID, [string[]]$script:TopMostAllowProcs))

    if (-not $ForceInitial -and -not $isMin -and $isTop -and $blockers.Count -eq 0) {
        return $true
    }

    # 识别反复回抢置顶的顽固白板（15秒内再次压到已置顶大屏上方 >= 2次 -> 直接升级方案B最小化，避免反复拉锯闪烁）
    $nowDt = Get-Date
    $repeatOffenders = @()
    if (-not $ForceInitial -and $blockers.Count -gt 0) {
        foreach ($blk in $blockers) {
            $k = $blk.ToInt64()
            $rec = $script:BlockerStrikes[$k]
            if ($rec -and (($nowDt - $rec.LastAt).TotalSeconds -le 15)) {
                $rec.Count = [int]$rec.Count + 1
                $rec.LastAt = $nowDt
            } else {
                $script:BlockerStrikes[$k] = [PSCustomObject]@{ Count = 1; LastAt = $nowDt }
            }
            if ([int]$script:BlockerStrikes[$k].Count -ge 2) {
                $repeatOffenders += $blk
            }
        }
    }

    if ($AllowMinimize -and $repeatOffenders.Count -gt 0) {
        foreach ($blk in $repeatOffenders) {
            $blkPid = [int][IdleWin32]::GetWindowPid($blk)
            $blkName = ""
            try { $blkName = (Get-Process -Id $blkPid -ErrorAction SilentlyContinue).ProcessName } catch {}
            Write-GuardDiagLog "TOP_GUARD" "Repeat blocker minimized: proc=$blkName pid=$blkPid" "min_$blkPid" 15
            $minRoot = [IdleWin32]::MinimizeWindowSafe($blk)
            if ($minRoot -ne [IntPtr]::Zero) {
                $val = $minRoot.ToInt64()
                if (-not $script:MinimizedBlockers.Contains($val)) {
                    $script:MinimizedBlockers.Add($val) | Out-Null
                }
            }
        }
        Start-Sleep -Milliseconds 60
        [IdleWin32]::ForceTopMostAndActivate($KioskHwnd, $true) | Out-Null
        $blockers = @([IdleWin32]::GetBlockingWindowsAbove($KioskHwnd, [int[]]$pids, $PID, [string[]]$script:TopMostAllowProcs))
        if ($blockers.Count -eq 0 -and [IdleWin32]::IsTopMost($KioskHwnd) -and -not [IdleWin32]::IsWindowMinimized($KioskHwnd)) {
            return $true
        }
    }

    # 方案A：先将大屏本身拉起至 HWND_TOPMOST 并尝试激活前景焦点（零打扰其他软件）
    [IdleWin32]::ForceTopMostAndActivate($KioskHwnd, ($blockers.Count -gt 0 -or $ForceInitial)) | Out-Null
    Start-Sleep -Milliseconds 80
    $blockers = @([IdleWin32]::GetBlockingWindowsAbove($KioskHwnd, [int[]]$pids, $PID, [string[]]$script:TopMostAllowProcs))
    if ($blockers.Count -eq 0 -and [IdleWin32]::IsTopMost($KioskHwnd) -and -not [IdleWin32]::IsWindowMinimized($KioskHwnd)) {
        return $true
    }

    # 方案B（软降级）：若仍有置顶白板挡在大屏前，先剥离其 HWND_TOPMOST 而不最小化它
    foreach ($blk in $blockers) {
        [IdleWin32]::DemoteTopMost($blk) | Out-Null
    }
    [IdleWin32]::ForceTopMostAndActivate($KioskHwnd, $true) | Out-Null
    Start-Sleep -Milliseconds 80
    $blockers = @([IdleWin32]::GetBlockingWindowsAbove($KioskHwnd, [int[]]$pids, $PID, [string[]]$script:TopMostAllowProcs))
    if ($blockers.Count -eq 0) { return $true }

    # 方案B（安全最小化兜底）：仍顽固盖在大屏前的白板/全屏窗口，仅最小化到任务栏（绝不关闭、不丢板书），延后时可一键恢复
    if ($AllowMinimize) {
        foreach ($blk in $blockers) {
            $blkPid = [int][IdleWin32]::GetWindowPid($blk)
            $blkName = ""
            try { $blkName = (Get-Process -Id $blkPid -ErrorAction SilentlyContinue).ProcessName } catch {}
            Write-GuardDiagLog "TOP_GUARD" "Stubborn blocker minimized: proc=$blkName pid=$blkPid" "smin_$blkPid" 15
            $minRoot = [IdleWin32]::MinimizeWindowSafe($blk)
            if ($minRoot -ne [IntPtr]::Zero) {
                $val = $minRoot.ToInt64()
                if (-not $script:MinimizedBlockers.Contains($val)) {
                    $script:MinimizedBlockers.Add($val) | Out-Null
                }
            }
        }
        Start-Sleep -Milliseconds 60
        [IdleWin32]::ForceTopMostAndActivate($KioskHwnd, $true) | Out-Null
    }
    $remain = @([IdleWin32]::GetBlockingWindowsAbove($KioskHwnd, [int[]]$pids, $PID, [string[]]$script:TopMostAllowProcs))
    return ($remain.Count -eq 0)
}

function Step-KioskTopMostGuard {
    $nowDt = Get-Date
    if (($nowDt - $script:LastGuardTickAt).TotalMilliseconds -lt 450) { return }
    $script:LastGuardTickAt = $nowDt

    if (-not $script:KioskGuardActive) { return }
    if ($nowDt -lt $script:OskGraceUntil) { return }

    $h = Get-BoardKioskWindowHandle $false
    if (-not [IdleWin32]::IsWindowValid($h)) {
        $pidsNow = @(Get-BoardKioskPids $true)
        if ($pidsNow.Count -eq 0 -and (($nowDt - $script:KioskLaunchedAt).TotalSeconds -ge 6)) {
            $script:KioskGuardActive = $false
            $script:KioskWindowHwnd = [IntPtr]::Zero
            $script:MinimizedBlockers.Clear()
            $script:BlockerStrikes.Clear()
        }
        return
    }
    Invoke-EnsureKioskTopMost $h $true $false | Out-Null
}

function Close-BoardKioskWindows([bool]$WaitForExit = $false) {
    $script:KioskGuardActive = $false
    $script:KioskWindowHwnd = [IntPtr]::Zero
    $script:KioskPids = @()
    $procs = Get-BoardKioskProcesses
    $closed = 0
    foreach ($p in $procs) {
        try {
            Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
            $closed++
        } catch {}
    }
    if ($WaitForExit -and $closed -gt 0) {
        $deadline = (Get-Date).AddMilliseconds(1500)
        while ((Get-Date) -lt $deadline) {
            if ((Get-BoardKioskProcesses).Count -eq 0) { break }
            Start-Sleep -Milliseconds 100
        }
    }
    return ($closed -gt 0)
}

function Open-BoardApp([string]$ClsCode, [string]$TargetTime = "", [int]$OffsetMin = 0, [bool]$HoldStabilize = $false) {
    if ($script:InOpenBoardApp) { return }
    $script:InOpenBoardApp = $true
    try {
        try { [IdleWin32]::WakeDisplayNow() } catch {}
        # 先清理可能被压在底层的旧 kiosk 实例，避免 Chromium 单例复用旧底层窗口或抢 Profile 锁
        Close-BoardKioskWindows $true | Out-Null
        $script:MinimizedBlockers.Clear()
        $script:BlockerStrikes.Clear()

        $exe = Get-BrowserExe
        $stOpen = Get-RuntimeState
        $savedEp = Get-SavedClassEp $stOpen $ClsCode
        $qs = "?class=$ClsCode&locked=1&stage=prep&offset=$OffsetMin&ep=$savedEp"
        if ($TargetTime -ne "") { $qs += "&target=$TargetTime" }
        $uri = ([System.Uri]$HtmlPath).AbsoluteUri + $qs
        $profDir = Join-Path $ScriptDir ".board_kiosk_profile"
        if ($exe -like "*msedge.exe*") {
            Start-Process -FilePath $exe -ArgumentList "--user-data-dir=`"$profDir`" --no-first-run --no-default-browser-check --kiosk `"$uri`" --edge-kiosk-type=fullscreen"
        } else {
            Start-Process -FilePath $exe -ArgumentList "--user-data-dir=`"$profDir`" --no-first-run --no-default-browser-check --kiosk `"$uri`""
        }

        $script:KioskLaunchedAt = Get-Date
        $script:KioskGuardActive = $true
        $script:KioskWindowHwnd = [IntPtr]::Zero
        $script:KioskPids = @()

        # 等待新浏览器主窗口句柄创建（同时响应本机 /status 心跳避免首屏卡顿），立即置顶并压制遮挡白板
        $foundHwnd = [IntPtr]::Zero
        $waitDeadline = (Get-Date).AddSeconds(8)
        while ((Get-Date) -lt $waitDeadline) {
            if (Get-Command Handle-LocalApiPending -ErrorAction SilentlyContinue) { Handle-LocalApiPending }
            $foundHwnd = Get-BoardKioskWindowHandle $true
            if ([IdleWin32]::IsWindowValid($foundHwnd)) { break }
            Start-Sleep -Milliseconds 140
        }

        if ([IdleWin32]::IsWindowValid($foundHwnd)) {
            Start-Sleep -Milliseconds 120
            Invoke-EnsureKioskTopMost $foundHwnd $true $true | Out-Null
            # 启动初期连守数轮，防止白板软件在 1~2 秒内自动回抢置顶
            $burstRounds = if ($HoldStabilize) { 6 } else { 3 }
            for ($r = 0; $r -lt $burstRounds; $r++) {
                Start-Sleep -Milliseconds 320
                if (Get-Command Handle-LocalApiPending -ErrorAction SilentlyContinue) { Handle-LocalApiPending }
                if (-not [IdleWin32]::IsWindowValid($foundHwnd)) { break }
                Invoke-EnsureKioskTopMost $foundHwnd $true $false | Out-Null
            }
        }
    } finally {
        $script:InOpenBoardApp = $false
    }
}

$cfg = Read-JsonSafe $CfgPath
if (-not $cfg) {
    $tplFallback = Join-Path $ScriptDir "schedule_template.json"
    $cfg = Read-JsonSafe $tplFallback
}
$cls = if ($cfg -and $cfg.current_blackboard_class) { [string]$cfg.current_blackboard_class } else { "10" }

if ($Mode -eq "RegisterTask") {
    if (-not (Test-IsAdministrator)) { exit 1 }
    $regOk = Register-GuardScheduledTask
    if (-not $regOk) { exit 2 }
    Stop-AllOtherDaemons | Out-Null
    Ensure-BoardNeverSleeps
    Start-GuardDaemonHidden $false
    exit 0
}

if ($Mode -eq "LaunchNow") {
    # 优先委托已在后台运行的高权限守护进程拉起大屏，以获得完整的置顶与持续防遮挡守卫
    $delegated = Send-LocalDaemonAction @{ type = "launch_now" } 1500
    if ($delegated -and $delegated.ok) {
        exit 0
    }
    $offNow = if ($cfg) { [int]$cfg.clock_offset_minutes } else { 0 }
    $nearSlot = if ($cfg) { Find-UpcomingSlot $cfg $cls -3.0 25.0 } else { $null }
    $nearTarget = if ($nearSlot) { $nearSlot.timeStr } else { "" }
    if ($nearSlot -and $nearSlot.diffMin -le 10.0) {
        $stNow = Get-RuntimeState
        $stNow.last_triggered_slot = $nearSlot.slotKey
        $stNow.last_triggered_ms = Get-NowMs
        $stNow.snooze_slot = ""
        Write-JsonSafe $StatePath $stNow
    }
    Open-BoardApp $cls $nearTarget $offNow $true
    exit 0
}

if ($Mode -eq "Uninstall") {
    $hasTask = Test-GuardScheduledTaskExists
    if ($hasTask -and (-not (Test-IsAdministrator)) -and (-not $SkipElevate)) {
        try {
            $p = Start-Process -FilePath "powershell.exe" -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode Uninstall -SkipElevate"
            if ($p -and $p.ExitCode -eq 0) { exit 0 }
        } catch {}
    }
    $killed = Stop-AllOtherDaemons
    Unregister-GuardScheduledTask | Out-Null
    Remove-LegacyStartupShortcuts
    if (Get-Command Remove-ObsoleteSyncShortcuts -ErrorAction SilentlyContinue) { Remove-ObsoleteSyncShortcuts }

    Write-Host "==========================================================" -ForegroundColor Yellow
    Write-Host "  [已停止] 已关闭后台值守进程 ($killed 个) 并移除高权限计划任务与开机自启！" -ForegroundColor Green
    Write-Host "  * 💡 提示：若仅考试几天不弹窗，无需卸载！直接用手机端或黑板【设置 -> 考试免打扰】到期自动恢复。" -ForegroundColor Yellow
    Write-Host "  * 如需恢复开机值守：双击【一键部署开机值守到本班黑板.bat】。" -ForegroundColor Cyan
    Write-Host "==========================================================" -ForegroundColor Yellow
    Start-Sleep -Seconds 4
    exit 0
}

function Open-TouchKeyboard {
    try {
        $tabTip = "C:\Program Files\Common Files\microsoft shared\ink\TabTip.exe"
        if (Test-Path $tabTip) {
            Start-Process -FilePath $tabTip -ErrorAction SilentlyContinue
            return $true
        }
    } catch {}
    try {
        Start-Process -FilePath "osk.exe" -ErrorAction SilentlyContinue
        return $true
    } catch {}
    return $false
}

function Show-TouchInstallWizard($curCfg, [string]$DefaultCls, [string]$PrefilledSecret) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        [System.Windows.Forms.Application]::EnableVisualStyles()

        $clsList = @(Get-ConfiguredClasses $curCfg)
        $validCodes = @($clsList | ForEach-Object { [string]$_.code })
        $clsRows = [math]::Max(1, [int][math]::Ceiling($clsList.Count / 2.0))
        $extraH  = ($clsRows - 1) * 58

        $form = New-Object System.Windows.Forms.Form
        $form.Text = "高三地理课前通关 · 无键盘纯触控部署向导"
        $form.Size = New-Object System.Drawing.Size(620, (560 + $extraH))
        $form.StartPosition = "CenterScreen"
        $form.TopMost = $true
        $form.AutoScroll = $true
        $form.FormBorderStyle = "FixedDialog"
        $form.MaximizeBox = $false
        $form.BackColor = [System.Drawing.Color]::FromArgb(11, 19, 36)
        $form.ForeColor = [System.Drawing.Color]::White
        $form.Add_Shown({
            $form.TopMost = $true
            $form.WindowState = [System.Windows.Forms.FormWindowState]::Normal
            $form.BringToFront()
            $form.Activate()
        })

        $fTitle = New-Object System.Drawing.Font("Microsoft YaHei", 15, [System.Drawing.FontStyle]::Bold)
        $fLab   = New-Object System.Drawing.Font("Microsoft YaHei", 11, [System.Drawing.FontStyle]::Bold)
        $fBtn   = New-Object System.Drawing.Font("Microsoft YaHei", 12, [System.Drawing.FontStyle]::Bold)

        $stateObj = [PSCustomObject]@{
            Confirmed = $false
            Cls       = if ($DefaultCls -in $validCodes) { $DefaultCls } else { $validCodes[0] }
            Parity    = if ($curCfg.anchor_week_parity -eq "even") { "even" } else { "odd" }
            Offset    = [int]$curCfg.clock_offset_minutes
            Secret    = $PrefilledSecret
        }

        $lblHead = New-Object System.Windows.Forms.Label
        $lblHead.Text = "🏫 青云实验中学 · 黑板纯触控一键部署（无需键盘）"
        $lblHead.Font = $fTitle
        $lblHead.ForeColor = [System.Drawing.Color]::FromArgb(250, 204, 21)
        $lblHead.Location = New-Object System.Drawing.Point(20, 16)
        $lblHead.Size = New-Object System.Drawing.Size(570, 34)
        $form.Controls.Add($lblHead)

        # 1. Dynamic Class buttons (2 columns)
        $l1 = New-Object System.Windows.Forms.Label
        $l1.Text = "1. 请点选本教室绑定班级："
        $l1.Font = $fLab; $l1.Location = New-Object System.Drawing.Point(22, 64); $l1.Size = New-Object System.Drawing.Size(550, 24)
        $form.Controls.Add($l1)

        $clsButtons = @()
        for ($idx = 0; $idx -lt $clsList.Count; $idx++) {
            $cItem = $clsList[$idx]
            $rowIdx = [math]::Floor($idx / 2)
            $colIdx = $idx % 2
            $bx = if ($colIdx -eq 0) { 22 } else { 310 }
            $by = 92 + ($rowIdx * 58)
            $b = New-Object System.Windows.Forms.Button
            $b.Text = "📍 $($cItem.name)"
            $b.Tag  = [string]$cItem.code
            $b.Font = $fBtn; $b.FlatStyle = "Flat"
            $b.Location = New-Object System.Drawing.Point($bx, $by); $b.Size = New-Object System.Drawing.Size(270, 50)
            $form.Controls.Add($b)
            $clsButtons += $b
        }

        # 2. Parity buttons
        $l2 = New-Object System.Windows.Forms.Label
        $l2.Text = "2. 请点选本周校历单双周（此后每周一自动翻转）："
        $l2.Font = $fLab; $l2.Location = New-Object System.Drawing.Point(22, (160 + $extraH)); $l2.Size = New-Object System.Drawing.Size(550, 24)
        $form.Controls.Add($l2)

        $btnOdd = New-Object System.Windows.Forms.Button
        $btnOdd.Text = "📅 本周是 单周"; $btnOdd.Font = $fBtn; $btnOdd.FlatStyle = "Flat"
        $btnOdd.Location = New-Object System.Drawing.Point(22, (188 + $extraH)); $btnOdd.Size = New-Object System.Drawing.Size(270, 52)
        $btnEven = New-Object System.Windows.Forms.Button
        $btnEven.Text = "📅 本周是 双周"; $btnEven.Font = $fBtn; $btnEven.FlatStyle = "Flat"
        $btnEven.Location = New-Object System.Drawing.Point(310, (188 + $extraH)); $btnEven.Size = New-Object System.Drawing.Size(270, 52)
        $form.Controls.AddRange(@($btnOdd, $btnEven))

        # 3. Clock offset stepper
        $l3 = New-Object System.Windows.Forms.Label
        $l3.Text = "3. 铃声校准（黑板比铃声快填负、慢填正）："
        $l3.Font = $fLab; $l3.Location = New-Object System.Drawing.Point(22, (256 + $extraH)); $l3.Size = New-Object System.Drawing.Size(550, 24)
        $form.Controls.Add($l3)

        $lblOffVal = New-Object System.Windows.Forms.Label
        $lblOffVal.Font = $fTitle; $lblOffVal.TextAlign = "MiddleCenter"
        $lblOffVal.ForeColor = [System.Drawing.Color]::FromArgb(110, 231, 183)
        $lblOffVal.Location = New-Object System.Drawing.Point(215, (286 + $extraH)); $lblOffVal.Size = New-Object System.Drawing.Size(170, 48)
        $form.Controls.Add($lblOffVal)

        $mkStepBtn = {
            param($txt, $x, $delta, $isReset)
            $b = New-Object System.Windows.Forms.Button
            $b.Text = $txt; $b.Font = $fBtn; $b.FlatStyle = "Flat"
            $b.BackColor = [System.Drawing.Color]::FromArgb(25, 42, 74); $b.ForeColor = [System.Drawing.Color]::White
            $b.Location = New-Object System.Drawing.Point($x, (286 + $extraH)); $b.Size = New-Object System.Drawing.Size(86, 48)
            $b.Add_Click({
                if ($isReset) { $stateObj.Offset = 0 } else { $stateObj.Offset += $delta }
                $lblOffVal.Text = "$($stateObj.Offset) 分钟"
            }.GetNewClosure())
            return $b
        }
        $form.Controls.Add((& $mkStepBtn "-5分" 22 -5 $false))
        $form.Controls.Add((& $mkStepBtn "-1分" 116 -1 $false))
        $form.Controls.Add((& $mkStepBtn "+1分" 396 1 $false))
        $form.Controls.Add((& $mkStepBtn "+5分" 490 5 $false))

        # 4. Remote control secret status (auto-loaded from USB if present)
        $l4 = New-Object System.Windows.Forms.Label
        $l4.Text = "4. 手机远控防伪签名口令（插U盘含口令文件时自动填入，免手打）："
        $l4.Font = $fLab; $l4.Location = New-Object System.Drawing.Point(22, (350 + $extraH)); $l4.Size = New-Object System.Drawing.Size(560, 24)
        $form.Controls.Add($l4)

        $tbSec = New-Object System.Windows.Forms.TextBox
        $tbSec.Font = $fLab; $tbSec.UseSystemPasswordChar = $true
        $tbSec.BackColor = [System.Drawing.Color]::FromArgb(8, 16, 32); $tbSec.ForeColor = [System.Drawing.Color]::White
        $tbSec.Location = New-Object System.Drawing.Point(22, (380 + $extraH)); $tbSec.Size = New-Object System.Drawing.Size(410, 34)
        if ($PrefilledSecret) { $tbSec.Text = $PrefilledSecret }
        $form.Controls.Add($tbSec)

        $btnOsk = New-Object System.Windows.Forms.Button
        $btnOsk.Text = "⌨️ 屏幕键盘"; $btnOsk.Font = $fLab; $btnOsk.FlatStyle = "Flat"
        $btnOsk.BackColor = [System.Drawing.Color]::FromArgb(30, 58, 138); $btnOsk.ForeColor = [System.Drawing.Color]::White
        $btnOsk.Location = New-Object System.Drawing.Point(442, (378 + $extraH)); $btnOsk.Size = New-Object System.Drawing.Size(138, 36)
        $btnOsk.Add_Click({ Open-TouchKeyboard | Out-Null; $tbSec.Focus() })
        $form.Controls.Add($btnOsk)

        $lblSecTip = New-Object System.Windows.Forms.Label
        $lblSecTip.Font = New-Object System.Drawing.Font("Microsoft YaHei", 9.5)
        $lblSecTip.Location = New-Object System.Drawing.Point(22, (418 + $extraH)); $lblSecTip.Size = New-Object System.Drawing.Size(560, 22)
        if ($PrefilledSecret) {
            $lblSecTip.ForeColor = [System.Drawing.Color]::FromArgb(110, 231, 183)
            $lblSecTip.Text = "🟢 已自动读取 U 盘预置远控口令，直接点下方绿色按钮完成部署！"
        } elseif ($curCfg.PSObject.Properties['remote_control_secret'] -and ([string]$curCfg.remote_control_secret).Trim()) {
            $lblSecTip.ForeColor = [System.Drawing.Color]::FromArgb(147, 197, 253)
            $lblSecTip.Text = "ℹ️ 本机已保存过远控口令（留空将保持原口令不变）。"
        } else {
            $lblSecTip.ForeColor = [System.Drawing.Color]::FromArgb(253, 230, 138)
            $lblSecTip.Text = "💡 无键盘可先留空直接部署，稍后插U盘或在大屏【设置】内置软键盘中录入。"
        }
        $form.Controls.Add($lblSecTip)

        $syncStyles = {
            $cActive = [System.Drawing.Color]::FromArgb(37, 99, 235)
            $cIdle   = [System.Drawing.Color]::FromArgb(19, 32, 59)
            foreach ($cb in $clsButtons) {
                $cb.BackColor = if ([string]$cb.Tag -eq [string]$stateObj.Cls) { $cActive } else { $cIdle }
            }
            $btnOdd.BackColor  = if ($stateObj.Parity -eq "odd") { $cActive } else { $cIdle }
            $btnEven.BackColor = if ($stateObj.Parity -eq "even") { $cActive } else { $cIdle }
            $lblOffVal.Text    = "$($stateObj.Offset) 分钟"
        }
        foreach ($cb in $clsButtons) {
            $codeCap = [string]$cb.Tag
            $cb.Add_Click({ $stateObj.Cls = $codeCap; & $syncStyles }.GetNewClosure())
        }
        $btnOdd.Add_Click({ $stateObj.Parity = "odd"; & $syncStyles })
        $btnEven.Add_Click({ $stateObj.Parity = "even"; & $syncStyles })
        & $syncStyles

        $btnOk = New-Object System.Windows.Forms.Button
        $btnOk.Text = "✅ 确认部署并启动零黑框静默值守"; $btnOk.Font = $fTitle; $btnOk.FlatStyle = "Flat"
        $btnOk.BackColor = [System.Drawing.Color]::FromArgb(16, 185, 129); $btnOk.ForeColor = [System.Drawing.Color]::FromArgb(5, 46, 22)
        $btnOk.Location = New-Object System.Drawing.Point(22, (452 + $extraH)); $btnOk.Size = New-Object System.Drawing.Size(558, 56)
        $btnOk.Add_Click({
            $stateObj.Secret = $tbSec.Text.Trim()
            $stateObj.Confirmed = $true
            $form.Close()
        })
        $form.Controls.Add($btnOk)

        $null = $form.ShowDialog()
        $form.Dispose()
        return $stateObj
    } catch {
        Write-Host ("⚠️ 触控图形向导未能打开（已自动切换命令行向导）: " + $_.Exception.Message) -ForegroundColor Yellow
        return $null
    }
}

if ($Mode -eq "Install") {
    $autoSecret = $PresetSecret.Trim()
    if (-not $autoSecret) {
        foreach ($cand in @((Join-Path $ScriptDir "local_ctl_secret.txt"), (Join-Path (Split-Path -Parent $ScriptDir) "local_ctl_secret.txt"))) {
            if (Test-Path $cand) {
                $autoSecret = ([System.IO.File]::ReadAllText($cand, [System.Text.Encoding]::UTF8)).Trim()
                if ($autoSecret) { break }
            }
        }
    }

    $wizRes = if (-not $CliMode) { Show-TouchInstallWizard $cfg $cls $autoSecret } else { $null }
    if ($wizRes) {
        if (-not $wizRes.Confirmed) {
            Write-Host "已取消部署。" -ForegroundColor Yellow
            exit 0
        }
        $cls = [string]$wizRes.Cls
        $cfg.current_blackboard_class = $cls
        $today = Get-Date
        $cfg.anchor_monday = $today.Date.AddDays(-(([int]$today.DayOfWeek + 6) % 7)).ToString("yyyy-MM-dd")
        $cfg.anchor_week_parity = [string]$wizRes.Parity
        $cfg.clock_offset_minutes = [int]$wizRes.Offset
        if ($wizRes.Secret -ne "") {
            $cfg | Add-Member -NotePropertyName "remote_control_secret" -NotePropertyValue ([string]$wizRes.Secret) -Force
        }
    } else {
        Write-Host "==========================================================" -ForegroundColor Cyan
        Write-Host "  青云实验中学 · 高三地理课前通关系统 一体机部署向导" -ForegroundColor Cyan
        Write-Host "==========================================================" -ForegroundColor Cyan
        $validCliCodes = Get-ValidClassCodes $cfg
        $codesHint = $validCliCodes -join " / "
        $inCls = (Read-Host "1. 请输入本教室绑定班级（可选: $codesHint，直接回车默认 [$cls]）").Trim()
        if ($inCls -in $validCliCodes) { $cfg.current_blackboard_class = $inCls; $cls = $inCls }

        $inParity = Read-Host "2. 本周在学校校历中是单周还是双周？（填 1=单周，2=双周，此后每周一自动翻转）"
        $today = Get-Date
        $cfg.anchor_monday = $today.Date.AddDays(-(([int]$today.DayOfWeek + 6) % 7)).ToString("yyyy-MM-dd")
        $cfg.anchor_week_parity = if ($inParity -eq "2") { "even" } else { "odd" }

        $inOff = Read-Host "3. 一体机时间校准：比学校铃声快2分钟填 -2，慢2分钟填 2（准点直接回车填 0）"
        if ($inOff -match "^-?\d+$") { $cfg.clock_offset_minutes = [int]$inOff }

        if ($autoSecret) {
            $cfg | Add-Member -NotePropertyName "remote_control_secret" -NotePropertyValue $autoSecret -Force
            Write-Host "4. 已自动注入 U 盘预置远控防伪签名口令！" -ForegroundColor Green
        } else {
            $curSecHint = if ($cfg.PSObject.Properties['remote_control_secret'] -and [string]$cfg.remote_control_secret) { "已配置" } else { "未配置" }
            $inCtlSec = (Read-Host "4. 手机远控防伪签名口令（与教师端一致，直接回车保持[$curSecHint]）").Trim()
            if ($inCtlSec -ne "") {
                $cfg | Add-Member -NotePropertyName "remote_control_secret" -NotePropertyValue $inCtlSec -Force
            }
        }
    }

    Write-JsonSafe $CfgPath $cfg
    Repair-Shortcuts $cls $false

    $usedHighestTask = $false
    if (Test-IsAdministrator) {
        $usedHighestTask = Register-GuardScheduledTask
        if ($usedHighestTask) {
            Stop-AllOtherDaemons | Out-Null
            Start-GuardDaemonHidden $false
        }
    } elseif (-not $SkipElevate) {
        Write-Host "🛡️ 正在申请高权限开机计划任务（可压制管理员权限白板软件；若弹出授权窗请点【是】）..." -ForegroundColor Cyan
        try {
            $elevProc = Start-Process -FilePath "powershell.exe" -Verb RunAs -Wait -PassThru -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode RegisterTask"
            if ($elevProc -and $elevProc.ExitCode -eq 0 -and (Test-GuardScheduledTaskExists)) {
                $usedHighestTask = $true
            }
        } catch {}
    }

    if (-not $usedHighestTask) {
        Stop-AllOtherDaemons | Out-Null
        Repair-Shortcuts $cls $true
        Start-GuardDaemonHidden $false
    }

    $pLabel = if ($cfg.anchor_week_parity -eq "odd") { "单周" } else { "双周" }
    $modeLabel = if ($usedHighestTask) { "高权限计划任务自启（可压制管理员级白板）" } else { "常规启动项自启（如需压制高权限白板，可右键管理员重跑部署）" }
    Ensure-BoardNeverSleeps
    Write-Host ""
    Write-Host "✅ 部署成功！本黑板已专属锁定【高三 ${cls}班】（本周：$pLabel，零黑框静默守护已启动）。" -ForegroundColor Green
    Write-Host "✅ 自启与防遮挡级别：$modeLabel。" -ForegroundColor Green
    Write-Host "✅ 桌面已清理精简，仅保留唯一图标【地理课前通关(${cls}班)】。" -ForegroundColor Green
    Start-Sleep -Seconds 3
    exit 0
}

if ($Mode -eq "CheckOnce") {
    $now = (Get-Date).AddMinutes([int]$cfg.clock_offset_minutes)
    $wp = Get-WeekParity $now $cfg
    $idleSec = [IdleWin32]::GetIdleSeconds()
    $st = Get-RuntimeState
    $pauseTxt = if ([int64]$st.pause_until_ms -gt (Get-NowMs)) { "PAUSED_UNTIL=$($st.pause_label)" } else { "ACTIVE" }
    $activeList = @()
    foreach ($d in @("1","2","3","4","5","6","7")) {
        $slots = $cfg.schedules.$cls.$d
        if ($slots) {
            foreach ($s in $slots) {
                if ($s.week -eq "all" -or $s.week -eq $wp) { $activeList += "$($s.label)($($s.time))" }
            }
        }
    }
    $secTag = if ($cfg.PSObject.Properties['remote_control_secret'] -and ([string]$cfg.remote_control_secret).Trim()) { "SIGNED_HMAC" } else { "REPO_ONLY_NO_NTFY" }
    $elevTag = if (Test-IsAdministrator) { "ADMIN" } else { "STANDARD" }
    $autoTag = if (Test-GuardScheduledTaskExists) { "TASK_HIGHEST" } elseif (Test-HasGuardAutoStart) { "STARTUP" } else { "NONE" }
    Write-Output ("SCHEDULE_OK | Class=${cls}班 | Status=$pauseTxt | RemoteCtl=$secTag | Elev=$elevTag | AutoStart=$autoTag | Parity=$wp | Idle=$([math]::Round($idleSec,1))s | ActiveSlots=" + ($activeList -join ", "))
    exit 0
}

# ==================== Daemon 模式：单实例强互斥 + 零子进程无闪烁守护 ====================
Stop-AllOtherDaemons | Out-Null
$MutexCreated = $false
$GlobalMutex = $null
try {
    $GlobalMutex = New-Object System.Threading.Mutex($true, "Global\GeoPreClassGuardSingleInstance", [ref]$MutexCreated)
    if (-not $MutexCreated) {
        if (-not $GlobalMutex.WaitOne(1500)) { exit 0 }
    }
} catch {}

if (Get-Command Remove-ObsoleteSyncShortcuts -ErrorAction SilentlyContinue) { Remove-ObsoleteSyncShortcuts }
if (Test-GuardScheduledTaskExists) {
    Repair-Shortcuts $cls $false
    Remove-LegacyStartupShortcuts
} elseif (Test-HasGuardAutoStart) {
    Repair-Shortcuts $cls $true
}
Ensure-BoardNeverSleeps

$MaxPauseSpanMs = [int64]31 * 86400 * 1000
$script:NeedImmediateHb = $false
$script:BgHbJob   = $null
$script:BgCtlJob  = $null
$script:BgSyncJob = $null
$script:BgLanJob  = $null

function Get-LocalBuildVer {
    $mf = Read-JsonSafe (Join-Path $ScriptDir "board_manifest.json")
    if ($mf -and $mf.build_version) { return [string]$mf.build_version }
    return "20261118"
}

$initElev = if (Test-IsAdministrator) { "ADMIN" } else { "STD" }
$initAuto = if (Test-GuardScheduledTaskExists) { "TASK" } elseif (Test-HasGuardAutoStart) { "STARTUP" } else { "NONE" }
$initOff  = if ($cfg) { [int]$cfg.clock_offset_minutes } else { 0 }
Write-GuardDiagLog "STARTUP" "Daemon PID=$PID cls=${cls}班 elev=$initElev auto=$initAuto offset=${initOff}m ver=$(Get-LocalBuildVer) hotReload=$HotReload"

function Get-CanonicalControlString($ctlObj) {
    $upd = if ($ctlObj -and $ctlObj.PSObject.Properties['updated_at'] -and $ctlObj.updated_at) { [int64]$ctlObj.updated_at } else { [int64]0 }
    $sigVer = if ($ctlObj -and $ctlObj.PSObject.Properties['sig_ver'] -and $ctlObj.sig_ver) { [int]$ctlObj.sig_ver } else { 1 }
    $keys = @("10", "11")
    if ($sigVer -ge 2 -and $ctlObj -and $ctlObj.PSObject.Properties['classes'] -and $ctlObj.classes) {
        [string[]]$kArr = @($ctlObj.classes.PSObject.Properties | ForEach-Object { [string]$_.Name })
        [Array]::Sort($kArr, [System.StringComparer]::Ordinal)
        $keys = $kArr
    }
    $parts = @()
    foreach ($k in $keys) {
        $e = if ($ctlObj -and $ctlObj.PSObject.Properties['classes'] -and $ctlObj.classes -and $ctlObj.classes.PSObject.Properties[$k]) { $ctlObj.classes.$k } else { $null }
        $cts = if ($e -and $e.PSObject.Properties['cmd_ts'] -and $e.cmd_ts) { [int64]$e.cmd_ts } else { [int64]0 }
        $pms = if ($e -and $e.PSObject.Properties['pause_until_ms'] -and $e.pause_until_ms) { [int64]$e.pause_until_ms } else { [int64]0 }
        $plb = if ($e -and $e.PSObject.Properties['pause_label'] -and $e.pause_label) { [string]$e.pause_label } else { "" }
        $parts += "${k}:${cts}:${pms}:${plb}"
    }
    $prefix = if ($sigVer -ge 2) { "v2" } else { "v1" }
    return "${prefix}|${upd}|" + ($parts -join "|")
}

function Get-HmacSha256Hex([string]$Secret, [string]$Message) {
    $keyBytes = [System.Text.Encoding]::UTF8.GetBytes($Secret)
    $msgBytes = [System.Text.Encoding]::UTF8.GetBytes($Message)
    $hmac = New-Object System.Security.Cryptography.HMACSHA256 (,$keyBytes)
    try {
        $hash = $hmac.ComputeHash($msgBytes)
        return ([BitConverter]::ToString($hash)).Replace("-", "").ToLowerInvariant()
    } finally {
        $hmac.Dispose()
    }
}

function Test-ControlObjectAllowed($ctlObj, [string]$Source, $curCfg) {
    if (-not $ctlObj -or -not $ctlObj.PSObject.Properties['classes'] -or -not $ctlObj.classes) { return $false }
    $secret = ""
    if ($curCfg -and $curCfg.PSObject.Properties['remote_control_secret'] -and $curCfg.remote_control_secret) {
        $secret = ([string]$curCfg.remote_control_secret).Trim()
    }
    $allowUnsignedNtfy = $false
    if ($curCfg -and $curCfg.PSObject.Properties['allow_unsigned_ntfy']) {
        $allowUnsignedNtfy = [bool]$curCfg.allow_unsigned_ntfy
    }
    if ($secret -ne "") {
        $sig = if ($ctlObj.PSObject.Properties['sig'] -and $ctlObj.sig) { ([string]$ctlObj.sig).Trim().ToLowerInvariant() } else { "" }
        if ($sig.Length -ne 64) { return $false }
        $expected = Get-HmacSha256Hex $secret (Get-CanonicalControlString $ctlObj)
        $diff = 0
        for ($idx = 0; $idx -lt 64; $idx++) { $diff = $diff -bor ([int]$sig[$idx] -bxor [int]$expected[$idx]) }
        return ($diff -eq 0)
    }
    if ($Source -eq "ntfy") { return $allowUnsignedNtfy }
    return ($Source -in @("repo", "disk"))
}

function Apply-RemoteControlCandidates($curCfg, $curState, [array]$TaggedCandidates) {
    $cCode = [string]$curCfg.current_blackboard_class
    $bestCmdTs = [int64]$curState.applied_remote_ts
    $winEntry = $null
    $nowMs = Get-NowMs
    $maxAllowedUntil = $nowMs + $MaxPauseSpanMs

    foreach ($item in $TaggedCandidates) {
        if (-not $item -or -not $item.obj) { continue }
        $c = $item.obj
        $src = [string]$item.source
        if (-not (Test-ControlObjectAllowed $c $src $curCfg)) { continue }
        if ($c.classes -and $c.classes.PSObject.Properties[$cCode] -and $c.classes.$cCode) {
            $entry = $c.classes.$cCode
            $cts = [int64]$entry.cmd_ts
            $pUntil = [int64]$entry.pause_until_ms
            if ($pUntil -gt $maxAllowedUntil) { continue }
            if ($cts -gt $bestCmdTs) {
                $bestCmdTs = $cts
                $winEntry = $entry
            }
        }
    }
    if ($winEntry) {
        $curState.pause_until_ms = [int64]$winEntry.pause_until_ms
        $curState.pause_label = [string]$winEntry.pause_label
        $curState.applied_remote_ts = $bestCmdTs
        Write-JsonSafe $StatePath $curState
        return $true
    }
    return $false
}

function Start-AsyncPowerShellJob([scriptblock]$ScriptBlock, [array]$ArgList) {
    $ps = [powershell]::Create()
    $null = $ps.AddScript($ScriptBlock)
    foreach ($a in $ArgList) { $null = $ps.AddArgument($a) }
    $handle = $ps.BeginInvoke()
    return [PSCustomObject]@{ Ps = $ps; Handle = $handle; StartedAt = (Get-Date) }
}

function Complete-AsyncJobIfDone($Job) {
    if (-not $Job) { return [PSCustomObject]@{ Done = $false; Result = $null } }
    if (-not $Job.Handle.IsCompleted) { return [PSCustomObject]@{ Done = $false; Result = $null } }
    $res = $null
    try { $res = $Job.Ps.EndInvoke($Job.Handle) } catch {}
    try { $Job.Ps.Dispose() } catch {}
    return [PSCustomObject]@{ Done = $true; Result = $res }
}

function Start-AsyncHeartbeat($curCfg, $curState) {
    if ($NoCloud -or $script:BgHbJob) { return }
    try {
        $cCode = [string]$curCfg.current_blackboard_class
        $epVal = Get-SavedClassEp $curState $cCode
        $hbElev = if (Test-IsAdministrator) { "ADMIN" } else { "STD" }
        $hbAuto = if (Test-GuardScheduledTaskExists) { "TASK" } elseif (Test-HasGuardAutoStart) { "STARTUP" } else { "NONE" }
        $payload = [PSCustomObject]@{
            cls          = "${cCode}班"
            clsCode      = $cCode
            host         = $env:COMPUTERNAME
            ver          = (Get-LocalBuildVer)
            ep           = [int]$epVal
            pauseUntilMs = [int64]$curState.pause_until_ms
            pauseLabel   = [string]$curState.pause_label
            offsetMin    = [int]$curCfg.clock_offset_minutes
            elev         = $hbElev
            autoStart    = $hbAuto
            lastTrig     = [string]$curState.last_triggered_slot
            diag         = [string]$script:LastDiagSummary
            ts           = (Get-NowMs)
        } | ConvertTo-Json -Compress
        $sb = {
            param($topic, $jsonBody)
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Add-Type -AssemblyName System.Net.Http
                $hc = New-Object System.Net.Http.HttpClient
                $hc.DefaultRequestHeaders.UserAgent.ParseAdd("GeoBoardDaemon/3.2")
                $hc.Timeout = [TimeSpan]::FromSeconds(4)
                $content = New-Object System.Net.Http.StringContent($jsonBody, [System.Text.Encoding]::UTF8, "application/json")
                $hc.PostAsync("https://ntfy.sh/$topic", $content).GetAwaiter().GetResult() | Out-Null
                $hc.Dispose()
            } catch {}
        }
        $script:BgHbJob = Start-AsyncPowerShellJob $sb @($HbTopic, $payload)
    } catch {}
}

function Start-AsyncRemoteControlFetch {
    if ($NoCloud -or $script:BgCtlJob) { return }
    try {
        $sb = {
            param($ctlTopic)
            $out = @()
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Add-Type -AssemblyName System.Net.Http
                $hc = New-Object System.Net.Http.HttpClient
                $hc.DefaultRequestHeaders.UserAgent.ParseAdd("GeoBoardDaemon/3.2")
                $hc.Timeout = [TimeSpan]::FromSeconds(4)
                try {
                    $rawLines = $hc.GetStringAsync("https://ntfy.sh/$ctlTopic/json?poll=1&since=12h").GetAwaiter().GetResult()
                    if ($rawLines) {
                        foreach ($line in ($rawLines -split "`r?`n")) {
                            if (-not $line.Trim()) { continue }
                            try {
                                $ev = $line | ConvertFrom-Json
                                if ($ev.event -eq "message" -and $ev.message) {
                                    $out += [PSCustomObject]@{ source = "ntfy"; raw = [string]$ev.message }
                                }
                            } catch {}
                        }
                    }
                } catch {}
                try {
                    $ts = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                    $ghCtlTxt = $hc.GetStringAsync("https://autumnsorrow.github.io/geo-pass-tracker/board/board_control.json?t=$ts").GetAwaiter().GetResult()
                    if ($ghCtlTxt) {
                        $out += [PSCustomObject]@{ source = "repo"; raw = [string]$ghCtlTxt }
                    }
                } catch {}
                $hc.Dispose()
            } catch {}
            return ,$out
        }
        $script:BgCtlJob = Start-AsyncPowerShellJob $sb @($CtlTopic)
    } catch {}
}

function Start-AsyncCloudSync([string]$LanUrl = "", [string]$ReplyHost = "", [int]$AckPort = 0, [string]$ClsLabel = "", [string]$TargetVer = "") {
    if ($NoCloud -and (-not $LanUrl)) { return }
    if (-not (Test-Path $SyncPath)) { return }
    if ($LanUrl) {
        if ($script:BgLanJob) { return }
    } else {
        if ($script:BgSyncJob) { return }
    }
    $sb = {
        param($syncScript, $targetDir, $lanBase, $replyIp, $ackPort, $clsLabel)
        $resStr = ""
        try {
            . $syncScript -LibraryOnly
            $resStr = Invoke-GeoBoardSync -SyncTargetDir $targetDir -SyncLanBaseUrl $lanBase -IsInteractive $false -IsSilent $true
        } catch { $resStr = "" }
        if ($replyIp -and $ackPort -gt 0) {
            try {
                $u = New-Object System.Net.Sockets.UdpClient
                $ackMsg = "GEO_ACK|${clsLabel}|$env:COMPUTERNAME|$resStr"
                $ackBytes = [System.Text.Encoding]::UTF8.GetBytes($ackMsg)
                $u.Send($ackBytes, $ackBytes.Length, $replyIp, $ackPort) | Out-Null
                $u.Close()
            } catch {}
        }
        return [string]$resStr
    }
    $job = Start-AsyncPowerShellJob $sb @($SyncPath, $ScriptDir, $LanUrl, $ReplyHost, $AckPort, $ClsLabel)
    if ($LanUrl) {
        $job | Add-Member -NotePropertyName "TargetVer" -NotePropertyValue $TargetVer -Force
        $script:BgLanJob = $job
    } else {
        $script:BgSyncJob = $job
    }
}

function Invoke-HotReloadExit {
    if ($UdpListener) { try { $UdpListener.Close() } catch {} }
    if ($ApiListener) { try { $ApiListener.Stop() } catch {} }
    if ($GlobalMutex) { try { $GlobalMutex.ReleaseMutex(); $GlobalMutex.Dispose() } catch {} }
    if (Test-Path $VbsPath) {
        Start-Process -FilePath "wscript.exe" -ArgumentList "//B //NoLogo `"$VbsPath`" HotReload" -WindowStyle Hidden
    } else {
        Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode Daemon -HotReload" -WindowStyle Hidden
    }
    exit 0
}

$ApiListener = $null
try {
    $ApiListener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $LocalApiPort)
    $ApiListener.Start()
} catch { $ApiListener = $null }

function Handle-LocalApiPending {
    if (-not $ApiListener) { return }
    while ($ApiListener.Pending()) {
        $client = $null
        try {
            $client = $ApiListener.AcceptTcpClient()
            $client.ReceiveTimeout = 800
            $client.SendTimeout = 800
            $stream = $client.GetStream()
            $ms = New-Object System.IO.MemoryStream
            $buf = New-Object byte[] 8192
            $readLen = $stream.Read($buf, 0, $buf.Length)
            if ($readLen -le 0) { $ms.Dispose(); $client.Close(); continue }
            $ms.Write($buf, 0, $readLen)
            $hdrProbe = [System.Text.Encoding]::ASCII.GetString($ms.ToArray())
            $hdrEnd = $hdrProbe.IndexOf("`r`n`r`n")
            if ($hdrEnd -ge 0 -and $hdrProbe -match '(?im)^Content-Length:\s*(\d+)') {
                $needTotal = $hdrEnd + 4 + [int]$Matches[1]
                while ($ms.Length -lt $needTotal) {
                    $r2 = $stream.Read($buf, 0, $buf.Length)
                    if ($r2 -le 0) { break }
                    $ms.Write($buf, 0, $r2)
                }
            }
            $reqRaw = [System.Text.Encoding]::UTF8.GetString($ms.ToArray())
            $ms.Dispose()
            $firstLine = ($reqRaw -split "`r`n")[0]
            $parts = $firstLine -split " "
            $method = $parts[0]
            $reqPath = if ($parts.Length -gt 1) { ($parts[1] -split "\?")[0] } else { "/" }

            $respJson = '{"ok":true}'
            $shouldCloseKiosk = $false
            $shouldRestoreBlockers = $false
            $shouldLaunchNow = $false
            $shouldHotReload = $false
            $shouldStopDaemon = $false
            $launchCls = $cls
            $launchTarget = ""
            $launchOffset = 0
            if ($method -eq "OPTIONS") {
                $respJson = ""
            } elseif ($reqPath -eq "/status") {
                $cCfg = Read-JsonSafe $CfgPath
                $cSt  = Get-RuntimeState
                $cSt.board_open_ping_ms = Get-NowMs
                Write-JsonSafe $StatePath $cSt
                if (-not $script:KioskGuardActive -and (Get-BoardKioskProcesses).Count -gt 0) {
                    $script:KioskGuardActive = $true
                    $script:KioskLaunchedAt = Get-Date
                }
                $cCls = [string]$cCfg.current_blackboard_class
                $savedEp = Get-SavedClassEp $cSt $cCls
                $todaySlots = @(Get-TodayActiveSlotTimes $cCfg $cCls)
                $nearSt = Find-UpcomingSlot $cCfg $cCls 0.0 25.0
                $hasCtlSec = ($cCfg.PSObject.Properties['remote_control_secret'] -and ([string]$cCfg.remote_control_secret).Trim() -ne "")
                $respJson = ([PSCustomObject]@{
                    ok               = $true
                    clsCode          = $cCls
                    cls              = "${cCls}班"
                    ep               = $savedEp
                    classEp          = $cSt.class_ep
                    recentOld        = $cSt.recent_old
                    vcntMap          = $cSt.vcnt_map
                    uiPrefs          = $cSt.ui_prefs
                    offsetMin        = [int]$cCfg.clock_offset_minutes
                    pauseUntilMs     = [int64]$cSt.pause_until_ms
                    pauseLabel       = [string]$cSt.pause_label
                    todaySlots       = $todaySlots
                    nextSlotTime     = if ($nearSt) { [string]$nearSt.timeStr } else { "" }
                    anchorMonday     = [string]$cCfg.anchor_monday
                    anchorWeekParity = [string]$cCfg.anchor_week_parity
                    hasControlSecret = [bool]$hasCtlSec
                    classes          = @(Get-ConfiguredClasses $cCfg)
                    ver              = (Get-LocalBuildVer)
                } | ConvertTo-Json -Depth 6 -Compress)
            } elseif ($method -eq "POST" -and $reqPath -eq "/action") {
                $idxBody = $reqRaw.IndexOf("`r`n`r`n")
                $bodyStr = if ($idxBody -ge 0) { $reqRaw.Substring($idxBody + 4) } else { "{}" }
                $act = $bodyStr | ConvertFrom-Json
                $cCfg = Read-JsonSafe $CfgPath
                $cSt  = Get-RuntimeState
                $cCls = [string]$cCfg.current_blackboard_class
                $needHb = $false
                $willClose = $false

                if ($act.type -eq "open_osk") {
                    $script:OskGraceUntil = (Get-Date).AddSeconds(3)
                    Open-TouchKeyboard | Out-Null
                } elseif ($act.type -eq "launch_now") {
                    if (-not $script:InOpenBoardApp) {
                        $launchOffset = if ($cCfg) { [int]$cCfg.clock_offset_minutes } else { 0 }
                        $nearL = if ($cCfg) { Find-UpcomingSlot $cCfg $cCls -3.0 25.0 } else { $null }
                        $launchTarget = if ($nearL) { [string]$nearL.timeStr } else { "" }
                        $launchCls = $cCls
                        if ($nearL -and $nearL.diffMin -le 10.0) {
                            $cSt.last_triggered_slot = $nearL.slotKey
                            $cSt.last_triggered_ms = Get-NowMs
                            $cSt.snooze_slot = ""
                            Write-JsonSafe $StatePath $cSt
                        }
                        Write-GuardDiagLog "MANUAL_OPEN" "launch_now cls=${cCls}班 target=$launchTarget"
                        $shouldLaunchNow = $true
                    }
                } elseif ($act.type -eq "hot_reload") {
                    $shouldHotReload = $true
                } elseif ($act.type -eq "stop_daemon") {
                    $shouldStopDaemon = $true
                } elseif ($act.type -eq "set_pause") {
                    $cSt.pause_until_ms = [int64]$act.pauseUntilMs
                    $cSt.pause_label = [string]$act.pauseLabel
                    Write-JsonSafe $StatePath $cSt
                    $needHb = $true
                } elseif ($act.type -eq "snooze") {
                    $sec = if ($act.sec) { [int]$act.sec } else { 120 }
                    $near = Find-UpcomingSlot $cCfg $cCls -2.0 20.0
                    $cSt.snooze_slot = if ($near) { $near.slotKey } else { "MANUAL_SNOOZE" }
                    $cSt.snooze_until_ms = (Get-NowMs) + ($sec * 1000)
                    $cSt.board_open_ping_ms = 0
                    Write-JsonSafe $StatePath $cSt
                    $script:KioskGuardActive = $false
                    if ((Get-BoardKioskProcesses).Count -gt 0) { $shouldCloseKiosk = $true; $willClose = $true }
                    $shouldRestoreBlockers = $true
                } elseif ($act.type -eq "close_lock") {
                    $near = Find-UpcomingSlot $cCfg $cCls -5.0 10.0
                    if ($near) {
                        $cSt.last_triggered_slot = $near.slotKey
                        $cSt.last_triggered_ms = Get-NowMs
                    }
                    $cSt.snooze_slot = ""
                    $cSt.board_open_ping_ms = 0
                    Write-JsonSafe $StatePath $cSt
                    $script:KioskGuardActive = $false
                    $script:MinimizedBlockers.Clear()
                    if ((Get-BoardKioskProcesses).Count -gt 0) { $shouldCloseKiosk = $true; $willClose = $true }
                } elseif ($act.type -eq "sync_ep") {
                    if ($act.ep -and ([int]$act.ep -ge 1)) {
                        $epVal = [int]$act.ep
                        $validCodesNow = Get-ValidClassCodes $cCfg
                        $tCls = if ($act.clsCode -and ([string]$act.clsCode -in $validCodesNow)) { [string]$act.clsCode } else { $cCls }
                        $prevClsEp = Get-SavedClassEp $cSt $tCls
                        $cSt.class_ep | Add-Member -NotePropertyName $tCls -NotePropertyValue $epVal -Force
                        if ($tCls -eq $cCls) { $cSt.current_ep = $epVal }
                        Write-JsonSafe $StatePath $cSt
                        if ($epVal -ne $prevClsEp) { $needHb = $true }
                    }
                } elseif ($act.type -eq "sync_board_prefs") {
                    $validCodesNow = Get-ValidClassCodes $cCfg
                    if ($act.clsCode -and ([string]$act.clsCode -in $validCodesNow) -and $null -ne $act.recent) {
                        $cSt.recent_old | Add-Member -NotePropertyName ([string]$act.clsCode) -NotePropertyValue @($act.recent) -Force
                    }
                    if ($act.vcntKey -and $null -ne $act.vcntVal) {
                        $cSt.vcnt_map | Add-Member -NotePropertyName ([string]$act.vcntKey) -NotePropertyValue ([int]$act.vcntVal) -Force
                    }
                    if ($act.uiPrefs) {
                        $cSt.ui_prefs = $act.uiPrefs
                    }
                    Write-JsonSafe $StatePath $cSt
                } elseif ($act.type -eq "update_cfg") {
                    if ($null -ne $act.offsetMin) { $cCfg.clock_offset_minutes = [int]$act.offsetMin }
                    if ($act.PSObject.Properties['remoteControlSecret'] -and $null -ne $act.remoteControlSecret) {
                        $cCfg | Add-Member -NotePropertyName "remote_control_secret" -NotePropertyValue ([string]$act.remoteControlSecret).Trim() -Force
                    }
                    $validCodesNow = Get-ValidClassCodes $cCfg
                    if ($act.clsCode -and ([string]$act.clsCode -in $validCodesNow) -and ([string]$act.clsCode -ne [string]$cCfg.current_blackboard_class)) {
                        $newCls = [string]$act.clsCode
                        $cCfg.current_blackboard_class = $newCls
                        $cSt.current_ep = Get-SavedClassEp $cSt $newCls
                        Write-JsonSafe $StatePath $cSt
                        if (Test-GuardScheduledTaskExists) {
                            Repair-Shortcuts $newCls $false
                        } elseif (Test-HasGuardAutoStart) {
                            Repair-Shortcuts $newCls $true
                        }
                        $needHb = $true
                    }
                    Write-JsonSafe $CfgPath $cCfg
                }
                if ($needHb) { $script:NeedImmediateHb = $true }
                $hasCtlSecNow = ($cCfg.PSObject.Properties['remote_control_secret'] -and ([string]$cCfg.remote_control_secret).Trim() -ne "")
                $respJson = ([PSCustomObject]@{
                    ok               = $true
                    willClose        = [bool]$willClose
                    clsCode          = [string]$cCfg.current_blackboard_class
                    pauseUntilMs     = [int64]$cSt.pause_until_ms
                    pauseLabel       = [string]$cSt.pause_label
                    hasControlSecret = [bool]$hasCtlSecNow
                } | ConvertTo-Json -Compress)
            }

            $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($respJson)
            $hdr = "HTTP/1.1 200 OK`r`nContent-Type: application/json; charset=utf-8`r`nAccess-Control-Allow-Origin: *`r`nAccess-Control-Allow-Methods: GET, POST, OPTIONS`r`nAccess-Control-Allow-Headers: *`r`nAccess-Control-Allow-Private-Network: true`r`nConnection: close`r`nContent-Length: $($bodyBytes.Length)`r`n`r`n"
            $hdrBytes = [System.Text.Encoding]::ASCII.GetBytes($hdr)
            $stream.Write($hdrBytes, 0, $hdrBytes.Length)
            if ($bodyBytes.Length -gt 0) { $stream.Write($bodyBytes, 0, $bodyBytes.Length) }
            $stream.Flush()
        } catch {} finally {
            if ($client) { try { $client.Close() } catch {} }
        }
        if ($shouldCloseKiosk) {
            Start-Sleep -Milliseconds 120
            Close-BoardKioskWindows $false | Out-Null
        }
        if ($shouldRestoreBlockers) {
            Restore-MinimizedBlockers
        }
        if ($shouldLaunchNow) {
            Open-BoardApp $launchCls $launchTarget $launchOffset $false
        }
        if ($shouldHotReload) {
            Invoke-HotReloadExit
        }
        if ($shouldStopDaemon) {
            if ($UdpListener) { try { $UdpListener.Close() } catch {} }
            if ($ApiListener) { try { $ApiListener.Stop() } catch {} }
            if ($GlobalMutex) { try { $GlobalMutex.ReleaseMutex(); $GlobalMutex.Dispose() } catch {} }
            exit 0
        }
    }
}

$UdpPort = 18766
$UdpListener = $null
try { $UdpListener = New-Object System.Net.Sockets.UdpClient($UdpPort) } catch { $UdpListener = $null }

$lastCloudSync = (Get-Date).AddSeconds(-172)
$lastHbSent    = (Get-Date).AddSeconds(-892)
$lastRemoteCtl = (Get-Date).AddSeconds(-170)
$script:LastLanVer = ""

function Poll-AsyncJobs {
    if ($script:BgHbJob) {
        $hbDone = Complete-AsyncJobIfDone $script:BgHbJob
        if ($hbDone.Done) { $script:BgHbJob = $null }
    }
    if ($script:BgCtlJob) {
        $ctlDone = Complete-AsyncJobIfDone $script:BgCtlJob
        if ($ctlDone.Done) {
            $script:BgCtlJob = $null
            try {
                $curCfg = Read-JsonSafe $CfgPath
                $curSt  = Get-RuntimeState
                $tagged = @()
                if ($ctlDone.Result) {
                    foreach ($row in @($ctlDone.Result)) {
                        if ($row -and $row.raw) {
                            try {
                                $parsed = ([string]$row.raw) | ConvertFrom-Json
                                if ($parsed) { $tagged += [PSCustomObject]@{ source = [string]$row.source; obj = $parsed } }
                            } catch {}
                        }
                    }
                }
                $diskCtl = Read-JsonSafe (Join-Path $ScriptDir "board_control.json")
                if ($diskCtl) { $tagged += [PSCustomObject]@{ source = "disk"; obj = $diskCtl } }
                if ($curCfg -and (Apply-RemoteControlCandidates $curCfg $curSt $tagged)) {
                    $script:NeedImmediateHb = $true
                }
            } catch {}
        }
    }
    if ($script:BgSyncJob) {
        $syDone = Complete-AsyncJobIfDone $script:BgSyncJob
        if ($syDone.Done) {
            $script:BgSyncJob = $null
            $resStr = ($syDone.Result | Select-Object -Last 1) -as [string]
            if ($resStr -like "UPDATED_DAEMON*") { Invoke-HotReloadExit }
        }
    }
    if ($script:BgLanJob) {
        $tVer = $script:BgLanJob.TargetVer
        $lanDone = Complete-AsyncJobIfDone $script:BgLanJob
        if ($lanDone.Done) {
            $script:BgLanJob = $null
            $resStr = ($lanDone.Result | Select-Object -Last 1) -as [string]
            if ($resStr -and $tVer) { $script:LastLanVer = $tVer }
            if ($resStr -like "UPDATED_DAEMON*") { Invoke-HotReloadExit }
        }
    }
    if ($script:NeedImmediateHb -and (-not $script:BgHbJob)) {
        $script:NeedImmediateHb = $false
        $curCfg = Read-JsonSafe $CfgPath
        $curSt  = Get-RuntimeState
        if ($curCfg) { Start-AsyncHeartbeat $curCfg $curSt }
    }
}

while ($true) {
    try {
        [IdleWin32]::KeepSystemAwake()
        Poll-AsyncJobs
        $cfg = Read-JsonSafe $CfgPath
        $st  = Get-RuntimeState
        $nowMs = Get-NowMs
        $cls = [string]$cfg.current_blackboard_class
        $offset = [int]$cfg.clock_offset_minutes
        $leadMin = if ($cfg.trigger_before_minutes) { [double]$cfg.trigger_before_minutes } else { 5.0 }
        $reqIdle = if ($cfg.idle_required_seconds) { [double]$cfg.idle_required_seconds } else { 90.0 }

        $isPausedMode = ([int64]$st.pause_until_ms -gt $nowMs)
        $isBoardAlreadyOpen = (($nowMs - [int64]$st.board_open_ping_ms) -lt 8000)

        $now = (Get-Date).AddMinutes($offset)
        $wp  = Get-WeekParity $now $cfg
        $dow = [int]$now.DayOfWeek; if ($dow -eq 0) { $dow = 7 }
        $daySlots = $cfg.schedules.$cls."$dow"

        if ($daySlots) {
            foreach ($s in $daySlots) {
                if ($s.week -ne "all" -and $s.week -ne $wp) { continue }
                $slotTimeStr = [string]$s.time
                $targetTime  = Get-SlotDateTime $now $slotTimeStr
                $minsToClass = ($targetTime - $now).TotalMinutes
                $slotKey     = "$($now.ToString('yyyyMMdd'))_${cls}_$slotTimeStr"

                $isMorningSlot = ($slotTimeStr -lt "07:30")
                $minBound = 0.5
                $maxBound = if ($isMorningSlot) { [math]::Max($leadMin, 8.0) } else { [math]::Max($leadMin, 6.0) }

                # 若已错过窗口且本节未触发，记一次明确诊断日志并推送心跳，杜绝静默漏弹黑盒
                if ($minsToClass -lt $minBound -and $minsToClass -ge -2.0 -and $st.last_triggered_slot -ne $slotKey -and -not $script:MissedLoggedSlots.ContainsKey($slotKey)) {
                    $script:MissedLoggedSlots[$slotKey] = $true
                    $missDetail = if ($isPausedMode) { "PAUSED($($st.pause_label))" } elseif ($isBoardAlreadyOpen) { "BOARD_OPEN" } else { if ($script:LastDiagSummary) { $script:LastDiagSummary } else { "NO_IDLE_MATCH" } }
                    Write-GuardDiagLog "WINDOW_MISSED" "slot=$slotKey offset=${offset}m reason=$missDetail"
                    Set-LastDiagSummary ("MISS $slotTimeStr $missDetail")
                    $script:NeedImmediateHb = $true
                    continue
                }

                if ($isPausedMode) {
                    if ($minsToClass -le $maxBound -and $minsToClass -ge $minBound) {
                        Write-GuardDiagLog "WINDOW_SKIP" "slot=$slotKey reason=PAUSED until=$($st.pause_label)" "skip_$slotKey" 60
                        Set-LastDiagSummary ("PAUSED $slotTimeStr until $($st.pause_label)")
                    }
                    continue
                }
                if ($isBoardAlreadyOpen) {
                    if ($minsToClass -le $maxBound -and $minsToClass -ge $minBound -and $st.last_triggered_slot -ne $slotKey) {
                        Write-GuardDiagLog "WINDOW_SKIP" "slot=$slotKey reason=BOARD_ALREADY_OPEN" "skip_$slotKey" 30
                    }
                    continue
                }

                if ($st.snooze_slot -eq $slotKey) {
                    if ($nowMs -lt [int64]$st.snooze_until_ms) { continue }
                    $st.snooze_slot = ""
                    # 延后到期后若距上课仍 >= 30 秒（0.5 分钟），立即弹出
                    if ($minsToClass -ge 0.5 -and $minsToClass -le 15.0) {
                        $st.last_triggered_slot = $slotKey
                        $st.last_triggered_ms = $nowMs
                        Write-JsonSafe $StatePath $st
                        $mRound = [math]::Round($minsToClass, 1)
                        Write-GuardDiagLog "TRIGGER_SNOOZE" "slot=$slotKey minsToClass=$mRound offset=${offset}m"
                        Set-LastDiagSummary ("TRIG_SNOOZE $slotTimeStr @-${mRound}m")
                        $script:NeedImmediateHb = $true
                        Open-BoardApp $cls $slotTimeStr $offset
                        break
                    } else {
                        $st.last_triggered_slot = $slotKey
                        $st.last_triggered_ms = $nowMs
                        Write-JsonSafe $StatePath $st
                        Write-GuardDiagLog "SNOOZE_EXPIRED" "slot=$slotKey minsToClass=$([math]::Round($minsToClass,1)) skipped"
                        continue
                    }
                }

                if ($st.last_triggered_slot -eq $slotKey) { continue }

                if ($minsToClass -le $maxBound -and $minsToClass -ge $minBound) {
                    $idleSec = [IdleWin32]::GetIdleSeconds()
                    $fg = Get-ForegroundAppName
                    $shellApps = @("explorer", "SearchHost", "ShellExperienceHost", "StartMenuExperienceHost", "LockApp")
                    $busyApps = @("POWERPNT", "wpp", "wps", "et", "EasiNote", "HiteBoard", "AcroRd32", "FoxitReader", "PotPlayerMini64", "vlc")
                    $isRealFullscreen = ([IdleWin32]::IsForegroundFullscreen()) -and (-not ($fg -in $shellApps))
                    $isTeachingActive = ($fg -in $busyApps) -or $isRealFullscreen

                    # 阶梯防拖堂空闲门槛：课前 6~3 分钟防上节拖堂，临近上课 3 分钟内自动降档，避免课间偶发碰屏凑不满 75s 导致整节漏弹
                    if ($isMorningSlot) {
                        $needIdle = if ($minsToClass -gt 3.0) { 20.0 } else { 10.0 }
                    } elseif ($minsToClass -gt 3.0) {
                        $needIdle = if ($isTeachingActive) { [math]::Min([math]::Max($reqIdle, 45.0), 55.0) } else { [math]::Min($reqIdle, 20.0) }
                    } elseif ($minsToClass -gt 1.8) {
                        $needIdle = if ($isTeachingActive) { 25.0 } else { 12.0 }
                    } else {
                        $needIdle = if ($isTeachingActive) { 12.0 } else { 8.0 }
                    }

                    if ($idleSec -ge $needIdle) {
                        $st.last_triggered_slot = $slotKey
                        $st.last_triggered_ms = $nowMs
                        Write-JsonSafe $StatePath $st
                        $mRound = [math]::Round($minsToClass, 1)
                        $iRound = [math]::Round($idleSec, 0)
                        Write-GuardDiagLog "TRIGGER_OPEN" "slot=$slotKey mins=$mRound idle=${iRound}s/${needIdle}s fg=$fg full=$isRealFullscreen offset=${offset}m"
                        Set-LastDiagSummary ("TRIG $slotTimeStr @-${mRound}m idle=${iRound}s fg=$fg")
                        $script:NeedImmediateHb = $true
                        Open-BoardApp $cls $slotTimeStr $offset
                        break
                    } else {
                        $mRound = [math]::Round($minsToClass, 1)
                        $iRound = [math]::Round($idleSec, 0)
                        Write-GuardDiagLog "WINDOW_SKIP" "slot=$slotKey mins=$mRound idle=${iRound}s/${needIdle}s fg=$fg full=$isRealFullscreen offset=${offset}m" "idle_$slotKey" 20
                        Set-LastDiagSummary ("WAIT $slotTimeStr @-${mRound}m idle=${iRound}/${needIdle}s fg=$fg")
                    }
                }
            }
        }

        if (((Get-Date) - $lastRemoteCtl).TotalSeconds -ge 180) {
            $lastRemoteCtl = Get-Date
            if ($NoCloud) {
                $diskCtl = Read-JsonSafe (Join-Path $ScriptDir "board_control.json")
                if ($diskCtl) {
                    Apply-RemoteControlCandidates $cfg $st @([PSCustomObject]@{ source = "disk"; obj = $diskCtl }) | Out-Null
                }
            } else {
                Start-AsyncRemoteControlFetch
            }
        }

        if (((Get-Date) - $lastCloudSync).TotalSeconds -ge 180) {
            $lastCloudSync = Get-Date
            Start-AsyncCloudSync ""
        }

        if (((Get-Date) - $lastHbSent).TotalSeconds -ge 900) {
            $lastHbSent = Get-Date
            $curHm = (Get-Date).AddMinutes($offset).ToString("HH:mm")
            if ($curHm -ge "06:15" -and $curHm -le "22:10") {
                $stAfter = Get-RuntimeState
                Start-AsyncHeartbeat $cfg $stAfter
            }
        }
    } catch {
        Write-GuardDiagLog "LOOP_ERR" $_.Exception.Message "loop_err" 60
    }

    for ($i = 0; $i -lt 8; $i++) {
        Handle-LocalApiPending
        Step-KioskTopMostGuard
        Poll-AsyncJobs
        if ($UdpListener -and $UdpListener.Available -gt 0) {
            try {
                $remoteEp = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Any, 0)
                $pkt = $UdpListener.Receive([ref]$remoteEp)
                $msg = [System.Text.Encoding]::UTF8.GetString($pkt)
                if ($msg -match '^GEO_SYNC\|([^|]*)\|([^|]*)\|(\d+)$') {
                    $lanUrl = $Matches[1]
                    $targetVer = $Matches[2]
                    $ackPort = [int]$Matches[3]
                    if ($targetVer -and $targetVer -eq $script:LastLanVer) {
                        $ackMsg = "GEO_ACK|${cls}班|$env:COMPUTERNAME|UP_TO_DATE|$targetVer"
                        $ackBytes = [System.Text.Encoding]::UTF8.GetBytes($ackMsg)
                        $UdpListener.Send($ackBytes, $ackBytes.Length, $remoteEp.Address.ToString(), $ackPort) | Out-Null
                    } else {
                        Start-AsyncCloudSync $lanUrl $remoteEp.Address.ToString() $ackPort "${cls}班" $targetVer
                    }
                }
            } catch {}
        }
        Start-Sleep -Milliseconds 250
    }
}
