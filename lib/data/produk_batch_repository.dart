import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast_web/sembast_web.dart';

import '../model/detail_muatan.dart';
import '../model/produk_batch.dart';
import 'data_batch_contoh.dart';

abstract class RepositoriProdukBatch {
  Future<ProdukBatch> simpanBatch(ProdukBatch batch);

  Future<void> simpanBanyakBatch(List<ProdukBatch> daftar);

  Future<List<ProdukBatch>> ambilSemuaBatch({bool hanyaTersedia = false});

  Future<ProdukBatch?> ambilBatchBerdasarkanId(String idBatch);

  Future<ProdukBatch?> cariBerdasarkanBarcode(String kodeBarcode);

  Future<List<ProdukBatch>> ambilBatchProdukSejenis(
    String namaProduk, {
    bool hanyaTersedia = true,
  });

  Future<ProdukBatch> kurangiStokBatch({
    required String idBatch,
    required int jumlahKeluar,
  });

  Future<DetailMuatan> simpanDetailMuatan(DetailMuatan detail);

  Future<List<DetailMuatan>> ambilDetailPerPengiriman(String idPengiriman);

  Future<void> isiDataContohJikaKosong();

  Future<void> tutupDatabase();
}

/// Repositori cache lokal batch produk dan detail muatan menggunakan database
/// Sembast terpisah: `silog_fefo.db`.
///
/// Mengikuti pola `AntreanSinkronisasiRepository` (`stringMapStoreFactory`
/// dan `databaseFactoryOverride`) agar tidak mengganggu `silog.db`,
/// `silog_order_cache.db`, maupun `silog_sync_queue.db`.
class ProdukBatchRepository implements RepositoriProdukBatch {
  static const String namaDatabaseDefault = 'silog_fefo.db';
  static const String namaStoreBatch = 'produk_batch_store';
  static const String namaStoreDetailMuatan = 'detail_muatan_store';

  static final ProdukBatchRepository instance = ProdukBatchRepository();

  final String _namaDatabase;
  final DatabaseFactory? _factoryOverride;
  final _storeBatch = stringMapStoreFactory.store(namaStoreBatch);
  final _storeDetail = stringMapStoreFactory.store(namaStoreDetailMuatan);

  Future<Database>? _databaseFuture;
  Database? _db;

  ProdukBatchRepository({
    this._namaDatabase = namaDatabaseDefault,
    DatabaseFactory? databaseFactoryOverride,
  }) : _factoryOverride = databaseFactoryOverride;

  Future<Database> get _database {
    if (_db != null) return Future.value(_db!);
    return _databaseFuture ??= _bukaDatabase().catchError((Object error) {
      _databaseFuture = null;
      throw error;
    });
  }

  Future<Database> _bukaDatabase() async {
    final Database db;
    if (_factoryOverride != null) {
      db = await _factoryOverride.openDatabase(_namaDatabase);
    } else if (kIsWeb) {
      db = await databaseFactoryWeb.openDatabase(_namaDatabase);
    } else {
      final dir = await getApplicationDocumentsDirectory();
      final dbPath = p.join(dir.path, _namaDatabase);
      db = await databaseFactoryIo.openDatabase(dbPath);
    }
    _db = db;
    return db;
  }

  @override
  Future<ProdukBatch> simpanBatch(ProdukBatch batch) async {
    final db = await _database;
    await _storeBatch.record(batch.idBatch).put(db, batch.toMap());
    return batch;
  }

  @override
  Future<void> simpanBanyakBatch(List<ProdukBatch> daftar) async {
    if (daftar.isEmpty) return;
    final db = await _database;
    await db.transaction((txn) async {
      for (final batch in daftar) {
        await _storeBatch.record(batch.idBatch).put(txn, batch.toMap());
      }
    });
  }

  @override
  Future<List<ProdukBatch>> ambilSemuaBatch({bool hanyaTersedia = false}) async {
    final db = await _database;
    final rekaman = await _storeBatch.find(db);
    final hasil = rekaman
        .map((r) => ProdukBatch.fromMap(Map<String, Object?>.from(r.value)))
        .where((b) => !hanyaTersedia || b.tersedia)
        .toList()
      ..sort(ProdukBatch.bandingkanFefo);
    return hasil;
  }

