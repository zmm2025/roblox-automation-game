# Starts Roblox Studio where the owner cannot see it, and places its window.
#
#   window.ps1 launch -Place <file.rbxl>   starts Studio on a place, on a desktop of its own that is never shown
#   window.ps1 launch -Place <file> -Show  starts Studio the ordinary way, on screen, for the owner to use
#   window.ps1 park                        gives a hidden Studio's window its size again; moves an on-screen one off
#                                          every screen (it keeps drawing there)
#   window.ps1 show                        puts a parked window on the main screen, for the owner to use
#   window.ps1 rescue                      maximises the window on the main screen, if it does not fit on a screen
#   window.ps1 status                      prints where the window is, and what else a hidden Studio has open
#
# Windows can hold several desktops and shows one. A program started on another one runs, draws and answers as usual,
# but nothing it opens can reach the screen or take the keyboard: not its start-up picture, not its window, not a
# dialog. That is where tests run Studio. Moving Studio's windows off screen as they appeared was tried first and was
# not enough: a Studio that is loading does not act on a move for seconds, so its start-up picture stayed in view.
#
# A window on that desktop can't be brought to the screen. The owner gets Studio on screen by starting it with -Show.
#
# A hidden Studio's window is not minimised, because a minimised Studio draws nothing and its captures come back blank.
param(
	[Parameter(Mandatory, Position = 0)] [ValidateSet('launch', 'park', 'show', 'rescue', 'status')] [string] $Action,
	[string] $Place,
	[switch] $Show,
	[int] $Width = 1920,
	[int] $Height = 1200,
	[int] $TimeoutSeconds = 90
)

