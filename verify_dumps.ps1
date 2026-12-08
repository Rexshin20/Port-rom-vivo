# =============================================================================
#  verify_dumps.ps1  -  Validasi hasil dump QFIL + batas ukuran partisi
#  Vivo Y91 (PD1818EF) / SDM439  -  Windows Native (PowerShell 5.1)
#  Pakai: powershell -NoProfile -ExecutionPolicy Bypass -File .\verify_dumps.ps1
# =============================================================================
$ErrorActionPreference = 'SilentlyContinue'
$Root = Split-Path -Parent $MyInvocation.MyCommand.Definition
if (-not $Root) { $Root = 'D:\VivoY91_Port' }
$Backup = Join-Path $Root '4_Backup_Asli'
$Stock  = Join-Path $Root '2_Stock_QFIL'

function Fmt([long]$b) {
    if ($b -lt 0) { return '-' }
    if ($b -ge 1GB) { return ('{0:N2} GiB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N2} MiB' -f ($b / 1MB)) }
    if ($b -ge 1KB) { return ('{0:N1} KiB' -f ($b / 1KB)) }
    return "$b B"
}

function Get-MagicBytes([string]$Path, [int]$Offset, [int]$Count) {
    $fs = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try {
        [void]$fs.Seek($Offset, 'Begin')
        $buf = New-Object byte[] $Count
        $n = $fs.Read($buf, 0, $Count)
        if ($n -lt $Count) { return $null }
        return $buf
    } finally { $fs.Dispose() }
}

function Get-Format([string]$Path) {
    $len = (Get-Item -LiteralPath $Path).Length
    if ($len -lt 2048) { return 'TERLALU KECIL' }
    $h = Get-MagicBytes $Path 0 8
    if ($h) {
        $ascii = [System.Text.Encoding]::ASCII.GetString($h)
        if ($ascii -eq 'ANDROID!') { return 'android-boot' }
        if ($ascii -eq 'VNDRBOOT') { return 'vendor-boot' }
        if ($ascii.StartsWith('CrAU')) { return 'chromeos-update' }
        if ($h[0] -eq 0x1F -and $h[1] -eq 0x8B) { return 'gzip' }
        if ($h[0] -eq 0xED -and $h[1] -eq 0x26 -and $h[2] -eq 0xFF -and $h[3] -eq 0x3A) { return 'sparse' }
        if ($h[0] -eq 0x3A -and $h[1] -eq 0xFF -and $h[2] -eq 0x26 -and $h[3] -eq 0xED) { return 'sparse' }
        if ($h[0] -eq 0xD7 -and $h[1] -eq 0x6D -and $h[2] -eq 0xE3) { return 'sparse-ext4(raw)' }
    }
    $sb = Get-MagicBytes $Path 1080 2
    if ($sb -and $sb[0] -eq 0x53 -and $sb[1] -eq 0xEF) { return 'ext4' }
    $sb2 = Get-MagicBytes $Path 1024 2
    if ($sb2 -and $sb2[0] -eq 0xE2 -and $sb2[1] -eq 0xE1) { return 'f2fs' }
    return 'unknown'
}

# --- batas partisi dari rawprogram0.xml ---------------------------------------
$limits = @{}
$xmlPath = Join-Path $Stock 'rawprogram0.xml'
if (Test-Path -LiteralPath $xmlPath) {
    try {
        [xml]$x = Get-Content -LiteralPath $xmlPath -Raw
        foreach ($p in $x.SelectNodes('//program')) {
            $label = $p.label
            if (-not $label) { continue }
            $by = -1
            if ($p.num_partition_sectors) { $by = [long]$p.num_partition_sectors * 512 }
            elseif ($p.size_in_KB) { $by = [long]$p.size_in_KB * 1024 }
            if ($by -gt 0) { $limits[$label.ToLower()] = $by }
        }
        Write-Host ("[OK] rawprogram0.xml terbaca: {0} partisi" -f $limits.Count) -ForegroundColor Green
    } catch {
        Write-Host "[!] rawprogram0.xml gagal diparse: $($_.Exception.Message)" -ForegroundColor Yellow
    }
} else {
    Write-Host '[i] rawprogram0.xml belum ada -> batas partisi belum bisa dihitung.' -ForegroundColor DarkGray
}

# --- scan 4_Backup_Asli -------------------------------------------------------
if (-not (Test-Path -LiteralPath $Backup)) { Write-Host "Folder tidak ada: $Backup" -ForegroundColor Red; return }

