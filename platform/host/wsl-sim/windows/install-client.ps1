<#
 Cliente Windows del laboratorio WSL (simula el equipo del administrador en la tailnet). Idempotente, sin admin.
   - clave SSH ed25519 sin passphrase (solo simulacion) en ~\.ssh\id_ed25519_lab
   - alias `lab-server` en ~\.ssh\config (puerto 2222 en localhost)
   - tarea programada "lab-server-keepalive": mantiene viva la distro (WSL la apaga ~15 s tras la ultima sesion)
   - exporta la CA local de Caddy a ~\.lab-server\caddy-root.crt (para curl --cacert / Playwright)
 Uso: powershell -ExecutionPolicy Bypass -File install-client.ps1 [-Distro Debian] [-ExportCa]
#>
param([string]$Distro = 'Debian', [string]$LabUser = 'admin', [switch]$ExportCa)
$ErrorActionPreference = 'Stop'
$ssh = Join-Path $HOME '.ssh'; New-Item -ItemType Directory -Force $ssh, (Join-Path $HOME '.lab-server') | Out-Null
$key = Join-Path $ssh 'id_ed25519_lab'
if (-not (Test-Path $key)) { ssh-keygen -t ed25519 -N '""' -C lab-server-sim -f $key | Out-Null }
$cfg = Join-Path $ssh 'config'
if (-not (Test-Path $cfg) -or -not (Select-String -Path $cfg -Pattern '^Host lab-server$' -Quiet)) {
  Add-Content $cfg @"

Host lab-server
    HostName 127.0.0.1
    Port 2222
    User $LabUser
    IdentityFile $($key -replace '\\','/')
    IdentitiesOnly yes
    StrictHostKeyChecking accept-new
"@
}
$act = New-ScheduledTaskAction -Execute 'wsl.exe' -Argument "-d $Distro -u root --exec /bin/sleep infinity"
$trg = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$set = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -Hidden
Register-ScheduledTask -TaskName 'lab-server-keepalive' -Action $act -Trigger $trg -Settings $set -Force | Out-Null
if ((Get-ScheduledTask lab-server-keepalive).State -ne 'Running') { Start-ScheduledTask lab-server-keepalive }
if ($ExportCa) {
  $out = Join-Path $HOME '.lab-server\caddy-root.crt'
  wsl.exe -d $Distro -u root -- cat /srv/data/platform/caddy/data/caddy/pki/authorities/local/root.crt | Set-Content -Encoding ascii $out
  Write-Host "CA de Caddy en $out"
}
Write-Host "Clave publica para bootstrap.sh --admin-key-file:"; Get-Content "$key.pub"