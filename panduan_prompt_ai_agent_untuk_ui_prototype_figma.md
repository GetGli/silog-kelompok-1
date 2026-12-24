# PANDUAN PEMBUATAN UI PROTOTYPE INTERAKTIF & WIREFRAME FIGMA
**Proyek:** SiLog — Sistem Distribusi Produk Perishable Berbasis FEFO, Kapasitas Muatan Kendaraan & Offline-First
**Tujuan:** Dokumen ini berfungsi sebagai *system prompt* dan spesifikasi teknis bagi AI Agent (Anti Gravity) untuk membangun pratinjau antarmuka (*interactive wireframe webpage*) seluruh layar aplikasi beserta data tiruan (*dummy data*), sekaligus siap diimpor menjadi *layer* terstruktur di Figma.

---

## 1. INSTRUKSI UTAMA UNTUK AI AGENT (ANTI GRAVITY)

> **Salin dan berikan perintah berikut kepada AI Agent di Anti Gravity:**
> "Baca seluruh spesifikasi pada file `PANDUAN_UI_PROTOTYPE.md` ini. Buatkan satu file pratinjau web mandiri bernama `ui_prototype_silog.html` di dalam folder `docs/wireframe/` menggunakan HTML5, Tailwind CSS (via CDN), dan Vanilla JavaScript. Halaman web tersebut harus menampilkan keseluruhan 7 layar aplikasi mobile (`360px x 800px`) secara berdampingan maupun dalam mode simulasi klik interaktif antarlayar, dilengkapi switcher untuk 3 Aktor (Operator, Petugas Gudang, Pengemudi) dan switcher 4 Kondisi Layar (Normal, Kosong, Memuat, Gagal) sesuai aturan Modul 12."

---

## 2. ATURAN DESAIN & KOMPATIBILITAS FIGMA (`html.to.design`)

Agar hasil halaman HTML dapat diimpor dengan sempurna ke Figma menjadi komponen/frame yang rapi dan terpisah, AI Agent **WAJIB** mematuhi aturan berikut:

1. **Ukuran Frame Layar:** Setiap layar mobile wajib dibungkus dalam kontainer `div` berukuran tetap `width: 360px` dan `min-height: 800px`, dengan sudut membulat (`rounded-3xl`), border tipis, dan label judul jelas di atas setiap frame (contoh: `01 - Login`, `02 - Beranda`, dst.).
2. **Gaya Visual Wireframe Modern (Low-to-Mid Fidelity):**
   - Gunakan palet warna netral & fungsional berbasis **Material Design 3**: Latar belakang `#F8FAFC`, permukaan kartu `#FFFFFF`, teks utama `#0F172A`, aksen utama Biru Logistik `#1D4ED8`, status Lolos FEFO/Aman `#15803D`, peringatan kapasitas `#D97706`, dan error/tolak FEFO `#B91C1C`.
   - Gunakan ikon vektor sederhana (SVG inline atau Lucide Icons CDN) yang tajam saat dikonversi ke Figma.
3. **Kontrol Panel Pratinjau (Di Luar Frame Mobile):**
   - Sediakan bilah kontrol di bagian atas halaman web (*sticky header*) yang **tidak ikut terpotong** saat ekspor layar, berisi:
     - **Filter Aktor:** `Semua Layar`, `Operator`, `Petugas Gudang`, `Pengemudi / Kurir`.
     - **Simulasi State Layar:** `Normal`, `Kosong (Empty)`, `Memuat (Loading)`, `Gagal (Error)`.
     - **Mode Tampilan:** `Grid Peta Navigasi (Semua Layar Tampil)` vs `Mode Interaktif (Klik Alur Layar)`.
4. **Data Tiruan (*Dummy Data*):** Dilarang menggunakan teks *Lorem Ipsum*. Seluruh nama barang, nomor *batch*, tanggal kedaluwarsa, berat muatan (kg), dan nama lokasi wajib menggunakan data logistik produk *perishable* Indonesia yang realistis.

---

## 3. SPESIFIKASI DATA TIRUAN (*DUMMY DATA*)

Gunakan dataset berikut secara konsisten di seluruh layar:

* **Akun Demo (3 Aktor):**
  * **Operator:** `Raka Pratama` (NIP: `SPV-01`)
  * **Petugas Gudang:** `Dimas Saputra` (NIP: `GDG-04`)
  * **Pengemudi:** `Budi Santoso` (NIP: `DRV-09` — Armada: *Daihatsu Gran Max Box B 9124 KXT*, Kapasitas Maksimal: **1.000 kg**)
