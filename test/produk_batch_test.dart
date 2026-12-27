import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

import 'package:silog_app/data/produk_batch_repository.dart';
import 'package:silog_app/model/detail_muatan.dart';
import 'package:silog_app/model/produk_batch.dart';

void main() {
  group('Model ProdukBatch', () {
    test('serialisasi toMap dan deserialisasi fromMap konsisten (ISO 8601)', () {
      final batch = ProdukBatch(
        idBatch: 'BCH-2026-08A',
        kodeBarcode: '8991234560012',
        namaProduk: 'Susu UHT Full Cream 1L',
        beratSatuanKg: 12.0,
        tanggalKedaluwarsa: DateTime.utc(2027, 1, 5),
        jumlahStok: 50,
      );

      final map = batch.toMap();
      expect(map['tanggalKedaluwarsa'], '2027-01-05T00:00:00.000Z');

      final pulih = ProdukBatch.fromMap(map);
      expect(pulih.idBatch, batch.idBatch);
      expect(pulih.kodeBarcode, batch.kodeBarcode);
      expect(pulih.namaProduk, batch.namaProduk);
      expect(pulih.beratSatuanKg, 12.0);
      expect(pulih.tanggalKedaluwarsa, batch.tanggalKedaluwarsa);
      expect(pulih.jumlahStok, 50);
    });

    test('fromJson mendukung format snake_case REST API', () {
      final batch = ProdukBatch.fromJson({
        'id_batch': 'BCH-2026-09B',
        'kode_barcode': '8991234560036',
        'nama_produk': 'Yogurt Drink Stroberi',
        'berat_satuan_kg': 8,
        'tanggal_kedaluwarsa': '2027-01-08T00:00:00Z',
        'jumlah_stok': 35,
      });

      expect(batch.idBatch, 'BCH-2026-09B');
      expect(batch.beratSatuanKg, 8.0);
      expect(batch.jumlahStok, 35);
    });

    test('menolak berat <= 0 atau stok negatif', () {
      expect(
        () => ProdukBatch(
          idBatch: 'B-1',
          kodeBarcode: '123',
          namaProduk: 'Susu',
          beratSatuanKg: 0,
          tanggalKedaluwarsa: DateTime.utc(2027, 1, 1),
          jumlahStok: 10,
        ),
        throwsArgumentError,
      );
      expect(
        () => ProdukBatch(
          idBatch: 'B-1',
          kodeBarcode: '123',
          namaProduk: 'Susu',
          beratSatuanKg: 5,
          tanggalKedaluwarsa: DateTime.utc(2027, 1, 1),
          jumlahStok: -1,
        ),
        throwsArgumentError,
      );
    });

    test('deteksi isMendekatiKedaluwarsa (< 14 hari) untuk KF-06', () {
      final sekarang = DateTime.utc(2026, 12, 27);
      final dekat = ProdukBatch(
        idBatch: 'B-DEKAT',
        kodeBarcode: '111',
        namaProduk: 'Yogurt',
        beratSatuanKg: 4,
        tanggalKedaluwarsa: DateTime.utc(2027, 1, 5), // 9 hari lagi
        jumlahStok: 10,
      );
      final jauh = dekat.salinDengan(
        idBatch: 'B-JAUH',
        tanggalKedaluwarsa: DateTime.utc(2027, 2, 15),
      );
      final habis = dekat.salinDengan(idBatch: 'B-HABIS', jumlahStok: 0);

      expect(dekat.isMendekatiKedaluwarsa(sekarang: sekarang), isTrue);
      expect(jauh.isMendekatiKedaluwarsa(sekarang: sekarang), isFalse);
      expect(habis.isMendekatiKedaluwarsa(sekarang: sekarang), isFalse);
    });
  });

  group('Model DetailMuatan', () {
    test('hitungSubtotal menghitung berat otomatis dan serialisasi konsisten', () {
      final detail = DetailMuatan.buat(
        idDetail: 'DTL-001',
        idPengiriman: 'DO-20261227-001',
        idBatch: 'BCH-2026-08A',
        jumlahUnit: 20,
        beratSatuanKg: 12.0,
      );

      expect(detail.subtotalBeratKg, 240.0);

      final pulih = DetailMuatan.fromMap(detail.toMap());
      expect(pulih.idDetail, 'DTL-001');
      expect(pulih.subtotalBeratKg, 240.0);
    });
  });

  group('ProdukBatchRepository (Sembast in-memory)', () {
    late ProdukBatchRepository repo;

    setUp(() {
      repo = ProdukBatchRepository(
        namaDatabase: 'test_batch_${DateTime.now().microsecondsSinceEpoch}.db',
        databaseFactoryOverride: newDatabaseFactoryMemory(),
      );
    });

    tearDown(() async {
      await repo.tutupDatabase();
    });

    test('mengurutkan batch secara FEFO dan mencari berdasarkan barcode', () async {
      await repo.simpanBanyakBatch([
        ProdukBatch(
          idBatch: 'B-BARU',
          kodeBarcode: 'BAR-BARU',
          namaProduk: 'Susu UHT',
          beratSatuanKg: 12,
          tanggalKedaluwarsa: DateTime.utc(2027, 3, 1),
          jumlahStok: 20,
        ),
        ProdukBatch(
          idBatch: 'B-LAMA',
          kodeBarcode: 'BAR-LAMA',
          namaProduk: 'Susu UHT',
          beratSatuanKg: 12,
          tanggalKedaluwarsa: DateTime.utc(2027, 1, 10),
          jumlahStok: 15,
        ),
      ]);

      final urut = await repo.ambilBatchProdukSejenis('Susu UHT');
      expect(urut.map((b) => b.idBatch).toList(), ['B-LAMA', 'B-BARU']);

      final ketemu = await repo.cariBerdasarkanBarcode('bar-lama');
      expect(ketemu, isNotNull);
      expect(ketemu!.idBatch, 'B-LAMA');
    });

    test('kurangiStokBatch mengurangi stok atomik dan menolak jika kurang', () async {
      await repo.simpanBatch(
        ProdukBatch(
          idBatch: 'B-01',
          kodeBarcode: '8990001',
          namaProduk: 'Roti Tawar',
          beratSatuanKg: 2,
          tanggalKedaluwarsa: DateTime.utc(2027, 1, 3),
          jumlahStok: 5,
        ),
      );

      final baru = await repo.kurangiStokBatch(
        idBatch: 'B-01',
        jumlahKeluar: 3,
      );
      expect(baru.jumlahStok, 2);

      await expectLater(
        () => repo.kurangiStokBatch(idBatch: 'B-01', jumlahKeluar: 4),
        throwsStateError,
      );
    });

    test('simpan dan ambil DetailMuatan per idPengiriman', () async {
      await repo.simpanDetailMuatan(
        DetailMuatan.buat(
          idDetail: 'D-1',
          idPengiriman: 'PGR-01',
          idBatch: 'B-01',
          jumlahUnit: 10,
          beratSatuanKg: 5,
        ),
      );
      await repo.simpanDetailMuatan(
        DetailMuatan.buat(
          idDetail: 'D-2',
          idPengiriman: 'PGR-02',
          idBatch: 'B-02',
          jumlahUnit: 3,
          beratSatuanKg: 4,
        ),
      );

      final daftar = await repo.ambilDetailPerPengiriman('PGR-01');
      expect(daftar.length, 1);
      expect(daftar.first.subtotalBeratKg, 50.0);
    });
  });
}
