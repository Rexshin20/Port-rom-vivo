# =============================================================================
#  audit_fase1.ps1  -  Audit Kelengkapan Bahan Cross-Port ROM vivo 1817
#  Target : Vivo Y91 (PD1818EF) / SDM439 / arm64-v8a / Android 8.1.0
#  Host   : Windows Native (PowerShell 5.1)  -  TANPA WSL/Linux
#  Pakai  : powershell -ExecutionPolicy Bypass -File .\audit_fase1.ps1
# =============================================================================
$ErrorActionPreference = 'SilentlyContinue'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Definition
if (-not $Root) { $Root = 'D:\VivoY91_Port' }

function Get-Bytes([string]$p) { if (Test-Path -LiteralPath $p) { (Get-Item -LiteralPath $p).Length } else { -1 } }
function Fmt-Size([long]$b) {
    if ($b -lt 0) { return '-' }
    if ($b -ge 1GB) { return ('{0:N2} GiB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N2} MiB' -f ($b / 1MB)) }
    if ($b -ge 1KB) { return ('{0:N1} KiB' -f ($b / 1KB)) }
    return "$b B"
}

$rows = New-Object System.Collections.ArrayList
function Add-Check {
    param($Group, $Name, $Path, $MinBytes, $Required, $Hint)
    $b = Get-Bytes $Path
    $state = if ($b -lt 0) { 'MISSING' }
             elseif ($MinBytes -gt 0 -and $b -lt $MinBytes) { 'SUSPECT' }
             else { 'OK' }
    [void]$rows.Add([pscustomobject]@{
        Group   = $Group
        Item    = $Name
        Status  = $state
        Size    = (Fmt-Size $b)
        Bytes   = $b
        Req     = $(if ($Required) { 'WAJIB' } else { 'opsional' })
        Path    = $Path
        Hint    = $Hint
    })
}

# ---------------------------------------------------------------- 1_Tools ----
$T = Join-Path $Root '1_Tools'
Add-Check '1_Tools' 'AIK-Windows\unpackimg.bat'        (Join-Path $T 'AIK-Windows\unpackimg.bat')        1        $true  'AIK scripts (osm0sis)'
Add-Check '1_Tools' 'AIK-Windows\bin\magiskboot.exe'   (Join-Path $T 'AIK-Windows\bin\magiskboot.exe')   100000   $true  'mesin unpack/repack boot - dipakai patch_boot.ps1'
Add-Check '1_Tools' 'ext4tools\make_ext4fs.exe'        (Join-Path $T 'ext4tools\make_ext4fs.exe')        100000   $true  'BUILD ext4 dari folder (pengganti CRB)'
Add-Check '1_Tools' 'ext4tools\e2fstool.exe'           (Join-Path $T 'ext4tools\e2fstool.exe')           100000   $false 'extract ext4 dengan permission+symlink'
Add-Check '1_Tools' 'imgtools\simg2img.exe'            (Join-Path $T 'imgtools\simg2img.exe')            100000   $true  'sparse -> raw'
Add-Check '1_Tools' 'imgtools\img2simg.exe'            (Join-Path $T 'imgtools\img2simg.exe')            100000   $true  'raw -> sparse'
Add-Check '1_Tools' '7zip\...\7z.exe'                  (Join-Path $T '7zip\Files\7-Zip\7z.exe')          100000   $true  'baca ext4 + xz + 7z'
Add-Check '1_Tools' 'edl\edl-ng.exe'                   (Join-Path $T 'edl\edl-ng.exe')                   100000   $true  'auto-dump EDL'
Add-Check '1_Tools' 'platform-tools\adb.exe'           (Join-Path $T 'platform-tools\adb.exe')           100000   $true  'adb'
Add-Check '1_Tools' 'platform-tools\fastboot.exe'      (Join-Path $T 'platform-tools\fastboot.exe')      100000   $true  'fastboot'
Add-Check '1_Tools' 'CRB (GUI, opsional)'              (Join-Path $T 'CRB\_CRB.bat')                     1        $false 'CRB 4 berbayar / CRB 3 manual - TIDAK wajib lagi'
Add-Check '1_Tools' 'QPST/QFIL (opsional)'             (Join-Path $T 'QPST\bin\QFIL.exe')                1        $false 'untuk flashing via GUI EDL'

# ----------------------------------------------------------- 2_Stock_QFIL ---
$S = Join-Path $Root '2_Stock_QFIL'
Add-Check '2_Stock_QFIL' 'prog_emmc_firehose_8937_ddr.mbn' (Join-Path $S 'prog_emmc_firehose_8937_ddr.mbn') 200000 $true 'Programmer EDL MSM8937/SDM439 - JANGAN pakai programmer MSM8916/8953'
Add-Check '2_Stock_QFIL' 'rawprogram0.xml'       (Join-Path $S 'rawprogram0.xml')             1        $true  'Part of firmware PD1818EF (factory/EDL package)'
Add-Check '2_Stock_QFIL' 'patch0.xml'            (Join-Path $S 'patch0.xml')                 1        $true  'idem'
Add-Check '2_Stock_QFIL' 'gpt_main0.bin'         (Join-Path $S 'gpt_main0.bin')              1        $false 'Opsional: untuk restore tabel partisi'
Add-Check '2_Stock_QFIL' 'firmware AP/EDL (zip)' (Join-Path $S 'PD1818EF_MSM8937_8.1.zip')   1        $false 'Firmware resmi PD1818EF 8.1.0 (Funtouch 4.5, patch 2021-05)'

