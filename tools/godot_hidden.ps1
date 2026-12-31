# Runs Godot with a real renderer but nothing on screen: the window lives on a
# separate Windows desktop, so it never shows, takes focus or plays sound.
# Use it for every screenshot, capture or bench script.
#
#   powershell -ExecutionPolicy Bypass -File tools/godot_hidden.ps1 [-TimeoutSec 90] res://tools/capture_m15.gd C:/tmp/shots
#
# The first argument is the -s script, the rest reach it after "--".
#
# -Command runs any other command line on that desktop, for example the benchmark:
#   tools/godot_hidden.ps1 -TimeoutSec 900 -Command "node tools/perf-bench.mjs --suite=quick --godot=D:/tools/godot/Godot_v4.8-stable_win64_console.exe"
param(
	[int]$TimeoutSec = 90,
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { "D:\tools\godot\Godot_v4.8-stable_win64_console.exe" }),
	[string]$EngineArgs = "",
	[string]$Command = "",
	[Parameter(Position = 0)][string]$Script = "",
	[Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)
$ErrorActionPreference = "Stop"
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class HiddenDesktop {
	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
	struct STARTUPINFO { public int cb; public string r1; public string desktop; public string title;
		public int x, y, w, h, cx, cy, fill, flags; public short show, r2; public IntPtr r3, i, o, e; }
	[StructLayout(LayoutKind.Sequential)]
	struct PROCESS_INFORMATION { public IntPtr process, thread; public int pid, tid; }
	[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern IntPtr CreateDesktop(string name, IntPtr dev, IntPtr mode, int flags, uint access, IntPtr attr);
	[DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
	[DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
	[DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out int code);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern bool CreateProcess(string app, string cmd, IntPtr pa, IntPtr ta, bool inherit, uint flags,
		IntPtr env, string dir, ref STARTUPINFO si, out PROCESS_INFORMATION pi);
	// Returns the exit code, or 124 after killing a run that took too long.
	public static int Run(string cmd, string dir, int timeoutMs) {
		string name = "godot_hidden_" + System.Diagnostics.Process.GetCurrentProcess().Id;
		IntPtr desk = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
		if (desk == IntPtr.Zero) throw new System.ComponentModel.Win32Exception();
		try {
			STARTUPINFO si = new STARTUPINFO();
			si.cb = Marshal.SizeOf(si);
			si.desktop = name;
			PROCESS_INFORMATION pi;
			// CREATE_NO_WINDOW | IDLE_PRIORITY_CLASS
			if (!CreateProcess(null, cmd, IntPtr.Zero, IntPtr.Zero, false, 0x08000000 | 0x40, IntPtr.Zero, dir, ref si, out pi))
				throw new System.ComponentModel.Win32Exception();
			int code = 124;
			if (WaitForSingleObject(pi.process, (uint)timeoutMs) == 0) GetExitCodeProcess(pi.process, out code);
			else {
				var kill = new System.Diagnostics.ProcessStartInfo("taskkill", "/T /F /PID " + pi.pid);
				kill.UseShellExecute = false; kill.CreateNoWindow = true;
				System.Diagnostics.Process.Start(kill).WaitForExit();
			}
			CloseHandle(pi.process); CloseHandle(pi.thread);
			return code;
		} finally { CloseDesktop(desk); }
	}
}
'@
$game = (Resolve-Path (Join-Path $PSScriptRoot "..\game")).Path
$log = Join-Path ([IO.Path]::GetTempPath()) "godot_hidden_$PID.log"
$tail = ($Rest | ForEach-Object { '"' + $_ + '"' }) -join " "
$cmd = "cmd.exe /d /s /c `"`"$Godot`" --path . --rendering-driver opengl3 --audio-driver Dummy $EngineArgs -s $Script -- $tail > `"$log`" 2>&1`""
$dir = $game
if ($Command) {
	$cmd = "cmd.exe /d /s /c `"$Command > `"$log`" 2>&1`""
	$dir = Split-Path $game -Parent
} elseif (-not $Script) { throw "Name a script or a -Command." }
$code = [HiddenDesktop]::Run($cmd, $dir, $TimeoutSec * 1000)
Get-Content $log
Remove-Item $log -Confirm:$false
if ($code -eq 124) { Write-Output "TIMED OUT after $TimeoutSec s" }
exit $code
