# hunt.ps1 -TargetPid n -Go file [-Max m] | -Control -Go file: starts
# PING.EXE processes until one gets the process id n, which a peer that
# has ended had, and leaves that one running; at most 400 of them run at a
# time (the oldest is ended for each new one), m in all, 150 s at most.
# Writes what happened to Go. -Control: first starts and ends a process of
# its own, which nobody connected to, and hunts its id: how soon Windows
# gives an id again at all (probes/windows-unix-peer, check 2).
param([int]$TargetPid, [string]$Go, [int]$Max = 3000, [switch]$Control)
function Start-Ping([string]$count) {
  $si = New-Object Diagnostics.ProcessStartInfo("$env:SystemRoot\System32\PING.EXE", "-n $count 127.0.0.1")
  $si.UseShellExecute = $false; $si.CreateNoWindow = $true; $si.RedirectStandardOutput = $true
  return [Diagnostics.Process]::Start($si)
}
if ($Control) {
  $c = Start-Ping 1
  $c.WaitForExit(); $TargetPid = $c.Id; $c.Dispose()
  "control: process $TargetPid started and ended; nobody connected to it"
}
$alive = New-Object System.Collections.Generic.Queue[System.Diagnostics.Process]
$hit = $null; $other = $null; $n = 0
$sw = [Diagnostics.Stopwatch]::StartNew()
while ($n -lt $Max -and $sw.Elapsed.TotalSeconds -lt 150) {
  $p = Start-Ping 900; $n++
  if ($p.Id -eq $TargetPid) { $hit = $p; break }
  $alive.Enqueue($p)
  if ($alive.Count -gt 400) { $o = $alive.Dequeue(); try { $o.Kill(); $o.WaitForExit() } catch {}; $o.Dispose() }
  if ($n % 25 -eq 0) {
    $q = Get-Process -Id $TargetPid -ErrorAction SilentlyContinue
    if ($q) { $other = $q; break }
  }
}
foreach ($p in $alive) { try { $p.Kill() } catch {} }
$who = "$env:USERDOMAIN\$env:USERNAME"
$ms = [int]$sw.Elapsed.TotalMilliseconds
if ($hit) { $msg = "process id $TargetPid taken again by PING.EXE of $who after $n new processes ($ms ms)" }
elseif ($other) { $msg = "process id $TargetPid taken again by $($other.ProcessName) (not ours) after $n new processes ($ms ms)" }
else { $msg = "process id $TargetPid not taken again in $n new processes ($ms ms)" }
$msg
Set-Content -Path $Go -Value $msg