* **Data Stok Batch Produk (Untuk Validasi FEFO):**
  * `BCH-2026-08A` | Susu UHT Full Cream 1L (Karton) | Exp: **2026-12-22** (Prioritas 1 — Harus Keluar Dulu) | Berat: `12 kg/karton`
  * `BCH-2026-11C` | Susu UHT Full Cream 1L (Karton) | Exp: **2027-02-15** (Prioritas 2 — Ditolak jika `08A` masih ada) | Berat: `12 kg/karton`
  * `BCH-2026-09B` | Yogurt Drink Stroberi (Pack) | Exp: **2026-12-25** | Berat: `8 kg/pack`
* **Daftar Manifest Pengiriman:**
  1. `DO-20261216-001` | Tujuan: **Swalayan Segar Jaya, Bandung** | Status: `Siap Muat` | Muatan: `840 / 1.000 kg (84%)` | Item: 50 Karton Susu UHT, 30 Pack Yogurt.
  2. `DO-20261216-002` | Tujuan: **Minimarket Mitra Utama, Cimahi** | Status: `Dalam Pengiriman` | Muatan: `960 / 1.000 kg (96% - Mendekati Batas)` | Item: 80 Karton Susu UHT.
  3. `DO-20261216-003` | Tujuan: **Toko Roti Harapan, Sumedang** | Status: `Selesai (Menunggu Sinkronisasi Offline)` | Muatan: `450 / 1.000 kg (45%)`.

---

## 4. RINCIAN 7 LAYAR UTAMA & 4 KONDISI LAYAR

Setiap layar berikut harus dibuatkan komponen tampilannya beserta simulasi **4 State** (Normal, Kosong, Memuat, Gagal):

### Layar 01: Login & Autentikasi (`screen-login`)
* **Aktor:** Semua Aktor
* **Komponen UI (Kondisi Normal):**
  * Logo aplikasi `SiLog` + subjudul *"Distribusi Perishable & Manajemen Armada"*.
  * Input field `ID Pengguna / Email` dan `Kata Sandi`.
  * Tombol pintas demo (*Quick Role Login*): `Masuk sebagai Operator`, `Masuk sebagai Petugas Gudang`, `Masuk sebagai Pengemudi`.
  * Badge indikator keamanan di bagian bawah: *"Penyimpanan Token Terenkripsi (AES-256)"*.
* **State Lainnya:**
  * *Memuat:* Tombol masuk menampilkan spinner *"Memverifikasi kredensial..."*.
  * *Gagal:* Banner merah *"ID Pengguna atau kata sandi tidak sesuai"*.

### Layar 02: Beranda / Dashboard Ringkas (`screen-dashboard`)
* **Aktor:** Semua Aktor (konten menyesuaikan peran aktif)
* **Komponen UI (Kondisi Normal):**
  * **Header Status Koneksi (Offline-First):** Pill indikator hijau `Online • Tersinkron` atau oranye `Offline • 1 Transaksi Tersimpan Lokal (Sembast)` dengan tombol `Sinkronkan Sekarang`.
  * **Kartu Ringkasan Hari Ini:** Total Pengiriman (`3 Manifest`), Persentase Isi Muatan Rata-rata (`75%`), dan Peringatan Kedaluwarsa (`2 Batch Mendekati Exp < 7 Hari`).
  * **Menu Cepat Sesuai Peran:**
    * Operator: tombol `+ Buat Rencana Pengiriman`.
    * Petugas Gudang: tombol `Mulai Scan Muat Barang (FEFO)`.
    * Pengemudi: tombol `Lihat Rute & Serah Terima`.
  * **Daftar Aktivitas Terbaru:** 3 item singkat dengan navigasi klik menuju Layar 03 atau Layar 06.
* **State Lainnya:**
  * *Kosong:* Ilustrasi kotak kosong + teks *"Belum ada jadwal distribusi untuk hari ini"*.
  * *Memuat:* Kartu skeleton abu-abu berkedip (*shimmer*).
  * *Gagal:* Banner peringatan *"Gagal memuat ringkasan server. Menampilkan data cache lokal terakhir."*.

### Layar 03: Daftar Pengiriman & Indikator Isi Muatan (`screen-delivery-list`)
* **Aktor:** Semua Aktor
* **Komponen UI (Kondisi Normal):**
  * Kolom pencarian nomor DO / tujuan + Chip Filter (`Semua`, `Siap Muat`, `Dikirim`, `Selesai`).
  * **Kartu Manifest Pengiriman** (menampilkan 3 data dummy DO):
    * Nomor DO, nama toko tujuan, dan badge status.
    * **Progress Bar Kapasitas Muatan Kendaraan:** Menampilkan label eksplisit `Persentase isi muatan: 84%` (`840 / 1.000 kg`) dengan warna hijau (`<85%`), kuning (`85–100% Mendekati Batas Muatan`), dan merah (`>100% Melebihi Daya Angkut / Overload`).
    * Tombol aksi cepat pada kartu menuju Layar 06 (Detail).
