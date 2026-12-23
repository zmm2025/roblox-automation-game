# Watches a multiplayer test, which starts more Studios, so that nobody at this PC sees or hears it. cli.mjs
# test-multiplayer runs this around every test, and starts the test only once this says "ready".
#
#   guard.ps1 -Studios <process id>[,<process id>...] -Parent <process id> -Until <file>
#
# The Studios named are the hidden ones to begin with. They and everything they start, down to the last child, are the
# test's. About 40 times a second this looks at two things, and at the first fault it stops every one of them:
#
#   - Windows: one of the test's has a window on the owner's desktop.
#   - Sound: one of the test's is not muted in the volume mixer, on any output. It is muted on the spot as well, so the
#     next Studio starts muted (Windows remembers it from the last one that ended). The place makes no sound in any
#     case (see silence.luau). The mixer's peak meter, which reads what a program plays before the mute, shows that.
#
# A Studio that is not the test's is the owner's. It is never touched, and the test's are stopped to make way for it.
#
# Prints a line for each Studio that starts or ends, for a fault, and at the end one that sums up. It ends when the
# file is there. If one with ".stop" after its name is there too, or -Parent, the command that started this, has died, it
# stops the Studios the test added.
# Exit codes: 0 nothing was seen or heard, 4 the owner opened Studio, 5 a window or a sound.
param(
	[Parameter(Mandatory)] [string] $Studios,
	[Parameter(Mandatory)] [int] $Parent,
	[Parameter(Mandatory)] [string] $Until
)

