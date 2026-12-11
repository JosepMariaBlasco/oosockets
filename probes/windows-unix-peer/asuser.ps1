# asuser.ps1 -Exe file -Out file [-NoWait]: runs a program as the standard
# user oosprobe that run.sh made (password in OOSPROBE_PASS), with the
# arguments in ASUSER_ARGS (an environment variable, so that arguments that
# begin with "-" do not reach this script's own parameters), its output in
# Out and Out.err (probes/windows-unix-peer).
param([string]$Exe, [string]$Out, [switch]$NoWait)
$Arguments = $env:ASUSER_ARGS
$cred = New-Object System.Management.Automation.PSCredential('oosprobe',
          (ConvertTo-SecureString $env:OOSPROBE_PASS -AsPlainText -Force))
try {
  $p = Start-Process -FilePath $Exe -ArgumentList $Arguments -Credential $cred -WorkingDirectory 'C:\oosprobe' `
         -RedirectStandardOutput $Out -RedirectStandardError "$Out.err" -LoadUserProfile -PassThru -ErrorAction Stop
  "asuser: started process $($p.Id) as oosprobe: $Exe $Arguments"
  if (-not $NoWait) { $p.WaitForExit() }
} catch {
  "asuser: Start-Process -Credential failed: $($_.Exception.Message)"
  exit 1
}
