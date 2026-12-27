# Instala a Global IPTV numa TV LG (webOS) em modo de programador.
# Uso (PowerShell, na pasta onde descompactou o zip):
#   .\instalar-lg.ps1 -TvIp 192.168.1.60 -Frase ABC123
# -Frase: a "Passphrase" que a app Developer Mode mostra na TV (só na 1.ª vez).
# Requisitos: Node.js e a CLI da LG (o script instala-a: npm i -g @webos-tools/cli).
param(
  [Parameter(Mandatory = $true)][string]$TvIp,
  [string]$Frase = "",
  [string]$Nome = "tvlg",
  [string]$Pacote = ""
)
$ErrorActionPreference = "Stop"
if (-not $Pacote) { $Pacote = (Get-ChildItem $PSScriptRoot -Filter "cv.globaliptv.tv_*.ipk" | Sort-Object Name -Descending | Select-Object -First 1).FullName }
if (-not $Pacote -or -not (Test-Path $Pacote)) { throw "Não encontrei o .ipk ao lado deste script." }

if (-not (Get-Command ares-install -ErrorAction SilentlyContinue)) {
  if (-not (Get-Command npm -ErrorAction SilentlyContinue)) { throw "Falta o Node.js (https://nodejs.org). Instale e volte a correr." }
  Write-Host "0/4 A instalar a CLI da LG ..." -ForegroundColor Cyan
  npm install -g @webos-tools/cli
}

Write-Host "1/4 A registar a TV $TvIp ..." -ForegroundColor Cyan
$existe = (ares-setup-device --list | Select-String "^$Nome\s")
$info = "{'host':'$TvIp','port':'9922','username':'prisoner'}"
if ($existe) { ares-setup-device --modify $Nome --info $info } else { ares-setup-device --add $Nome --info $info }

Write-Host "2/4 A obter a chave da TV ..." -ForegroundColor Cyan
if ($Frase) {
  ares-novacom --device $Nome --getkey
  Write-Host "    Se pedir a passphrase, escreva: $Frase"
} else {
  Write-Host "    (sem -Frase: usa a chave já obtida antes)"
}

Write-Host "3/4 A instalar $([IO.Path]::GetFileName($Pacote)) ..." -ForegroundColor Cyan
ares-install --device $Nome $Pacote
if ($LASTEXITCODE -ne 0) {
  # TVs recentes (ex.: webOS 25) têm um SSH antigo que só aceita ssh-rsa e a
  # CLI da LG falha com "All configured authentication methods failed".
  # Plano B: o ssh do Windows com ssh-rsa ligado + serviço de instalação da TV.
  Write-Host "    A CLI falhou; a tentar pelo ssh do Windows (pede a passphrase da chave) ..." -ForegroundColor Yellow
  $chave = Join-Path $env:USERPROFILE ".ssh\$($Nome)_webos"
  if (-not (Test-Path $chave)) { throw "Não encontrei a chave $chave. Corra de novo com -Frase." }
  $op = @("-i", $chave, "-P", "9922", "-o", "HostKeyAlgorithms=+ssh-rsa", "-o", "PubkeyAcceptedAlgorithms=+ssh-rsa", "-o", "StrictHostKeyChecking=no")
  $nomeIpk = [IO.Path]::GetFileName($Pacote)
  & scp -O @op $Pacote "prisoner@$($TvIp):/media/developer/temp/$nomeIpk"
  if ($LASTEXITCODE -ne 0) { throw "Não consegui enviar o pacote. Confirme Dev Mode ON e Key Server ligado." }
  $opSsh = @("-i", $chave, "-p", "9922", "-o", "HostKeyAlgorithms=+ssh-rsa", "-o", "PubkeyAcceptedAlgorithms=+ssh-rsa", "-o", "StrictHostKeyChecking=no")
  # Os comandos vão num ficheiro .sh (evita as aspas do PowerShell no ssh).
  $sh = Join-Path $env:TEMP "instalar-globaliptv.sh"
  $linhas = @(
    "luna-send-pub -i -f luna://com.webos.appInstallService/dev/install '{`"id`":`"cv.globaliptv.tv`",`"ipkUrl`":`"/media/developer/temp/$nomeIpk`",`"subscribe`":true}' &",
    "sleep 25; kill `$! 2>/dev/null",
    "rm -f /media/developer/temp/$nomeIpk /media/developer/temp/instalar-globaliptv.sh",
    "luna-send-pub -n 1 luna://com.webos.applicationManager/launch '{`"id`":`"cv.globaliptv.tv`"}'"
  )
  [IO.File]::WriteAllText($sh, ($linhas -join "`n") + "`n")
  & scp -O @op $sh "prisoner@$($TvIp):/media/developer/temp/instalar-globaliptv.sh"
  & ssh @opSsh "prisoner@$TvIp" "sh /media/developer/temp/instalar-globaliptv.sh"
  if ($LASTEXITCODE -ne 0) { throw "A instalação pelo ssh falhou." }
  Write-Host "Pronto (instalada pelo ssh)." -ForegroundColor Green
  Write-Host "Nota: renove o modo de programador na app Developer Mode (Extend) antes de expirar, ou a app é apagada." -ForegroundColor Green
  return
}

Write-Host "4/4 A abrir a app ..." -ForegroundColor Cyan
ares-launch --device $Nome cv.globaliptv.tv
Write-Host "Pronto. Nota: renove o modo de programador na app Developer Mode (Extend) antes de expirar, ou a app é apagada." -ForegroundColor Green
