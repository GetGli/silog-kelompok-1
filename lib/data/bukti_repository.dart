import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast_web/sembast_web.dart';

import '../model/bukti_serah_terima.dart';

/// Repositori offline-first untuk bukti serah terima berbasis Sembast.
/// Mendukung penyimpanan berkas lokal (Android/iOS/Desktop) dan IndexedDB (Web).
class BuktiRepository {
  static final BuktiRepository instance = BuktiRepository._();

  final DatabaseFactory? _factoryKustom;
  final String namaDb;

  BuktiRepository._() : _factoryKustom = null, namaDb = 'silog_bukti.db';

  /// Konstruktor khusus pengujian (misalnya memakai `databaseFactoryMemory`).
  BuktiRepository.untukPengujian(
    DatabaseFactory factory, {
    this.namaDb = 'silog_bukti_test.db',
  }) : _factoryKustom = factory;

  Database? _db;
  final _store = intMapStoreFactory.store('bukti_serah_terima');

  Future<Database> get _database async {
    if (_db != null) return _db!;

    if (_factoryKustom != null) {
      _db = await _factoryKustom.openDatabase(namaDb);
    } else if (kIsWeb) {
      _db = await databaseFactoryWeb.openDatabase(namaDb);
    } else {
      final dir = await getApplicationDocumentsDirectory();
      final dbPath = p.join(dir.path, namaDb);
      _db = await databaseFactoryIo.openDatabase(dbPath);
    }

    return _db!;
  }

  /// Menyimpan bukti serah terima secara lokal (upsert berdasarkan nomor resi).
  Future<int> simpan(BuktiSerahTerima bukti) async {
    final db = await _database;
    return db.transaction((txn) async {
      await _store.delete(
        txn,
        finder: Finder(filter: Filter.equals('resi', bukti.resi)),
      );
      return _store.add(txn, bukti.toMap());
    });
  }

  /// Mengambil bukti serah terima berdasarkan nomor resi.
  Future<BuktiSerahTerima?> ambilBerdasarkanResi(String resi) async {
    final db = await _database;
    final finder = Finder(
      filter: Filter.equals('resi', resi),
      sortOrders: [SortOrder('dibuatPada', false)],
    );
    final rekaman = await _store.findFirst(db, finder: finder);
    if (rekaman == null) return null;
    return BuktiSerahTerima.fromMap(rekaman.key, rekaman.value);
  }

  /// Mengambil seluruh bukti serah terima yang tersimpan secara lokal.
  Future<List<BuktiSerahTerima>> ambilSemua() async {
    final db = await _database;
    final finder = Finder(sortOrders: [SortOrder('dibuatPada', false)]);
    final rekaman = await _store.find(db, finder: finder);
    return rekaman
        .map((r) => BuktiSerahTerima.fromMap(r.key, r.value))
        .toList();
  }

  /// Mengambil daftar bukti lokal yang masih menunggu sinkronisasi ke server.
  Future<List<BuktiSerahTerima>> ambilMenungguSinkron() async {
    final db = await _database;
    final finder = Finder(
      filter: Filter.equals(
        'statusSinkron',
        BuktiSerahTerima.statusMenungguSinkron,
      ),
      sortOrders: [SortOrder('dibuatPada', false)],
    );
    final rekaman = await _store.find(db, finder: finder);
    return rekaman
        .map((r) => BuktiSerahTerima.fromMap(r.key, r.value))
        .toList();
  }

  /// Memperbarui status sinkronisasi bukti lokal setelah terkirim ke server.
  Future<void> tandaiTersinkron(String resi) async {
    final db = await _database;
    await _store.update(db, {
      'statusSinkron': BuktiSerahTerima.statusTersinkron,
    }, finder: Finder(filter: Filter.equals('resi', resi)));
  }

  /// Menghapus bukti serah terima untuk nomor resi tertentu.
  Future<void> hapusBerdasarkanResi(String resi) async {
    final db = await _database;
    await _store.delete(
      db,
      finder: Finder(filter: Filter.equals('resi', resi)),
    );
  }

  /// Mengosongkan seluruh data bukti lokal.
  Future<void> kosongkan() async {
    final db = await _database;
    await _store.delete(db);
  }

  /// Menutup koneksi basis data (berguna saat selesai pengujian).
  Future<void> tutup() async {
    await _db?.close();
    _db = null;
  }
}