Add-Type @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public static class StudioWindow {
	[StructLayout(LayoutKind.Sequential)] public struct Point { public int X, Y; }
	[StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
	[StructLayout(LayoutKind.Sequential)] public struct Placement {
		public int Length, Flags, ShowCmd; public Point Min, Max; public Rect Normal;
	}
	[DllImport("user32.dll")] static extern bool GetWindowPlacement(IntPtr window, ref Placement placement);
	[DllImport("user32.dll")] static extern bool SetWindowPlacement(IntPtr window, ref Placement placement);
	[DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int w, int h, uint flags);
	[DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr window, out Rect rect);
	[DllImport("user32.dll")] static extern bool IsIconic(IntPtr window);
	[DllImport("user32.dll")] static extern int GetSystemMetrics(int index);
	[StructLayout(LayoutKind.Sequential)] public struct ScreenInfo { public int Size; public Rect Screen, Work; public uint Flags; }
	[DllImport("user32.dll")] static extern IntPtr MonitorFromRect(ref Rect rect, uint flags);
	[DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr screen, ref ScreenInfo info);
	[DllImport("user32.dll")] static extern bool IsZoomed(IntPtr window);
	[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
	[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();

	// SW_SHOWNOACTIVATE, and SWP_NOZORDER | SWP_NOACTIVATE.
	const int ShowNoActivate = 4;
	const uint NoZOrderNoActivate = 0x14;

	// The left edge of the leftmost screen.
	public static int ScreensLeft() { return GetSystemMetrics(76); }

	public static void Move(IntPtr window, int x, int y, int w, int h) {
		Placement placement = new Placement();
		placement.Length = Marshal.SizeOf(typeof(Placement));
		GetWindowPlacement(window, ref placement);
		placement.Flags = 0;
		placement.ShowCmd = ShowNoActivate;
		placement.Normal.Left = x; placement.Normal.Top = y;
		placement.Normal.Right = x + w; placement.Normal.Bottom = y + h;
		SetWindowPlacement(window, ref placement);
		// Windows pulls a restored window back onto a screen, so it is put where it belongs again at once.
		SetWindowPos(window, IntPtr.Zero, x, y, w, h, NoZOrderNoActivate);
	}

	public static string Describe(IntPtr window) {
		Rect rect;
		GetWindowRect(window, out rect);
		return "minimised=" + IsIconic(window) + " at=" + rect.Left + "," + rect.Top
			+ " size=" + (rect.Right - rect.Left) + "x" + (rect.Bottom - rect.Top);
	}

	// True if the window is maximised, or the place it sits (or goes back to when it is restored) is wholly on one
	// screen. Studio remembers its last place and size, which can be off every screen or bigger than one.
	public static bool Fits(IntPtr window) {
		if (IsZoomed(window)) return true;
		Placement placement = new Placement();
		placement.Length = Marshal.SizeOf(typeof(Placement));
		GetWindowPlacement(window, ref placement);
		Rect rect = placement.Normal;
		// MONITOR_DEFAULTTONULL: no screen is returned for a rectangle that touches none.
		IntPtr screen = MonitorFromRect(ref rect, 0);
		if (screen == IntPtr.Zero) return false;
		ScreenInfo info = new ScreenInfo();
		info.Size = Marshal.SizeOf(typeof(ScreenInfo));
		GetMonitorInfo(screen, ref info);
		// A window's invisible resize border may hang a few pixels over the edge.
		const int Slack = 16;
		return rect.Left >= info.Work.Left - Slack && rect.Top >= info.Work.Top - Slack
			&& rect.Right <= info.Work.Right + Slack && rect.Bottom <= info.Work.Bottom + Slack;
	}

	// Maximises the window on the main screen. For the owner, who asked for the window.
	public static void Maximise(IntPtr window, int w, int h) {
		Placement placement = new Placement();
		placement.Length = Marshal.SizeOf(typeof(Placement));
		GetWindowPlacement(window, ref placement);
		placement.Flags = 0;
		placement.ShowCmd = 3; // SW_SHOWMAXIMIZED
		placement.Normal.Left = 40; placement.Normal.Top = 40;
		placement.Normal.Right = 40 + w; placement.Normal.Bottom = 40 + h;
		SetWindowPlacement(window, ref placement);
	}

	// ---- The desktop of its own that tests run Studio on ----

	delegate bool EachWindow(IntPtr window, IntPtr unused);
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct StartInfo {
		public int Size; public string Reserved, Desktop, Title;
		public int X, Y, W, H, Columns, Rows, Fill, Flags;
		public short ShowWindow, Reserved2Size; public IntPtr Reserved2, Input, Output, Error;
	}
	[StructLayout(LayoutKind.Sequential)] struct Started { public IntPtr Process, Thread; public int ProcessId, ThreadId; }
	[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
	static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr security);
	[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
	static extern IntPtr OpenDesktop(string name, int flags, bool inherit, uint access);
	[DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desktop, EachWindow each, IntPtr unused);
	[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
	static extern bool CreateProcess(string program, StringBuilder command, IntPtr processSecurity, IntPtr threadSecurity,
		bool inherit, uint flags, IntPtr environment, string folder, ref StartInfo info, out Started started);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
	[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
	[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
	[DllImport("user32.dll")] static extern int GetWindowLong(IntPtr window, int index);
	[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr window, StringBuilder text, int size);
	[DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr window, int how);

	const string StudioName = "RobloxStudioBeta";
	const string DesktopName = "DeepbeltStudio";
	// GENERIC_ALL.
	const uint Everything = 0x10000000;

	// Held open until this script ends: Windows only lets a program ask about, or move, the windows of a desktop it
	// has open.
	static IntPtr desktop = IntPtr.Zero;

	// Starts Studio on the hidden desktop, making that desktop if it is not there. Returns what went wrong, or nothing.
	// The desktop lasts as long as a program runs on it, so it goes when Studio does.
	public static string StartHidden(string program, string place) {
		desktop = CreateDesktop(DesktopName, IntPtr.Zero, IntPtr.Zero, 0, Everything, IntPtr.Zero);
		if (desktop == IntPtr.Zero) return "Windows would not make a hidden desktop (error " + Marshal.GetLastWin32Error() + ").";
		StartInfo info = new StartInfo();
		info.Size = Marshal.SizeOf(typeof(StartInfo));
		info.Desktop = "WinSta0\\" + DesktopName;
		Started started;
		StringBuilder command = new StringBuilder("\"" + program + "\" \"" + place + "\"");
		// Studio runs from its own folder, so it holds no folder of the repo open.
		string folder = System.IO.Path.GetDirectoryName(program);
		if (!CreateProcess(null, command, IntPtr.Zero, IntPtr.Zero, false, 0, IntPtr.Zero, folder, ref info, out started)) {
			return "Windows would not start Studio (error " + Marshal.GetLastWin32Error() + ").";
		}
		CloseHandle(started.Thread);
		CloseHandle(started.Process);
		return "";
	}

	static readonly Dictionary<uint, bool> known = new Dictionary<uint, bool>();
	static bool IsStudio(uint process) {
		bool yes;
		if (known.TryGetValue(process, out yes)) return yes;
		try {
			using (Process found = Process.GetProcessById((int)process)) { yes = found.ProcessName == StudioName; }
		} catch (Exception) { yes = false; }
		known[process] = yes;
		return yes;
	}

	static string Title(IntPtr window) {
		StringBuilder text = new StringBuilder(260);
		GetWindowText(window, text, 260);
		return text.ToString();
	}

	// Studio's window on the hidden desktop, or zero if no Studio is hidden. `others` gets the titles of everything
	// else that is open there, such as a dialog that is waiting for an answer nobody can give.
	public static IntPtr HiddenWindow(List<string> others) {
		if (desktop == IntPtr.Zero) desktop = OpenDesktop(DesktopName, 0, false, Everything);
		if (desktop == IntPtr.Zero) return IntPtr.Zero;
		IntPtr best = IntPtr.Zero;
		long bestArea = -1;
		List<KeyValuePair<IntPtr, string>> titled = new List<KeyValuePair<IntPtr, string>>();
		EnumDesktopWindows(desktop, delegate(IntPtr window, IntPtr unused) {
			uint process;
			if (!IsWindowVisible(window) || GetWindowThreadProcessId(window, out process) == 0 || !IsStudio(process)) return true;
			string title = Title(window);
			if (title.Length > 0) titled.Add(new KeyValuePair<IntPtr, string>(window, title));
			// WS_THICKFRAME: a window with a border to drag, which Studio's start-up picture and its tips don't have.
			// Studio's own window is the biggest of those, and its title ends with its name.
			if ((GetWindowLong(window, -16) & 0x00040000) == 0 || !title.EndsWith("Roblox Studio")) return true;
			Rect rect;
			GetWindowRect(window, out rect);
			long area = (long)(rect.Right - rect.Left) * (rect.Bottom - rect.Top);
			if (area > bestArea) { bestArea = area; best = window; }
			return true;
		}, IntPtr.Zero);
		if (others != null) {
			foreach (KeyValuePair<IntPtr, string> one in titled) if (one.Key != best) others.Add(one.Value);
		}
		return best;
	}

	public static bool IsAt(IntPtr window, int x, int y, int w, int h) {
		Rect rect;
		GetWindowRect(window, out rect);
		return !IsIconic(window) && rect.Left == x && rect.Top == y && rect.Right - rect.Left == w && rect.Bottom - rect.Top == h;
	}

	// Asks for a window to be put at a place and size without waiting for its owner to do it, so a Studio that is busy
	// or has stopped can't hold this script up.
	public static void MoveLater(IntPtr window, int x, int y, int w, int h) {
		if (IsIconic(window) || IsZoomed(window)) ShowWindowAsync(window, ShowNoActivate);
		// SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS.
		SetWindowPos(window, IntPtr.Zero, x, y, w, h, 0x4014);
	}

	// Waits until the hidden Studio's window has kept its size for a while, and returns it. Zero if none came in time.
	// Studio swaps its start-up window for the real one and sizes itself again as it loads, so each window is sized
	// when it is first seen and whenever it has changed.
	public static IntPtr Settle(int w, int h, int timeoutSeconds, int settledSeconds) {
		DateTime until = DateTime.UtcNow.AddSeconds(timeoutSeconds);
		DateTime sizedSince = DateTime.MaxValue;
		HashSet<IntPtr> seen = new HashSet<IntPtr>();
		IntPtr window = IntPtr.Zero;
		while (DateTime.UtcNow < until) {
			System.Threading.Thread.Sleep(300);
			window = HiddenWindow(null);
			if (window == IntPtr.Zero) { sizedSince = DateTime.MaxValue; continue; }
			if (seen.Add(window) || !IsAt(window, 0, 0, w, h)) {
				sizedSince = DateTime.MaxValue;
				MoveLater(window, 0, 0, w, h);
			} else {
				if (sizedSince == DateTime.MaxValue) sizedSince = DateTime.UtcNow;
				if ((DateTime.UtcNow - sizedSince).TotalSeconds >= settledSeconds) break;
			}
		}
		return window;
	}
}
'@
[StudioWindow]::SetProcessDPIAware() | Out-Null

function Get-StudioWindow {
	$studio = Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue |
		Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
	if ($studio) { $studio.MainWindowHandle } else { [IntPtr]::Zero }
}

$parkedX = [StudioWindow]::ScreensLeft() - $Width - 400
$front = [StudioWindow]::GetForegroundWindow()

if ($Action -eq 'launch') {
	if (-not $Place -or -not (Test-Path $Place)) { Write-Error "launch needs -Place <file.rbxl>"; exit 2 }
	$exe = Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions\*\RobloxStudioBeta.exe" -ErrorAction SilentlyContinue |
		Sort-Object LastWriteTime -Descending | Select-Object -First 1
	if (-not $exe) { Write-Error 'Roblox Studio is not installed for this user.'; exit 1 }
	$placePath = (Resolve-Path $Place).Path
	if ($Show) {
		# For the owner it starts the ordinary way and is left where Studio puts it.
		$start = New-Object System.Diagnostics.ProcessStartInfo
		$start.FileName = $exe.FullName
		$start.Arguments = '"' + $placePath + '"'
		$start.UseShellExecute = $true
		[System.Diagnostics.Process]::Start($start) | Out-Null
		$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
		while ((Get-Date) -lt $deadline -and (Get-StudioWindow) -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 400 }
		$window = Get-StudioWindow
		if ($window -eq [IntPtr]::Zero) { "Studio did not show a window within $TimeoutSeconds s."; exit 3 }
		"launched $([StudioWindow]::Describe($window)) focusKept=$($front -eq [StudioWindow]::GetForegroundWindow())"
		exit 0
	}
	$wrong = [StudioWindow]::StartHidden($exe.FullName, $placePath)
	if ($wrong) { $wrong; exit 3 }
	$window = [StudioWindow]::Settle($Width, $Height, $TimeoutSeconds, 5)
	if ($window -eq [IntPtr]::Zero) { "Studio did not open a window within $TimeoutSeconds s."; exit 3 }
	if (-not [StudioWindow]::IsAt($window, 0, 0, $Width, $Height)) {
		"Studio's window would not take its size within $TimeoutSeconds s: $([StudioWindow]::Describe($window))"
		exit 3
	}
	"launched hidden=True $([StudioWindow]::Describe($window)) focusKept=$($front -eq [StudioWindow]::GetForegroundWindow())"
	exit 0
}

$others = New-Object 'System.Collections.Generic.List[string]'
$hidden = [StudioWindow]::HiddenWindow($others)
if ($hidden -ne [IntPtr]::Zero) {
	if ($Action -eq 'show' -or $Action -eq 'rescue') {
		"Studio is running hidden, on a desktop of its own, and can't be moved to the screen. Start it on screen with: node scripts/dev-open.mjs --show"
		exit 1
	}
	if ($Action -eq 'park' -and -not [StudioWindow]::IsAt($hidden, 0, 0, $Width, $Height)) {
		[StudioWindow]::MoveLater($hidden, 0, 0, $Width, $Height)
		Start-Sleep -Milliseconds 300
	}
	$also = if ($others.Count -gt 0) { " alsoOpen=" + (($others | ForEach-Object { "'$_'" }) -join ', ') } else { '' }
	"hidden=True $([StudioWindow]::Describe($hidden)) focusKept=$($front -eq [StudioWindow]::GetForegroundWindow())$also"
	exit 0
}

$window = Get-StudioWindow
if ($window -eq [IntPtr]::Zero) { 'no Roblox Studio window'; exit 1 }
if ($Action -eq 'park') { [StudioWindow]::Move($window, $parkedX, 0, $Width, $Height) }
if ($Action -eq 'show') { [StudioWindow]::Move($window, 40, 40, $Width - 200, $Height - 200) }
if ($Action -eq 'rescue' -and -not [StudioWindow]::Fits($window)) { [StudioWindow]::Maximise($window, 1280, 720) }
Start-Sleep -Milliseconds 300
"hidden=False $([StudioWindow]::Describe($window)) focusKept=$($front -eq [StudioWindow]::GetForegroundWindow())"
