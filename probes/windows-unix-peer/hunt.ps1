# hunt.ps1 -TargetPid n -Go file [-Max m]: starts PING.EXE processes (kept
# running) until one gets the process id n, which a peer that has ended
# had; writes what happened to Go (probes/windows-unix-peer, check 2).
param([int]$TargetPid, [string]$Go, [int]$Max = 600)
$kept = New-Object System.Collections.Generic.List[System.Diagnostics.Process]
$hit = $null; $other = $null; $n = 0
$sw = [Diagnostics.Stopwatch]::StartNew()
while ($n -lt $Max -and $sw.Elapsed.TotalSeconds -lt 240) {
  $si = New-Object Diagnostics.ProcessStartInfo("$env:SystemRoot\System32\PING.EXE", "-n 900 127.0.0.1")
  $si.UseShellExecute = $false; $si.CreateNoWindow = $true; $si.RedirectStandardOutput = $true
  $p = [Diagnostics.Process]::Start($si); $n++
  if ($p.Id -eq $TargetPid) { $hit = $p; break }
  $kept.Add($p)
  if ($n % 25 -eq 0) {
    $q = Get-Process -Id $TargetPid -ErrorAction SilentlyContinue
    if ($q) { $other = $q; break }
  }
}
foreach ($p in $kept) { try { $p.Kill() } catch {} }
$who = "$env:USERDOMAIN\$env:USERNAME"
$ms = [int]$sw.Elapsed.TotalMilliseconds
if ($hit) { $msg = "process id $TargetPid taken again by PING.EXE of $who after $n new processes ($ms ms)" }
elseif ($other) { $msg = "process id $TargetPid taken again by $($other.ProcessName) (not ours) after $n new processes ($ms ms)" }
else { $msg = "process id $TargetPid not taken again in $n new processes ($ms ms)" }
$msg
Set-Content -Path $Go -Value $msg
