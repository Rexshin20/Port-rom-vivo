# =============================================================================
#  get_stock_firmware.ps1  -  Unduh firmware PD1818EF dengan resume + ekstrak
#  Windows Native (curl.exe + tar.exe). TIDAK memakai WSL/Linux.
#
#  Pemakaian:
#    .\get_stock_firmware.ps1 -Url "<link langsung>"
#    .\get_stock_firmware.ps1 -Url "<link>" -FileName "PD1818EF_EX_A_1.10.12_sdm439_split.tar.gz"
#    .\get_stock_firmware.ps1 -List          (tampilkan daftar target yang dikenal)
# =============================================================================
[CmdletBinding()]
param(
    [string]$Url,
    [string]$FileName,
    [string]$OutDir = 'D:\VivoY91_Port\2_Stock_QFIL',
    [switch]$List,
    [switch]$Extract
)

$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force $OutDir | Out-Null

$known = @(
    @{ build = 'PD1818EF_EX_A_1.10.12'; size = '2.80 GB'; note = 'paling umum, 9008 split'; file = 'PD1818EF_EX_A_1.10.12_vivo_qcom_LA.UM.6.6.2.r1-04200-89xx.0_sdm439_split.tar.gz' },
    @{ build = 'PD1818EF_EX_A_1.8.12';  size = '2.91 GB'; note = 'stabil'; file = 'PD1818EF_EX_A_1.8.12_vivo_qcom_LA.UM.6.6.2.r1-04200-89xx.0_sdm439_split.tar.gz' },
    @{ build = 'PD1818EF_EX_A_1.8.10';  size = '2.12 GB'; note = 'paling kecil (OTA full)'; file = 'PD1818EF_EX_A_1.8.10-update-full.zip' },
    @{ build = 'PD1818EF_EX_A_1.10.7';  size = '3.00 GB'; note = ''; file = 'PD1818EF_EX_A_1.10.7_vivo_qcom_LA.UM.6.6.2.r1-04200-89xx.0_sdm439_split.tar.gz' }
)

if ($List -or -not $Url) {
    Write-Host ''
    Write-Host 'Firmware PD1818EF yang dikenal (taruh hasilnya di 2_Stock_QFIL\):' -ForegroundColor Cyan
    $known | Format-Table -AutoSize build, size, note, file
    Write-Host 'Sumber (butuh klik manual - Mediafire/Google Drive tidak bisa diotomasi):' -ForegroundColor Yellow
    Write-Host '  - https://romdevelopers.com/index.php?a=downloads&b=folder&id=10068'
    Write-Host '  - https://www.ahmadservicecenter.com/2023/04/official-firmware-vivo-y91-y95-pd1818f.html'
    Write-Host '  - https://vnrom.net/2018/12/rom-stock-vivo-y95-y91-pd1818f'
    Write-Host ''
    Write-Host 'Setelah dapat link langsung (mis. dari Mediafire -> Copy Link), jalankan:' -ForegroundColor Green
    Write-Host '  .\get_stock_firmware.ps1 -Url "https://download####.mediafire.com/..." -FileName "<nama file>"' -ForegroundColor Green
    return
}

if (-not $FileName) { $FileName = Split-Path -Leaf ([uri]$Url).AbsolutePath }
$dest = Join-Path $OutDir $FileName
Write-Host "Target : $dest" -ForegroundColor Cyan
Write-Host 'Mulai unduh (resume otomatis, aman diputus-sambung)...' -ForegroundColor Cyan

# curl -C - = resume; --retry-all-errors supaya tahan putus
& curl.exe -L -C - --retry 10 --retry-all-errors --retry-delay 5 -o $dest $Url
$code = $LASTEXITCODE
if ($code -ne 0 -and $code -ne 33) { Write-Host "curl exit $code" -ForegroundColor Red }
if (-not (Test-Path -LiteralPath $dest)) { Write-Host 'File tidak terbentuk.' -ForegroundColor Red; return }
$sz = (Get-Item -LiteralPath $dest).Length
Write-Host ("Ukuran terunduh: {0:N2} GB" -f ($sz / 1GB)) -ForegroundColor Green

# cek apakah file sudah utuh (bandingkan dengan Content-Length bila bisa)
$head = & curl.exe -sIL $Url 2>$null
$cl = ($head | Select-String -Pattern '^content-length:\s*(\d+)' | Select-Object -Last 1)
if ($cl -and $cl.Matches.Count) {
    $expected = [long]$cl.Matches[0].Groups[1].Value
    if ($expected -gt 0) {
        if ($sz -eq $expected) { Write-Host 'Ukuran cocok dengan server -> unduhan LENGKAP.' -ForegroundColor Green }
        else { Write-Host ("BELUM LENGKAP: {0:N0} / {1:N0} bytes - jalankan ulang perintah yang sama untuk resume." -f $sz, $expected) -ForegroundColor Yellow }
    }
}

# ------------------------------------------------------------ ekstrak ------
if ($Extract) {
    Write-Host ''
    Write-Host 'Ekstrak...' -ForegroundColor Cyan
    if ($FileName -match '\.tar\.gz$') {
        & tar.exe -xzf $dest -C $OutDir
        Write-Host "tar exit: $LASTEXITCODE" -ForegroundColor DarkGray
    } elseif ($FileName -match '\.(zip|tar|tgz)$') {
        & tar.exe -xf $dest -C $OutDir
        Write-Host "tar exit: $LASTEXITCODE" -ForegroundColor DarkGray
    } else {
        $sevenZip = 'D:\VivoY91_Port\1_Tools\7zip\Files\7-Zip\7z.exe'
        if (Test-Path $sevenZip) { & $sevenZip x -y "-o$OutDir" $dest }
        else { Expand-Archive -LiteralPath $dest -DestinationPath $OutDir -Force }
    }
    # cari file penting
    Write-Host ''
    Write-Host 'Mencari file wajib QFIL...' -ForegroundColor Cyan
    foreach ($pat in @('prog_emmc_firehose_*.mbn', 'rawprogram*.xml', 'patch*.xml')) {
        $hit = Get-ChildItem -Path $OutDir -Recurse -Filter $pat -ErrorAction SilentlyContinue
        if ($hit) { $hit | Select-Object -First 5 | ForEach-Object { Write-Host "  [OK] $($_.FullName) ($([math]::Round($_.Length/1KB)) KB)" -ForegroundColor Green } }
        else { Write-Host "  [X] $pat belum ada" -ForegroundColor Red }
    }
}