$ErrorActionPreference = 'Stop'
Add-Type @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class StudioGuard {
	// ---- Processes ----

	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Entry {
		public int Size, Usage, Id; public IntPtr Heap; public int Module, Threads, Parent, Priority, Flags;
		[MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string File;
	}
	[DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateToolhelp32Snapshot(uint what, uint process);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr snapshot, ref Entry entry);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr snapshot, ref Entry entry);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);

	const string StudioFile = "RobloxStudioBeta.exe";
	const int LookMs = 20;
	const int ListMs = 100;

	static int[] first;
	// The test's processes that are running, and all that are running, by the last list.
	static readonly HashSet<int> ours = new HashSet<int>();
	static readonly HashSet<int> all = new HashSet<int>();
	static readonly HashSet<int> studios = new HashSet<int>();
	static DateTime listedAt = DateTime.MinValue;

	// Lists what is running. Returns false if there is a Studio that is not the test's.
	static bool List() {
		IntPtr snapshot = CreateToolhelp32Snapshot(2, 0);
		if (snapshot == new IntPtr(-1)) throw new Exception("Windows would not list the programs running.");
		List<Entry> entries = new List<Entry>();
		try {
			Entry entry = new Entry();
			entry.Size = Marshal.SizeOf(typeof(Entry));
			for (bool more = Process32FirstW(snapshot, ref entry); more; more = Process32NextW(snapshot, ref entry)) entries.Add(entry);
		} finally { CloseHandle(snapshot); }
		listedAt = DateTime.UtcNow;
		all.Clear();
		foreach (Entry entry in entries) all.Add(entry.Id);
		ours.IntersectWith(all);
		// A child can be listed before its parent.
		for (bool grew = true; grew;) {
			grew = false;
			foreach (Entry entry in entries) if (ours.Contains(entry.Parent) && ours.Add(entry.Id)) grew = true;
		}
		bool alone = true;
		foreach (Entry entry in entries) {
			if (!entry.File.Equals(StudioFile, StringComparison.OrdinalIgnoreCase)) continue;
			if (!ours.Contains(entry.Id)) alone = false;
			else if (studios.Add(entry.Id) && Array.IndexOf(first, entry.Id) < 0) Say("started " + entry.Id);
		}
		studios.RemoveWhere(delegate(int id) {
			if (all.Contains(id)) return false;
			Say("ended " + id);
			return true;
		});
		return alone;
	}

	// ---- Windows ----

	delegate bool EachWindow(IntPtr window, IntPtr unused);
	[StructLayout(LayoutKind.Sequential)] struct Rect { public int Left, Top, Right, Bottom; }
	[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern IntPtr OpenDesktop(string name, int flags, bool inherit, uint access);
	[DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desktop, EachWindow each, IntPtr unused);
	[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
	[DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr window, out Rect rect);
	[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
	[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr window, StringBuilder text, int size);

	static IntPtr ownersDesktop;

	// What the test shows on the owner's desktop, or null.
	static string Window() {
		string found = null;
		int seen = 0;
		EnumDesktopWindows(ownersDesktop, delegate(IntPtr window, IntPtr unused) {
			seen++;
			uint process;
			Rect rect;
			if (!IsWindowVisible(window) || GetWindowThreadProcessId(window, out process) == 0) return true;
			if (!all.Contains((int)process)) List();
			if (!ours.Contains((int)process) || !GetWindowRect(window, out rect)) return true;
			if (rect.Right <= rect.Left || rect.Bottom <= rect.Top) return true;
			StringBuilder title = new StringBuilder(260);
			GetWindowText(window, title, 260);
			found = "window of " + process + " '" + title + "' at " + rect.Left + "," + rect.Top + " size "
				+ (rect.Right - rect.Left) + "x" + (rect.Bottom - rect.Top);
			return false;
		}, IntPtr.Zero);
		// The owner's desktop always has windows, so none means that this sees nothing.
		if (seen == 0) throw new Exception("Windows would not list the windows on the owner's desktop.");
		return found;
	}

	// ---- Sound ----

	[ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class DeviceEnumerator { }
	[Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface IDeviceEnumerator { void EnumAudioEndpoints(int flow, int state, out IDevices devices); }
	[Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface IDevices { void GetCount(out int count); void Item(int index, out IDevice device); }
	[Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface IDevice {
		void Activate(ref Guid iid, int context, IntPtr parameters, [MarshalAs(UnmanagedType.IUnknown)] out object made);
	}
	[Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface ISessionManager { void Unused1(); void Unused2(); void GetSessionEnumerator(out ISessions sessions); }
	[Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface ISessions { void GetCount(out int count); void GetSession(int index, out ISession session); }
	[Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface ISession {
		void Unused0(); void Unused1(); void Unused2(); void Unused3(); void Unused4(); void Unused5(); void Unused6();
		void Unused7(); void Unused8(); void Unused9(); void Unused10();
		// Not an error for a session that several programs share, which no Studio's is.
		[PreserveSig] int GetProcessId(out uint process);
	}
	[Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface IVolume {
		void SetMasterVolume(float level, ref Guid context); void GetMasterVolume(out float level);
		void SetMute(bool mute, ref Guid context); void GetMute(out bool mute);
	}
	[Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
	interface IMeter { void GetPeakValue(out float peak); }

	const int AllContexts = 23;
	const int DevicesMs = 1000;
	static readonly List<IDevice> devices = new List<IDevice>();
	static DateTime devicesAt = DateTime.MinValue;
	// The test's processes that have had a place in the mixer, and the loudest any was, muted and not.
	static readonly HashSet<int> heard = new HashSet<int>();
	static float loudest = 0, loudestUnmuted = 0;

	// Which of the test's is not muted, or null.
	static string Sound() {
		if ((DateTime.UtcNow - devicesAt).TotalMilliseconds >= DevicesMs) {
			IDevices found;
			int devicesNow;
			// Every output that is switched on.
			((IDeviceEnumerator)new DeviceEnumerator()).EnumAudioEndpoints(0, 1, out found);
			found.GetCount(out devicesNow);
			devices.Clear();
			for (int i = 0; i < devicesNow; i++) { IDevice device; found.Item(i, out device); devices.Add(device); }
			devicesAt = DateTime.UtcNow;
		}
		string fault = null;
		foreach (IDevice device in devices) {
			object made;
			Guid iid = typeof(ISessionManager).GUID;
			ISessions sessions;
			int count;
			try {
				device.Activate(ref iid, AllContexts, IntPtr.Zero, out made);
				((ISessionManager)made).GetSessionEnumerator(out sessions);
				sessions.GetCount(out count);
			} catch (COMException) {
				// An output that was unplugged. What is left of them is listed again at the next look.
				devicesAt = DateTime.MinValue;
				continue;
			}
			for (int i = 0; i < count; i++) {
				ISession session;
				uint process;
				bool muted;
				float peak;
				try {
					sessions.GetSession(i, out session);
					if (session.GetProcessId(out process) < 0 || process == 0) continue;
					if (!all.Contains((int)process)) List();
					if (!ours.Contains((int)process)) continue;
					((IVolume)session).GetMute(out muted);
					Guid none = Guid.Empty;
					if (!muted) ((IVolume)session).SetMute(true, ref none);
					((IMeter)session).GetPeakValue(out peak);
				} catch (COMException) { continue; }
				if (heard.Add((int)process)) Say("mixer " + process + " muted=" + muted);
				loudest = Math.Max(loudest, peak);
				if (!muted) {
					loudestUnmuted = Math.Max(loudestUnmuted, peak);
					fault = "sound of " + process + " was not muted, at a peak of " + Number(peak);
				}
			}
		}
		return fault;
	}

	// ---- The watch ----

	static string Number(double value) { return value.ToString("0.0000", CultureInfo.InvariantCulture); }
	static void Say(string line) { Console.Out.WriteLine(line); Console.Out.Flush(); }

	static void Stop(bool alsoFirst) {
		// Twice, for one that was being started.
		for (int round = 0; round < 2; round++) {
			List();
			foreach (int id in new List<int>(alsoFirst ? ours : studios)) {
				if (!alsoFirst && Array.IndexOf(first, id) >= 0) continue;
				try { using (Process one = Process.GetProcessById(id)) one.Kill(); } catch (Exception) { }
			}
			Thread.Sleep(100);
		}
		List();
	}

	static int Watch(int parent, string until) {
		ownersDesktop = OpenDesktop("Default", 0, false, 0x41);
		if (ownersDesktop == IntPtr.Zero) throw new Exception("Windows would not open the owner's desktop.");
		foreach (int id in first) ours.Add(id);
		Stopwatch clock = Stopwatch.StartNew();
		long looks = 0;
		double before = 0, longest = 0;
		int code = 0;
		string fault = null;
		while (!System.IO.File.Exists(until)) {
			bool alone = (DateTime.UtcNow - listedAt).TotalMilliseconds < ListMs || List();
			fault = Window();
			string sound = Sound();
			fault = fault ?? sound;
			double now = clock.Elapsed.TotalMilliseconds;
			if (looks > 0) longest = Math.Max(longest, now - before);
			before = now;
			looks++;
			if (fault != null) {
				Stop(true);
				Say("fault " + fault);
				code = 5;
				break;
			}
			if (!alone) {
				Stop(true);
				Say("owner");
				code = 4;
				break;
			}
			if (!all.Contains(parent)) {
				Stop(false);
				Say("abandoned");
				code = 1;
				break;
			}
			if (looks == 1) { Say("ready"); before = clock.Elapsed.TotalMilliseconds; }
			Thread.Sleep(Math.Max(1, LookMs - (int)(clock.Elapsed.TotalMilliseconds - now)));
		}
		if (System.IO.File.Exists(until + ".stop")) Stop(false);
		Say("summary looks=" + looks + " every=" + (clock.Elapsed.TotalMilliseconds / Math.Max(looks, 1)).ToString("0", CultureInfo.InvariantCulture)
			+ "ms longest=" + longest.ToString("0", CultureInfo.InvariantCulture) + "ms windows=" + (fault != null && fault.StartsWith("window") ? 1 : 0)
			+ " mixer=" + heard.Count + " peak=" + Number(loudest) + " peakUnmuted=" + Number(loudestUnmuted));
		return code;
	}

	public static int Run(int[] studios, int parent, string until) {
		first = studios;
		Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.AboveNormal;
		int code = 1;
		string wrong = null;
		// The mixer is asked from a thread of its own kind, whichever PowerShell this runs in.
		Thread thread = new Thread(delegate() {
			try { code = Watch(parent, until); }
			catch (Exception error) {
				wrong = error.Message;
				// Unwatched, the test may not go on.
				try { Stop(true); } catch (Exception) { }
			}
		});
		thread.SetApartmentState(ApartmentState.MTA);
		thread.Start();
		thread.Join();
		if (wrong != null) Say("broken " + wrong);
		return code;
	}
}
'@
exit [StudioGuard]::Run([int[]]($Studios -split ','), $Parent, $Until)
