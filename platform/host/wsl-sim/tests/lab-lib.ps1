# Utilidades de prueba del laboratorio WSL (cliente Windows). Dot-source: . .\lab-lib.ps1
$Script:Lab = @{
  Admin = 'https://admin.int.localtest.me:8443'
  Ca    = Join-Path $HOME '.lab-server\caddy-root.crt'
  Jar   = Join-Path $env:TEMP 'lab-admin-cookies.txt'
  Cred  = Join-Path $HOME '.lab-server\credentials.txt'
}
function Get-LabCred { $h=@{}; Get-Content $Lab.Cred | ? { $_ -notmatch '^#' -and $_ -match '=' } | % { $k,$v = $_ -split '=',2; $h[$k]=$v }; $h }
function Invoke-LabCurl { # curl.exe contra el laboratorio (CA de Caddy, sin comprobacion de revocacion de schannel)
  & curl.exe -s --ssl-no-revoke --cacert $Lab.Ca @args
}
function Connect-LabAdmin {
  $cred = Get-LabCred
  $f = Join-Path $env:TEMP 'lab-login.json'; [IO.File]::WriteAllText($f, (@{password=$cred.panel_admin_password} | ConvertTo-Json -Compress))
  $r = Invoke-LabCurl -c $Lab.Jar -H "Origin: $($Lab.Admin)" -H 'Content-Type: application/json' --data "@$f" "$($Lab.Admin)/api/administration/v1/session" | ConvertFrom-Json
  Remove-Item $f -Force; $Lab.Csrf = $r.csrfToken; $r.user
}
function Invoke-LabApi { # Invoke-LabApi METHOD /ruta [-Body obj] -> objeto JSON (o texto)
  param([string]$Method, [string]$Path, $Body, [string]$Key = [guid]::NewGuid().ToString())
  $a = @('-X', $Method, '-b', $Lab.Jar, '-H', "Origin: $($Lab.Admin)", '-H', "X-CSRF-Token: $($Lab.Csrf)", '-H', "Idempotency-Key: $Key")
  if ($null -ne $Body) { $f = Join-Path $env:TEMP 'lab-body.json'; [IO.File]::WriteAllText($f, ($Body | ConvertTo-Json -Compress)); $a += @('-H','Content-Type: application/json','--data',"@$f") }
  $out = Invoke-LabCurl @a -w "`n%{http_code}" "$($Lab.Admin)/api/administration/v1$Path"
  $code = ($out -split "`n")[-1]; $txt = ($out -split "`n" | Select-Object -SkipLast 1) -join "`n"
  $obj = $null; try { $obj = $txt | ConvertFrom-Json } catch { $obj = $txt }
  [pscustomobject]@{ Status = [int]$code; Body = $obj }
}
function Wait-LabOperation { # espera a que la operacion termine; devuelve la operacion
  param([string]$App, [string]$Env, [string]$Id, [int]$TimeoutSec = 300)
  $t = [Diagnostics.Stopwatch]::StartNew()
  while ($t.Elapsed.TotalSeconds -lt $TimeoutSec) {
    $r = Invoke-LabApi GET "/apps/$App/environments/$Env/operations/$Id"
    if ($r.Body.status -in 'succeeded','failed') { return $r.Body }
    Start-Sleep 2
  }
  throw "operacion $Id sin terminar en ${TimeoutSec}s"
}