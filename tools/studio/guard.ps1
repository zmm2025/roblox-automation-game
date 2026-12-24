# Watches a multiplayer test, which starts more Studios, so that nobody at this PC sees or hears it. cli.mjs
# test-multiplayer runs this around every test, and starts the test only once this says "ready".
#
#   guard.ps1 -Studios <process id>[,<process id>...] -Parent <process id> -Until <file>
#
# The Studios named are the hidden ones to begin with. They go into a Windows job object, and Windows itself puts every
# program they start from then on into it too. That is how this knows what belongs to the test. A process id proves
# nothing, because Windows gives the id of a program that has ended to another one. So nothing outside the job is ever
# stopped or muted, and every question about a program is asked of an open handle, which keeps its id from being reused.
#
# 20 to 28 times a second (as measured) this looks at two things, and at the first fault it stops the whole test:
#
#   - Windows: one of the test's has a window on the owner's desktop.
#   - Sound: one of the test's is not muted in the volume mixer, on any output. It is muted on the spot as well, so the
#     next Studio starts muted (Windows remembers it from the last one that ended). The place makes no sound in any
#     case (see silence.luau). The mixer's peak meter, which reads what a program plays before the mute, shows that.
#
# A Studio that is not in the job is the owner's. It is never touched, and the test's are stopped to make way for it.
#
# The job ends everything in it when its last handle closes, and only this holds one. So however this ends, killed or
# crashed, the test can't go on unwatched. Only the ordinary end lifts that first, and leaves the Studios named running.
#
# Prints a line for each Studio that starts or ends, for a fault, "alive" every second, and at the end one that sums up.
# -Parent is the command that started this: once it has ended, the whole test is stopped. The command says what it wants
# with files:
#
#   <Until>        the ordinary end, once no Studio the test added is left
#   <Until>.stop   stop the Studios the test added, and from then on any it still starts. Says "cleared" once they are
#                  gone, and goes on watching
#   <Until>.all    stop the Studios named as well, and end
#
# It looks just as often while it stops them. If some are still there 5 seconds after it first told one to end, it says
# "stuck" and stops all.
#
# Exit codes: 0 nothing was seen or heard, 1 it could not watch, the command ended first, or it was stuck, 4 the owner opened Studio,
# 5 a window or a sound. -Program, -Hidden and -StopMs are for this file's own tests, which run it on programs of their own.
param(
	[Parameter(Mandatory)] [string] $Studios,
	[Parameter(Mandatory)] [int] $Parent,
	[Parameter(Mandatory)] [string] $Until,
	[string] $Program = 'RobloxStudioBeta',
	[string] $Hidden = 'DeepbeltStudio',
	[int] $StopMs = 5000
)

