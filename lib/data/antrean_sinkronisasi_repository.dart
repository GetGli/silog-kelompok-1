import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast_web/sembast_web.dart';

import '../model/antrean_sinkronisasi.dart';

class IdempotencyDuplikatException implements Exception {
  final String idempotencyKey;
  const IdempotencyDuplikatException(this.idempotencyKey);

  @override
  String toString() =>
      'Antrean dengan idempotencyKey "$idempotencyKey" sudah terdaftar.';
}

abstract class RepositoriAntreanSinkronisasi {
  Future<AntreanSinkronisasi> tambahAntrean(AntreanSinkronisasi item);

  Future<List<AntreanSinkronisasi>> ambilAntreanMenunggu({
    DateTime? sekarang,
    int? batas,
  });

  Future<AntreanSinkronisasi?> ambilAntreanBerdasarkanId(String id);

  Future<AntreanSinkronisasi> perbaruiStatus({
    required String id,
    required StatusSinkronisasi status,
    int? jumlahPercobaan,
    DateTime? diperbaruiPada,
    DateTime? jadwalRetryBerikutnya,
    bool hapusJadwalRetry = false,
    String? pesanErrorTerakhir,
    bool hapusPesanError = false,
  });

  Future<List<AntreanSinkronisasi>> ambilSemuaAntrean();

  Future<int> pulihkanSedangProses({DateTime? sekarang});

  Future<int> bersihkanRiwayatBerhasil({DateTime? lebihLamaDari});

  Future<void> tutupDatabase();
}

