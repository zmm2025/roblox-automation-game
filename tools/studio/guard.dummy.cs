// A program that stands in for Studio, and for programs that have nothing to do with it, in the tests of guard.ps1. It
// has no window, takes no focus and makes no sound. Every one that waits ends by itself when its folder goes, or when the
// test does whose process id is in the file `test` there.
//
//   studio <folder>                 waits, as the hidden Studio does. When the folder has a file called go, it starts a
//                                   server, which starts two clients, the way Studio starts a multiplayer test. When
//                                   it has one called stuck, it starts one that nothing can end but its own end.
//   other <folder>                  waits
//   launch <desktop> <file> <args>  starts a program on a desktop ("-" for the one this is on) and prints its id
//   children <id>                   prints the ids of the programs that this one started
//   suspend <id>                    makes a program hang
//   hold <id> <file> <ms>           makes a program hang for a while, a moment after a file has appeared
//   older <desktop> <studio> <other> <folder>
//                                   gets Windows to give a studio the id of the ended program that had started an
//                                   `other`, which is older. Prints the two ids.
//   reused <desktop> <studio> <other> <folder>
//                                   gets Windows to give an `other` the id of a studio that has ended. Prints the id.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class Dummy {
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct StartInfo {
		public int Size; public string Reserved, Desktop, Title;
		public int X, Y, W, H, Columns, Rows, Fill, Flags;
		public short ShowWindow, Reserved2Size; public IntPtr Reserved2, Input, Output, Error;
	}
	[StructLayout(LayoutKind.Sequential)] struct Started { public IntPtr Process, Thread; public int ProcessId, ThreadId; }
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct Entry {
		public int Size, Usage, Id; public IntPtr Heap; public int Module, Threads, Parent, Priority, Flags;
		[MarshalAs(UnmanagedType.ByValTStr, SizeConst = 260)] public string File;
	}
	[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
	static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr security);
	[DllImport("user32.dll")] static extern bool IsGUIThread(bool convert);
	[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
	static extern bool CreateProcess(string program, StringBuilder command, IntPtr processSecurity, IntPtr threadSecurity,
		bool inherit, uint flags, IntPtr environment, string folder, ref StartInfo info, out Started started);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);
	[DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr process, uint code);
	[DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr handle, uint ms);
	[DllImport("kernel32.dll")] static extern IntPtr CreateToolhelp32Snapshot(uint what, uint process);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32FirstW(IntPtr snapshot, ref Entry entry);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] static extern bool Process32NextW(IntPtr snapshot, ref Entry entry);

	[DllImport("ntdll.dll")] static extern int NtSuspendProcess(IntPtr process);
	[DllImport("ntdll.dll")] static extern int NtResumeProcess(IntPtr process);

	[DllImport("kernel32.dll")] static extern bool WaitForDebugEvent(byte[] what, uint ms);
	[DllImport("kernel32.dll")] static extern bool ContinueDebugEvent(int process, int thread, uint how);

	const int Many = 60, Tries = 6000;
	static readonly string Me = Process.GetCurrentProcess().MainModule.FileName;

	static Started Start(string desktop, string file, params string[] args) { return Start(0, desktop, file, args); }
	static Started Start(uint flags, string desktop, string file, string[] args) {
		StartInfo info = new StartInfo();
		info.Size = Marshal.SizeOf(typeof(StartInfo));
		// STARTF_FORCEOFFFEEDBACK, or the pointer would turn into the busy one for a while.
		info.Flags = 0x80;
		if (desktop != "-") info.Desktop = "WinSta0\\" + desktop;
		StringBuilder command = new StringBuilder("\"" + file + "\"");
		foreach (string arg in args) command.Append(" \"" + arg + "\"");
		Started started;
		if (!CreateProcess(null, command, IntPtr.Zero, IntPtr.Zero, false, flags, IntPtr.Zero, null, ref info, out started)) {
			throw new Exception("Windows would not start " + file + " (error " + Marshal.GetLastWin32Error() + ").");
		}
		return started;
	}
	static void End(Started one) {
		TerminateProcess(one.Process, 1);
		WaitForSingleObject(one.Process, 60000);
		Let(one);
	}
	static void Let(Started one) { CloseHandle(one.Process); CloseHandle(one.Thread); }

	static List<Entry> All() {
		List<Entry> all = new List<Entry>();
		IntPtr snapshot = CreateToolhelp32Snapshot(2, 0);
		Entry entry = new Entry();
		entry.Size = Marshal.SizeOf(typeof(Entry));
		for (bool more = Process32FirstW(snapshot, ref entry); more; more = Process32NextW(snapshot, ref entry)) all.Add(entry);
		CloseHandle(snapshot);
		return all;
	}

	// Starts one as its debugger. Windows tells a debugger that a program is ending, and waits for its answer before the
	// program is gone. This gives none, so it is there until this ends as well.
	static void Stuck(string folder) {
		Start(2, "-", Me, new string[] { "extra", folder });
		byte[] what = new byte[512];
		while (true) {
			if (!WaitForDebugEvent(what, 1000)) continue;
			// EXIT_PROCESS_DEBUG_EVENT.
			if (BitConverter.ToInt32(what, 0) == 5) Thread.Sleep(Timeout.Infinite);
			// EXCEPTION_DEBUG_EVENT: all but the breakpoint that every debugger gets are the program's own.
			bool isOwn = BitConverter.ToInt32(what, 0) == 1 && BitConverter.ToUInt32(what, 16) != 0x80000003;
			ContinueDebugEvent(BitConverter.ToInt32(what, 4), BitConverter.ToInt32(what, 8), isOwn ? 0x80010001 : 0x00010002);
		}
	}

	// Until a program has said that it is there, and so on its desktop.
	static int Wait(Started one, string role, string folder) {
		string file = Path.Combine(folder, role + "-" + one.ProcessId);
		for (int i = 0; i < 3000 && !File.Exists(file); i++) Thread.Sleep(20);
		if (!File.Exists(file)) throw new Exception("The " + role + " did not get going.");
		return one.ProcessId;
	}

	static void Stay(string role, string folder) {
		// Windows only says which desktop a program is on once it has asked for something to do with windows.
		IsGUIThread(true);
		File.WriteAllText(Path.Combine(folder, role + "-" + Process.GetCurrentProcess().Id), "");
		Process test = Process.GetProcessById(int.Parse(File.ReadAllText(Path.Combine(folder, "test"))));
		bool hasStarted = false, isStuck = false;
		while (Directory.Exists(folder) && !test.HasExited) {
			if (!hasStarted && role == "studio" && File.Exists(Path.Combine(folder, "go"))) {
				hasStarted = true;
				// The server itself may be stopped before it can say that it was there.
				string begun = Path.Combine(folder, "begun-");
				try {
					Started server = Start("-", Me, "server", folder);
					File.WriteAllText(begun + server.ProcessId, "");
					Let(server);
				} catch (Exception) {
					// Or so early that Windows had not done starting it. No program ever has the id 1.
					File.WriteAllText(begun + 1, "");
				}
			}
			if (!hasStarted && role == "server") {
				hasStarted = true;
				Let(Start("-", Me, "client", folder));
				Let(Start("-", Me, "client", folder));
			}
			if (role == "studio" && !isStuck && File.Exists(Path.Combine(folder, "stuck"))) {
				isStuck = true;
				new Thread(delegate() { Stuck(folder); }) { IsBackground = true }.Start();
			}
			if ((role == "server" || role == "client") && File.Exists(Path.Combine(folder, "close"))) return;
			Thread.Sleep(20);
		}
	}

	// Starts programs until one has an id out of `ids`, and ends the others.
	static Started Hunt(HashSet<int> ids, string desktop, string file, params string[] args) {
		for (int i = 0; i < Tries; i++) {
			Started one = Start(desktop, file, args);
			if (ids.Contains(one.ProcessId)) return one;
			End(one);
		}
		throw new Exception("Windows gave none of the ids out again.");
	}

	public static int Main(string[] args) {
		if (args[0] == "studio" || args[0] == "server" || args[0] == "client" || args[0] == "extra" || args[0] == "other") Stay(args[0], args[1]);
		else if (args[0] == "leave") Let(Start("-", args[1], "other", args[2]));
		else if (args[0] == "suspend") return NtSuspendProcess(Process.GetProcessById(int.Parse(args[1])).Handle);
		else if (args[0] == "hold") {
			Process held = Process.GetProcessById(int.Parse(args[1]));
			IntPtr handle = held.Handle;
			while (!File.Exists(args[2])) if (held.WaitForExit(5)) return 1;
			Thread.Sleep(200);
			NtSuspendProcess(handle);
			Thread.Sleep(int.Parse(args[3]));
			return NtResumeProcess(handle);
		} else if (args[0] == "children") {
			foreach (Entry entry in All()) if (entry.Parent == int.Parse(args[1])) Console.Out.WriteLine(entry.Id);
		} else {
			string desktop = args[1];
			// Lasts as long as a program runs on it.
			if (desktop != "-") CreateDesktop(desktop, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
			if (args[0] == "launch") {
				string[] rest = new string[args.Length - 3];
				Array.Copy(args, 3, rest, 0, rest.Length);
				// The desktop this made would go with this if nothing was on it yet.
				Console.Out.WriteLine(Wait(Start(desktop, args[2], rest), rest[0], rest[1]));
				return 0;
			}
			string studio = args[2], other = args[3], folder = args[4];
			HashSet<int> ids = new HashSet<int>();
			if (args[0] == "older") {
				for (int i = 0; i < Many; i++) {
					Started one = Start("-", other, "leave", other, folder);
					WaitForSingleObject(one.Process, 60000);
					Let(one);
					ids.Add(one.ProcessId);
				}
				Thread.Sleep(100);
				int id = Wait(Hunt(ids, desktop, studio, "studio", folder), "studio", folder);
				int child = 0;
				foreach (Entry entry in All()) {
					if (entry.Parent != id) continue;
					// The guard this is for might stop these, so not one of them may be anybody else's.
					if (entry.File != Path.GetFileName(other)) throw new Exception("The id was also " + entry.File + "'s.");
					child = entry.Id;
				}
				if (child == 0) throw new Exception("The older program has ended.");
				Console.Out.WriteLine(id + " " + child);
			} else {
				for (int i = 0; i < Many; i++) {
					Started one = Start(desktop, studio, "studio", folder);
					ids.Add(one.ProcessId);
					End(one);
				}
				Console.Out.WriteLine(Wait(Hunt(ids, "-", other, "other", folder), "other", folder));
			}
		}
		return 0;
	}
}
