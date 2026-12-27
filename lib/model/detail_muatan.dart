/// Model item penghubung antara `ProdukBatch` dan satu `Pengiriman`
/// (daftar muatan).
///
/// Selaras dengan Diagram Kelas (Bab 4.1) dan skema `detail_muatan_store`
/// pada Sembast (Bab 4.2).
class DetailMuatan {
  final String idDetail;
  final String idPengiriman;
  final String idBatch;
  final int jumlahUnit;
  final double subtotalBeratKg;

  DetailMuatan({
    required this.idDetail,
    required this.idPengiriman,
    required this.idBatch,
    required this.jumlahUnit,
    required this.subtotalBeratKg,
  }) {
    if (idDetail.trim().isEmpty) {
      throw ArgumentError('idDetail tidak boleh kosong.');
    }
    if (idPengiriman.trim().isEmpty) {
      throw ArgumentError('idPengiriman tidak boleh kosong.');
    }
    if (idBatch.trim().isEmpty) {
      throw ArgumentError('idBatch tidak boleh kosong.');
    }
    if (jumlahUnit <= 0) {
      throw ArgumentError('jumlahUnit harus lebih dari 0.');
    }
    if (subtotalBeratKg <= 0 ||
        subtotalBeratKg.isNaN ||
        subtotalBeratKg.isInfinite) {
      throw ArgumentError('subtotalBeratKg harus berupa angka lebih dari 0.');
    }
  }

  /// Menghitung subtotal berat muatan (`jumlahUnit * beratSatuanKg`).
  static double hitungSubtotal({
    required int jumlahUnit,
    required double beratSatuanKg,
  }) {
    if (jumlahUnit <= 0) {
      throw ArgumentError('jumlahUnit harus lebih dari 0.');
    }
    if (beratSatuanKg <= 0 || beratSatuanKg.isNaN || beratSatuanKg.isInfinite) {
      throw ArgumentError('beratSatuanKg harus berupa angka lebih dari 0.');
    }
    return jumlahUnit * beratSatuanKg;
  }

  /// Membuat instance [DetailMuatan] sekaligus menghitung [subtotalBeratKg]
  /// secara otomatis.
  factory DetailMuatan.buat({
    required String idDetail,
    required String idPengiriman,
    required String idBatch,
    required int jumlahUnit,
    required double beratSatuanKg,
  }) =>
      DetailMuatan(
        idDetail: idDetail,
        idPengiriman: idPengiriman,
        idBatch: idBatch,
        jumlahUnit: jumlahUnit,
        subtotalBeratKg: hitungSubtotal(
          jumlahUnit: jumlahUnit,
          beratSatuanKg: beratSatuanKg,
        ),
      );

  Map<String, Object?> toMap() => {
        'idDetail': idDetail,
        'idPengiriman': idPengiriman,
        'idBatch': idBatch,
        'jumlahUnit': jumlahUnit,
        'subtotalBeratKg': subtotalBeratKg,
      };

  factory DetailMuatan.fromMap(Map<String, Object?> map) {
    final idDetail = _wajibString(map, 'idDetail');
    final idPengiriman = _wajibString(map, 'idPengiriman');
    final idBatch = _wajibString(map, 'idBatch');
    final jumlahUnit = _wajibInt(map, 'jumlahUnit');
    final subtotalBeratKg = _wajibDouble(map, 'subtotalBeratKg');

    return DetailMuatan(
      idDetail: idDetail,
      idPengiriman: idPengiriman,
      idBatch: idBatch,
      jumlahUnit: jumlahUnit,
      subtotalBeratKg: subtotalBeratKg,
    );
  }

  static String _wajibString(Map<String, Object?> map, String kunci) {
    final nilai = map[kunci];
    if (nilai is String && nilai.trim().isNotEmpty) {
      return nilai.trim();
    }
    throw FormatException('Field $kunci wajib berupa teks tidak kosong.');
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

  static double _wajibDouble(Map<String, Object?> map, String kunci) {
    final nilai = map[kunci];
    if (nilai is num) return nilai.toDouble();
    if (nilai is String) {
      final parsed = double.tryParse(nilai.trim());
      if (parsed != null) return parsed;
    }
    throw FormatException('Field $kunci wajib berupa angka.');
  }

  @override
  String toString() =>
      'DetailMuatan(idDetail: $idDetail, idPengiriman: $idPengiriman, '
      'idBatch: $idBatch, jumlahUnit: $jumlahUnit, '
      'subtotalBeratKg: $subtotalBeratKg)';
}
