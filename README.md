# Port ROM Vivo Y91 (1817 / PD1818EF) — Cross-Port Toolkit

Toolkit **100% Windows Native** (PowerShell + Batch) untuk cross-porting custom ROM
ke **Vivo Y91 `vivo 1817` / PD1818EF** — Snapdragon 439 (SDM439 / MSM8937), arm64-v8a,
RAM 2 GB, stok Android 8.1.0 (Funtouch 4.5, patch 2021-05-01, Treble A-only / VNDK 27–28).

Tanpa WSL, tanpa Linux, tanpa VM.

---

## Struktur

| Folder | Isi |
|---|---|
| `1_Tools\` | AIK-Windows + magiskboot, ext4tools (make_ext4fs), imgtools (simg2img), 7-Zip, edl-ng, platform-tools |
| `2_Stock_QFIL\` | firmware stok + `loaders\` (7 firehose loader Vivo/MSM8937) |
| `3_Donor_ROM\` | donor GSI (lihat `3_Donor_ROM\README.md`) |
| `4_Backup_Asli\` | dump partisi asli (**tidak di-commit** — sensitif) |
| `5_Output\` | hasil akhir `boot_patched.img`, `system_ported.img` |

## Skrip

| Skrip | Fungsi |
|---|---|
| `audit_fase1.ps1` | audit kelengkapan bahan |
| `patch_boot.ps1` | patch `fstab.qcom` + cmdline + flag vbmeta → `5_Output\boot_patched.img` |
| `auto_dump_edl.ps1` | dump 9 partisi via EDL 9008 (READ-ONLY, auto-pilih loader) |
| `verify_dumps.ps1` | validasi dump + SHA256 + batas ukuran partisi |
| `get_stock_firmware.ps1` | unduh firmware dengan resume |
| `3_Donor_ROM\fetch_donor.ps1` | pulihkan donor GSI (file besar) |

## Alur cepat

```powershell
cd D:\VivoY91_Port

# 1. audit bahan
powershell -NoProfile -ExecutionPolicy Bypass -File .\audit_fase1.ps1

# 2. pulihkan donor (kalau belum ada)
powershell -NoProfile -ExecutionPolicy Bypass -File .\3_Donor_ROM\fetch_donor.ps1

# 3. dump partisi asli (HP harus di mode EDL 9008)
powershell -NoProfile -ExecutionPolicy Bypass -File .\auto_dump_edl.ps1 -DryRun   # tes GPT
powershell -NoProfile -ExecutionPolicy Bypass -File .\auto_dump_edl.ps1

# 4. patch boot
powershell -NoProfile -ExecutionPolicy Bypass -File .\patch_boot.ps1
```

## Toolchain pengganti CRB (terbukti jalan)

```
ekstrak : 1_Tools\7zip\...\7z.exe  x  system.img        (7z bisa baca ext4)
edit    : PowerShell (build.prop, keylayout, debloat)
build   : 1_Tools\ext4tools\make_ext4fs.exe -s -l <size> -a system -L system out.img <folder>
sparse  : 1_Tools\imgtools\img2simg.exe  /  simg2img.exe
```

## Keamanan

- `auto_dump_edl.ps1` hanya memakai `printgpt` + `read-part` — **tidak ada perintah tulis**.
- `modemst1`, `modemst2`, `fsg`, `persist`, `devinfo`, `abl`, `xbl` hanya dibaca, tidak pernah ditulis.
- `4_Backup_Asli\` tidak di-commit: `modemst*`/`fsg`/`persist` memuat **IMEI & data baseband**.

Status lengkap & gate teknis: lihat [`STATUS.md`](STATUS.md).
