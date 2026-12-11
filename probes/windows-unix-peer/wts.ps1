# wts.ps1 -TargetPid n: what this user can learn of process n's user, three
# ways: OpenProcess and OpenProcessToken (what ooSockets' peerUser does),
# WTSEnumerateProcessesEx (level 1, every session), and WMI's GetOwner
# (probes/windows-unix-peer, check 3).
param([int]$TargetPid)
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class W {
  [StructLayout(LayoutKind.Sequential)]
  public struct PI {
    public int SessionId; public int ProcessId;
    public IntPtr pProcessName; public IntPtr pUserSid;
    public int NumberOfThreads; public int HandleCount;
    public int PagefileUsage; public int PeakPagefileUsage;
    public int WorkingSetSize; public int PeakWorkingSetSize;
    public long UserTime; public long KernelTime;
  }
  [DllImport("wtsapi32.dll", SetLastError=true)]
  public static extern bool WTSEnumerateProcessesExW(IntPtr server, ref int level, int session, out IntPtr info, out int count);
  [DllImport("wtsapi32.dll", SetLastError=true)]
  public static extern bool WTSFreeMemoryExW(int type, IntPtr memory, int count);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern IntPtr OpenProcess(int access, bool inherit, int pid);
  [DllImport("advapi32.dll", SetLastError=true)]
  public static extern bool OpenProcessToken(IntPtr process, int access, out IntPtr token);
  [DllImport("kernel32.dll")]
  public static extern bool CloseHandle(IntPtr h);
}
"@
$wh = "$env:SystemRoot\System32\whoami.exe"
$me = (& $wh)
$il = ((& $wh /groups) | Select-String 'Mandatory Label') -replace '\s{2,}', ' '
"wts.ps1 as $me ($il), process $TargetPid"
$h = [W]::OpenProcess(0x1000, $false, $TargetPid)          # PROCESS_QUERY_LIMITED_INFORMATION
if ($h -eq [IntPtr]::Zero) {
  "  OpenProcess: error $([Runtime.InteropServices.Marshal]::GetLastWin32Error())"
} else {
  $t = [IntPtr]::Zero
  if ([W]::OpenProcessToken($h, 8, [ref]$t)) { "  OpenProcess and OpenProcessToken: ok"; [void][W]::CloseHandle($t) }
  else { "  OpenProcess ok, OpenProcessToken: error $([Runtime.InteropServices.Marshal]::GetLastWin32Error())" }
  [void][W]::CloseHandle($h)
}
$level = 1; $ptr = [IntPtr]::Zero; $count = 0
if ([W]::WTSEnumerateProcessesExW([IntPtr]::Zero, [ref]$level, -2, [ref]$ptr, [ref]$count)) {
  $size = [Runtime.InteropServices.Marshal]::SizeOf([type][W+PI])
  $found = $false
  for ($i = 0; $i -lt $count; $i++) {
    $pi = [Runtime.InteropServices.Marshal]::PtrToStructure([IntPtr]($ptr.ToInt64() + $i * $size), [type][W+PI])
    if ($pi.ProcessId -ne $TargetPid) { continue }
    $found = $true
    $name = [Runtime.InteropServices.Marshal]::PtrToStringUni($pi.pProcessName)
    if ($pi.pUserSid -eq [IntPtr]::Zero) { "  WTSEnumerateProcessesEx: $name, no SID given" }
    else {
      $sid = New-Object Security.Principal.SecurityIdentifier($pi.pUserSid)
      try { $acct = $sid.Translate([Security.Principal.NTAccount]).Value } catch { $acct = '(no name)' }
      "  WTSEnumerateProcessesEx: $name, user $acct, SID $($sid.Value)"
    }
  }
  if (-not $found) { "  WTSEnumerateProcessesEx: process $TargetPid is not among the $count listed" }
  [void][W]::WTSFreeMemoryExW(1, $ptr, $count)
} else {
  "  WTSEnumerateProcessesEx: error $([Runtime.InteropServices.Marshal]::GetLastWin32Error())"
}
try {
  $o = Get-CimInstance Win32_Process -Filter "ProcessId=$TargetPid" -ErrorAction Stop | Invoke-CimMethod -MethodName GetOwner -ErrorAction Stop
  "  WMI GetOwner: ReturnValue $($o.ReturnValue), $($o.Domain)\$($o.User)"
} catch { "  WMI GetOwner: $($_.Exception.Message)" }
