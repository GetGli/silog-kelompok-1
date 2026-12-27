import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Utilitas perhitungan dan verifikasi checksum SHA-256 untuk bukti foto (KF-04).
class BuktiHash {
  BuktiHash._();

  /// Menghitung digest SHA-256 dalam format heksadesimal huruf kecil (64 karakter).
  static String hitungSha256(Uint8List bytes) {
    return sha256.convert(bytes).toString();
  }

  /// Memverifikasi apakah [bytes] masih cocok dengan checksum [hashDiharapkan].
  static bool verifikasiSha256(Uint8List bytes, String hashDiharapkan) {
    final bersih = hashDiharapkan.trim().toLowerCase();
    if (bersih.isEmpty) return false;
    return hitungSha256(bytes) == bersih;
  }

  /// Mempersingkat tampilan hash panjang agar nyaman dibaca di kartu UI.
  static String ringkas(String hash, {int awal = 12, int akhir = 8}) {
    if (hash.length <= awal + akhir + 3) return hash;
    return '${hash.substring(0, awal)}...${hash.substring(hash.length - akhir)}';
  }

  /// Mengubah jumlah byte menjadi teks ukuran yang mudah dibaca (B, KB, MB).
  static String formatUkuran(int jumlahByte) {
    if (jumlahByte < 1024) return '$jumlahByte B';
    final kb = jumlahByte / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }
}