* **State Lainnya:**
  * *Kosong:* *"Tidak ada manifest pengiriman yang sesuai dengan filter"*.
  * *Memuat:* 3 baris skeleton kartu pengiriman.
  * *Gagal:* Pesan error dengan tombol `Muat Ulang Data`.

### Layar 04: Buat / Atur Muatan Pengiriman (`screen-create-manifest`)
* **Aktor:** Operator
* **Komponen UI (Kondisi Normal):**
  * Form pemilihan tujuan pelanggan dan pilihan Armada (`Gran Max Box — Batas Muatan 1.000 kg`).
  * **Kalkulator Daya Angkut Kendaraan Real-Time (Sticky Card):** Menampilkan persentase isi muatan dan sisa batas muatan secara langsung setiap kali jumlah barang ditambah/dikurangi (misal: `Persentase isi muatan: 104% • Terisi: 1.040 / 1.000 kg — PERINGATAN: Melebihi batas muatan 40 kg!`).
  * Daftar pilihan produk beserta informasi *batch* FEFO yang direkomendasikan sistem secara otomatis.
  * Tombol `Simpan & Tugaskan ke Gudang` (nonaktif/terkunci jika muatan melebihi 100% daya angkut kendaraan / batas muatan agar tidak *overload*).
* **State Lainnya:**
  * *Kosong:* Daftar item muatan belum dipilih (*"Tambahkan minimal 1 produk untuk menghitung kapasitas muatan"*).
  * *Memuat:* Indikator proses menyimpan jadwal pengiriman.
  * *Gagal:* Alert merah *"Daya angkut kendaraan (batas muatan 1.000 kg) terlampaui. Kurangi muatan atau ganti armada."*.

### Layar 05: Pemindaian Barcode & Validasi FEFO (`screen-scan-fefo`)
* **Aktor:** Petugas Gudang
* **Komponen UI (Kondisi Normal):**
  * Area simulasi jendela kamera pemindai barcode dengan garis laser hijau di tengah + tombol simulasi cepat: `[Simulasi Scan Batch Valid: BCH-2026-08A]` dan `[Simulasi Scan Batch Salah Urutan: BCH-2026-11C]`.
  * **Kartu Hasil Validasi FEFO (Hijau — Lolos):**
    * Menampilkan kode batch `BCH-2026-08A`, tanggal kedaluwarsa `22 Des 2026`, status `LOLOS VALIDASI FEFO (Batch Terlama)`, serta pembaruan berat muatan kendaraan.
  * Daftar progres barang yang sudah dipindai vs target manifest (`35 / 50 Karton`).
* **State Lainnya:**
  * *Kosong:* Kamera siap memindai (*"Arahkan kamera ke barcode kemasan batch barang"*).
  * *Memuat:* *"Memeriksa urutan tanggal kedaluwarsa batch..."*.
  * *Gagal (Tolak FEFO):* Kartu merah besar: **`DITOLAK — PELANGGARAN FEFO!`** dengan penjelasan *"Batch BCH-2026-11C (Exp: 15 Feb 2027) tidak dapat dimuat karena masih tersedia Batch BCH-2026-08A (Exp: 22 Des 2026) di Rak A-02."*.

### Layar 06: Detail Pengiriman & Peta Armada (`screen-delivery-detail`)
* **Aktor:** Semua Aktor
* **Komponen UI (Kondisi Normal):**
  * **Kontainer Peta Geolokasi:** Menampilkan visualisasi peta rute dari Gudang ke titik koordinat tujuan pelanggan beserta estimasi jarak (`14,2 km`).
  * Rincian informasi armada, pengemudi, total berat muatan, dan daftar item *batch* yang dimuat.
  * **Tombol Aksi Dinamis di Bawah Layar:**
    * Jika aktor = *Petugas Gudang*: tombol `Lanjut Scan Barcode FEFO` (ke Layar 05).
    * Jika aktor = *Pengemudi*: tombol `Konfirmasi Serah Terima Barang` (ke Layar 07).
    * Jika aktor = *Operator*: tombol `Unduh Laporan Manifest`.
