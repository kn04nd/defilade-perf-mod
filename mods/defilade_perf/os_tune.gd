extends RefCounted
## Windows scheduling for this game process, done once by a hidden PowerShell (Godot has no call for it):
##   - priority class ABOVE_NORMAL. The engine already gives its window that class, but the split's headless battle
##     process, the one that limits the simulation, runs at NORMAL (seen in Task Manager / Get-Process): this puts it
##     level with the window and ahead of background apps (browser, launcher, overlays);
##   - Windows power throttling ("EcoQoS") off for the process. A process with no window, like the split's headless
##     battle, counts as background to Windows, which may run it at lower clocks or on slower cores to save power.
## Not HIGH: that can starve the system's audio and input threads. Undone when the process ends.

const PS := "C:/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"


static func apply(pid: int, log_fn: Callable) -> void:
	if OS.get_name() != "Windows" or not FileAccess.file_exists(PS):
		return
	var script := """
$ErrorActionPreference = 'SilentlyContinue'
$p = Get-Process -Id %d
if ($p) { $p.PriorityClass = 'AboveNormal' }
Add-Type -Namespace DP -Name Native -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)] public struct PT { public uint Version; public uint ControlMask; public uint StateMask; }
[DllImport("kernel32.dll")] public static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
[DllImport("kernel32.dll")] public static extern bool SetProcessInformation(IntPtr h, int cls, ref PT info, int size);
[DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
'@
$h = [DP.Native]::OpenProcess(0x0200, $false, %d)
if ($h -ne [IntPtr]::Zero) {
  $s = New-Object DP.Native+PT
  $s.Version = 1; $s.ControlMask = 5; $s.StateMask = 0
  [void][DP.Native]::SetProcessInformation($h, 4, [ref]$s, 12)
  [void][DP.Native]::CloseHandle($h)
}
""" % [pid, pid]
	# -EncodedCommand (base64 of UTF-16LE) so no quoting of the script on the command line
	var args := PackedStringArray(["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass",
		"-EncodedCommand", Marshalls.raw_to_base64(script.to_utf16_buffer())])
	var child := OS.create_process(PS, args, false)
	if log_fn.is_valid():
		log_fn.call("process %d: priority above normal and power throttling off (helper pid %d)" % [pid, child])
