/// Model entitas batch produk mudah kedaluwarsa untuk validasi FEFO (KF-02).
///
/// Selaras dengan Diagram Kelas (Bab 4.1) dan skema `produk_batch_store`
/// pada Sembast (Bab 4.2) serta kontrak REST API `GET /batch-produk`.
class ProdukBatch {
  final String idBatch;
  final String kodeBarcode;
  final String namaProduk;
  final double beratSatuanKg;
  final DateTime tanggalKedaluwarsa;
  final int jumlahStok;

  ProdukBatch({
    required this.idBatch,
    required this.kodeBarcode,
    required this.namaProduk,
    required this.beratSatuanKg,
    required DateTime tanggalKedaluwarsa,
    required this.jumlahStok,
  }) : tanggalKedaluwarsa = tanggalKedaluwarsa.toUtc() {
    if (idBatch.trim().isEmpty) {
      throw ArgumentError('idBatch tidak boleh kosong.');
    }
    if (kodeBarcode.trim().isEmpty) {
      throw ArgumentError('kodeBarcode tidak boleh kosong.');
    }
    if (namaProduk.trim().isEmpty) {
      throw ArgumentError('namaProduk tidak boleh kosong.');
    }
    if (beratSatuanKg <= 0 || beratSatuanKg.isNaN || beratSatuanKg.isInfinite) {
      throw ArgumentError('beratSatuanKg harus berupa angka lebih dari 0.');
    }
    if (jumlahStok < 0) {
      throw ArgumentError('jumlahStok tidak boleh negatif.');
    }
  }

  /// Apakah batch ini masih memiliki stok yang dapat dikeluarkan.
  bool get tersedia => jumlahStok > 0;

  /// Apakah tanggal kedaluwarsa sudah terlewati pada acuan waktu [sekarang].
  bool apakahSudahKedaluwarsa({DateTime? sekarang}) {
    final acuan = (sekarang ?? DateTime.now()).toUtc();
    return _awalHariUtc(tanggalKedaluwarsa).isBefore(_awalHariUtc(acuan));
  }

  /// Sisa hari menuju tanggal kedaluwarsa (bernilai negatif bila sudah lewat).
  int sisaHariKedaluwarsa({DateTime? sekarang}) {
    final acuan = (sekarang ?? DateTime.now()).toUtc();
    return _awalHariUtc(tanggalKedaluwarsa)
        .difference(_awalHariUtc(acuan))
        .inDays;
  }

  /// Penanda peringatan visual untuk KF-06 (< 14 hari menuju kedaluwarsa).
  bool isMendekatiKedaluwarsa({int batasHari = 14, DateTime? sekarang}) {
    if (!tersedia) return false;
    final sisa = sisaHariKedaluwarsa(sekarang: sekarang);
    return sisa >= 0 && sisa < batasHari;
  }

  /// Menentukan apakah batch ini merupakan prioritas FEFO dibandingkan daftar
  /// [kandidatSejenis] yang masih tersedia (`jumlahStok > 0`).
  bool isPrioritasFEFO(List<ProdukBatch> kandidatSejenis) {
    final tersediaList = kandidatSejenis.where((b) => b.tersedia).toList()
      ..sort(bandingkanFefo);
    if (tersediaList.isEmpty) return false;
    final palingAwal = tersediaList.first.tanggalKedaluwarsa;
    return !tanggalKedaluwarsa.isAfter(palingAwal);
  }

  /// Pembanding deterministik FEFO: tanggal kedaluwarsa terawal lebih dulu,
  /// lalu [idBatch] sebagai pemutus seri.
  static int bandingkanFefo(ProdukBatch a, ProdukBatch b) {
    final bandingTanggal = a.tanggalKedaluwarsa.compareTo(b.tanggalKedaluwarsa);
    if (bandingTanggal != 0) return bandingTanggal;
    return a.idBatch.compareTo(b.idBatch);
  }

  static DateTime _awalHariUtc(DateTime dt) =>
      DateTime.utc(dt.year, dt.month, dt.day);

  /// Serialisasi ke `Map` aman untuk Sembast (`DateTime` -> String ISO 8601).
  Map<String, Object?> toMap() => {
        'idBatch': idBatch,
        'kodeBarcode': kodeBarcode,
        'namaProduk': namaProduk,
        'beratSatuanKg': beratSatuanKg,
        'tanggalKedaluwarsa': tanggalKedaluwarsa.toUtc().toIso8601String(),
        'jumlahStok': jumlahStok,
      };

