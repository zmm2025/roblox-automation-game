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
	[System.Diagnostics.Process]::Start($start) | Out-Null

	$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
	while ($Show -and (Get-Date) -lt $deadline -and (Get-StudioWindow) -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 400 }
	if ($Show) { $deadline = Get-Date }
	$parkedSince = $null
	while ((Get-Date) -lt $deadline) {
		Start-Sleep -Milliseconds 400
		$window = Get-StudioWindow
		if ($window -eq [IntPtr]::Zero) { $parkedSince = $null; continue }
		if ([StudioWindow]::IsParked($window, $parkedX)) {
			# Studio swaps its start-up window for the real one, and re-places itself as it loads: wait until it stays put.
			if (-not $parkedSince) { $parkedSince = Get-Date }
			if (((Get-Date) - $parkedSince).TotalSeconds -ge 8) { break }
		} else {
			$parkedSince = $null
			[StudioWindow]::Move($window, $parkedX, 0, $Width, $Height)
		}
	}
	$window = Get-StudioWindow
	if ($window -eq [IntPtr]::Zero) { Write-Error "Studio did not show a window within $TimeoutSeconds s."; exit 1 }
	"launched $([StudioWindow]::Describe($window)) focusKept=$($front -eq [StudioWindow]::GetForegroundWindow())"
	exit 0
}

$window = Get-StudioWindow
if ($window -eq [IntPtr]::Zero) { 'no Roblox Studio window'; exit 1 }
if ($Action -eq 'park') { [StudioWindow]::Move($window, $parkedX, 0, $Width, $Height) }
if ($Action -eq 'show') { [StudioWindow]::Move($window, 40, 40, $Width - 200, $Height - 200) }
if ($Action -eq 'rescue' -and -not [StudioWindow]::Fits($window)) { [StudioWindow]::Maximise($window, 1280, 720) }
Start-Sleep -Milliseconds 300
"$([StudioWindow]::Describe($window)) focusKept=$($front -eq [StudioWindow]::GetForegroundWindow())"
