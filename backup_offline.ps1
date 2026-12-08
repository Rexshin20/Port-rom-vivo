# =============================================================================
#  backup_offline.ps1  -  Backup file yang TIDAK masuk Git ke HDD/flashdisk lain
#
#  Kenapa perlu: repo GitHub hanya berisi skrip + tools (53.7 MB).
#  File image besar & dump partisi asli TIDAK ikut, dan sebagian TIDAK bisa
#  diunduh ulang (dump perangkat memuat IMEI/baseband unik milik HP Anda).
#
#  Pakai:
#    .\backup_offline.ps1 -Target "E:\VivoY91_Backup"
#    .\backup_offline.ps1 -Target "E:\VivoY91_Backup" -ListOnly
#    .\backup_offline.ps1 -Target "E:\VivoY91_Backup" -IncludeOutput
# =============================================================================
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Target,
    [switch]$ListOnly,
    [switch]$IncludeOutput,
    [switch]$VerifyOnly
)

$ErrorActionPreference = 'Continue'
$Root = 'D:\VivoY91_Port'

function Step([string]$m) { Write-Host "`n== $m" -ForegroundColor Cyan }
function Ok([string]$m)   { Write-Host "   [OK] $m" -ForegroundColor Green }
function Warn([string]$m) { Write-Host "   [!]  $m" -ForegroundColor Yellow }
function Bad([string]$m)  { Write-Host "   [X]  $m" -ForegroundColor Red }

# ------------------------------------------------------- kumpulkan daftar ----
$items = New-Object System.Collections.Generic.List[object]

function Add-Glob([string]$relDir, [string[]]$patterns, [string]$note) {
    $dir = Join-Path $Root $relDir
    if (-not (Test-Path -LiteralPath $dir)) { return }
    foreach ($p in $patterns) {
        Get-ChildItem -LiteralPath $dir -Filter $p -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -ne '.gitkeep' } |
            ForEach-Object {
                $items.Add([pscustomobject]@{
                    Source = $_.FullName
                    Rel    = Join-Path $relDir $_.Name
                    MB     = [math]::Round($_.Length / 1MB, 2)
                    Note   = $note
                })
            }
    }
}

# 1. Donor GSI  -> masih bisa diunduh ulang (fetch_donor.ps1), tapi tetap disalin
Add-Glob '3_Donor_ROM' @('*.img', '*.img.xz') 'bisa diunduh ulang'

# 2. Dump partisi asli -> TIDAK BISA diunduh ulang, WAJIB disalin
Add-Glob '4_Backup_Asli' @('*') 'UNIK - tidak bisa diunduh ulang'

# 3. Hasil build
if ($IncludeOutput) { Add-Glob '5_Output' @('*') 'hasil build' }

if ($items.Count -eq 0) {
    Warn 'Tidak ada file yang perlu dibackup.'
    Warn 'Kalau dump belum ada, jalankan auto_dump_edl.ps1 dulu.'
    return
}

$totalMB = ($items | Measure-Object MB -Sum).Sum
Step 'Daftar file'
$items | Format-Table -AutoSize @{ n = 'MB'; e = { '{0:N2}' -f $_.MB } }, Rel, Note
Write-Host ("`nTotal: {0} file, {1:N2} GB" -f $items.Count, ($totalMB / 1024)) -ForegroundColor White

if ($ListOnly) { Warn 'ListOnly: tidak ada file yang disalin.'; return }

# ------------------------------------------------------------- validasi target
$tgtFull = [System.IO.Path]::GetFullPath($Target)
$srcFull = [System.IO.Path]::GetFullPath($Root)
if ($tgtFull.StartsWith($srcFull, [StringComparison]::OrdinalIgnoreCase)) {
    Bad 'Target tidak boleh di dalam D:\VivoY91_Port (harus disk/folder lain).'
    exit 1
}
if (-not (Test-Path -LiteralPath $tgtFull)) {
    try { New-Item -ItemType Directory -Force $tgtFull | Out-Null; Ok "folder target dibuat: $tgtFull" }
    catch { Bad "tidak bisa membuat folder target: $tgtFull"; exit 1 }
}

