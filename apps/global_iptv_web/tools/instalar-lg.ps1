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
if ($LASTEXITCODE -ne 0) { throw "A instalação falhou. Confirme que a app Developer Mode está ligada (Dev Mode Status: ON) e o IP." }

Write-Host "4/4 A abrir a app ..." -ForegroundColor Cyan
ares-launch --device $Nome cv.globaliptv.tv
Write-Host "Pronto. Nota: o modo de programador da LG expira ao fim de 50 horas; renove na app Developer Mode (Extend)." -ForegroundColor Green
