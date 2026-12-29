import 'package:flutter/material.dart';

/// Helper terpadu untuk ambang warna indikator kapasitas muatan kendaraan (KF-01 & KF-03).
///
/// - `< 85%`: Hijau (Aman)
/// - `85% - 100%`: Oranye (Mendekati batas muatan)
/// - `> 100%`: Merah (Melebihi daya angkut / overload)
class IndikatorKapasitasHelper {
  IndikatorKapasitasHelper._();

  static const double ambangPeringatanPersen = 85.0;
  static const double ambangOverloadPersen = 100.0;

  static Color warnaDariPersentase(double persen) {
    if (persen > ambangOverloadPersen) return Colors.red;
    if (persen >= ambangPeringatanPersen) return Colors.orange;
    return Colors.green;
  }

  static String formatKg(double nilai) {
    return nilai == nilai.roundToDouble()
        ? nilai.toStringAsFixed(0)
        : nilai.toStringAsFixed(1);
  }
}
