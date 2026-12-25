# Mutes or unmutes Roblox Studio in the Windows volume mixer (only Studio, nothing else).
# Usage: pwsh -NoProfile -File tools/studio/audio.ps1 mute | unmute | status | watch [-Minutes N]
# mute and watch only touch Studios that tests run hidden: one on the owner's screen keeps its sound.
# watch: keeps muting every Studio window, including new ones a multiplayer test opens, for N minutes (default 30).
param([Parameter(Mandatory = $true)][ValidateSet('mute', 'unmute', 'status', 'watch')][string]$Action, [int]$Minutes = 30)

. "$PSScriptRoot\native.ps1"
Import-Native @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;

namespace StudioAudio {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator { }

    [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator {
        int NotImpl1();
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    }

    [Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionManager2 {
        int NotImpl1();
        int NotImpl2();
        [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator sessions);
    }

    [Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionEnumerator {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetSession(int index, out IAudioSessionControl2 session);
    }

    [Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionControl2 {
        int NotImpl0();
        int NotImpl1();
        int NotImpl2();
        int NotImpl3();
        int NotImpl4();
        int NotImpl5();
        int NotImpl6();
        int NotImpl7();
        int NotImpl8();
        int NotImpl9();
        int NotImpl10();
        [PreserveSig] int GetProcessId(out uint pid);
    }

    [Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ISimpleAudioVolume {
        [PreserveSig] int SetMasterVolume(float level, ref Guid context);
        [PreserveSig] int GetMasterVolume(out float level);
        [PreserveSig] int SetMute(bool mute, ref Guid context);
        [PreserveSig] int GetMute(out bool mute);
    }

    public static class Mixer {
        // Returns one line per Studio audio session: "pid muted volume". Only those in `ours` get muted.
        public static List<string> Apply(string processName, int action, int[] ours) {
            var lines = new List<string>();
            var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
            IMMDevice device;
            Marshal.ThrowExceptionForHR(enumerator.GetDefaultAudioEndpoint(0, 1, out device));
            Guid iid = typeof(IAudioSessionManager2).GUID;
            object o;
            Marshal.ThrowExceptionForHR(device.Activate(ref iid, 23, IntPtr.Zero, out o));
            var manager = (IAudioSessionManager2)o;
            IAudioSessionEnumerator sessions;
            Marshal.ThrowExceptionForHR(manager.GetSessionEnumerator(out sessions));
            int count;
            sessions.GetCount(out count);
            for (int i = 0; i < count; i++) {
                IAudioSessionControl2 control;
                if (sessions.GetSession(i, out control) != 0) continue;
                uint pid;
                control.GetProcessId(out pid);
                string name = "";
                try { name = Process.GetProcessById((int)pid).ProcessName; } catch { }
                if (name.IndexOf(processName, StringComparison.OrdinalIgnoreCase) < 0) continue;
                var volume = (ISimpleAudioVolume)control;
                Guid none = Guid.Empty;
                if (action == 1 && Array.IndexOf(ours, (int)pid) >= 0) volume.SetMute(true, ref none);
                if (action == 2) volume.SetMute(false, ref none);
                bool muted; float level;
                volume.GetMute(out muted);
                volume.GetMasterVolume(out level);
                lines.Add(pid + " " + name + " muted=" + muted + " volume=" + level.ToString("0.00"));
            }
            return lines;
        }
    }
}
'@

# The Studios that tests run hidden, and the others: on the owner's screen, or not to be placed. desktop.ps1 says whose
# each one is. Only the ones it called hidden are muted, so one the owner opens a moment later keeps its sound.
function Get-Studios {
    # If it can't be told, nothing gets muted.
    $ErrorActionPreference = 'Stop'
    $told = @(& "$PSScriptRoot\desktop.ps1")
    @{
        Hidden = [int[]]@($told | Where-Object { $_ -match ' hidden$' } | ForEach-Object { ($_ -split ' ')[0] })
        Owners = [int[]]@($told | Where-Object { $_ -notmatch ' hidden$' } | ForEach-Object { ($_ -split ' ')[0] })
    }
}

if ($Action -eq 'watch') {
    $until = (Get-Date).AddMinutes($Minutes)
    while ((Get-Date) -lt $until) {
        try { [void][StudioAudio.Mixer]::Apply('RobloxStudio', 1, (Get-Studios).Hidden) } catch { }
        Start-Sleep -Milliseconds 400
    }
    Write-Output "watched for $Minutes minutes"
    return
}
$code = @{ status = 0; mute = 1; unmute = 2 }[$Action]
$studios = if ($Action -eq 'mute') { Get-Studios } else { @{ Hidden = [int[]]@(); Owners = [int[]]@() } }
$lines = [StudioAudio.Mixer]::Apply('RobloxStudio', $code, $studios.Hidden)
if ($lines.Count -eq 0) { Write-Output 'no Roblox Studio audio session found (Studio not running, or it has made no sound yet)' }
else { $lines | ForEach-Object { Write-Output $_ } }
if ($studios.Owners.Count -gt 0) {
    Write-Output "Studio is on the owner's screen: left alone"
    exit 4
}