/// Repositori antrean sinkronisasi offline (Outbox Pattern) menggunakan
/// database Sembast terpisah: `silog_sync_queue.db` dengan store `sync_queue`.
///
/// Tidak mengubah `silog.db`, `silog_order_cache.db`, `StokRepository`, maupun
/// `OrderCache`.
class AntreanSinkronisasiRepository
    implements RepositoriAntreanSinkronisasi {
  static const String namaDatabaseDefault = 'silog_sync_queue.db';
  static const String namaStore = 'sync_queue';

  static final AntreanSinkronisasiRepository instance =
      AntreanSinkronisasiRepository();

  final String _namaDatabase;
  final DatabaseFactory? _factoryOverride;
  final _store = stringMapStoreFactory.store(namaStore);

  Future<Database>? _databaseFuture;
  Database? _db;

  AntreanSinkronisasiRepository({
    this._namaDatabase = namaDatabaseDefault,
    DatabaseFactory? databaseFactoryOverride,
  }) : _factoryOverride = databaseFactoryOverride;

  /// Memoization `Future<Database>` agar pemanggilan paralel tidak membuka
  /// file database lebih dari satu kali.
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

  /// Menambahkan item baru secara atomik dengan `idempotencyKey` sebagai kunci
  /// unik store. Melempar [IdempotencyDuplikatException] bila duplikat.
  @override
  Future<AntreanSinkronisasi> tambahAntrean(AntreanSinkronisasi item) async {
    final db = await _database;
    final data = item.toMap();

    await db.transaction((txn) async {
      final sudahAda = await _store.record(item.idempotencyKey).get(txn);
      if (sudahAda != null) {
        throw IdempotencyDuplikatException(item.idempotencyKey);
      }
      await _store.record(item.idempotencyKey).put(txn, data);
    });

    return item;
  }

  /// Mengambil item yang siap diproses (`menunggu` atau `gagalSementara` yang
  /// jadwal retry-nya sudah tiba dan belum melewati `maksPercobaan`), FIFO.
  @override
  Future<List<AntreanSinkronisasi>> ambilAntreanMenunggu({
    DateTime? sekarang,
    int? batas,
  }) async {
    final db = await _database;
    final waktu = (sekarang ?? DateTime.now()).toUtc();
    final rekaman = await _store.find(
      db,
      finder: Finder(sortOrders: [SortOrder('dibuatPada')]),
    );

    final hasil = <AntreanSinkronisasi>[];
    for (final r in rekaman) {
      final item = AntreanSinkronisasi.fromMap(r.value);
      if (item.siapDiproses(sekarang: waktu)) {
        hasil.add(item);
        if (batas != null && hasil.length >= batas) break;
      }
    }
    return hasil;
  }

  @override
  Future<AntreanSinkronisasi?> ambilAntreanBerdasarkanId(String id) async {
    final db = await _database;
    final rekaman = await _store.findFirst(
      db,
      finder: Finder(filter: Filter.equals('id', id)),
    );
    if (rekaman == null) return null;
    return AntreanSinkronisasi.fromMap(rekaman.value);
  }

  @override
  Future<AntreanSinkronisasi> perbaruiStatus({
    required String id,
    required StatusSinkronisasi status,
    int? jumlahPercobaan,
    DateTime? diperbaruiPada,
    DateTime? jadwalRetryBerikutnya,
    bool hapusJadwalRetry = false,
    String? pesanErrorTerakhir,
    bool hapusPesanError = false,
  }) async {
    final db = await _database;
    final waktu = (diperbaruiPada ?? DateTime.now()).toUtc();

    return db.transaction((txn) async {
      final rekaman = await _store.findFirst(
        txn,
        finder: Finder(filter: Filter.equals('id', id)),
      );
      if (rekaman == null) {
        throw StateError('Item antrean dengan id "$id" tidak ditemukan.');
      }

      final lama = AntreanSinkronisasi.fromMap(rekaman.value);
      final baru = lama.salinDengan(
        status: status,
        jumlahPercobaan: jumlahPercobaan,
        diperbaruiPada: waktu,
        jadwalRetryBerikutnya: jadwalRetryBerikutnya,
        hapusJadwalRetry: hapusJadwalRetry,
        pesanErrorTerakhir: pesanErrorTerakhir,
        hapusPesanError: hapusPesanError,
      );

      await _store.record(rekaman.key).put(txn, baru.toMap());
      return baru;
    });
  }

  @override
  Future<List<AntreanSinkronisasi>> ambilSemuaAntrean() async {
    final db = await _database;
    final rekaman = await _store.find(
      db,
      finder: Finder(sortOrders: [SortOrder('dibuatPada')]),
    );
    return rekaman.map((r) => AntreanSinkronisasi.fromMap(r.value)).toList();
  }

  /// Memulihkan item yang tertahan di status `sedangProses` menjadi `menunggu`
  /// (misalnya setelah aplikasi tertutup paksa saat sinkronisasi berjalan).
  @override
  Future<int> pulihkanSedangProses({DateTime? sekarang}) async {
    final db = await _database;
    final waktu = (sekarang ?? DateTime.now()).toUtc();

    return db.transaction((txn) async {
      final rekaman = await _store.find(
        txn,
        finder: Finder(
          filter: Filter.equals('status', StatusSinkronisasi.sedangProses.kode),
        ),
      );
      for (final r in rekaman) {
        final lama = AntreanSinkronisasi.fromMap(r.value);
        final pulih = lama.salinDengan(
          status: StatusSinkronisasi.menunggu,
          diperbaruiPada: waktu,
        );
        await _store.record(r.key).put(txn, pulih.toMap());
      }
      return rekaman.length;
    });
  }

  /// Mekanisme pembersihan terpisah untuk riwayat item `berhasil`.
  /// Tidak dipanggil otomatis selama proses sinkronisasi.
  @override
  Future<int> bersihkanRiwayatBerhasil({DateTime? lebihLamaDari}) async {
    final db = await _database;
    final batas = lebihLamaDari?.toUtc();

    return db.transaction((txn) async {
      final rekaman = await _store.find(
        txn,
        finder: Finder(
          filter: Filter.equals('status', StatusSinkronisasi.berhasil.kode),
        ),
      );
      var jumlahDihapus = 0;
      for (final r in rekaman) {
        final item = AntreanSinkronisasi.fromMap(r.value);
        if (batas == null || item.diperbaruiPada.isBefore(batas)) {
          await _store.record(r.key).delete(txn);
          jumlahDihapus++;
        }
      }
      return jumlahDihapus;
    });
  }

  @override
  Future<void> tutupDatabase() async {
    final db = _db ?? (_databaseFuture != null ? await _databaseFuture : null);
    _db = null;
    _databaseFuture = null;
    await db?.close();
  }
}
