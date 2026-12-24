// A program that stands in for Studio, and for programs that have nothing to do with it, in the tests of guard.ps1. It
// has no window and makes no sound. Every one that waits ends by itself when its folder goes, or after two minutes.
//
//   studio <folder>                 waits, as the hidden Studio does. When the folder has a file called go, it starts a
//                                   server, which starts two clients, the way Studio starts a multiplayer test. While
//                                   it has one called more, it starts another program 20 times a second.
//   other <folder>                  waits
//   launch <desktop> <file> <args>  starts a program on a desktop ("-" for the one this is on) and prints its id
//   children <id>                   prints the ids of the programs that this one started
//   suspend <id>                    makes a program hang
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

	const int Many = 60, Tries = 6000;
	static readonly string Me = Process.GetCurrentProcess().MainModule.FileName;

	static Started Start(string desktop, string file, params string[] args) {
		StartInfo info = new StartInfo();
		info.Size = Marshal.SizeOf(typeof(StartInfo));
		if (desktop != "-") info.Desktop = "WinSta0\\" + desktop;
		StringBuilder command = new StringBuilder("\"" + file + "\"");
		foreach (string arg in args) command.Append(" \"" + arg + "\"");
		Started started;
		if (!CreateProcess(null, command, IntPtr.Zero, IntPtr.Zero, false, 0, IntPtr.Zero, null, ref info, out started)) {
			throw new Exception("Windows would not start " + file + " (error " + Marshal.GetLastWin32Error() + ").");
		}
		return started;
	}
	static void End(Started one) {
		TerminateProcess(one.Process, 1);
		WaitForSingleObject(one.Process, 5000);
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

	static void Stay(string role, string folder) {
		// Windows only says which desktop a program is on once it has asked for something to do with windows.
		IsGUIThread(true);
		File.WriteAllText(Path.Combine(folder, role + "-" + Process.GetCurrentProcess().Id), "");
		bool hasStarted = false;
		for (int i = 0; i < 6000 && Directory.Exists(folder); i++) {
			if (!hasStarted && role == "studio" && File.Exists(Path.Combine(folder, "go"))) {
				hasStarted = true;
				Let(Start("-", Me, "server", folder));
			}
			if (!hasStarted && role == "server") {
				hasStarted = true;
				Let(Start("-", Me, "client", folder));
				Let(Start("-", Me, "client", folder));
			}
			if (role == "studio" && i % 3 == 0 && File.Exists(Path.Combine(folder, "more"))) Let(Start("-", Me, "extra", folder));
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
		else if (args[0] == "children") {
			foreach (Entry entry in All()) if (entry.Parent == int.Parse(args[1])) Console.Out.WriteLine(entry.Id);
		} else {
			string desktop = args[1];
			// Lasts as long as a program runs on it.
			if (desktop != "-") CreateDesktop(desktop, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
			if (args[0] == "launch") {
				string[] rest = new string[args.Length - 3];
				Array.Copy(args, 3, rest, 0, rest.Length);
				Console.Out.WriteLine(Start(desktop, args[2], rest).ProcessId);
				// Until it has got on to that desktop, or the desktop would go with this.
				Thread.Sleep(500);
				return 0;
			}
			string studio = args[2], other = args[3], folder = args[4];
			HashSet<int> ids = new HashSet<int>();
			if (args[0] == "older") {
				for (int i = 0; i < Many; i++) {
					Started one = Start("-", other, "leave", other, folder);
					WaitForSingleObject(one.Process, 5000);
					Let(one);
					ids.Add(one.ProcessId);
				}
				Thread.Sleep(100);
				int id = Hunt(ids, desktop, studio, "studio", folder).ProcessId;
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
				Console.Out.WriteLine(Hunt(ids, "-", other, "other", folder).ProcessId);
			}
			Thread.Sleep(500);
		}
		return 0;
	}
}
