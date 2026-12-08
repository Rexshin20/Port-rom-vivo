# generator boot.img sintetis untuk uji patch_boot.ps1 (bukan bagian produksi)
$ErrorActionPreference = 'Stop'
$t = 'D:\VivoY91_Port\_test'
New-Item -ItemType Directory -Force "$t\src" | Out-Null

$fstab = @"
# Android fstab file.
#<src>                                                  <mnt_point>         <type>  <mnt_flags and options>                                 <fs_mgr_flags>
/dev/block/bootdevice/by-name/system                     /system             ext4    ro,barrier=1,discard                                    wait,slotselect,avb=vbmeta,verify
/dev/block/bootdevice/by-name/vendor                     /vendor             ext4    ro,barrier=1,discard                                    wait,slotselect,avb=vbmeta,verify
/dev/block/bootdevice/by-name/userdata                   /data               ext4    nosuid,nodev,barrier=1,noauto_da_alloc,discard          wait,check,forceencrypt=footer,quota,reservedsize=128M
/dev/block/bootdevice/by-name/cache                      /cache              ext4    nosuid,nodev,barrier=1                                  wait,check
"@

function New-CpioNewc {
    param([string]$Name, [byte[]]$Data)
    $ms = New-Object System.IO.MemoryStream
    $nameBytes = [System.Text.Encoding]::ASCII.GetBytes($Name + [char]0)
    function Pad4([System.IO.MemoryStream]$s) { while ($s.Length % 4 -ne 0) { $s.WriteByte(0) } }
    function Hdr([int]$ino, [int]$mode, [int]$size, [int]$namesize) {
        $f = @($ino, $mode, 0, 0, 1, 0, $size, 0, 0, 0, 0, $namesize, 0) | ForEach-Object { '{0:X8}' -f $_ }
        return '070701' + ($f -join '')
    }
    $h = Hdr 1 0x81A4 $Data.Length $nameBytes.Length
    $hb = [System.Text.Encoding]::ASCII.GetBytes($h)
    $ms.Write($hb, 0, $hb.Length); Pad4 $ms
    $ms.Write($nameBytes, 0, $nameBytes.Length); Pad4 $ms
    $ms.Write($Data, 0, $Data.Length); Pad4 $ms
    # trailer
    $tn = [System.Text.Encoding]::ASCII.GetBytes("TRAILER!!!" + [char]0)
    $th = Hdr 0 0 0 $tn.Length
    $tb = [System.Text.Encoding]::ASCII.GetBytes($th)
    $ms.Write($tb, 0, $tb.Length); Pad4 $ms
    $ms.Write($tn, 0, $tn.Length); Pad4 $ms
    return $ms.ToArray()
}

$fstabBytes = [System.Text.Encoding]::UTF8.GetBytes($fstab)
[System.IO.File]::WriteAllBytes("$t\src\fstab.qcom", $fstabBytes)
# bangun cpio pakai magiskboot (path relatif! magiskboot tidak suka path absolut)
$mb = 'D:\VivoY91_Port\1_Tools\AIK-Windows\bin\magiskboot.exe'
Remove-Item "$t\rd" -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$t\rd" | Out-Null
Copy-Item "$t\src\fstab.qcom" "$t\rd\fstab.qcom" -Force
Remove-Item "$t\ramdisk.cpio" -Force -ErrorAction SilentlyContinue
$oldEap = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
Push-Location $t
& $mb cpio pack 'rd' 'ramdisk.cpio' *> $null
$packCode = $LASTEXITCODE
Pop-Location
$ErrorActionPreference = $oldEap
if ($packCode -ne 0) { throw "cpio pack gagal (exit $packCode)" }
$cpio = [System.IO.File]::ReadAllBytes("$t\ramdisk.cpio")

# gzip
$msGz = New-Object System.IO.MemoryStream
$gz = New-Object System.IO.Compression.GZipStream($msGz, [System.IO.Compression.CompressionLevel]::Optimal, $true)
$gz.Write($cpio, 0, $cpio.Length); $gz.Dispose()
$ram = $msGz.ToArray()
[System.IO.File]::WriteAllBytes("$t\ramdisk.gz", $ram)

# ---- rakit boot.img (header v0, page 2048) ----
$page = 2048
$kernel = New-Object byte[] 4096
$hdr = New-Object byte[] 2048
function W32([byte[]]$b, [int]$off, [long]$v) { $x = [BitConverter]::GetBytes([int]$v); [Array]::Copy($x, 0, $b, $off, 4) }
[Array]::Copy([Text.Encoding]::ASCII.GetBytes('ANDROID!'), 0, $hdr, 0, 8)
W32 $hdr 8  4096
W32 $hdr 12 0x80008000
W32 $hdr 16 ([uint32]$ram.Length)
W32 $hdr 20 0x81000000
W32 $hdr 24 0
W32 $hdr 28 0
W32 $hdr 32 0x80000100
W32 $hdr 36 $page
W32 $hdr 40 0
W32 $hdr 44 0x08010000
[Array]::Copy([Text.Encoding]::ASCII.GetBytes('msm8937_64'), 0, $hdr, 48, 10)
$cmd = 'console=ttyMSM0,115200n8 androidboot.hardware=qcom androidboot.console=ttyMSM0'
[Array]::Copy([Text.Encoding]::ASCII.GetBytes($cmd), 0, $hdr, 64, $cmd.Length)

function PadTo([int]$n, [int]$p) { $r = $n % $p; if ($r -eq 0) { 0 } else { $p - $r } }
$out = New-Object System.Collections.Generic.List[byte]
$out.AddRange($hdr)
$out.AddRange($kernel); $out.AddRange((New-Object byte[] (PadTo $kernel.Length $page)))
$out.AddRange($ram);    $out.AddRange((New-Object byte[] (PadTo $ram.Length $page)))
[System.IO.File]::WriteAllBytes("$t\boot.img", $out.ToArray())
"boot.img sintetis : {0} bytes" -f $out.Count
"  kernel          : {0} B" -f $kernel.Length
"  ramdisk(gz)     : {0} B" -f $ram.Length
"  cpio            : {0} B" -f $cpio.Length