  @override
  Future<ProdukBatch?> ambilBatchBerdasarkanId(String idBatch) async {
    final db = await _database;
    final nilai = await _storeBatch.record(idBatch.trim()).get(db);
    if (nilai == null) return null;
    return ProdukBatch.fromMap(Map<String, Object?>.from(nilai));
  }

  @override
  Future<ProdukBatch?> cariBerdasarkanBarcode(String kodeBarcode) async {
    final target = kodeBarcode.trim().toLowerCase();
    if (target.isEmpty) return null;

    final semua = await ambilSemuaBatch();
    for (final batch in semua) {
      if (batch.kodeBarcode.trim().toLowerCase() == target) {
        return batch;
      }
    }
    return null;
  }

  @override
  Future<List<ProdukBatch>> ambilBatchProdukSejenis(
    String namaProduk, {
    bool hanyaTersedia = true,
  }) async {
    final target = namaProduk.trim().toLowerCase();
    final semua = await ambilSemuaBatch(hanyaTersedia: hanyaTersedia);
    return semua
        .where((b) => b.namaProduk.trim().toLowerCase() == target)
        .toList()
      ..sort(ProdukBatch.bandingkanFefo);
  }

  /// Mengurangi stok batch secara atomik di dalam transaksi Sembast.
  @override
  Future<ProdukBatch> kurangiStokBatch({
    required String idBatch,
    required int jumlahKeluar,
  }) async {
    if (jumlahKeluar <= 0) {
      throw ArgumentError('jumlahKeluar harus lebih dari 0.');
    }

    final db = await _database;
    return db.transaction((txn) async {
      final record = _storeBatch.record(idBatch.trim());
      final raw = await record.get(txn);
      if (raw == null) {
        throw StateError('Batch "$idBatch" tidak ditemukan di cache lokal.');
      }

      final lama = ProdukBatch.fromMap(Map<String, Object?>.from(raw));
      if (lama.jumlahStok < jumlahKeluar) {
        throw StateError(
          'Stok batch "${lama.idBatch}" tidak mencukupi '
          '(tersedia: ${lama.jumlahStok}, diminta: $jumlahKeluar).',
        );
      }

      final baru = lama.salinDengan(jumlahStok: lama.jumlahStok - jumlahKeluar);
      await record.put(txn, baru.toMap());
      return baru;
    });
  }

  @override
  Future<DetailMuatan> simpanDetailMuatan(DetailMuatan detail) async {
    final db = await _database;
    await _storeDetail.record(detail.idDetail).put(db, detail.toMap());
    return detail;
  }

  @override
  Future<List<DetailMuatan>> ambilDetailPerPengiriman(
    String idPengiriman,
  ) async {
    final db = await _database;
    final finder = Finder(
      filter: Filter.equals('idPengiriman', idPengiriman.trim()),
    );
    final rekaman = await _storeDetail.find(db, finder: finder);
    return rekaman
        .map((r) => DetailMuatan.fromMap(Map<String, Object?>.from(r.value)))
        .toList();
  }

  /// Mengisi `produk_batch_store` dengan data contoh bila masih kosong agar
  /// simulasi dan demo pemindaian FEFO langsung siap digunakan.
  @override
  Future<void> isiDataContohJikaKosong() async {
    final db = await _database;
    final jumlah = await _storeBatch.count(db);
    if (jumlah == 0) {
      await simpanBanyakBatch(buatDataBatchContoh());
    }
  }

  Future<void> kosongkanSemua() async {
    final db = await _database;
    await db.transaction((txn) async {
      await _storeBatch.delete(txn);
      await _storeDetail.delete(txn);
    });
  }

  @override
  Future<void> tutupDatabase() async {
    final db = _db;
    _db = null;
    _databaseFuture = null;
    if (db != null) {
      await db.close();
    }
  }
}
