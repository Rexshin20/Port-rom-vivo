# =============================================================================
#  fetch_donor.ps1  -  Pulihkan donor GSI (file besar tidak masuk Git)
#  Pakai: powershell -NoProfile -ExecutionPolicy Bypass -File .\fetch_donor.ps1
# =============================================================================
[CmdletBinding()]
param(
    [string]$OutDir = 'D:\VivoY91_Port\3_Donor_ROM'
)
$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force $OutDir | Out-Null

$name    = 'system-arm64-aonly-vanilla-nosu_v123.img.xz'
$sparse  = 'system-arm64-aonly-vanilla-nosu_v123.img'
$raw     = 'donor_system_raw.img'
$url     = "https://github.com/phhusson/treble_experimentations/releases/download/v123/$name"
$shaXz   = '4AE137AB6B02F8DACAED920C57E3D8877E2A382D843B093FACAE0B9B687C3AB4'
$shaRaw  = 'F894B55669E9F36376E98E7A65B601BD561ADE4D1E886CE2DD386A1B6B0ACC2A'
$sevenZip = 'D:\VivoY91_Port\1_Tools\7zip\Files\7-Zip\7z.exe'
$simg2img = 'D:\VivoY91_Port\1_Tools\imgtools\simg2img.exe'

function Step([string]$m) { Write-Host "`n== $m" -ForegroundColor Cyan }
function Ok([string]$m)   { Write-Host "   [OK] $m" -ForegroundColor Green }
function Bad([string]$m)  { Write-Host "   [X] $m"  -ForegroundColor Red; exit 1 }

Step '1/4 Unduh arsip donor'
$xz = Join-Path $OutDir $name
if ((Test-Path -LiteralPath $xz) -and ((Get-FileHash -LiteralPath $xz -Algorithm SHA256).Hash -eq $shaXz)) {
    Ok 'arsip sudah ada & hash cocok, lewati unduhan'
} else {
    & curl.exe -L -C - --retry 10 --retry-all-errors --retry-delay 3 -o $xz $url
    if (-not (Test-Path -LiteralPath $xz)) { Bad 'unduhan gagal' }
    $h = (Get-FileHash -LiteralPath $xz -Algorithm SHA256).Hash
    if ($h -ne $shaXz) { Bad "sha256 tidak cocok: $h" }
    Ok ("terunduh {0:N0} MB, sha256 cocok" -f ((Get-Item -LiteralPath $xz).Length / 1MB))
}

Step '2/4 Ekstrak .xz -> sparse image'
if (-not (Test-Path -LiteralPath $sevenZip)) { Bad "7z tidak ada: $sevenZip" }
& $sevenZip x -y -o$OutDir $xz | Out-Null
$sp = Join-Path $OutDir $sparse
if (-not (Test-Path -LiteralPath $sp)) { Bad 'hasil ekstrak tidak ditemukan' }
Ok ("sparse = {0:N0} MB" -f ((Get-Item -LiteralPath $sp).Length / 1MB))

Step '3/4 Konversi sparse -> raw ext4'
if (-not (Test-Path -LiteralPath $simg2img)) { Bad "simg2img tidak ada: $simg2img" }
$rawPath = Join-Path $OutDir $raw
& $simg2img $sp $rawPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $rawPath)) { Bad 'simg2img gagal' }
Ok ("raw = {0:N2} GB" -f ((Get-Item -LiteralPath $rawPath).Length / 1GB))

Step '4/4 Verifikasi'
$h2 = (Get-FileHash -LiteralPath $rawPath -Algorithm SHA256).Hash
if ($h2 -ne $shaRaw) { Write-Host "   [!] sha256 raw beda dari referensi: $h2" -ForegroundColor Yellow }
else { Ok 'sha256 raw cocok dengan referensi' }
Write-Host "`nSelesai. Lanjut ke Fase 3." -ForegroundColor Cyan
