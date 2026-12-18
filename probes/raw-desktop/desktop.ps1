# desktop.ps1: P12 (f) with a real user. Makes the standard user oosraw and
# runs probe.exe (probes/raw/probe.c, compiled in the workspace's root) as
# that user, so that its part without rights runs under a token that never
# had the administrators' group, besides the restricted token probe.exe makes
# itself; whoami /groups shows the user's groups. Rony's answer of 18/12/2026;
# probes/raw-desktop/README.md.
$ErrorActionPreference = 'Stop'
$os = Get-CimInstance Win32_OperatingSystem
"system: $($os.Caption) $($os.Version), $env:PROCESSOR_ARCHITECTURE, product type $($os.ProductType) (1 workstation, 3 server)"
$pass = 'Oos-Raw-' + [guid]::NewGuid().ToString('N').Substring(0, 12) + '!x'
$secure = ConvertTo-SecureString $pass -AsPlainText -Force
New-LocalUser -Name oosraw -Password $secure -PasswordNeverExpires | Out-Null
Add-LocalGroupMember -Group Users -Member oosraw
New-Item -ItemType Directory -Force C:\oosraw | Out-Null
Copy-Item probe.exe C:\oosraw\
icacls C:\oosraw /grant 'Everyone:(OI)(CI)F' /T /Q | Out-Null
$cred = New-Object System.Management.Automation.PSCredential('oosraw', $secure)

function AsUser([string]$Exe, [string]$Arguments, [string]$Out)
{
  try {
    $p = Start-Process -FilePath $Exe -ArgumentList $Arguments -Credential $cred -WorkingDirectory C:\oosraw `
           -RedirectStandardOutput $Out -RedirectStandardError "$Out.err" -LoadUserProfile -PassThru
  } catch {
    "Start-Process -Credential failed: $($_.Exception.Message)"
    return
  }
  if (-not $p.WaitForExit(180000)) { "still running after 180 s: stopped"; $p.Kill() }
  Get-Content $Out
  if ((Test-Path "$Out.err") -and (Get-Item "$Out.err").Length -gt 0) { "standard error:"; Get-Content "$Out.err" }
}

"--- whoami /groups, as oosraw"
AsUser 'C:\Windows\System32\whoami.exe' '/groups' 'C:\oosraw\groups.txt'
"--- probe.exe 1.1.1.1, as oosraw"
AsUser 'C:\oosraw\probe.exe' '1.1.1.1' 'C:\oosraw\probe.txt'