# ----------------------------------------------------------- 3_Donor_ROM ----
$D = Join-Path $Root '3_Donor_ROM'
$donor = Get-ChildItem -Path $D -Filter '*.img' -File -ErrorAction SilentlyContinue | Sort-Object Length -Descending | Select-Object -First 1
$donorPath = if ($donor) { $donor.FullName } else { Join-Path $D 'donor_system.img' }
Add-Check '3_Donor_ROM' 'Donor system image (.img)' $donorPath 104857600 $true 'GSI arm64 aonly / ROM olive-pine'
$donorXz = Get-ChildItem -Path $D -Filter '*.xz' -File -ErrorAction SilentlyContinue | Select-Object -First 1
Add-Check '3_Donor_ROM' 'Arsip donor (.xz/.zip)' $(if ($donorXz) { $donorXz.FullName } else { Join-Path $D 'donor.img.xz' }) 1000000 $false 'arsip sumber (boleh dihapus setelah ekstrak)'

# --------------------------------------------------------- 4_Backup_Asli ----
$B = Join-Path $Root '4_Backup_Asli'
Add-Check '4_Backup_Asli' 'boot.img'    (Join-Path $B 'boot.img')    1024      $true  'Dump QFIL Partition Manager (boot)'
Add-Check '4_Backup_Asli' 'system.img'  (Join-Path $B 'system.img')  104857600 $true  'Dump system (base porting) - wajib, jadi acuan batas ukuran'
Add-Check '4_Backup_Asli' 'vendor.img'  (Join-Path $B 'vendor.img')  10485760  $true  'Dump vendor (Treble A-only) - wajib utk fix audio/camera/HAL'
Add-Check '4_Backup_Asli' 'recovery.img' (Join-Path $B 'recovery.img') 1024    $false 'Opsional, cadangan'
Add-Check '4_Backup_Asli' 'devinfo.bin' (Join-Path $B 'devinfo.bin')  1024      $true  'WAJIB disimpan - JANGAN di-flash balik sembarangan'
foreach ($p in @('modemst1','modemst2','fsg','persist')) {
    Add-Check '4_Backup_Asli' $p (Join-Path $B $p) 1024 $true 'CRITICAL: read-only, tidak boleh dihapus/ditimpa'
}
Add-Check '4_Backup_Asli' 'SHA256 manifest' (Join-Path $B 'checksums.sha256') 1 $false 'Disarankan: hash semua dump utk verifikasi'

# -------------------------------------------------------------- 5_Output ----
$O = Join-Path $Root '5_Output'
Add-Check '5_Output' 'boot_patched.img'   (Join-Path $O 'boot_patched.img')   0 $false 'Dihasilkan Fase 2'
Add-Check '5_Output' 'system_ported.img'  (Join-Path $O 'system_ported.img')  0 $false 'Dihasilkan Fase 3'

# ------------------------------------------------------------------ REPORT --
$order = '1_Tools','2_Stock_QFIL','3_Donor_ROM','4_Backup_Asli','5_Output'
Write-Host ''
Write-Host '================= AUDIT FASE 1 : D:\VivoY91_Port =================' -ForegroundColor Cyan
foreach ($g in $order) {
    $grp = $rows | Where-Object { $_.Group -eq $g }
    $okc = ($grp | Where-Object { $_.Status -eq 'OK' }).Count
    $msc = ($grp | Where-Object { $_.Status -ne 'OK' }).Count
    Write-Host ''
    Write-Host ("[{0}]  siap={1}  kurang={2}" -f $g, $okc, $msc) -ForegroundColor Yellow
    foreach ($r in $grp) {
        $color = switch ($r.Status) { 'OK' { 'Green' } 'SUSPECT' { 'DarkYellow' } default { 'Red' } }
        $line = '  {0,-8} {1,-42} {2,10}  {3}' -f $r.Status, $r.Item, $r.Size, $r.Req
        Write-Host $line -ForegroundColor $color
        if ($r.Status -ne 'OK' -and $r.Hint) { Write-Host ("           -> {0}" -f $r.Hint) -ForegroundColor DarkGray }
    }
}

$reqMissing = $rows | Where-Object { $_.Req -eq 'WAJIB' -and $_.Status -ne 'OK' }
$sysBytes   = Get-Bytes (Join-Path $B 'system.img')

Write-Host ''
Write-Host '------------------------------ RINGKASAN ------------------------------' -ForegroundColor Cyan
Write-Host ("Bahan WAJIB belum lengkap : {0}" -f $reqMissing.Count) -ForegroundColor $(if ($reqMissing.Count) { 'Red' } else { 'Green' })
Write-Host ("Batas ukuran system.img   : {0} ({1} bytes)" -f (Fmt-Size $sysBytes), $sysBytes)
Write-Host ("Free space drive D:       : {0}" -f (Fmt-Size (Get-PSDrive D).Free))
$minFree = if ($sysBytes -gt 0) { $sysBytes * 4 } else { 8GB }
Write-Host ("Rekomendasi free space    : minimal {0} (4x system.img)" -f (Fmt-Size $minFree)) -ForegroundColor DarkGray
if ((Get-PSDrive D).Free -lt $minFree) { Write-Host 'PERINGATAN: ruang disk kurang untuk unpack + repack.' -ForegroundColor Red }
Write-Host 'Verdict: ' -NoNewline
if ($reqMissing.Count -eq 0) { Write-Host 'SIAP lanjut ke Fase 2.' -ForegroundColor Green }
else { Write-Host 'BELUM SIAP - lengkapi item merah di atas.' -ForegroundColor Red }
Write-Host '======================================================================' -ForegroundColor Cyan
$rows | Export-Csv -LiteralPath (Join-Path $Root 'audit_fase1_report.csv') -NoTypeInformation -Encoding UTF8
Write-Host 'Detail CSV: audit_fase1_report.csv' -ForegroundColor DarkGray