$freeGB = (Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -and $tgtFull.StartsWith($_.Root, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1).Free / 1GB
if ($freeGB) {
    Ok ("sisa ruang target: {0:N1} GB (butuh {1:N2} GB)" -f $freeGB, ($totalMB / 1024))
    if ($freeGB -lt ($totalMB / 1024) * 1.1) { Bad 'Ruang target tidak cukup.'; exit 1 }
}

# ------------------------------------------------------------------- salin ---
if (-not $VerifyOnly) {
    Step 'Menyalin (robocopy, tahan putus / bisa diulang)'
    $fail = 0
    foreach ($it in $items) {
        $dstDir = Join-Path $tgtFull (Split-Path -Parent $it.Rel)
        New-Item -ItemType Directory -Force $dstDir | Out-Null
        $name = Split-Path -Leaf $it.Source
        Write-Host ("   -> {0} ({1:N2} GB)" -f $it.Rel, ($it.MB / 1024)) -ForegroundColor DarkGray
        & robocopy (Split-Path -Parent $it.Source) $dstDir $name /J /R:2 /W:2 /NJH /NJS /NDL /NP | Out-Null
        $rc = $LASTEXITCODE
        if ($rc -ge 8) { Bad "gagal: $($it.Rel) (robocopy $rc)"; $fail++ }
    }
    if ($fail -eq 0) { Ok 'Semua file tersalin.' } else { Bad "$fail file gagal disalin." }
}

# --------------------------------------------------------- manifest SHA256 ---
Step 'Membuat manifest SHA256 di target'
$manifest = Join-Path $tgtFull 'MANIFEST.sha256'
$lines = New-Object System.Collections.Generic.List[string]
$badHash = 0
foreach ($it in $items) {
    $dst = Join-Path $tgtFull $it.Rel
    if (-not (Test-Path -LiteralPath $dst)) { Bad "hilang di target: $($it.Rel)"; $badHash++; continue }
    $h = (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash
    $lines.Add("$h  $($it.Rel -replace '\\', '/')")
}
$lines | Set-Content -LiteralPath $manifest -Encoding ASCII
Ok "manifest: $manifest ($($lines.Count) entri)"

# ------------------------------------------------------- panduan restore -----
$guide = @"
BACKUP OFFLINE - Vivo Y91 (PD1818EF) Port Toolkit
Dibuat: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
Sumber : $srcFull
Target : $tgtFull

ISI BACKUP
----------
$(if ($items) { ($items | ForEach-Object { " - $($_.Rel)  ($($_.MB) MB)  [$($_.Note)]" }) -join "`r`n" })

CARA PAKAI DI KOMPUTER LAIN
---------------------------
1. Clone repo:
     git clone https://github.com/Rexshin20/Port-rom-vivo.git D:\VivoY91_Port

2. Salin balik file besar dari backup ini:
     robocopy "$tgtFull\3_Donor_ROM" "D:\VivoY91_Port\3_Donor_ROM" /J /E
     robocopy "$tgtFull\4_Backup_Asli" "D:\VivoY91_Port\4_Backup_Asli" /J /E

3. Verifikasi integritas:
     Get-Content "$manifest" | ForEach-Object {
       if (`$_ -match '^([0-9A-F]{64})\s+(.+)$') {
         `$h = (Get-FileHash "D:\VivoY91_Port\`$(`$Matches[2] -replace '/','\')" -Algorithm SHA256).Hash
         if (`$h -ne `$Matches[1]) { "RUSAK: `$(`$Matches[2])" }
       }
     }

CATATAN PENTING
---------------
- 4_Backup_Asli berisi IMEI + data baseband unik. Jangan diunggah ke internet.
- 3_Donor_ROM bisa dipulihkan tanpa backup ini: jalankan 3_Donor_ROM\fetch_donor.ps1
- Simpan minimal 2 SALINAN di media berbeda (HDD eksternal + cloud pribadi).
"@
$guide | Set-Content -LiteralPath (Join-Path $tgtFull 'CARA_RESTORE.txt') -Encoding UTF8
Ok 'panduan restore: CARA_RESTORE.txt'

Step 'Selesai'
if ($badHash -gt 0) { Bad "$badHash file bermasalah saat verifikasi."; exit 1 }
Ok "Backup lengkap & terverifikasi di: $tgtFull"
