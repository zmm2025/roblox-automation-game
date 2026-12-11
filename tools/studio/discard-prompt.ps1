# Answers "Don't Save" in Studio's "Save changes to <place>?" prompt, which closing a place can show.
#
# The prompt is drawn by the engine, so it has no buttons that UI Automation can see, and Studio's input tools don't
# reach it. This posts a click to the window instead, which leaves the real mouse alone. Exits 0 once it has clicked.
param(
	[Parameter(Mandatory)] [string] $PlaceName,
	[int] $TimeoutSeconds = 45
)

Add-Type @'
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class SavePrompt {
	delegate bool EnumProc(IntPtr window, IntPtr param);
	[StructLayout(LayoutKind.Sequential)] struct Rect { public int Left, Top, Right, Bottom; }
	[DllImport("user32.dll")] static extern bool EnumWindows(EnumProc callback, IntPtr param);
	[DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr window, uint command);
	[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
	[DllImport("user32.dll")] static extern bool GetClientRect(IntPtr window, out Rect rect);
	[DllImport("user32.dll")] static extern bool SetProcessDPIAware();
	[DllImport("user32.dll")] static extern bool PostMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);
	[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr window, StringBuilder text, int max);

	const uint Owner = 4, Child = 5, MouseMove = 0x200, ButtonDown = 0x201, ButtonUp = 0x202;

	static string Title(IntPtr window) {
		var text = new StringBuilder(512);
		GetWindowText(window, text, text.Capacity);
		return text.ToString();
	}

	static IntPtr Find(string owner) {
		IntPtr found = IntPtr.Zero;
		EnumWindows((window, _) => {
			Rect rect;
			if (!IsWindowVisible(window) || Title(window) != "RobloxStudio") return true;
			// Studio's title shows the full path of a place opened from a file.
			string title = Title(GetWindow(window, Owner));
			if (title != owner && !title.EndsWith("\\" + owner)) return true;
			// At 100% scale the prompt is 438 x 128. Studio has other dialogs, but not in this shape.
			if (!GetClientRect(window, out rect) || rect.Bottom == 0) return true;
			double shape = (double)rect.Right / rect.Bottom;
			if (shape < 2.8 || shape > 4.5) return true;
			found = window;
			return false;
		}, IntPtr.Zero);
		return found;
	}

	public static void UseRealPixels() { SetProcessDPIAware(); }

	public static bool Click(string owner) {
		IntPtr window = Find(owner);
		if (window == IntPtr.Zero) return false;
		Rect rect;
		GetClientRect(window, out rect);
		double scale = rect.Bottom / 128.0;
		// The buttons hang off the bottom right corner: Save, Don't Save, Cancel.
		int x = rect.Right - (int)(145 * scale), y = rect.Bottom - (int)(30 * scale);
		IntPtr at = (IntPtr)((y << 16) | x);
		IntPtr target = GetWindow(window, Child);
		if (target == IntPtr.Zero) target = window;
		PostMessage(target, MouseMove, IntPtr.Zero, at);
		System.Threading.Thread.Sleep(200);
		PostMessage(target, ButtonDown, (IntPtr)1, at);
		System.Threading.Thread.Sleep(150);
		PostMessage(target, ButtonUp, IntPtr.Zero, at);
		return true;
	}
}
'@

[SavePrompt]::UseRealPixels()
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ((Get-Date) -lt $deadline) {
	Start-Sleep -Milliseconds 400
	if ([SavePrompt]::Click("$PlaceName - Roblox Studio")) {
		exit 0
	}
}
exit 1
