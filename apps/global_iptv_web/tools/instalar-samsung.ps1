# Assina e instala a Global IPTV numa TV Samsung em modo de programador.
# Uso (PowerShell, na pasta onde descompactou o zip):
#   .\instalar-samsung.ps1 -TvIp 192.168.1.50 -Perfil GlobalIPTV
# Requisitos: Tizen Studio (ou só a CLI) com a extensão Samsung, e um perfil de
# certificado Samsung criado no Certificate Manager com o DUID desta TV.
param(
  [Parameter(Mandatory = $true)][string]$TvIp,
  [Parameter(Mandatory = $true)][string]$Perfil,
  [string]$TizenHome = "",
  [string]$Pasta = (Join-Path $PSScriptRoot "tizen")
)
$ErrorActionPreference = "Stop"
if (-not $TizenHome) {
  # A instalação com as extensões Samsung pode estar em C: ou D:; usa a que tem o Certificate Manager.
  $TizenHome = @("C:\tizen-studio", "D:\tizen-studio", (Join-Path $env:USERPROFILE "tizen-studio")) |
    Where-Object { Test-Path (Join-Path $_ "tools\certificate-manager") } | Select-Object -First 1
  if (-not $TizenHome) { $TizenHome = "C:\tizen-studio" }
}
Write-Host "Tizen Studio: $TizenHome"
$tizen = Join-Path $TizenHome "tools\ide\bin\tizen.bat"
$sdb = Join-Path $TizenHome "tools\sdb.exe"
foreach ($f in @($tizen, $sdb)) {
  if (-not (Test-Path $f)) { throw "Não encontrei $f. Indique a pasta do Tizen Studio com -TizenHome." }
}
if (-not (Test-Path (Join-Path $Pasta "config.xml"))) { throw "Não encontrei a app em $Pasta." }

Write-Host "1/4 A ligar à TV $TvIp ..." -ForegroundColor Cyan
& $sdb connect $TvIp
$linha = (& $sdb devices | Select-String $TvIp | Select-Object -First 1)
if (-not $linha) { throw "A TV não respondeu. Confirme o modo de programador e o IP do PC na TV." }
$alvo = ($linha.ToString() -split "\s+")[-1]
if (-not $alvo -or $alvo -eq "device") { $alvo = ($linha.ToString() -split "\s+")[0] }
Write-Host "    TV: $alvo"

Write-Host "2/4 A assinar com o perfil $Perfil ..." -ForegroundColor Cyan
Get-ChildItem $Pasta -Filter *.wgt | Remove-Item -Force
& $tizen package -t wgt -s $Perfil -- $Pasta
$wgt = Get-ChildItem $Pasta -Filter *.wgt | Select-Object -First 1
if (-not $wgt) { throw "A assinatura falhou. Veja o perfil no Certificate Manager." }
# O nome vem do <name> do config.xml ("Global IPTV.wgt"); com espaço a instalação falha na TV.
$nome = "GlobalIPTV.wgt"
if ($wgt.Name -ne $nome) {
  Remove-Item (Join-Path $Pasta $nome) -Force -ErrorAction SilentlyContinue
  $wgt = Rename-Item $wgt.FullName $nome -PassThru
}

Write-Host "3/4 A instalar $($wgt.Name) ..." -ForegroundColor Cyan
$saida = (& $tizen install -n $wgt.Name -t $alvo -- $Pasta 2>&1 | Out-String)
Write-Host $saida
if ($saida -match "Failed|failed|error") {
  Write-Host "    A tentar com o instalador da TV ..." -ForegroundColor Yellow
  $remoto = "/home/owner/share/tmp/sdk_tools/tmp/$nome"
  & $sdb -s $alvo push $wgt.FullName $remoto
  $saida = (& $sdb -s $alvo shell 0 vd_appinstall GlbIPTV001.GlobalIPTV $remoto 2>&1 | Out-String)
  Write-Host $saida
  if ($saida -notmatch "100%|completed|success") { throw "A TV recusou a instalação. Desinstale a versão anterior na TV (Apps > Global IPTV > Eliminar) e repita." }
}

Write-Host "4/4 A abrir a app ..." -ForegroundColor Cyan
& $tizen run -p GlbIPTV001.GlobalIPTV -t $alvo
Write-Host "Feito. A app 'Global IPTV' fica na lista de apps da TV." -ForegroundColor Green
