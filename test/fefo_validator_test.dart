import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

import 'package:silog_app/data/antrean_sinkronisasi_repository.dart';
import 'package:silog_app/data/produk_batch_repository.dart';
import 'package:silog_app/layanan/authorization_guard.dart';
import 'package:silog_app/layanan/fefo_validator_service.dart';
import 'package:silog_app/model/antrean_sinkronisasi.dart';
import 'package:silog_app/model/pengguna.dart';
import 'package:silog_app/model/produk_batch.dart';

Pengguna _buatPengguna(RolePengguna role, {DateTime? kedaluwarsaPada}) =>
    Pengguna(
      id: 'USR-${role.kode}',
      nama: 'Pengguna ${role.label}',
      email: '${role.kode}@silog.id',
      role: role,
      accessToken: 'token-valid-${role.kode}',
      kedaluwarsaPada: kedaluwarsaPada ?? DateTime.utc(2028, 1, 1),
    );

void main() {
  final sekarang = DateTime.utc(2026, 12, 27, 10, 0);
  late ProdukBatchRepository batchRepo;
  late AntreanSinkronisasiRepository antreanRepo;
  late FefoValidatorService service;

  setUp(() async {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    batchRepo = ProdukBatchRepository(
      namaDatabase: 'test_fefo_batch_$suffix.db',
      databaseFactoryOverride: newDatabaseFactoryMemory(),
    );
    antreanRepo = AntreanSinkronisasiRepository(
      namaDatabase: 'test_fefo_queue_$suffix.db',
      databaseFactoryOverride: newDatabaseFactoryMemory(),
    );
    service = FefoValidatorService(
      batchRepository: batchRepo,
      antreanRepository: antreanRepo,
      jamSekarang: () => sekarang,
    );

    await batchRepo.simpanBanyakBatch([
      ProdukBatch(
        idBatch: 'BCH-2026-08A',
        kodeBarcode: '8991234560012',
        namaProduk: 'Susu UHT Full Cream 1L',
        beratSatuanKg: 12.0,
        tanggalKedaluwarsa: DateTime.utc(2027, 1, 5),
        jumlahStok: 5,
      ),
      ProdukBatch(
        idBatch: 'BCH-2026-11C',
        kodeBarcode: '8991234560029',
        namaProduk: 'Susu UHT Full Cream 1L',
        beratSatuanKg: 12.0,
        tanggalKedaluwarsa: DateTime.utc(2027, 2, 15),
        jumlahStok: 20,
      ),
    ]);
  });

  tearDown(() async {
    await batchRepo.tutupDatabase();
    await antreanRepo.tutupDatabase();
  });

  test('menolak akses peran selain Petugas Gudang (RBAC)', () async {
    final operator = _buatPengguna(RolePengguna.operator);
    final pengemudi = _buatPengguna(RolePengguna.pengemudi);

    await expectLater(
      () => service.validasiBarcodeKeluar(
        kodeBarcode: '8991234560012',
        idPengiriman: 'DO-001',
        pengguna: operator,
        sekarang: sekarang,
      ),
      throwsA(isA<AksesDitolak>()),
    );

    await expectLater(
      () => service.validasiBarcodeKeluar(
        kodeBarcode: '8991234560012',
        idPengiriman: 'DO-001',
        pengguna: pengemudi,
        sekarang: sekarang,
      ),
      throwsA(isA<AksesDitolak>()),
    );
  });

  test('batch terlama lolos validasi FEFO dan respons < 1 detik (KNF-04)',
      () async {
    final petugas = _buatPengguna(RolePengguna.petugasGudang);

    final hasil = await service.validasiBarcodeKeluar(
      kodeBarcode: '8991234560012',
      idPengiriman: 'DO-001',
      pengguna: petugas,
      sekarang: sekarang,
    );

    expect(hasil.status, StatusValidasiFefo.lolos);
    expect(hasil.apakahLolos, isTrue);
    expect(hasil.batchDipindai?.idBatch, 'BCH-2026-08A');
    expect(hasil.durasiProses, lessThan(const Duration(seconds: 1)));
  });

  test('menolak batch lebih baru dan menunjuk batch wajib FEFO', () async {
    final petugas = _buatPengguna(RolePengguna.petugasGudang);

    final hasil = await service.validasiBarcodeKeluar(
      kodeBarcode: '8991234560029',
      idPengiriman: 'DO-001',
      pengguna: petugas,
      sekarang: sekarang,
    );

    expect(hasil.status, StatusValidasiFefo.ditolakFefo);
    expect(hasil.apakahLolos, isFalse);
    expect(hasil.batchDipindai?.idBatch, 'BCH-2026-11C');
    expect(hasil.batchWajibFefo?.idBatch, 'BCH-2026-08A');
    expect(hasil.pesan, contains('PELANGGARAN FEFO'));
  });

  test('batch lebih baru lolos apabila stok batch lama sudah habis', () async {
    final petugas = _buatPengguna(RolePengguna.petugasGudang);

    await batchRepo.kurangiStokBatch(
      idBatch: 'BCH-2026-08A',
      jumlahKeluar: 5,
    );

    final hasil = await service.validasiBarcodeKeluar(
      kodeBarcode: '8991234560029',
      idPengiriman: 'DO-001',
      pengguna: petugas,
      sekarang: sekarang,
    );

    expect(hasil.status, StatusValidasiFefo.lolos);
    expect(hasil.batchDipindai?.idBatch, 'BCH-2026-11C');
  });

  test('mengembalikan batchTidakDitemukan untuk barcode asing', () async {
    final petugas = _buatPengguna(RolePengguna.petugasGudang);

    final hasil = await service.validasiBarcodeKeluar(
      kodeBarcode: '0000000000000',
      idPengiriman: 'DO-001',
      pengguna: petugas,
      sekarang: sekarang,
    );

    expect(hasil.status, StatusValidasiFefo.batchTidakDitemukan);
  });

  test('catatKeluarDanAntrekan mengurangi stok dan menulis ke antrean offline',
      () async {
    final petugas = _buatPengguna(RolePengguna.petugasGudang);
    final batch = (await batchRepo.cariBerdasarkanBarcode('8991234560012'))!;

    final terbaru = await service.catatKeluarDanAntrekan(
      batch: batch,
      idPengiriman: 'DO-001',
      pengguna: petugas,
      jumlahKeluar: 2,
      sekarang: sekarang,
    );

    expect(terbaru.jumlahStok, 3);

    final antrean = await antreanRepo.ambilSemuaAntrean();
    expect(antrean.length, 1);
    expect(antrean.first.jenisEntitas, 'validasi_fefo');
    expect(antrean.first.status, StatusSinkronisasi.menunggu);
    expect(antrean.first.payload['idBatch'], 'BCH-2026-08A');
    expect(antrean.first.payload['jumlahKeluar'], 2);
  });
}
