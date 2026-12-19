# Assina e instala a Global IPTV numa TV Samsung em modo de programador.
# Uso (PowerShell, na pasta onde descompactou o zip):
#   .\instalar-samsung.ps1 -TvIp 192.168.1.50 -Perfil GlobalIPTV
# Requisitos: Tizen Studio (ou só a CLI) com a extensão Samsung, e um perfil de
# certificado Samsung criado no Certificate Manager com o DUID desta TV.
param(
  [Parameter(Mandatory = $true)][string]$TvIp,
  [Parameter(Mandatory = $true)][string]$Perfil,
  [string]$TizenHome = "D:\tizen-studio",
  [string]$Pasta = (Join-Path $PSScriptRoot "tizen")
)
$ErrorActionPreference = "Stop"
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

Write-Host "3/4 A instalar $($wgt.Name) ..." -ForegroundColor Cyan
& $tizen install -n $wgt.Name -t $alvo -- $Pasta

Write-Host "4/4 A abrir a app ..." -ForegroundColor Cyan
& $tizen run -p GlbIPTV001.GlobalIPTV -t $alvo
Write-Host "Feito. A app 'Global IPTV' fica na lista de apps da TV." -ForegroundColor Green
