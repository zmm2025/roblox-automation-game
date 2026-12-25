# Says whose desktop each running Studio is on. One line each, nothing if no Studio is running:
#
#   <process id> hidden     a test's Studio, on the desktop of its own that window.ps1 makes
#   <process id> owner      a Studio on the owner's desktop
#   <process id> unknown    a Studio that has not said which desktop it is on. Treat it as the owner's.
#
# A Studio that was started a moment ago by a hidden one, as the server and clients of a multiplayer test are, counts as
# hidden before it says so itself: Windows puts a program on the desktop of the one that started it.
#
# With -Answers, each line also ends in answering, hung (its window left a message unanswered for 5 seconds, or Windows
# already counts it as not responding) or silent (it has no window to ask). Nothing here changes Studio in any way.
#
# desktop.mjs is the one caller for scripts; audio.ps1 and window.ps1 run it directly.
#
# -Program and -Hidden are for the tests of guard.ps1, which ask this about programs of their own.
param([switch] $Answers, [string] $Program = 'RobloxStudioBeta', [string] $Hidden = 'DeepbeltStudio')

$ErrorActionPreference = 'Stop'
if (-not (Get-Process $Program -ErrorAction SilentlyContinue)) { return }

if (-not ('StudioDesktop' -as [type])) {
	# desktop.mjs carries native.ps1 along and has already run it.
	if (-not (Get-Command Import-Native -ErrorAction SilentlyContinue)) { . "$PSScriptRoot\native.ps1" }
	Import-Native @'
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public static class StudioDesktop {
	delegate bool EachWindow(IntPtr window, IntPtr unused);
	[StructLayout(LayoutKind.Sequential)] struct Rect { public int Left, Top, Right, Bottom; }
	[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr OpenDesktop(string name, int flags, bool inherit, uint access);
	[DllImport("user32.dll")] static extern IntPtr GetThreadDesktop(uint thread);
	[DllImport("user32.dll", CharSet = CharSet.Unicode)]
	static extern bool GetUserObjectInformation(IntPtr thing, int what, StringBuilder text, int size, out int needed);
	[DllImport("user32.dll")] static extern bool EnumDesktopWindows(IntPtr desktop, EachWindow each, IntPtr unused);
	[DllImport("user32.dll")] static extern bool IsWindow(IntPtr window);
	[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
	[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
	[DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr window, out Rect rect);
	[DllImport("user32.dll")]
	static extern IntPtr SendMessageTimeout(IntPtr window, uint message, IntPtr a, IntPtr b, uint flags, uint wait, out IntPtr result);

	[StructLayout(LayoutKind.Sequential)] struct Basics { public IntPtr Exit, Block, Affinity, Priority, Id, Parent; }
	[DllImport("ntdll.dll")]
	static extern int NtQueryInformationProcess(IntPtr process, int what, ref Basics basics, int size, out int needed);

	static string Program, Hidden;
	// How long a window may take to answer: the time after which Windows itself calls a program not responding.
	const uint AnswerMs = 5000;

	// Which desktop a program's windows are on, from its threads. Windows only names a desktop this script has open, so
	// a thread on any other one, or with no windows of its own, says nothing.
	static string Whose(Process studio) {
		foreach (ProcessThread thread in studio.Threads) {
			IntPtr desktop = GetThreadDesktop((uint)thread.Id);
			if (desktop == IntPtr.Zero) continue;
			StringBuilder name = new StringBuilder(260);
			int needed;
			// UOI_NAME.
			if (!GetUserObjectInformation(desktop, 2, name, 520, out needed)) continue;
			if (name.ToString() == Hidden) return "hidden";
			if (name.ToString() == "Default") return "owner";
		}
		return "unknown";
	}

	// Whether the program that started a Studio is a Studio on the hidden desktop, and still runs.
	static bool IsFromHidden(Process studio) {
		Basics basics = new Basics();
		int needed;
		try {
			if (NtQueryInformationProcess(studio.Handle, 0, ref basics, Marshal.SizeOf(typeof(Basics)), out needed) != 0) return false;
			using (Process parent = Process.GetProcessById(basics.Parent.ToInt32())) {
				// Windows gives the id of a program that has ended to another one, which is then the younger of the two.
				return parent.ProcessName == studio.ProcessName && parent.StartTime <= studio.StartTime && Whose(parent) == "hidden";
			}
		} catch (ArgumentException) {
			return false;
		} catch (InvalidOperationException) {
			// One of the two ended while it was being looked at.
			return false;
		}
	}

	// Asks the biggest window a program has on a desktop to answer an empty message.
	static string Answer(IntPtr desktop, int process) {
		IntPtr best = IntPtr.Zero;
		long bestArea = -1;
		EnumDesktopWindows(desktop, delegate(IntPtr window, IntPtr unused) {
			uint owner;
			GetWindowThreadProcessId(window, out owner);
			if (owner != process || !IsWindowVisible(window)) return true;
			Rect rect;
			GetWindowRect(window, out rect);
			long area = (long)(rect.Right - rect.Left) * (rect.Bottom - rect.Top);
			if (area > bestArea) { bestArea = area; best = window; }
			return true;
		}, IntPtr.Zero);
		if (best == IntPtr.Zero) return "silent";
		IntPtr result;
		// WM_NULL, with SMTO_ABORTIFHUNG.
		if (SendMessageTimeout(best, 0, IntPtr.Zero, IntPtr.Zero, 2, AnswerMs, out result) != IntPtr.Zero) return "answering";
		// A window that was closed while it was asked can't answer either.
		return IsWindow(best) ? "hung" : "silent";
	}

	public static List<string> Find(bool answers, string program, string hiddenDesktop) {
		Program = program;
		Hidden = hiddenDesktop;
		// Stays open until this script's process ends. Zero when nothing runs on it, which is fine.
		IntPtr hidden = OpenDesktop(Hidden, 0, false, 0x10000000);
		List<string> lines = new List<string>();
		foreach (Process studio in Process.GetProcessesByName(Program)) {
			using (studio) {
				string whose = "unknown";
				try {
					// A Studio started a moment ago has no windows yet, so it is given two seconds to say.
					for (int i = 0; i < 10 && whose == "unknown"; i++) {
						if (i > 0) System.Threading.Thread.Sleep(200);
						studio.Refresh();
						if (studio.HasExited) break;
						if (hidden == IntPtr.Zero) hidden = OpenDesktop(Hidden, 0, false, 0x10000000);
						whose = Whose(studio);
						if (whose == "unknown" && IsFromHidden(studio)) whose = "hidden";
					}
					if (studio.HasExited) continue;
				} catch (InvalidOperationException) {
					// It ended while it was being looked at.
					continue;
				} catch (Win32Exception) { }
				string line = studio.Id + " " + whose;
				if (answers) line += " " + (whose == "unknown" ? "silent" : Answer(whose == "hidden" ? hidden : IntPtr.Zero, studio.Id));
				lines.Add(line);
			}
		}
		return lines;
	}
}
'@
}
[StudioDesktop]::Find($Answers, $Program, $Hidden)
