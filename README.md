# SiLog FEFO - Kelompok 1

Aplikasi proyek kelompok Praktikum Pemrograman IV untuk pencatatan stok dan pengiriman logistik.

## Baseline proyek

Baseline diambil dari cabang `praktikum/modul-10` pada repositori individu Modul 1 sampai Modul 10. Struktur kode mengikuti lapisan `model`, `data`, `layanan`, `tampilan`, dan `widget`.

## Menjalankan aplikasi

```powershell
flutter pub get
flutter run
```

## Pemeriksaan

```powershell
flutter analyze
flutter test
```

## Alur kerja Git

Repo ini menggunakan dua cabang utama:

- `main`: kode stabil yang sudah diuji.
- `dev`: cabang integrasi pekerjaan seluruh anggota.
- `fitur/<nama-fitur>`: cabang kerja per anggota dan per fitur.

### Inisialisasi cabang pengembangan

Koordinator membuat cabang `dev` dari `main` setelah baseline siap:

```powershell
git switch main
git pull origin main
git switch -c dev
git push -u origin dev
```

### Memulai pengerjaan fitur

Setiap anggota membuat cabang sendiri dari `dev`:

```powershell
git switch dev
git pull origin dev
git switch -c fitur/nama-fitur
```

Contoh:

```text
fitur/stok
fitur/pengiriman
fitur/pemindaian
fitur/peta-armada
```

### Menyimpan dan mengunggah pekerjaan

Gunakan format pesan commit yang konsisten:

```text
feat: menambah pencatatan stok
fix: memperbaiki perhitungan stok
docs: memperbarui dokumentasi proyek
```

```powershell
git add .
git commit -m "feat: menambah pencatatan stok"
git push -u origin fitur/nama-fitur
```

Gabungkan fitur ke `dev` melalui **Pull Request** pada GitHub:

1. Pilih cabang fitur sebagai source.
2. Pilih `dev` sebagai target.
3. Beri deskripsi ringkas tentang perubahan dan cara pengujian.
4. Mintalah pemeriksaan kode dari anggota lain.
5. Gabungkan hanya setelah tidak ada konflik dan pengujian berhasil.

Jangan push langsung ke `main`. Cabang `main` diperbarui dari `dev` hanya setelah versi integrasi dinyatakan siap dan diuji.

## Catatan integrasi

- Endpoint web sementara masih memakai `jsonplaceholder.typicode.com` pada modul data pengiriman.
- Endpoint produksi/FEFO akan diganti dan dikonfigurasi saat integrasi Modul 13.