$ErrorActionPreference = 'Stop'
Add-Type @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class StudioGuard {
	// ---- The test's programs ----

	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Entry {
		public int Size, Usage, Id; public IntPtr Heap; public int Module, Threads, Parent, Priority, Flags;
		[MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string File;
	}
	[StructLayout(LayoutKind.Sequential)] struct Limits {
		public long ProcessTime, JobTime; public uint Flags; public UIntPtr LeastSet, MostSet; public uint Processes;
		public UIntPtr Affinity; public uint Priority, Scheduling;
		public ulong Reads, Writes, Others, ReadBytes, WriteBytes, OtherBytes;
		public UIntPtr ProcessMemory, JobMemory, PeakProcessMemory, PeakJobMemory;
	}
	[DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr CreateToolhelp32Snapshot(uint what, uint process);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr snapshot, ref Entry entry);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr snapshot, ref Entry entry);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
	[DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr OpenProcess(uint access, bool inherit, int id);
	[DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr handle, uint ms);
	[DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr process, uint code);
	[DllImport("kernel32.dll")] static extern bool GetProcessTimes(IntPtr process, out long made, out long ended, out long kernel, out long user);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
	static extern bool QueryFullProcessImageNameW(IntPtr process, int how, StringBuilder name, ref int size);
	[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr CreateJobObjectW(IntPtr security, string name);
	[DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
	[DllImport("kernel32.dll", SetLastError = true)] static extern bool IsProcessInJob(IntPtr process, IntPtr job, out bool yes);
	[DllImport("kernel32.dll")] static extern bool TerminateJobObject(IntPtr job, uint code);
	[DllImport("kernel32.dll", SetLastError = true)] static extern bool SetInformationJobObject(IntPtr job, int what, ref Limits limits, int size);

	// PROCESS_TERMINATE, PROCESS_SET_QUOTA, PROCESS_QUERY_LIMITED_INFORMATION and SYNCHRONIZE.
	const uint ToHold = 0x101101, ToAsk = 0x101000, ToStop = 0x101001;
	const uint KillOnClose = 0x2000;
	const int LookMs = 20, ListMs = 100, AliveMs = 1000;
	// How many lists in a row without an added Studio mean that they are gone, and not that one is just being started.
	const int Quiet = 5;

	static string program, file;
	static IntPtr job, parent;
	static readonly Dictionary<int, IntPtr> first = new Dictionary<int, IntPtr>();
	// The test's Studios that are running, those it began with aside. An open handle keeps each one's id its own.
	static readonly Dictionary<int, IntPtr> added = new Dictionary<int, IntPtr>();
	static DateTime listedAt = DateTime.MinValue;

	static bool Runs(IntPtr process) { return WaitForSingleObject(process, 0) != 0; }
	static bool IsOurs(IntPtr process) { bool yes; return IsProcessInJob(process, job, out yes) && yes; }
	static string FileOf(IntPtr process) {
		StringBuilder name = new StringBuilder(1024);
		int size = name.Capacity;
		return QueryFullProcessImageNameW(process, 0, name, ref size) ? name.ToString() : "";
	}
	static long MadeAt(IntPtr process) {
		long made, ended, kernel, user;
		return GetProcessTimes(process, out made, out ended, out kernel, out user) ? made : long.MaxValue;
	}
	static bool IsProgram(string path) { return Path.GetFileName(path).Equals(program + ".exe", StringComparison.OrdinalIgnoreCase); }

	// Takes hold of the programs with these ids, so that the ids stay theirs. desktop.ps1 is asked whose they are after
	// this, not before.
	public static void Hold(int[] studios, int command, string programName) {
		program = programName;
		parent = OpenProcess(ToAsk, false, command);
		// A program younger than this one can't have started it: the command has ended, and its id is another's.
		if (parent == IntPtr.Zero || MadeAt(parent) > MadeAt(Process.GetCurrentProcess().Handle)) throw new Exception("The command has ended.");
		foreach (int id in studios) {
			IntPtr studio = OpenProcess(ToHold, false, id);
			if (studio == IntPtr.Zero || !Runs(studio) || !IsProgram(FileOf(studio))) throw new Exception("The Studio with process id " + id + " has ended.");
			first[id] = studio;
			file = FileOf(studio);
		}
	}

	static bool EndWithThis(bool yes) {
		Limits limits = new Limits();
		limits.Flags = yes ? KillOnClose : 0;
		// JobObjectExtendedLimitInformation.
		return SetInformationJobObject(job, 9, ref limits, Marshal.SizeOf(typeof(Limits)));
	}

	static void TakeIn() {
		job = CreateJobObjectW(IntPtr.Zero, null);
		if (job == IntPtr.Zero) throw new Win32Exception();
		foreach (IntPtr studio in first.Values) if (!AssignProcessToJobObject(job, studio)) throw new Win32Exception();
		if (!EndWithThis(true)) throw new Win32Exception();
	}

	// Looks at every Studio running. Returns false if there is one that is not the test's.
	static bool List() {
		IntPtr snapshot = CreateToolhelp32Snapshot(2, 0);
		if (snapshot == new IntPtr(-1)) throw new Exception("Windows would not list the programs running.");
		List<int> named = new List<int>();
		try {
			Entry entry = new Entry();
			entry.Size = Marshal.SizeOf(typeof(Entry));
			for (bool more = Process32FirstW(snapshot, ref entry); more; more = Process32NextW(snapshot, ref entry)) if (IsProgram(entry.File)) named.Add(entry.Id);
		} finally { CloseHandle(snapshot); }
		listedAt = DateTime.UtcNow;
		bool alone = true;
		foreach (int id in named) {
			if (first.ContainsKey(id) || added.ContainsKey(id)) continue;
			IntPtr one = OpenProcess(ToStop, false, id);
			if (one == IntPtr.Zero) {
				// ERROR_INVALID_PARAMETER: it has ended. One that can't be asked is taken for the owner's.
				if (Marshal.GetLastWin32Error() != 87) alone = false;
				continue;
			}
			string path = FileOf(one);
			if (IsOurs(one) && path.Equals(file, StringComparison.OrdinalIgnoreCase)) {
				added[id] = one;
				Say("started " + id);
				continue;
			}
			if (Runs(one) && (path == "" || IsProgram(path)) && !IsOurs(one)) alone = false;
			CloseHandle(one);
		}
		foreach (int id in new List<int>(added.Keys)) {
			if (Runs(added[id])) continue;
			CloseHandle(added[id]);
			added.Remove(id);
			Say("ended " + id);
		}
		return alone;
	}

	static void StopAll() {
		TerminateJobObject(job, 1);
		foreach (IntPtr one in added.Values) WaitForSingleObject(one, 2000);
		foreach (IntPtr one in first.Values) WaitForSingleObject(one, 2000);
	}

	// Whether a program is the test's. Asked of a handle that is open while `then` runs, so the id can't change hands.
	static bool IfOurs(int id, Action then) {
		IntPtr one = OpenProcess(ToAsk, false, id);
		if (one == IntPtr.Zero) return false;
		try {
			if (!IsOurs(one) || !Runs(one)) return false;
			then();
			return true;
		} finally { CloseHandle(one); }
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
			if (!GetWindowRect(window, out rect) || rect.Right <= rect.Left || rect.Bottom <= rect.Top) return true;
			return !IfOurs((int)process, delegate {
				StringBuilder title = new StringBuilder(260);
				GetWindowText(window, title, 260);
				found = "window of " + process + " '" + title + "' at " + rect.Left + "," + rect.Top + " size "
					+ (rect.Right - rect.Left) + "x" + (rect.Bottom - rect.Top);
			});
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
	static string loudestWas = "";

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
				try {
					ISession session;
					uint process;
					sessions.GetSession(i, out session);
					if (session.GetProcessId(out process) < 0 || process == 0) continue;
					IfOurs((int)process, delegate {
						bool muted;
						float peak;
						((IVolume)session).GetMute(out muted);
						Guid none = Guid.Empty;
						if (!muted) ((IVolume)session).SetMute(true, ref none);
						((IMeter)session).GetPeakValue(out peak);
						if (heard.Add((int)process)) Say("mixer " + process + " muted=" + muted);
						if (peak > loudest) {
							loudest = peak;
							loudestWas = " peakBy=" + process + " peakAt=" + DateTime.Now.ToString("HH:mm:ss.fff", CultureInfo.InvariantCulture);
						}
						if (muted) return;
						loudestUnmuted = Math.Max(loudestUnmuted, peak);
						fault = "sound of " + process + " was not muted, at a peak of " + Number(peak);
					});
				} catch (COMException) { }
			}
		}
		return fault;
	}

	// ---- The watch ----

	// Four decimals, or more for a number that would otherwise look like 0.
	static string Number(double value) { return value.ToString("0.0000######", CultureInfo.InvariantCulture); }
	static void Say(string line) { Console.Out.WriteLine(line); Console.Out.Flush(); }

	static bool isReady = false;

	static int Watch(string until, int stopMs) {
		ownersDesktop = OpenDesktop("Default", 0, false, 0x41);
		if (ownersDesktop == IntPtr.Zero) throw new Exception("Windows would not open the owner's desktop.");
		TakeIn();
		Stopwatch clock = Stopwatch.StartNew();
		long looks = 0;
		double before = 0, longest = 0, aliveAt = 0, toldAt = -1;
		int code = 0;
		string fault = null;
		bool alone = true, isStopping = false, isStuck = false, hasCleared = false;
		int quiet = 0;
		while (true) {
			bool isEnding = File.Exists(until);
			isStopping = isStopping || isEnding || File.Exists(until + ".stop");
			bool hasListed = (DateTime.UtcNow - listedAt).TotalMilliseconds >= ListMs;
			if (hasListed) alone = List();
			if (hasListed && isStopping && added.Count == 0) quiet++;
			else if (hasListed && isStopping) {
				// Counted from the first time one was told to end, and only while one is there: a PC that is slow to get
				// here has not failed to stop anything.
				double listed = clock.Elapsed.TotalMilliseconds;
				if (toldAt < 0 || quiet >= Quiet) toldAt = listed;
				isStuck = listed - toldAt > stopMs;
				quiet = 0;
				foreach (IntPtr one in added.Values) TerminateProcess(one, 1);
			}
			fault = Window();
			string sound = Sound();
			fault = fault ?? sound;
			double now = clock.Elapsed.TotalMilliseconds;
			if (looks > 0) longest = Math.Max(longest, now - before);
			before = now;
			looks++;
			if (fault != null) {
				StopAll();
				Say("fault " + fault);
				code = 5;
				break;
			}
			if (!alone) {
				StopAll();
				Say("owner");
				code = 4;
				break;
			}
			if (!Runs(parent)) {
				StopAll();
				Say("abandoned");
				code = 1;
				break;
			}
			if (File.Exists(until + ".all")) {
				StopAll();
				break;
			}
			if (isStuck) {
				StopAll();
				Say("stuck");
				code = 1;
				break;
			}
			if (isStopping && quiet >= Quiet && !hasCleared) {
				hasCleared = true;
				Say("cleared");
			}
			// Only right after a list that found none.
			if (isEnding && hasListed && quiet >= Quiet) {
				// From here on the Studios named no longer end with this.
				if (!EndWithThis(false)) throw new Win32Exception();
				break;
			}
			if (looks == 1) {
				isReady = true;
				Say("ready");
				before = clock.Elapsed.TotalMilliseconds;
			}
			if (now - aliveAt >= AliveMs) {
				aliveAt = now;
				Say("alive");
			}
			Thread.Sleep(Math.Max(1, LookMs - (int)(clock.Elapsed.TotalMilliseconds - now)));
		}
		Say("summary looks=" + looks + " every=" + (clock.Elapsed.TotalMilliseconds / Math.Max(looks, 1)).ToString("0", CultureInfo.InvariantCulture)
			+ "ms longest=" + longest.ToString("0", CultureInfo.InvariantCulture) + "ms windows=" + (fault != null && fault.StartsWith("window") ? 1 : 0)
			+ " mixer=" + heard.Count + " peak=" + Number(loudest) + " peakUnmuted=" + Number(loudestUnmuted) + loudestWas);
		return code;
	}

	public static int Run(string until, int stopMs) {
		// Real Studios can keep the PC busy, and this must see what they do all the same. Its tests take nothing from anyone.
		if (program == "RobloxStudioBeta") Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.AboveNormal;
		int code = 1;
		string wrong = null;
		// The mixer is asked from a thread of its own kind, whichever PowerShell this runs in.
		Thread thread = new Thread(delegate() {
			try { code = Watch(until, stopMs); }
			catch (Exception error) {
				wrong = error.Message;
				// Unwatched, the test may not go on. Before "ready" there is none yet, and nothing needs to be stopped.
				if (isReady) StopAll();
				else if (job != IntPtr.Zero) EndWithThis(false);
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

try {
	$ids = [int[]]($Studios -split ',')
	[StudioGuard]::Hold($ids, $Parent, $Program)
	$told = @(& "$PSScriptRoot\desktop.ps1" -Program $Program -Hidden $Hidden)
	foreach ($id in $ids) {
		if ($told -notcontains "$id hidden") { throw "The Studio with process id $id is not on the hidden desktop." }
	}
} catch {
	"broken $($_.Exception.GetBaseException().Message)"
	exit 1
}
exit [StudioGuard]::Run($Until, $StopMs)
