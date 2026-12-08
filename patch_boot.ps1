# =============================================================================
#  patch_boot.ps1  -  Fase 2: patch boot.img (fstab + kernel cmdline + vbmeta)
#  Device : Vivo Y91 PD1818EF (SDM439) - Android 8.1 boot header v0/v1
#  Host   : Windows Native (PowerShell 5.1) + magiskboot.exe
#  Pakai  : powershell -NoProfile -ExecutionPolicy Bypass -File .\patch_boot.ps1
# =============================================================================
[CmdletBinding()]
param(
    [string]$BootImg = 'D:\VivoY91_Port\4_Backup_Asli\boot.img',
    [string]$OutImg  = 'D:\VivoY91_Port\5_Output\boot_patched.img',
    [string]$AikDir  = 'D:\VivoY91_Port\1_Tools\AIK-Windows',
    [string]$WorkDir = 'D:\VivoY91_Port\_work\boot',
    [switch]$NoPermissive
)

$ErrorActionPreference = 'Stop'
$script:log = New-Object System.Collections.ArrayList

function Say([string]$m, [string]$c = 'Gray') { Write-Host $m -ForegroundColor $c; [void]$script:log.Add($m) }
function Step([string]$m) { Write-Host ''; Write-Host "== $m" -ForegroundColor Cyan; [void]$script:log.Add("== $m") }
function Ok([string]$m)   { Say "   [OK] $m"  'Green' }
function Warn([string]$m) { Say "   [!] $m"   'Yellow' }
function Die([string]$m)  { Say "   [X] $m"   'Red'; exit 1 }

# Wrapper native command: PowerShell 5.1 melempar NativeCommandError bila exe
# menulis ke stderr sementara $ErrorActionPreference='Stop'.
function Invoke-Native {
    param([string]$Exe, [string[]]$ArgList, [switch]$Quiet)
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        if ($Quiet) { $o = & $Exe @ArgList *> $null; $c = $LASTEXITCODE }
        else        { $o = (& $Exe @ArgList 2>&1 | ForEach-Object { $_.ToString() } | Out-String); $c = $LASTEXITCODE }
    } finally { $ErrorActionPreference = $old }
    return @{ code = $c; out = $o }
}

# ---------------------------------------------------------------- preflight --
Step 'Preflight'
if (-not (Test-Path -LiteralPath $BootImg)) { Die "boot.img tidak ditemukan: $BootImg" }
$mb = Join-Path $AikDir 'bin\magiskboot.exe'
if (-not (Test-Path -LiteralPath $mb)) { Die "magiskboot.exe tidak ada di $mb" }
$bootSize = (Get-Item -LiteralPath $BootImg).Length
Ok ("boot.img = {0:N0} bytes ({1:N1} MiB)" -f $bootSize, ($bootSize / 1MB))
Ok ("magiskboot = $mb")

