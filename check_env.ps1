# =============================================================================
#  check_env.ps1  -  Cek kesehatan lingkungan kerja sebelum build/flash
#  Device : Vivo Y91 PD1818EF (SDM439)   Host: Windows Native
#  Pakai  : powershell -NoProfile -ExecutionPolicy Bypass -File .\check_env.ps1
#  Exit   : 0 = semua komponen wajib siap, 1 = ada yang kurang
# =============================================================================
[CmdletBinding()]
param(
    [string]$Root = 'D:\VivoY91_Port',
    [switch]$Quiet
)

$ErrorActionPreference = 'Continue'
$script:fail = 0

function Step([string]$m) { if (-not $Quiet) { Write-Host "`n== $m" -ForegroundColor Cyan } }
function Row([string]$name, [bool]$ok, [string]$detail, [bool]$required) {
    if ($ok) {
        Write-Host ("   [OK]   {0,-34} {1}" -f $name, $detail) -ForegroundColor Green
    } elseif ($required) {
        Write-Host ("   [X]    {0,-34} {1}" -f $name, $detail) -ForegroundColor Red
        $script:fail++
    } else {
        Write-Host ("   [..]   {0,-34} {1}" -f $name, $detail) -ForegroundColor DarkGray
    }
}

Write-Host ''
Write-Host '==========================================================' -ForegroundColor Cyan
Write-Host ' CEK LINGKUNGAN - Vivo Y91 (PD1818EF) Cross-Port Toolkit' -ForegroundColor Cyan
Write-Host '==========================================================' -ForegroundColor Cyan
Write-Host (" Root : $Root") -ForegroundColor DarkGray
Write-Host (" Host : PowerShell $($PSVersionTable.PSVersion)  |  $([Environment]::OSVersion.VersionString)") -ForegroundColor DarkGray

# ---------------------------------------------------------------- tools -----
Step 'Toolchain'
$tools = @(
    @{ n = 'magiskboot.exe';    p = '1_Tools\AIK-Windows\bin\magiskboot.exe'; req = $true;  v = @() },
    @{ n = 'AIK unpackimg.bat'; p = '1_Tools\AIK-Windows\unpackimg.bat';      req = $false; v = @() },
    @{ n = 'make_ext4fs.exe';   p = '1_Tools\ext4tools\make_ext4fs.exe';      req = $true;  v = @() },
    @{ n = 'e2fstool.exe';      p = '1_Tools\ext4tools\e2fstool.exe';         req = $false; v = @() },
    @{ n = 'simg2img.exe';      p = '1_Tools\imgtools\simg2img.exe';          req = $true;  v = @() },
    @{ n = 'img2simg.exe';      p = '1_Tools\imgtools\img2simg.exe';          req = $true;  v = @() },
    @{ n = '7z.exe';            p = '1_Tools\7zip\Files\7-Zip\7z.exe';        req = $true;  v = @('i') },
    @{ n = 'edl-ng.exe';        p = '1_Tools\edl\edl-ng.exe';                 req = $true;  v = @('--version') },
    @{ n = 'adb.exe';           p = '1_Tools\platform-tools\adb.exe';         req = $true;  v = @('version') },
    @{ n = 'fastboot.exe';      p = '1_Tools\platform-tools\fastboot.exe';    req = $true;  v = @('--version') }
)
foreach ($t in $tools) {
    $full = Join-Path $Root $t.p
    $exists = Test-Path -LiteralPath $full
    $detail = if ($exists) { '{0:N0} KB' -f ((Get-Item -LiteralPath $full).Length / 1KB) } else { 'tidak ada' }
    Row $t.n $exists $detail $t.req
}

# --------------------------------------------------------------- donor ------
Step 'Donor ROM'
$donorRaw = Join-Path $Root '3_Donor_ROM\donor_system_raw.img'
$donorXz  = Join-Path $Root '3_Donor_ROM\system-arm64-aonly-vanilla-nosu_v123.img.xz'
if (Test-Path -LiteralPath $donorRaw) {
    $sz = (Get-Item -LiteralPath $donorRaw).Length
    $fs = [System.IO.File]::OpenRead($donorRaw)
    try {
        $b = New-Object byte[] 2
        [void]$fs.Seek(1080, 'Begin'); [void]$fs.Read($b, 0, 2)
    } finally { $fs.Dispose() }
    $ext4 = ($b[0] -eq 0x53 -and $b[1] -eq 0xEF)
    Row 'donor_system_raw.img' $ext4 ('{0:N2} GB, magic {1}' -f ($sz / 1GB), $(if ($ext4) { '53EF (ext4 valid)' } else { 'bukan ext4' })) $true
} else {
    Row 'donor_system_raw.img' $false 'belum ada -> jalankan 3_Donor_ROM\fetch_donor.ps1' $true
}
Row 'arsip donor (.xz)' (Test-Path -LiteralPath $donorXz) 'opsional (bisa diunduh ulang)' $false

# ------------------------------------------------------------- dump asli ----
Step 'Dump partisi asli'
$dumps = @('boot.img', 'recovery.img', 'vendor.img', 'system.img')
$have = @()
foreach ($d in $dumps) {
    $p = Join-Path $Root "4_Backup_Asli\$d"
    $ok = (Test-Path -LiteralPath $p) -and ((Get-Item -LiteralPath $p).Length -gt 0)
    if ($ok) { $have += $d }
    Row $d $ok $(if ($ok) { '{0:N1} MB' -f ((Get-Item -LiteralPath $p).Length / 1MB) } else { 'belum ada (butuh HP di EDL 9008)' }) $false
}
$persist = Test-Path -LiteralPath (Join-Path $Root '4_Backup_Asli\persist')
Row 'persist/modemst/fsg' $persist $(if ($persist) { 'ADA - jangan pernah di-commit' } else { 'belum ada - WAJIB sebelum flashing' }) $false

# ------------------------------------------------------------------ output --
Step 'Hasil build'
$bootOut = Join-Path $Root '5_Output\boot_patched.img'
Row 'boot_patched.img' (Test-Path -LiteralPath $bootOut) $(if (Test-Path -LiteralPath $bootOut) { '{0:N2} MB' -f ((Get-Item -LiteralPath $bootOut).Length / 1MB) } else { 'belum dibuat' }) $false

# ---------------------------------------------------------------- ringkasan -
Write-Host ''
Write-Host '--------------------------- RINGKASAN -------------------------' -ForegroundColor Cyan
if ($script:fail -eq 0) {
    Write-Host ' Semua komponen WAJIB siap.' -ForegroundColor Green
    Write-Host ' Langkah berikutnya:' -ForegroundColor Gray
    if ($have.Count -eq 0) {
        Write-Host '   -> dump partisi: .\auto_dump_edl.ps1 -DryRun' -ForegroundColor Gray
    } elseif (-not (Test-Path -LiteralPath $bootOut)) {
        Write-Host '   -> patch boot   : .\patch_boot.ps1' -ForegroundColor Gray
    } else {
        Write-Host '   -> lanjut build system (Fase 3)' -ForegroundColor Gray
    }
    exit 0
} else {
    Write-Host (" {0} komponen wajib belum siap." -f $script:fail) -ForegroundColor Red
    Write-Host ' Jalankan audit_fase1.ps1 atau lihat TROUBLESHOOTING.md.' -ForegroundColor Yellow
    exit 1
}
