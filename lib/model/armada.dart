/// Model kendaraan/armada pengiriman untuk perhitungan kapasitas
/// dan validasi overload (KF-01).
class Armada {
  final String idArmada;
  final String namaKendaraan;
  final String platNomor;
  final String jenis;
  final double kapasitasKg;
  final bool tersedia;

  Armada({
    required this.idArmada,
    required this.namaKendaraan,
    required this.platNomor,
    required this.kapasitasKg,
    this.jenis = 'Box',
    this.tersedia = true,
  }) {
    if (idArmada.trim().isEmpty) {
      throw ArgumentError('idArmada tidak boleh kosong.');
    }
    if (namaKendaraan.trim().isEmpty) {
      throw ArgumentError('namaKendaraan tidak boleh kosong.');
    }
    if (platNomor.trim().isEmpty) {
      throw ArgumentError('platNomor tidak boleh kosong.');
    }
    if (kapasitasKg <= 0 || kapasitasKg.isNaN || kapasitasKg.isInfinite) {
      throw ArgumentError('kapasitasKg harus berupa angka lebih dari 0.');
    }
  }

  /// Menghitung persentase pemakaian kapasitas (bisa > 100 jika overload).
  double hitungPersentaseMuatan(double totalBeratKg) {
    if (totalBeratKg <= 0 || totalBeratKg.isNaN || totalBeratKg.isInfinite) {
      return 0;
    }
    return (totalBeratKg / kapasitasKg) * 100;
  }

  /// Mengecek apakah total muatan melebihi kapasitas armada (KF-01).
  bool apakahOverload(double totalBeratKg) => totalBeratKg > kapasitasKg;

  /// Sisa kapasitas dalam kg (bernilai negatif jika overload).
  double sisaKapasitasKg(double totalBeratKg) => kapasitasKg - totalBeratKg;

  Map<String, Object?> toMap() => {
    'idArmada': idArmada,
    'namaKendaraan': namaKendaraan,
    'platNomor': platNomor,
    'jenis': jenis,
    'kapasitasKg': kapasitasKg,
    'tersedia': tersedia,
  };

  factory Armada.fromMap(Map<String, Object?> map) {
    final jenisRaw = map['jenis'];
    final tersediaRaw = map['tersedia'];

    return Armada(
      idArmada: _wajibString(map, 'idArmada'),
      namaKendaraan: _wajibString(map, 'namaKendaraan'),
      platNomor: _wajibString(map, 'platNomor'),
      kapasitasKg: _wajibDouble(map, 'kapasitasKg'),
      jenis: jenisRaw is String && jenisRaw.trim().isNotEmpty
          ? jenisRaw.trim()
          : 'Box',
      tersedia: tersediaRaw is bool ? tersediaRaw : true,
    );
  }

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

  @override
  String toString() =>
      'Armada($idArmada: $namaKendaraan [$platNomor], '
      'kapasitas: ${kapasitasKg.toStringAsFixed(0)} kg)';
}
