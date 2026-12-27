import '../model/produk_batch.dart';

/// Data contoh stok batch untuk pengujian dan demonstrasi validasi FEFO
/// (KF-02 & KF-06) ketika cache lokal `produk_batch_store` masih kosong.
///
/// Sengaja memuat beberapa pasangan batch produk yang sama dengan tanggal
/// kedaluwarsa berbeda agar skenario lolos/ditolak FEFO mudah diperagakan.
List<ProdukBatch> buatDataBatchContoh() => [
      ProdukBatch(
        idBatch: 'BCH-2026-08A',
        kodeBarcode: '8991234560012',
        namaProduk: 'Susu UHT Full Cream 1L',
        beratSatuanKg: 12.0,
        tanggalKedaluwarsa: DateTime.utc(2027, 1, 5),
        jumlahStok: 50,
      ),
      ProdukBatch(
        idBatch: 'BCH-2026-11C',
        kodeBarcode: '8991234560029',
        namaProduk: 'Susu UHT Full Cream 1L',
        beratSatuanKg: 12.0,
        tanggalKedaluwarsa: DateTime.utc(2027, 2, 15),
        jumlahStok: 80,
      ),
      ProdukBatch(
        idBatch: 'BCH-2026-09B',
        kodeBarcode: '8991234560036',
        namaProduk: 'Yogurt Drink Stroberi',
        beratSatuanKg: 8.0,
        tanggalKedaluwarsa: DateTime.utc(2027, 1, 8),
        jumlahStok: 35,
      ),
      ProdukBatch(
        idBatch: 'BCH-2026-12D',
        kodeBarcode: '8991234560043',
        namaProduk: 'Yogurt Drink Stroberi',
        beratSatuanKg: 8.0,
        tanggalKedaluwarsa: DateTime.utc(2027, 3, 20),
        jumlahStok: 60,
      ),
    ];