$expect = @{
    'boot.img'     = @('android-boot')
    'recovery.img' = @('android-boot')
    'system.img'   = @('ext4','sparse','sparse-ext4(raw)')
    'vendor.img'   = @('ext4','sparse','sparse-ext4(raw)')
    'persist'      = @('ext4','unknown')
    'devinfo.bin'  = @('unknown','ext4')
}

$files = Get-ChildItem -LiteralPath $Backup -File | Sort-Object Name
Write-Host ''
Write-Host '=================== VERIFIKASI 4_Backup_Asli ===================' -ForegroundColor Cyan
if ($files.Count -eq 0) {
    Write-Host 'Folder masih kosong. Ikuti dump_via_qfil.md dulu.' -ForegroundColor Red
    Write-Host '===============================================================' -ForegroundColor Cyan
    return
}

$lines = New-Object System.Collections.ArrayList
$bad = 0
foreach ($f in $files) {
    if ($f.Name -eq 'checksums.sha256') { continue }
    $fmt = Get-Format $f.FullName
    $lim = $limits[$f.BaseName.ToLower()]
    if (-not $lim) { $lim = $limits[$f.Name.ToLower()] }

    $verdict = 'OK'
    $note = ''
    if ($fmt -eq 'unknown' -or $fmt -eq 'TERLALU KECIL') { $verdict = 'CEK'; $note = 'format tidak dikenali' }
    if ($expect.ContainsKey($f.Name) -and ($expect[$f.Name] -notcontains $fmt)) {
        $verdict = 'CEK'; $note = "harusnya $($expect[$f.Name] -join '/')"
    }
    if ($lim -and $f.Name -eq 'system.img') {
        if ($f.Length -eq $lim) { $note = 'ukuran = batas partisi (normal)' }
        elseif ($f.Length -gt $lim) { $verdict = 'LEBIH'; $note = 'melebihi batas partisi!' }
        else { $note = 'lebih kecil dari partisi (bisa jadi sparse/kompresi)' }
    }
    if ($verdict -ne 'OK') { $bad++ }

    [void]$lines.Add([pscustomobject]@{
        File = $f.Name; Size = (Fmt $f.Length); Bytes = $f.Length
        Format = $fmt; Limit = $(if ($lim) { Fmt $lim } else { '-' })
        Status = $verdict; Note = $note
    })
}

$lines | Format-Table -AutoSize File, Size, Format, Limit, Status, Note

# --- hash manifest ------------------------------------------------------------
Write-Host 'Menghitung SHA256 (bisa lama untuk system.img)...' -ForegroundColor DarkGray
$manifest = Join-Path $Backup 'checksums.sha256'
$hashLines = foreach ($f in ($files | Where-Object { $_.Name -ne 'checksums.sha256' })) {
    $h = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLower()
    '{0}  {1}' -f $h, $f.Name
}
$hashLines | Set-Content -LiteralPath $manifest -Encoding ASCII
Write-Host ("[OK] manifest ditulis: {0} ({1} entri)" -f $manifest, $hashLines.Count) -ForegroundColor Green

# --- batas system -------------------------------------------------------------
Write-Host ''
$sysDump = Join-Path $Backup 'system.img'
$sysLim  = $limits['system']
if ($sysLim -and (Test-Path -LiteralPath $sysDump)) {
    Write-Host ("BATAS PARTISI system : {0} ({1} bytes)" -f (Fmt $sysLim), $sysLim) -ForegroundColor Cyan
    Write-Host ("DUMP system.img      : {0} ({1} bytes)" -f (Fmt (Get-Item -LiteralPath $sysDump).Length), (Get-Item -LiteralPath $sysDump).Length) -ForegroundColor Cyan
    Write-Host 'Nilai BATAS PARTISI inilah yang dipakai sebagai gate di Fase 3.' -ForegroundColor DarkGray
} elseif (Test-Path -LiteralPath $sysDump) {
    Write-Host ("system.img = {0} - batas partisi belum diketahui (rawprogram0.xml belum ada)." -f (Fmt (Get-Item -LiteralPath $sysDump).Length)) -ForegroundColor Yellow
}

Write-Host ''
if ($bad -eq 0) { Write-Host 'VERDICT: semua dump valid.' -ForegroundColor Green }
else { Write-Host ("VERDICT: {0} file perlu dicek ulang." -f $bad) -ForegroundColor Yellow }
Write-Host '===============================================================' -ForegroundColor Cyan
