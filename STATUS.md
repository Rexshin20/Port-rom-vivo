# STATUS PROYEK — Cross-Port ROM Vivo Y91 (PD1818EF)

Update terakhir: autopilot run #1 (Fase 1 selesai, Fase 2 siap & teruji, Fase 3 toolchain siap)

---

## 1. Inventori yang SUDAH terpasang

### `1_Tools\`
| Komponen | Versi / sumber | Fungsi |
|---|---|---|
| `platform-tools\adb.exe`, `fastboot.exe` | 37.0.1 | ADB + flashing |
| `AIK-Windows\` (unpackimg/repackimg/cleanup .bat) | osm0sis AIK (GitHub master) | skrip referensi |
| `AIK-Windows\bin\magiskboot.exe` | MagiskBoot (svoboda18 1.0-3, Windows) | **mesin utama** unpack/repack boot |
| `ext4tools\make_ext4fs.exe` | svoboda18 android_tools (MINGW) | **build ext4 dari folder** (pengganti CRB) |
| `ext4tools\e2fstool.exe` | idem | ekstrak ext4 lengkap (symlink+perm) |
| `ext4tools\mke2fs.exe`, `e2fsdroid.exe` | idem | utilitas tambahan (`-d` rusak di Windows, jangan dipakai) |
| `imgtools\simg2img.exe`, `img2simg.exe`, `ext2simg.exe`, `append2simg.exe` | Rprop/aosp15_partition_tools | konversi sparse ↔ raw |
| `7zip\Files\7-Zip\7z.exe` + `7z.dll` | 25.01 x64 | baca **ext4**, **xz**, **7z** |
| `edl\edl-ng.exe` + `libusb-1.0.dll` | edl-ng 1.6.0 (Windows x64 native) | dump/flash EDL tanpa Python |

**Catatan:** CRB **tidak** diunduh — CRB 4 berbayar tanpa trial, CRB 3 hanya lewat mirror Mediafire/Mega yang tidak bisa diotomasi. Toolchain di atas sudah menggantikan seluruh fungsi CRB yang kita butuhkan (ekstrak ext4 → edit → build ext4 sparse).

### `2_Stock_QFIL\loaders\` — 7 firehose loader
| File | Ukuran | Status |
|---|---|---|
| `6004000000010000_..._fhprg.bin` | 686 KB | firehose penuh (Vivo) |
| `0000000000730003_..._fhprg_vivo_pd2020.bin` | 685 KB | firehose penuh (Vivo) |
| `000950e100730003_..._fhprg.bin` | 622 KB | firehose penuh (Vivo) |
| `009600e100000000_..._fhprg_peek.bin` | 272 KB | peek (SDM439) |
| 3× `qualcomm/model_generic/msm8937/..._peek.bin` | ~400 KB | peek |

Sumber: `github.com/bkerler/Loaders`.

### `3_Donor_ROM\`
| File | Ukuran | Keterangan |
|---|---|---|
| `system-arm64-aonly-vanilla-nosu_v123.img.xz` | 429 MB | arsip asli |
| `system-arm64-aonly-vanilla-nosu_v123.img` | 1.39 GiB | sparse |
| `donor_system_raw.img` | **1.94 GiB (2,080,374,784 B)** | **ext4 raw, magic 53EF valid** |

Donor = **Phh-Treble AOSP 9 (SDK 28) arm64 A-only vanilla, tanpa GApps/SU**.
Ini pilihan paling tepat: varian `aonly` cocok untuk perangkat non-A/B, dan SDK 28 cocok untuk vendor VNDK 27–28 Vivo.

---

## 2. Skrip yang sudah dibuat & diuji

| Skrip | Status uji | Fungsi |
|---|---|---|
| `patch_boot.ps1` | ✅ **teruji end-to-end** pada boot.img sintetis | patch cmdline + fstab + flag vbmeta, repack ke `5_Output\boot_patched.img` |
| `auto_dump_edl.ps1` | ✅ parse & jalan (gagal rapi tanpa device) | auto-pilih loader, dump 9 partisi, panggil verifikasi |
| `verify_dumps.ps1` | ✅ | deteksi format dump + SHA256 + batas partisi |
| `audit_fase1.ps1` | ✅ | audit kelengkapan bahan |
| `get_stock_firmware.ps1` | ✅ tulis, belum dipakai | unduh firmware dengan resume (`curl -C -`) + ekstrak otomatis |
| `dump_via_qfil.md` | — | panduan dump lewat QFIL GUI (jalur cadangan) |

### Bukti uji `patch_boot.ps1`
```
cmdline baru : ... androidboot.selinux=permissive androidboot.veritymode=disabled
fstab baris 3: wait,slotselect,avb=vbmeta,verify        -> wait,slotselect
fstab baris 4: wait,slotselect,avb=vbmeta,verify        -> wait,slotselect
fstab baris 5: wait,check,forceencrypt=footer,quota...  -> wait,check,encryptable=footer,quota...
repack        : OK, cmdline permissive terverifikasi, delta ukuran 0 byte
```

---

## 3. Yang MASIH terblokir

### A. `2_Stock_QFIL` — firmware PD1818EF
Semua mirror (romdevelopers, ahmadservicecenter, firmwarefile, mobifirmware) mengarah ke **Mediafire / Google Drive / premium** → tidak bisa diotomasi.

**Tapi tidak wajib untuk dump.** Loader firehose sudah kita punya, jadi `auto_dump_edl.ps1` bisa membaca partisi tanpa firmware penuh. Firmware baru dibutuhkan kalau:
- EDL read ditolak (auth Vivo), atau
- kita perlu `rawprogram0.xml` untuk mengetahui **batas ukuran partisi system** secara pasti.

Alternatif cepat menentukan batas partisi: `auto_dump_edl.ps1` menyimpan `_gpt.txt` dari `printgpt` — ukuran partisi ada di situ.

### B. `4_Backup_Asli` — dump partisi
Butuh **tindakan fisik**: colok HP dalam mode EDL 9008. Ini satu-satunya langkah yang tidak bisa diotomasi.

### C. CRB — opsional
Kalau tetap ingin GUI CRB: CRB 4 (`crbplus-setup.exe`, 8.97 MB, berbayar) atau CRB 3.4.0 (219 MB `crb_340.7z`, free + fitur donate). Keduanya butuh login/klik manual.

---

## 4. ⚠️ Tiga gate teknis yang harus disadari sebelum lanjut

### Gate #1 — Driver Windows (WinUSB vs driver serial Qualcomm)
`edl-ng` memakai **libusb**, yang di Windows hanya bisa mengakses device bila driver-nya **WinUSB/libusbK**.
Driver resmi Qualcomm (QDLoader 9008 = `qcusbser.sys`, driver COM) **tidak** bisa dipakai libusb.

Artinya:
- Untuk `auto_dump_edl.ps1` → device harus di-bind ke **WinUSB** (pakai Zadig).
- Untuk QFIL → device harus di-bind ke **driver Qualcomm**.
- Keduanya **tidak bisa bersamaan**; harus ganti driver saat berpindah jalur.

Kalau tidak mau utak-atik driver: pakai QFIL Partition Manager (`dump_via_qfil.md`) — lebih lambat, tapi tanpa ganti driver.

### Gate #2 — Bootloader lock (paling menentukan)
PD1818EF umumnya **tidak punya unlock bootloader resmi**. Boot yang sudah dimodifikasi akan tetap diverifikasi ABL. Kalau secure boot aktif dan bootloader terkunci, `boot_patched.img` **tidak akan lolos verifikasi** → bootloop, apa pun yang kita patch.

Konsekuensi: proyek ini hanya bisa berjalan bila salah satu terpenuhi:
1. bootloader perangkat sudah/ bisa di-unlock, atau
2. ada jalur bypass (mis. exploit devinfo — **tidak saya rekomendasikan**, dan bertentangan dengan aturan safety Anda), atau
3. perangkat menerima `fastboot flash` pada partisi boot/system (perlu unlock juga).

Saya perlu status bootloader perangkat Anda sebelum Fase 4. Cek di fastboot: `fastboot getvar unlocked` atau lihat layar boot (warning "orange state").

### Gate #3 — Ukuran partisi `system`
GSI donor = **1.94 GiB raw**. Ukuran partisi system Vivo 1817 varian 2/16 GB bisa lebih kecil dari itu. Kalau iya, GSI harus di-debloat/di-shrink, atau pakai GSI yang lebih kecil.
Angka pastinya baru diketahui setelah `printgpt` / `rawprogram0.xml`.

---

## 5. Kapan HP perlu dicolok?

**Belum sekarang.** Urutannya:

1. Pasang **QPST/QFIL + driver Qualcomm** (untuk jalur aman), dan/atau **Zadig** (untuk jalur edl-ng).
2. Colok HP dalam EDL 9008.
3. Jalankan `.\auto_dump_edl.ps1 -DryRun` → kalau GPT terbaca, lanjut tanpa `-DryRun`.
4. `verify_dumps.ps1` otomatis jalan di akhir.
5. Salin `4_Backup_Asli\` ke HDD/flashdisk eksternal **sebelum** fase flashing.

Kalau langkah 3 gagal: pakai QFIL Partition Manager sesuai `dump_via_qfil.md`.

---

## 6. Aturan safety yang dipegang skrip

- Tidak ada satu pun perintah tulis/erase di `auto_dump_edl.ps1` (hanya `printgpt` + `read-part`).
- `modemst1`, `modemst2`, `fsg`, `persist`, `devinfo`, `abl`, `xbl` hanya dibaca, tidak pernah ditulis.
- `patch_boot.ps1` hanya menulis ke `5_Output\`, tidak menyentuh `4_Backup_Asli\`.
- Semua output build diverifikasi ukurannya sebelum dianggap siap flash.

---

## 7. Folder kerja

| Folder | Isi |
|---|---|
| `_work\` | log (`patch_boot.log`, `auto_dump_edl.log`) + workdir boot |
| `_downloads\` | arsip mentah unduhan (boleh dihapus) |
| `_test\` | fixture boot.img sintetis untuk uji `patch_boot.ps1` |
