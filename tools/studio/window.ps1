# Starts Roblox Studio and places its window, without taking focus from whatever the owner is doing.
#
#   window.ps1 launch -Place <file.rbxl>   starts Studio on a place, with its window parked off every screen
#   window.ps1 launch -Place <file> -Show  starts Studio the ordinary way, on screen, for the owner to use
#   window.ps1 park                        moves the window off every screen (it keeps drawing there)
#   window.ps1 show                        puts the window on the main screen, for the owner to use
#   window.ps1 rescue                      maximises the window on the main screen, if it does not fit on a screen
#   window.ps1 status                      prints where the window is
#
# The window is parked, not minimised, because a minimised Studio draws nothing and its captures come back blank.
#
# Studio shows a start-up picture and then its real window wherever it likes, which is on the owner's screen. So a
# launch listens for Studio's windows being made, shown or moved, and puts each one off screen the moment Windows
# reports it, before the owner can see more than a flicker of it.
#
# A window only moves when the program that owns it gets round to it, and a Studio that is loading on a busy PC can
# take a long time. Three rules keep that off the owner's screen:
#   - Studio is not started while the owner has a full-screen game, app or presentation up (exit code 4). That is
#     when a stray window does the most harm, and when the PC is busiest. DEEPBELT_STUDIO_ANYTIME=1 turns this off.
#   - Every request to move a window is posted, never waited for, so this script cannot get stuck behind Studio.
#   - A launch that ends with the window still on a screen fails (exit code 3), and the caller kills that Studio.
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

	public static bool IsParked(IntPtr window, int x) {
		Rect rect;
		GetWindowRect(window, out rect);
		return !IsIconic(window) && rect.Left == x;
	}

	// ---- Parking Studio's windows the moment they appear ----

	delegate void WinEventProc(IntPtr hook, uint what, IntPtr window, int idObject, int idChild, uint thread, uint time);
	[StructLayout(LayoutKind.Sequential)] struct Message {
		public IntPtr Window; public uint Id; public IntPtr W, L; public uint Time; public Point At;
	}
	[DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint first, uint last, IntPtr module, WinEventProc proc, uint process, uint thread, uint flags);
	[DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr hook);
	[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
	[DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr window, uint which);
	[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
	[DllImport("user32.dll")] static extern bool PeekMessage(out Message message, IntPtr window, uint first, uint last, uint remove);
	[DllImport("user32.dll")] static extern bool TranslateMessage(ref Message message);
	[DllImport("user32.dll")] static extern IntPtr DispatchMessage(ref Message message);
	[DllImport("user32.dll")] static extern uint MsgWaitForMultipleObjects(uint count, IntPtr handles, bool all, uint ms, uint wake);
	[DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr window, int how);
	[DllImport("shell32.dll")] static extern int SHQueryUserNotificationState(out int state);

	// What the owner has up that a window must not land on, or nothing. Windows keeps this for programs that want to
	// show a notice: 2 is a full-screen app, 3 a full-screen game, 4 a presentation.
	public static string OwnerBusyWith() {
		int state;
		if (SHQueryUserNotificationState(out state) != 0) return "";
		return state == 2 ? "a full-screen app" : state == 3 ? "a full-screen game" : state == 4 ? "a presentation" : "";
	}

	// Asks for a window to be put at a place and size without waiting for its owner to do it.
	static void MoveLater(IntPtr window, int x, int y, int w, int h) {
		if (IsIconic(window) || IsZoomed(window)) ShowWindowAsync(window, ShowNoActivate);
		// SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS.
		SetWindowPos(window, IntPtr.Zero, x, y, w, h, 0x4014);
	}

	const string StudioName = "RobloxStudioBeta";
	// EVENT_OBJECT_CREATE to EVENT_OBJECT_SHOW, and EVENT_OBJECT_LOCATIONCHANGE.
	const uint Created = 0x8000, Shown = 0x8002, Moved = 0x800B;
	// WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS.
	const uint Listen = 0x0002;
	// SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS: posted, so a busy Studio can't hold this up.
	const uint MoveOnly = 0x4015;

	static WinEventProc listener;
	static readonly List<IntPtr> hooks = new List<IntPtr>();
	static readonly HashSet<uint> studios = new HashSet<uint>();
	static readonly HashSet<uint> others = new HashSet<uint>();
	static int parkX;

	// How many times a window was sent off screen, and the longest a shown one had been on screen by then, in ms.
	// Studio still has to act on the request, so a busy Studio shows its window for longer than this says.
	public static int Parkings;
	public static int LongestSeenMs;

	static bool IsStudio(uint process) {
		if (studios.Contains(process)) return true;
		if (others.Contains(process)) return false;
		bool yes = false;
		try {
			using (Process found = Process.GetProcessById((int)process)) { yes = found.ProcessName == StudioName; }
		} catch (Exception) { }
		if (yes) {
			studios.Add(process);
			// A window that moves reports it for every pixel, and so does the mouse pointer, so only Studio is listened to.
			hooks.Add(SetWinEventHook(Moved, Moved, IntPtr.Zero, listener, process, 0, Listen));
		} else {
			others.Add(process);
		}
		return yes;
	}

	static void OnWindowEvent(IntPtr hook, uint what, IntPtr window, int idObject, int idChild, uint thread, uint time) {
		// Only whole windows: not the things inside them, and not the mouse pointer or the text cursor.
		if (idObject != 0 || idChild != 0 || window == IntPtr.Zero) return;
		uint process;
		if (GetWindowThreadProcessId(window, out process) == 0 || !IsStudio(process)) return;
		if (GetAncestor(window, 2) != window) return;
		Rect rect;
		if (!GetWindowRect(window, out rect)) return;
		// The whole desktop, over every screen. A window that touches none of it can't be seen: a parked one, a
		// minimised one, and the menus and tips a parked window opens.
		int left = GetSystemMetrics(76), top = GetSystemMetrics(77);
		int right = left + GetSystemMetrics(78), bottom = top + GetSystemMetrics(79);
		if (rect.Right <= left || rect.Left >= right || rect.Bottom <= top || rect.Top >= bottom) return;
		bool visible = IsWindowVisible(window);
		SetWindowPos(window, IntPtr.Zero, parkX, 0, 0, 0, MoveOnly);
		Parkings++;
		if (visible) {
			int seen = unchecked(Environment.TickCount - (int)time);
			if (seen > LongestSeenMs) LongestSeenMs = seen;
		}
	}

	// Starts listening for Studio's windows, on the thread that calls this. That thread has to call Settle afterwards:
	// the reports only arrive while it is there.
	public static void StartListening(int x) {
		parkX = x;
		listener = OnWindowEvent;
		hooks.Add(SetWinEventHook(Created, Shown, IntPtr.Zero, listener, 0, 0, Listen));
	}

	public static void StopListening() {
		foreach (IntPtr hook in hooks) UnhookWinEvent(hook);
		hooks.Clear();
	}

	static IntPtr MainWindow() {
		IntPtr window = IntPtr.Zero;
		foreach (Process studio in Process.GetProcessesByName(StudioName)) {
			try {
				if (window == IntPtr.Zero && studio.MainWindowHandle != IntPtr.Zero) window = studio.MainWindowHandle;
			} catch (Exception) { }
			studio.Dispose();
		}
		return window;
	}

	// Waits until Studio's window has stayed parked for a while, and returns it. Zero if none came in time.
	public static IntPtr Settle(int x, int w, int h, int timeoutSeconds, int settledSeconds) {
		DateTime until = DateTime.UtcNow.AddSeconds(timeoutSeconds);
		DateTime nextLook = DateTime.UtcNow;
		DateTime parkedSince = DateTime.MaxValue;
		HashSet<IntPtr> sized = new HashSet<IntPtr>();
		IntPtr window = IntPtr.Zero;
		while (DateTime.UtcNow < until) {
			// QS_ALLINPUT: wakes for a report at once, and every 15 ms in any case.
			MsgWaitForMultipleObjects(0, IntPtr.Zero, false, 15, 0x04FF);
			Message message;
			while (PeekMessage(out message, IntPtr.Zero, 0, 0, 1)) {
				TranslateMessage(ref message);
				DispatchMessage(ref message);
			}
			if (DateTime.UtcNow < nextLook) continue;
			nextLook = DateTime.UtcNow.AddMilliseconds(400);
			window = MainWindow();
			if (window == IntPtr.Zero) { parkedSince = DateTime.MaxValue; continue; }
			// Each window is given its size once, wherever it is. Studio swaps its start-up window for the real one,
			// and re-places itself as it loads: wait until it stays put.
			if (sized.Add(window) || !IsParked(window, x)) {
				parkedSince = DateTime.MaxValue;
				MoveLater(window, x, 0, w, h);
			} else {
				if (parkedSince == DateTime.MaxValue) parkedSince = DateTime.UtcNow;
				if ((DateTime.UtcNow - parkedSince).TotalSeconds >= settledSeconds) break;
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
	$start = New-Object System.Diagnostics.ProcessStartInfo
	$start.FileName = $exe.FullName
	$start.Arguments = '"' + (Resolve-Path $Place).Path + '"'
	$start.UseShellExecute = $true
	# Minimised and not activated, so it never comes up over the owner's work. It is parked as soon as it has a window.
	# For the owner it starts the ordinary way and is left where Studio puts it.
	if (-not $Show) { $start.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Minimized }
	if ($Show) {
		[System.Diagnostics.Process]::Start($start) | Out-Null
		$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
		while ((Get-Date) -lt $deadline -and (Get-StudioWindow) -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 400 }
		$window = Get-StudioWindow
		$parked = ''
	} else {
		$busyWith = [StudioWindow]::OwnerBusyWith()
		if ($busyWith -and -not $env:DEEPBELT_STUDIO_ANYTIME) {
			"Studio was not started: the owner has $busyWith on screen. Try again when it has closed."
			exit 4
		}
		# This script does next to nothing while it waits, but it has to be let in the moment a window appears, even on
		# a PC whose processors are all busy. So it runs ahead of ordinary programs for as long as the launch takes.
		try { [System.Diagnostics.Process]::GetCurrentProcess().PriorityClass = 'High' } catch {}
		# Listening starts before Studio does, so that not even its first window is missed.
		[StudioWindow]::StartListening($parkedX)
		try {
			[System.Diagnostics.Process]::Start($start) | Out-Null
			$window = [StudioWindow]::Settle($parkedX, $Width, $Height, $TimeoutSeconds, 8)
		} finally {
			[StudioWindow]::StopListening()
		}
		$parked = " parkings=$([StudioWindow]::Parkings) longestSeenMs=$([StudioWindow]::LongestSeenMs)"
	}
	if ($window -eq [IntPtr]::Zero) { "Studio did not show a window within $TimeoutSeconds s."; exit 3 }
	if (-not $Show -and -not [StudioWindow]::IsParked($window, $parkedX)) {
		"Studio's window would not leave the screen within $TimeoutSeconds s: $([StudioWindow]::Describe($window))"
		exit 3
	}
	"launched $([StudioWindow]::Describe($window)) focusKept=$($front -eq [StudioWindow]::GetForegroundWindow())$parked"
	exit 0
}

$window = Get-StudioWindow
if ($window -eq [IntPtr]::Zero) { 'no Roblox Studio window'; exit 1 }
if ($Action -eq 'park') { [StudioWindow]::Move($window, $parkedX, 0, $Width, $Height) }
if ($Action -eq 'show') { [StudioWindow]::Move($window, 40, 40, $Width - 200, $Height - 200) }
if ($Action -eq 'rescue' -and -not [StudioWindow]::Fits($window)) { [StudioWindow]::Maximise($window, 1280, 720) }
Start-Sleep -Milliseconds 300
"$([StudioWindow]::Describe($window)) focusKept=$($front -eq [StudioWindow]::GetForegroundWindow())"