* **State Lainnya:**
  * *Kosong:* *"Rincian item manifest belum tersedia"*.
  * *Memuat:* Memuat titik koordinat peta dan detail manifest.
  * *Gagal:* *"Peta offline tidak tersedia. Koordinat tujuan tetap tersimpan: -6.917464, 107.619123"*.

### Layar 07: Serah Terima & Bukti Foto Offline-First (`screen-handover`)
* **Aktor:** Pengemudi / Kurir
* **Komponen UI (Kondisi Normal):**
  * Ringkasan paket yang diserahkan (`DO-20261216-001` — 80 Koli).
  * **Area Pengambilan Bukti Foto:** Kotak pratinjau foto kemasan di lokasi pelanggan + metadata otomatis (`Waktu: 16 Des 2026, 10:15 WIB` | `GPS: -6.9174, 107.6191` | `Hash SHA-256 Terverifikasi`).
  * Input `Nama Penerima di Lokasi` (contoh: *Ibu Ratna — Kepala Toko*) dan pilihan kondisi barang (`Baik & Lengkap` / `Ada Selisih`).
  * Tombol `Simpan Bukti Serah Terima` (menampilkan simulasi penyimpanan ke Sembast saat offline dan antrean sinkronisasi).
* **State Lainnya:**
  * *Kosong:* Kotak kamera kosong dengan tombol `Ambil Foto Bukti Serah Terima`.
  * *Memuat:* *"Menghitung checksum SHA-256 foto & menyimpan ke penyimpanan lokal..."*.
  * *Gagal:* *"Izin lokasi GPS atau kamera belum aktif. Aktifkan untuk melanjutkan serah terima."*.

---

## 5. ALUR NAVIGASI ANTARLAYAR (UNTUK PETA NAVIGASI & INTERAKSI KLIK)

AI Agent wajib menghubungkan interaksi klik pada `ui_prototype_silog.html` sesuai peta navigasi berikut:

1. **Layar 01 (Login)** $\rightarrow$ Klik peran demo $\rightarrow$ Masuk ke **Layar 02 (Beranda)** dengan peran aktif tersebut.
2. **Layar 02 (Beranda)** $\rightarrow$
   * Klik kartu ringkasan / menu daftar $\rightarrow$ **Layar 03 (Daftar Pengiriman)**.
   * Klik tombol `+ Buat Rencana` (Operator) $\rightarrow$ **Layar 04 (Buat Muatan)**.
   * Klik tombol `Mulai Scan FEFO` (Petugas Gudang) $\rightarrow$ **Layar 05 (Pemindaian FEFO)**.
3. **Layar 03 (Daftar Pengiriman)** $\rightarrow$ Klik salah satu kartu DO $\rightarrow$ **Layar 06 (Detail & Peta)**.
4. **Layar 04 (Buat Muatan)** $\rightarrow$ Klik `Simpan & Tugaskan` $\rightarrow$ Kembali ke **Layar 03 (Daftar Pengiriman)** dengan manifest baru muncul.
5. **Layar 06 (Detail & Peta)** $\rightarrow$
   * Klik `Scan Barang` (Petugas Gudang) $\rightarrow$ **Layar 05 (Pemindaian FEFO)**.
   * Klik `Serah Terima` (Pengemudi) $\rightarrow$ **Layar 07 (Serah Terima & Bukti Foto)**.
6. **Layar 07 (Serah Terima)** $\rightarrow$ Klik `Simpan Bukti` $\rightarrow$ Kembali ke **Layar 02 (Beranda)** dengan indikator status berubah menjadi `Tersimpan Offline / Selesai`.

---

## 6. LANGKAH EKSPOR KE FIGMA SETELAH HALAMAN WEB JADI

1. Jalankan atau buka file `docs/wireframe/ui_prototype_silog.html` melalui *Live Server* (misalnya `http://127.0.0.1:5500/docs/wireframe/ui_prototype_silog.html`).
2. Pastikan mode tampilan pada halaman web disetel ke **`Grid Peta Navigasi (Semua Layar Tampil)`** dan state disetel ke **`Normal`**.
3. Buka aplikasi **Figma** $\rightarrow$ buat file desain baru $\rightarrow$ jalankan plugin **`html.to.design`**.
4. Masukkan URL lokal dari *Live Server* (atau unggah file `.html` langsung melalui opsi *Upload HTML file* di plugin tersebut).
5. Ulangi langkah impor yang sama untuk state **`Kosong`**, **`Memuat`**, dan **`Gagal`** sehingga keempat kondisi layar yang diwajibkan Modul 12 tersusun lengkap di kanvas Figma dan siap diekspor ke PNG/PDF untuk asistensi.