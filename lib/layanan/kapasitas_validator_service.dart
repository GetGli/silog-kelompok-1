import '../model/armada.dart';
import '../model/detail_muatan.dart';

class HasilValidasiKapasitas {
  final bool valid;
  final double totalBeratKg;
  final double kapasitasKg;
  final double persentase;
  final double kelebihanKg;
  final String pesan;

  const HasilValidasiKapasitas({
    required this.valid,
    required this.totalBeratKg,
    required this.kapasitasKg,
    required this.persentase,
    required this.kelebihanKg,
    required this.pesan,
  });
}

class KapasitasValidatorService {
  /// Menjumlahkan `subtotalBeratKg` dari daftar `DetailMuatan`.
  static double hitungTotalBeratDariDetail(List<DetailMuatan> daftarMuatan) {
    return daftarMuatan.fold<double>(
      0.0,
      (total, item) => total + item.subtotalBeratKg,
    );
  }

  /// Validasi penolakan overload (KF-01).
  /// Contoh: kapasitas 500 kg -> 560 kg ditolak, 420 kg diterima.
  static HasilValidasiKapasitas validasi({
    required Armada armada,
    required double totalBeratKg,
  }) {
    if (totalBeratKg <= 0 || totalBeratKg.isNaN || totalBeratKg.isInfinite) {
      return HasilValidasiKapasitas(
        valid: false,
        totalBeratKg: totalBeratKg,
        kapasitasKg: armada.kapasitasKg,
        persentase: 0,
        kelebihanKg: 0,
        pesan: 'Berat muatan harus lebih besar dari 0 kg.',
      );
    }

    final persentase = armada.hitungPersentaseMuatan(totalBeratKg);

    if (armada.apakahOverload(totalBeratKg)) {
      final kelebihan = totalBeratKg - armada.kapasitasKg;
      return HasilValidasiKapasitas(
        valid: false,
        totalBeratKg: totalBeratKg,
        kapasitasKg: armada.kapasitasKg,
        persentase: persentase,
        kelebihanKg: kelebihan,
        pesan:
            'Overload ditolak (KF-01): muatan '
            '${_formatKg(totalBeratKg)} kg melebihi kapasitas '
            '${armada.namaKendaraan} (${_formatKg(armada.kapasitasKg)} kg) '
            'sebesar ${_formatKg(kelebihan)} kg.',
      );
    }

    return HasilValidasiKapasitas(
      valid: true,
      totalBeratKg: totalBeratKg,
      kapasitasKg: armada.kapasitasKg,
      persentase: persentase,
      kelebihanKg: 0,
      pesan:
          'Muatan aman: ${persentase.toStringAsFixed(1)}% dari kapasitas '
          '${armada.namaKendaraan}.',
    );
  }

  /// Validasi overload (KF-01) langsung dari daftar item `DetailMuatan`.
  static HasilValidasiKapasitas validasiDaftarMuatan({
    required Armada armada,
    required List<DetailMuatan> daftarMuatan,
  }) {
    final totalBerat = hitungTotalBeratDariDetail(daftarMuatan);
    return validasi(armada: armada, totalBeratKg: totalBerat);
  }

  static String _formatKg(double nilai) {
    return nilai == nilai.roundToDouble()
        ? nilai.toStringAsFixed(0)
        : nilai.toStringAsFixed(1);
  }
}
