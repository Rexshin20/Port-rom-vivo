# =============================================================================
#  auto_dump_edl.ps1  -  Dump partisi wajib via EDL 9008 (READ-ONLY, 1 klik)
#  Device : Vivo Y91 PD1818EF (SDM439 / MSM8937)  -  Windows Native
#  Tool   : 1_Tools\edl\edl-ng.exe
#  Pakai  : powershell -NoProfile -ExecutionPolicy Bypass -File .\auto_dump_edl.ps1
#           .\auto_dump_edl.ps1 -DryRun     (cuma baca GPT)
#           .\auto_dump_edl.ps1 -Loader "D:\...\prog_emmc_firehose_8937_ddr.mbn"
# =============================================================================
[CmdletBinding()]
param(
    [string]$Loader,
    [string]$OutDir     = 'D:\VivoY91_Port\4_Backup_Asli',
    [string]$EdlExe     = 'D:\VivoY91_Port\1_Tools\edl\edl-ng.exe',
    [string]$LoadersDir = 'D:\VivoY91_Port\2_Stock_QFIL\loaders',
    [string]$StockDir   = 'D:\VivoY91_Port\2_Stock_QFIL',
    [int]$WaitSeconds   = 240,
    [switch]$DryRun,
    [switch]$SkipExtra
)

$ErrorActionPreference = 'Continue'
$logFile = 'D:\VivoY91_Port\_work\auto_dump_edl.log'
New-Item -ItemType Directory -Force (Split-Path -Parent $logFile), $OutDir | Out-Null

function Log([string]$m, [string]$c = 'Gray') {
    $ts = (Get-Date).ToString('HH:mm:ss')
    Write-Host "[$ts] $m" -ForegroundColor $c
    Add-Content -LiteralPath $logFile -Value "[$ts] $m" -Encoding UTF8
}

Write-Host ''
Write-Host '===============================================================' -ForegroundColor Cyan
Write-Host ' AUTO DUMP EDL - Vivo Y91 PD1818EF   (READ-ONLY / TANPA TULIS)' -ForegroundColor Cyan
Write-Host '===============================================================' -ForegroundColor Cyan

if (-not (Test-Path -LiteralPath $EdlExe)) { Log "edl-ng.exe tidak ada: $EdlExe" Red; return }

# ------------------------------------------------- kumpulkan kandidat loader --
$candidates = New-Object System.Collections.Generic.List[string]
if ($Loader) {
    if (Test-Path -LiteralPath $Loader) { $candidates.Add($Loader) } else { Log "loader tidak ada: $Loader" Red; return }
} else {
    $okFile = Join-Path $StockDir 'loader_ok.txt'
    if (Test-Path -LiteralPath $okFile) {
        $prev = (Get-Content -LiteralPath $okFile -Raw).Trim()
        if ($prev -and (Test-Path -LiteralPath $prev)) { $candidates.Add($prev) }
    }
    $all = @()
    if (Test-Path -LiteralPath $LoadersDir) { $all += Get-ChildItem -LiteralPath $LoadersDir -Filter '*.bin' -File }
    $all += Get-ChildItem -LiteralPath $StockDir -Filter 'prog_emmc_firehose_*.mbn' -File -ErrorAction SilentlyContinue
    # firehose penuh dulu (bukan 'peek'), lalu yang lebih besar
    $all = $all | Sort-Object @{ Expression = { if ($_.Name -match '_peek') { 1 } else { 0 } } }, @{ Expression = { $_.Length }; Descending = $true }
    foreach ($f in $all) { if (-not $candidates.Contains($f.FullName)) { $candidates.Add($f.FullName) } }
}
if ($candidates.Count -eq 0) {
    Log 'Tidak ada loader sama sekali. Taruh firehose (.mbn/.bin) di 2_Stock_QFIL atau 2_Stock_QFIL\loaders.' Red
    return
}
Log ("Kandidat loader: {0}" -f $candidates.Count) Cyan
$i = 0
foreach ($c in $candidates) { $i++; Log ("  [$i] {0} ({1:N0} KB)" -f (Split-Path -Leaf $c), ((Get-Item -LiteralPath $c).Length / 1KB)) DarkGray }

# ------------------------------------------------------------- edl runner ----
function Invoke-Edl {
    param([string]$LoaderPath, [string[]]$ArgList)
    $all = @('--loader', $LoaderPath, '--memory', 'sdcc', '--slot', '0', '--loglevel', 'Warning') + $ArgList
    $out = & $EdlExe @all 2>&1 | ForEach-Object { $_.ToString() }
    return @{ code = $LASTEXITCODE; out = ($out -join "`n") }
}

# ------------------------------------------- tunggu device + pilih loader ----
Log "Menunggu perangkat EDL 9008 (maks $WaitSeconds detik)..." White
Log 'Cara masuk EDL: HP mati total, tahan Vol+ dan Vol- BERSAMAAN, lalu colok USB.' Yellow
$deadline = (Get-Date).AddSeconds($WaitSeconds)
$good = $null
$gptText = $null
$probed = @{}
$round = 0
while ((Get-Date) -lt $deadline -and -not $good) {
    $round++
    Write-Host ("  ronde $round " + (Get-Date).ToString('HH:mm:ss')) -ForegroundColor DarkGray
    foreach ($c in $candidates) {
        $r = Invoke-Edl -LoaderPath $c -ArgList @('printgpt')
        if ($r.code -eq 0 -and $r.out -match '(?i)(partition|lun|num_partition_sectors)') {
            $good = $c; $gptText = $r.out
            break
        }
        # bedakan "device tidak ada" vs "loader ditolak": simpan pesan sekali saja
        if (-not $probed.ContainsKey($c)) {
            $probed[$c] = (($r.out -split "`n" | Where-Object { $_ -match '\S' } | Select-Object -First 1) -join '')
            Log ("    {0}: {1}" -f (Split-Path -Leaf $c), $probed[$c]) DarkGray
        }
    }
    if (-not $good) { Start-Sleep -Seconds 3 }
}
Write-Host ''

