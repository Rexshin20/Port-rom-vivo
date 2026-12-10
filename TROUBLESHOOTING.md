# Troubleshooting — Port ROM Vivo Y91 (PD1818EF)

Kumpulan error yang **sudah pernah terjadi** saat membangun toolkit ini, beserta
penyebab dan solusinya. Semua langkah tetap 100% Windows (tanpa WSL/Linux).

---

## 1. `make_ext4fs` / build ext4

### `mke2fs -d <folder>` gagal `lstat` (path jadi mojibake)
```
__populate_fs: No such file or directory while lstat "ຓ�"
```
**Penyebab:** build `mke2fs` Windows tidak menangani path non-ASCII dengan benar.
**Solusi:** jangan pakai `mke2fs -d`. Gunakan `make_ext4fs.exe`:

```powershell
1_Tools\ext4tools\make_ext4fs.exe -s -l 1G -a system -L system out.img <folder>
```

### Image hasil build tidak bisa dibuka 7-Zip
Pastikan opsi `-s` (sparse) hanya dipakai bila image akan di-flash sebagai sparse.
`simg2img` dulu sebelum diperiksa manual:

```powershell
1_Tools\imgtools\simg2img.exe out.img out.raw.img
```

---

## 2. `magiskboot`

### `cpio pack` tidak menghasilkan apa-apa / file tidak ditemukan
**Penyebab:** `magiskboot` tidak menerima **path absolut** (khususnya ber-backslash).
**Solusi:** `Push-Location` ke folder kerja, lalu pakai path relatif.

```powershell
Push-Location $work
& $magiskboot cpio pack 'ramdisk_dir' 'ramdisk.cpio'
Pop-Location
```

### `cpio` tidak punya perintah `ls`
Benar — `magiskboot cpio` hanya mendukung `exists`, `extract`, `rm`, `add`, `mkdir`, dll.
Untuk melihat isi cpio, pakai 7-Zip (`7z l ramdisk.cpio`).

### `NativeCommandError` padahal exit code 0
**Penyebab:** PowerShell 5.1 melempar error bila exe menulis ke `stderr`
sementara `$ErrorActionPreference = 'Stop'`.
**Solusi:** bungkus pemanggilan native dan set `ErrorActionPreference = 'Continue'`
di dalam wrapper (lihat `Invoke-Native` di `patch_boot.ps1`).

---

## 3. Unduhan & jaringan

### `Could not resolve host: github.com`
DNS lokal kadang gagal sesaat (terutama setelah idle).
**Solusi:** ulangi perintah, atau:

```powershell
ipconfig /flushdns
Resolve-DnsName github.com
```

Semua unduhan di repo ini memakai `curl.exe -L -C - --retry-all-errors`
sehingga aman diulang tanpa kehilangan progres.

### GitHub menolak file > 100 MB
**Solusi:** image besar tidak disimpan di Git. Pulihkan dengan
`3_Donor_ROM\fetch_donor.ps1` (sudah memverifikasi SHA256).

---

## 4. EDL 9008 (dump / flash)

### `No Qualcomm EDL devices found` padahal HP tercolok
Urutan penyebab paling sering:

1. **HP belum di mode 9008.** Cek Device Manager — harus muncul
   `Qualcomm HS-USB QDLoader 9008`.
2. **Driver salah jenis.** `edl-ng` memakai **libusb/WinUSB**; driver Qualcomm
   resmi (`qcusbser.sys`, device COM) **tidak bisa** dipakai libusb.
   - Jalur `edl-ng` → ganti driver ke **WinUSB** (Zadig).
   - Jalur QFIL → pakai driver **Qualcomm** (tidak bisa bersamaan).
3. **Loader ditolak.** Coba loader lain di `2_Stock_QFIL\loaders\`
   (skrip mencoba 7 loader otomatis; yang berhasil dicatat di `loader_ok.txt`).
4. **Butuh test point**, bukan kombinasi tombol volume.

### `printgpt` berhasil tapi `read-part` gagal
Sebagian unit menolak baca partisi tertentu (auth Vivo). Coba loader yang
lebih cocok, atau pakai QFIL Partition Manager (`dump_via_qfil.md`).

---

## 5. Boot image

### `magic bukan ANDROID!`
File yang diberikan bukan boot image (mungkin `boot.img` hasil dump sparse,
atau file lain). Periksa 8 byte pertama; bila sparse (`3A FF 26 ED`),
konversi dulu dengan `simg2img`.

### `header_version 3/4 belum didukung`
Header v3/v4 (Android 11+) tidak dipakai di perangkat ini (Android 8.1 = v0/v1).
Kalau muncul, berarti file berasal dari perangkat lain.

---

## 6. Aturan keamanan yang tidak boleh dilanggar

- `auto_dump_edl.ps1` hanya `printgpt` + `read-part` — **tidak ada perintah tulis**.
- Jangan pernah menulis ke `modemst1`, `modemst2`, `fsg`, `persist`, `devinfo`,
  `abl`, `xbl`.
- `4_Backup_Asli\` memuat IMEI — jangan pernah commit atau unggah ke internet.
- Backup dump asli minimal 2 salinan (`backup_offline.ps1`).
