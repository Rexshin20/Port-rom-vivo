# Ambil ulang donor GSI (file besar tidak disimpan di Git)

Image donor berukuran **1.39–1.94 GB**, melebihi batas keras GitHub (100 MB per file,
dan Git LFS gratis hanya 1 GB). Karena itu file `.img` / `.img.xz` **di-ignore** dari repo,
tapi bisa dipulihkan byte-per-byte lewat skrip ini.

## Pemulihan otomatis (1 perintah)

```powershell
cd D:\VivoY91_Port\3_Donor_ROM
powershell -NoProfile -ExecutionPolicy Bypass -File .\fetch_donor.ps1
```

Skrip akan:
1. Unduh `system-arm64-aonly-vanilla-nosu_v123.img.xz` (429 MB) dari GitHub Releases phhusson,
   dengan resume (`curl -C -`), lalu **verifikasi SHA256**.
2. Ekstrak `.xz` → sparse `.img` dengan `1_Tools\7zip\...\7z.exe`.
3. Konversi sparse → raw ext4 `donor_system_raw.img` dengan `1_Tools\imgtools\simg2img.exe`.
4. Verifikasi ulang SHA256 hasil akhir.

## Hash referensi

| File | SHA256 |
|---|---|
| `system-arm64-aonly-vanilla-nosu_v123.img.xz` | `4AE137AB6B02F8DACAED920C57E3D8877E2A382D843B093FACAE0B9B687C3AB4` |
| `system-arm64-aonly-vanilla-nosu_v123.img` (sparse) | `F8B05EAEF4A5BAE7E2F9A9F6E69A8E1010D4B30508D8D3FEA926702C8F451FCD` |
| `donor_system_raw.img` (raw ext4) | `F894B55669E9F36376E98E7A65B601BD561ADE4D1E886CE2DD386A1B6B0ACC2A` |

## Spesifikasi donor

- **Phh-Treble AOSP 9.0 v123**, `arm64-aonly-vanilla-nosu`
- Android 9 / SDK 28, tanpa GApps, tanpa root
- A-only (bukan A/B) → cocok untuk Vivo 1817 yang non-A/B
- SDK 28 → cocok dengan vendor VNDK 27–28 milik Fongo 8.1

## Alternatif donor

Kalau butuh donor lain (LineageOS / Redmi 8 `olive`), ganti URL di dalam `fetch_donor.ps1`.
Untuk LineageOS 18.1 GSI: **tidak disarankan** untuk vendor Android 8.1, karena butuh VNDK 30.