if (-not $good) {
    Log 'GAGAL: perangkat tidak bisa dibaca dengan loader yang tersedia.' Red
    Log 'Kemungkinan penyebab (urut dari paling sering):' Yellow
    Log '  1. HP belum di mode 9008 -> cek Device Manager, harus "Qualcomm HS-USB QDLoader 9008".' Yellow
    Log '  2. Windows masih memakai driver SERIAL Qualcomm. libusb/edl-ng butuh driver WinUSB.' Yellow
    Log '     -> Pakai Zadig: pilih device 9008, ganti driver ke WinUSB. (Balik ke QFIL nanti: uninstall driver)' Yellow
    Log '  3. Loader tidak cocok (Vivo kadang butuh signed loader dari firmware PD1818EF).' Yellow
    Log '  4. Model ini butuh test point, bukan tombol volume.' Yellow
    Log 'Jalur alternatif yang pasti: QFIL Partition Manager (lihat dump_via_qfil.md).' Yellow
    return
}

Log ("LOADER COCOK: {0}" -f (Split-Path -Leaf $good)) Green
Set-Content -LiteralPath (Join-Path $StockDir 'loader_ok.txt') -Value $good -Encoding ASCII
$gptText | Set-Content -LiteralPath (Join-Path $OutDir '_gpt.txt') -Encoding UTF8
Log "GPT disimpan: $OutDir\_gpt.txt" DarkGray

# --------------------------------------------------------- daftar partisi ---
$map = [ordered]@{
    'persist'  = 'persist'
    'modemst1' = 'modemst1'
    'modemst2' = 'modemst2'
    'fsg'      = 'fsg'
    'devinfo'  = 'devinfo.bin'
    'boot'     = 'boot.img'
    'recovery' = 'recovery.img'
    'vendor'   = 'vendor.img'
    'system'   = 'system.img'
}
$extra = [ordered]@{ 'vbmeta' = 'vbmeta.img'; 'dtbo' = 'dtbo.img' }

if ($DryRun) {
    Log 'DRY RUN: GPT terbaca, tidak ada partisi yang dibaca. Cek 4_Backup_Asli\_gpt.txt' Cyan
    return
}

# ------------------------------------------------------------ baca data -----
Write-Host ''
Log 'Membaca partisi (READ ONLY - tidak ada perintah tulis)...' Cyan
$results = New-Object System.Collections.ArrayList
$idx = 0
foreach ($kv in $map.GetEnumerator()) {
    $idx++; $part = $kv.Key; $file = $kv.Value
    $target = Join-Path $OutDir $file
    Log "[$idx/$($map.Count)] $part -> $file" White
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Invoke-Edl -LoaderPath $good -ArgList @('read-part', $part, $target)
    $sw.Stop()
    $exists = (Test-Path -LiteralPath $target) -and ((Get-Item -LiteralPath $target).Length -gt 0)
    if ($r.code -eq 0 -and $exists) {
        $sz = (Get-Item -LiteralPath $target).Length
        Log ("      OK {0:N1} MiB / {1:N0}s" -f ($sz / 1MB), $sw.Elapsed.TotalSeconds) Green
        [void]$results.Add([pscustomobject]@{ partisi = $part; file = $file; status = 'OK'; bytes = $sz })
    } else {
        $err = ($r.out -split "`n" | Where-Object { $_ -match '\S' } | Select-Object -Last 1)
        Log ("      GAGAL (exit $($r.code)): $err") Red
        [void]$results.Add([pscustomobject]@{ partisi = $part; file = $file; status = 'GAGAL'; bytes = 0 })
    }
}

if (-not $SkipExtra) {
    Write-Host ''
    $ans = Read-Host 'Baca juga vbmeta + dtbo? [y/N]'
    if ($ans -match '^(y|ya)$') {
        foreach ($kv in $extra.GetEnumerator()) {
            $part = $kv.Key; $file = $kv.Value; $target = Join-Path $OutDir $file
            Log "extra: $part -> $file" White
            $r = Invoke-Edl -LoaderPath $good -ArgList @('read-part', $part, $target)
            $exists = (Test-Path -LiteralPath $target) -and ((Get-Item -LiteralPath $target).Length -gt 0)
            if ($r.code -eq 0 -and $exists) { Log '      OK' Green; [void]$results.Add([pscustomobject]@{ partisi = $part; file = $file; status = 'OK'; bytes = (Get-Item -LiteralPath $target).Length }) }
            else { Log '      gagal/dilewati' Yellow; [void]$results.Add([pscustomobject]@{ partisi = $part; file = $file; status = 'GAGAL'; bytes = 0 }) }
        }
    }
}

Write-Host ''
Write-Host '--------------------------- RINGKASAN -------------------------' -ForegroundColor Cyan
$results | Format-Table -AutoSize partisi, file, status, @{ n = 'MiB'; e = { '{0:N1}' -f ($_.bytes / 1MB) } }
$fail = ($results | Where-Object { $_.status -ne 'OK' }).Count
if ($fail -eq 0) { Log 'Semua partisi wajib berhasil dibaca.' Green } else { Log "$fail partisi gagal." Yellow }

Write-Host ''
Log 'Menjalankan verify_dumps.ps1 ...' Cyan
$verify = 'D:\VivoY91_Port\verify_dumps.ps1'
if (Test-Path -LiteralPath $verify) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $verify }
Log "Log: $logFile" DarkGray