  /// Deserialisasi dari record Sembast (`produk_batch_store`).
  factory ProdukBatch.fromMap(Map<String, Object?> map) {
    final idBatch = _wajibString(map, 'idBatch');
    final kodeBarcode = _wajibString(map, 'kodeBarcode');
    final namaProduk = _wajibString(map, 'namaProduk');
    final beratSatuanKg = _wajibDouble(map, 'beratSatuanKg');
    final tanggalRaw = _wajibString(map, 'tanggalKedaluwarsa');
    final tanggalKedaluwarsa = DateTime.tryParse(tanggalRaw);
    if (tanggalKedaluwarsa == null) {
      throw FormatException(
        'Format tanggalKedaluwarsa tidak valid: "$tanggalRaw".',
      );
    }
    final jumlahStok = _wajibInt(map, 'jumlahStok');

    return ProdukBatch(
      idBatch: idBatch,
      kodeBarcode: kodeBarcode,
      namaProduk: namaProduk,
      beratSatuanKg: beratSatuanKg,
      tanggalKedaluwarsa: tanggalKedaluwarsa,
      jumlahStok: jumlahStok,
    );
  }

  /// Deserialisasi fleksibel dari respons JSON REST API (`GET /batch-produk`).
  factory ProdukBatch.fromJson(Map<String, dynamic> json) {
    final idRaw = json['idBatch'] ?? json['id_batch'] ?? json['id'];
    final barcodeRaw = json['kodeBarcode'] ?? json['kode_barcode'];
    final namaRaw = json['namaProduk'] ?? json['nama_produk'];
    final beratRaw = json['beratSatuanKg'] ?? json['berat_satuan_kg'];
    final expRaw = json['tanggalKedaluwarsa'] ?? json['tanggal_kedaluwarsa'];
    final stokRaw = json['jumlahStok'] ?? json['jumlah_stok'];

    return ProdukBatch.fromMap({
      'idBatch': idRaw,
      'kodeBarcode': barcodeRaw,
      'namaProduk': namaRaw,
      'beratSatuanKg': beratRaw,
      'tanggalKedaluwarsa': expRaw,
      'jumlahStok': stokRaw,
    });
  }

  ProdukBatch salinDengan({
    String? idBatch,
    String? kodeBarcode,
    String? namaProduk,
    double? beratSatuanKg,
    DateTime? tanggalKedaluwarsa,
    int? jumlahStok,
  }) =>
      ProdukBatch(
        idBatch: idBatch ?? this.idBatch,
        kodeBarcode: kodeBarcode ?? this.kodeBarcode,
        namaProduk: namaProduk ?? this.namaProduk,
        beratSatuanKg: beratSatuanKg ?? this.beratSatuanKg,
        tanggalKedaluwarsa: tanggalKedaluwarsa ?? this.tanggalKedaluwarsa,
        jumlahStok: jumlahStok ?? this.jumlahStok,
      );

  static String _wajibString(Map<String, Object?> map, String kunci) {
    final nilai = map[kunci];
    if (nilai is String && nilai.trim().isNotEmpty) {
      return nilai.trim();
    }
    throw FormatException('Field $kunci wajib berupa teks tidak kosong.');
  }

  static double _wajibDouble(Map<String, Object?> map, String kunci) {
    final nilai = map[kunci];
    if (nilai is num) return nilai.toDouble();
    if (nilai is String) {
      final parsed = double.tryParse(nilai.trim());
      if (parsed != null) return parsed;
    }
    throw FormatException('Field $kunci wajib berupa angka.');
  }

  static int _wajibInt(Map<String, Object?> map, String kunci) {
    final nilai = map[kunci];
    if (nilai is int) return nilai;
    if (nilai is num && nilai == nilai.roundToDouble()) return nilai.toInt();
    if (nilai is String) {
      final parsed = int.tryParse(nilai.trim());
      if (parsed != null) return parsed;
    }
    throw FormatException('Field $kunci wajib berupa bilangan bulat.');
  }

  @override
  String toString() =>
      'ProdukBatch(idBatch: $idBatch, kodeBarcode: $kodeBarcode, '
      'namaProduk: $namaProduk, exp: ${tanggalKedaluwarsa.toIso8601String()}, '
      'stok: $jumlahStok)';
}