# ------------------------------------------------------------ baca header ---
Step 'Membaca header boot image'
function Read-BootHeader([string]$Path) {
    $fs = [System.IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try {
        $br = New-Object System.IO.BinaryReader($fs)
        $magic = [System.Text.Encoding]::ASCII.GetString($br.ReadBytes(8))
        if ($magic -ne 'ANDROID!') { Die "magic bukan ANDROID! (dapat: '$magic') - bukan boot image valid" }
        $h = [ordered]@{}
        $h.kernel_size     = $br.ReadUInt32()
        $h.kernel_addr     = $br.ReadUInt32()
        $h.ramdisk_size    = $br.ReadUInt32()
        $h.ramdisk_addr    = $br.ReadUInt32()
        $h.second_size     = $br.ReadUInt32()
        $h.second_addr     = $br.ReadUInt32()
        $h.tags_addr       = $br.ReadUInt32()
        $h.page_size       = $br.ReadUInt32()
        $h.header_version  = $br.ReadUInt32()
        $h.os_version      = $br.ReadUInt32()
        $h.name            = [System.Text.Encoding]::ASCII.GetString($br.ReadBytes(16)).TrimEnd([char]0)
        $h.cmdline         = [System.Text.Encoding]::ASCII.GetString($br.ReadBytes(512)).TrimEnd([char]0)
        $h.magic           = $magic
        return $h
    } finally { $fs.Dispose() }
}

$hdr = Read-BootHeader $BootImg
Ok ("header_version = {0}  page_size = {1}" -f $hdr.header_version, $hdr.page_size)
Ok ("kernel = {0:N0} B | ramdisk = {1:N0} B | second = {2:N0} B" -f $hdr.kernel_size, $hdr.ramdisk_size, $hdr.second_size)
Ok ("board name = '$($hdr.name)'")
Say ("   cmdline asli : " + $(if ($hdr.cmdline) { $hdr.cmdline } else { '(kosong)' }))
if ($hdr.header_version -gt 2) { Die "header_version $($hdr.header_version) (v3/v4) belum didukung skrip ini - laporkan ke saya" }

# ------------------------------------------------------ patch kernel cmdline -
Step 'Patch kernel cmdline (androidboot.selinux=permissive)'
$cmd = $hdr.cmdline
$origCmd = $cmd
if (-not $NoPermissive) {
    # buang token lama agar tidak dobel
    $cmd = ($cmd -split '\s+') | Where-Object { $_ -notmatch '^androidboot\.selinux=' } | Where-Object { $_ -ne '' }
    $cmd = @($cmd) + 'androidboot.selinux=permissive'
    # verity: paksa disabled supaya dm-verity tidak menolak system yang dimodifikasi
    $cmd = $cmd | Where-Object { $_ -notmatch '^androidboot\.veritymode=' }
    $cmd = @($cmd) + 'androidboot.veritymode=disabled'
    $cmd = ($cmd -join ' ').Trim()
}
if ($cmd.Length -gt 511) { Die "cmdline terlalu panjang ($($cmd.Length) > 511 byte)" }
Say ("   cmdline baru : $cmd") 'White'

New-Item -ItemType Directory -Force $WorkDir | Out-Null
$tmpImg = Join-Path $WorkDir 'boot_cmdline.img'
Copy-Item -LiteralPath $BootImg -Destination $tmpImg -Force
$bytes = New-Object byte[] 512
$enc = [System.Text.Encoding]::ASCII.GetBytes($cmd)
[Array]::Copy($enc, $bytes, $enc.Length)
$fs = [System.IO.File]::Open($tmpImg, 'Open', 'Write')
try { [void]$fs.Seek(64, 'Begin'); $fs.Write($bytes, 0, 512) } finally { $fs.Dispose() }
Ok 'cmdline ditulis ke offset 0x40 (field 512 byte)'

# ------------------------------------------------------------- unpack ------
Step 'Unpack ramdisk (magiskboot)'
Push-Location $WorkDir
try {
    foreach ($f in @('kernel', 'ramdisk.cpio', 'header', 'dtb', 'second', 'new-boot.img')) {
        Remove-Item -LiteralPath (Join-Path $WorkDir $f) -Force -ErrorAction SilentlyContinue
    }
    $r = Invoke-Native -Exe $mb -ArgList @('unpack', '-h', $tmpImg)
    $code = $r.code
    Say ("   magiskboot: " + (($r.out).Trim().Replace("`r", ''))) 'DarkGray'
    if ($code -ne 0) { Die "unpack gagal (exit $code)" }
    if (-not (Test-Path 'ramdisk.cpio')) { Die 'ramdisk.cpio tidak terbentuk' }
    Ok ("ramdisk.cpio = {0:N0} bytes" -f (Get-Item 'ramdisk.cpio').Length)

    # ------------------------------------------------- cari fstab di ramdisk --
    Step 'Mencari fstab di dalam ramdisk'
    $cands = @('fstab.qcom', 'fstab.emmc', 'fstab.qcom.orig')
    if ($hdr.name) { $cands += "fstab.$($hdr.name)" }
    $found = $null
    foreach ($c in $cands) {
        $r = Invoke-Native -Exe $mb -ArgList @('cpio', 'ramdisk.cpio', "exists $c") -Quiet
        if ($r.code -eq 0) { $found = $c; break }
    }
    if (-not $found) {
        # fallback: listing cpio pakai 7-Zip (magiskboot tidak punya 'ls')
        $sevenZip = 'D:\VivoY91_Port\1_Tools\7zip\Files\7-Zip\7z.exe'
        if (Test-Path -LiteralPath $sevenZip) {
            $lr = Invoke-Native -Exe $sevenZip -ArgList @('l', 'ramdisk.cpio')
            $hit = ($lr.out -split "`r?`n") | Where-Object { $_ -match 'fstab' }
            if ($hit) { Warn ("fstab terdeteksi tapi bukan nama standar:`n" + ($hit -join "`n")) }
        }
        Die 'fstab.qcom tidak ditemukan di ramdisk - kirimkan listing cpio-nya ke saya'
    }
    Ok "ditemukan: $found"

    $orig = Join-Path $WorkDir "$found.orig"
    $new  = Join-Path $WorkDir "$found.new"
    $r = Invoke-Native -Exe $mb -ArgList @('cpio', 'ramdisk.cpio', "extract $found $orig") -Quiet
    if ($r.code -ne 0 -or -not (Test-Path $orig)) { Die "gagal extract $found (exit $($r.code))" }

    # ------------------------------------------------------ patch fstab ------
    Step "Patch $found"
    $raw = [System.IO.File]::ReadAllText($orig)
    $nl = if ($raw -match "`r`n") { "`r`n" } else { "`n" }
    $lines = $raw -split "`r?`n"
    $outLines = New-Object System.Collections.Generic.List[string]
    $changes = New-Object System.Collections.Generic.List[string]
    $i = 0
    foreach ($line in $lines) {
        $i++
        if ($line -match '^\s*$' -or $line -match '^\s*#') { $outLines.Add($line); continue }
        $before = $line
        # 1) buang flag verify / avb (dengan atau tanpa koma di depan)
        $line = $line -replace ',\s*verify\b', ''
        $line = $line -replace '\sverify\b', ''
        $line = $line -replace ',\s*avb(=[^,\s]+)?', ''
        $line = $line -replace '\savb(=[^,\s]+)?', ''
        # 2) forceencrypt -> encryptable
        $line = $line -replace 'forceencrypt=', 'encryptable='
        $line = $line -replace 'forcefdeorfbe=', 'encryptable='
        # 3) buang support_scfs & quota (tidak relevan setelah verity mati)
        $line = $line -replace ',\s*support_scfs\b', ''
        if ($line -ne $before) { $changes.Add("baris $i : $($before.Trim())  ->  $($line.Trim())") }
        $outLines.Add($line)
    }
    if ($changes.Count -eq 0) { Warn 'tidak ada baris yang berubah (fstab mungkin sudah bersih)' }
    else { $changes | ForEach-Object { Say "   - $_" 'DarkYellow' } }
    $newText = ($outLines -join $nl)
    if (-not $newText.EndsWith($nl)) { $newText += $nl }
    [System.IO.File]::WriteAllText($new, $newText, (New-Object System.Text.UTF8Encoding($false)))

    # masukkan kembali ke ramdisk
    Invoke-Native -Exe $mb -ArgList @('cpio', 'ramdisk.cpio', "rm $found") -Quiet | Out-Null
    $r = Invoke-Native -Exe $mb -ArgList @('cpio', 'ramdisk.cpio', "add 0644 $found $new") -Quiet
    if ($r.code -ne 0) { Die "gagal menambahkan $found kembali ke ramdisk (exit $($r.code))" }
    $r = Invoke-Native -Exe $mb -ArgList @('cpio', 'ramdisk.cpio', "exists $found") -Quiet
    if ($r.code -ne 0) { Die "$found hilang setelah add" }
    Ok "$found sudah diganti di dalam ramdisk.cpio"

    # ----------------------------------------------------------- repack ------
    Step 'Repack boot image (+ patch flag vbmeta AVB)'
    $env:PATCHVBMETAFLAG = 'true'
    $repackOut = Join-Path $WorkDir 'boot_patched.img'
    Remove-Item -LiteralPath $repackOut -Force -ErrorAction SilentlyContinue
    $rout = Invoke-Native -Exe $mb -ArgList @('repack', $tmpImg, $repackOut)
    $rcode = $rout.code
    Say ("   magiskboot: " + (($rout.out).Trim().Replace("`r", ''))) 'DarkGray'
    if ($rcode -ne 0 -or -not (Test-Path $repackOut)) { Die "repack gagal (exit $rcode)" }

    # ------------------------------------------------------ verifikasi -------
    Step 'Verifikasi hasil'
    $h2 = Read-BootHeader $repackOut
    if ($h2.cmdline -notmatch 'selinux=permissive') { Warn 'cmdline hasil repack tidak memuat selinux=permissive (cek header file)' }
    else { Ok 'cmdline memuat androidboot.selinux=permissive' }
    $newSize = (Get-Item -LiteralPath $repackOut).Length
    Ok ("ukuran hasil = {0:N0} bytes (asal {1:N0}, delta {2:+#;-#;0})" -f $newSize, $bootSize, ($newSize - $bootSize))
    $avb = $false
    $fsz = [System.IO.File]::OpenRead($repackOut)
    try {
        $peek = New-Object byte[] 64
        [void]$fsz.Seek([Math]::Max(0, $fsz.Length - 64), 'Begin')
        [void]$fsz.Read($peek, 0, 64)
        $tail = [System.Text.Encoding]::ASCII.GetString($peek)
        if ($tail -match 'AVBf') { $avb = $true }
    } finally { $fsz.Dispose() }
    if ($avb) { Ok 'AVB footer terdeteksi (flag verity/hashtree sudah di-disable-kan oleh PATCHVBMETAFLAG)' }
    else { Say '   [i] AVB footer tidak terdeteksi (boot.img tanpa AVB - normal untuk sebagian unit)' 'DarkGray' }

    # --------------------------------------------------------- simpan -------
    New-Item -ItemType Directory -Force (Split-Path -Parent $OutImg) | Out-Null
    Copy-Item -LiteralPath $repackOut -Destination $OutImg -Force
    Step 'SELESAI'
    Ok "output: $OutImg"
    Ok ("sha256: " + (Get-FileHash -LiteralPath $OutImg -Algorithm SHA256).Hash)
} finally {
    Pop-Location
    Remove-Item Env:\PATCHVBMETAFLAG -ErrorAction SilentlyContinue
}

$logPath = 'D:\VivoY91_Port\_work\patch_boot.log'
New-Item -ItemType Directory -Force (Split-Path -Parent $logPath) | Out-Null
$script:log | Set-Content -LiteralPath $logPath -Encoding UTF8
Say ''
Say "Log: $logPath" 'DarkGray'
