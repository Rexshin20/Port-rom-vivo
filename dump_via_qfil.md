# Panduan Dump Partisi Vivo Y91 (PD1818EF) — QFIL Partition Manager
### 100% Windows Native · READ-ONLY · tanpa menulis apa pun ke perangkat

> Tujuan: mengisi `D:\VivoY91_Port\4_Backup_Asli\` dengan raw dump partisi asli.
> **Mode ini hanya MEMBACA.** Jangan menyentuh tombol Erase / Download / Load Image di tahap ini.

---

## 0. Prasyarat

| Kebutuhan | Keterangan |
|---|---|
| QPST/QFIL | QPST 2.7.496 atau lebih baru (QFIL ada di dalamnya) |
| Driver | **Qualcomm HS-USB QDLoader 9008** (wajib muncul di Device Manager → Ports) |
| Programmer | `prog_emmc_firehose_8937_ddr.mbn` dari paket firmware PD1818EF |
| Kabel | USB data bagus, **hindari hub**, port USB 2.0 lebih stabil |
| Baterai | minimal 50% |

Cek programmer Anda benar: buka `2_Stock_QFIL\prog_emmc_firehose_8937_ddr.mbn`, ukurannya biasanya **±700 KB – 1.5 MB**. Kalau hanya beberapa KB, file itu rusak/placeholder.

---

## 1. Masuk mode EDL (9008)

1. Matikan perangkat total (tekan Power ±10 detik).
2. Tancapkan kabel USB ke PC, **sambil menahan Vol+ dan Vol−**.
3. Cek Device Manager → **Ports (COM & LPT)** harus muncul:
   `Qualcomm HS-USB QDLoader 9008 (COMx)`
4. Kalau yang muncul malah `Qualcomm USB Diagnostics` atau `Android ADB Interface`, lepas kabel, ulangi. Kalau tetap gagal, coba tanpa baterai (jika bisa dibuka) atau tekan Power 12 detik saat kabel tertancap.

> Tidak muncul di Device Manager? Driver belum terpasang — install `Qualcomm_HS-USB_Driver` lalu scan hardware.

---

## 2. Konfigurasi QFIL

1. Jalankan **QFIL.exe**.
2. **Select Port** → pilih COM port yang muncul tadi.
3. Menu **Configuration → Firehose Configuration**:
   - `Device Type` : **eMMC**
   - `Programmer` : arahkan ke `D:\VivoY91_Port\2_Stock_QFIL\prog_emmc_firehose_8937_ddr.mbn`
   - `Storage Type` : **eMMC** (bukan UFS)
4. **Tools → Partition Manager** → **OK**.

Jika Partition Manager berhasil membuka daftar partisi, koneksi firehose sudah sah. Kalau muncul error `Firehose request failed` / `Sahara`, lihat bagian Troubleshooting di bawah.

---

## 3. Baca (Read) partisi — URUTAN PENTING

Klik kanan partisi → **Read Data** → simpan ke `D:\VivoY91_Port\4_Backup_Asli\` dengan **nama persis** berikut (harus sama, script validator bergantung pada nama ini):

### Prioritas 1 — identitas perangkat (WAJIB, lakukan paling awal)
| Partisi | Simpan sebagai | Perkiraan ukuran |
|---|---|---|
| `persist` | `persist` | 32 MB |
| `modemst1` | `modemst1` | 2 MB |
| `modemst2` | `modemst2` | 2 MB |
| `fsg` | `fsg` | 2 MB |
| `devinfo` | `devinfo.bin` | 1 MB |
| `devinfo` (backup) | `devinfo.bin` → salin jadi `devinfo.bin.bak` | — |

> ⚠️ `modemst1` / `modemst2` / `fsg` menyimpan **IMEI & data baseband**. Kalau hilang: sinyal mati permanen dan tidak bisa dipulihkan lewat flashing biasa. `persist` menyimpan kalibrasi sensor & WiFi/BT MAC.

### Prioritas 2 — bahan porting
| Partisi | Simpan sebagai | Perkiraan ukuran |
|---|---|---|
| `boot` | `boot.img` | 64 MB |
| `recovery` | `recovery.img` | 64 MB |
| `vendor` | `vendor.img` | 512 MB – 1 GB |
| `system` | `system.img` | 2.5 – 3.5 GB |

> `system` butuh waktu paling lama (5–20 menit). Jangan cabut kabel, jangan biarkan PC sleep.

### Prioritas 3 — referensi tambahan (sangat membantu Fase 3/4)
| Partisi | Simpan sebagai | Alasan |
|---|---|---|
| `vbmeta` | `vbmeta.img` | perlu untuk menonaktifkan verifikasi AVB |
| `dtbo` | `dtbo.img` | overlay DT (kamera/panel) |
| `misc`, `frp` | `misc.img`, `frp.img` | cadangan |
| `abl`, `xbl` | `abl.img`, `xbl.img` | **hanya dibaca sebagai cadangan, TIDAK akan pernah di-flash** |

---

## 4. Verifikasi hasil dump

Jalankan:

```powershell
cd D:\VivoY91_Port
powershell -NoProfile -ExecutionPolicy Bypass -File .\verify_dumps.ps1
```

Script akan:
- mendeteksi format tiap file (Android boot / sparse / ext4 / gzip / unknown),
- membuat `4_Backup_Asli\checksums.sha256`,
- membaca `2_Stock_QFIL\rawprogram0.xml` (jika ada) dan menampilkan **batas ukuran partisi resmi**, termasuk `system`.

Yang harus lolos:
- `boot.img` → magic `ANDROID!`
- `system.img`, `vendor.img`, `persist` → magic `ext4` (byte 1080–1081 = `53 EF`)
- `system.img` ukuran **sama dengan** batas partisi `system` di tabel (itu dump mentah seluruh partisi)

---

## 5. Troubleshooting

| Gejala | Penyebab & solusi |
|---|---|
| `Sahara protocol error` | Programmer salah / bukan untuk 8937-DDR. Ambil dari paket PD1818EF. |
| `Firehose read failed` | Coba `Storage Type = eMMC`, ganti port USB 2.0, atau restart QFIL. |
| Partition Manager kosong | Firehose tidak ter-load; ulangi langkah 2.3. |
| Perangkat keluar dari EDL sendiri | Kabel longgar / baterai habis. Tancapkan ulang sambil menahan Vol+ Vol−. |
| Diminta "authentication" / SMT auth | Vivo kadang mengunci EDL read. Solusi: pakai session QFIL yang sama dengan file `rawprogram0.xml` dari firmware PD1818EF, atau gunakan tool Vivo service resmi. **Jangan** coba-coba menulis partisi untuk "melewati" auth. |

---

## 6. Aturan aman (dipakai sepanjang proyek)

1. **Read-only** sampai semua dump lengkap + hash tersimpan.
2. Backup `4_Backup_Asli\` disalin ke folder lain (flashdisk/HDD eksternal) **sebelum** Fase 4.
3. Perintah tulis apa pun di Fase 4 hanya boleh menyentuh `boot` dan `system`. Tidak ada skenario di mana `modemst1`, `modemst2`, `fsg`, `persist`, `devinfo`, `abl`, `xbl` ikut ditulis.
4. Jangan pernah memakai **Erase All Before Download** di QFIL.

---

## 7. Alternatif jika EDL read terkunci

Jika Partition Manager menolak membaca:

1. **adb + root sementara** — hanya jika perangkat sudah root. Perintah: `adb shell su -c "dd if=/dev/block/bootdevice/by-name/system of=/sdcard/system.img"` lalu `adb pull`. Ini butuh root, dan stok Funtouch 4.5 belum root → biasanya tidak tersedia.
2. **TWRP port** — butuh unlock bootloader (tidak tersedia resmi di PD1818EF).
3. **Custom backup tool** berbasis firehose (`firehose` open-source) tetap butuh programmer sah yang sama.

Karena itu EDL + QFIL Partition Manager adalah jalur paling realistis. Jangan lanjut ke fase berikutnya sebelum minimal `boot`, `system`, `vendor`, `persist`, `modemst1/2`, `fsg` berhasil didump.
