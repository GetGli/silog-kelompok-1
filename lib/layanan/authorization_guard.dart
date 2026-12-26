import '../model/pengguna.dart';

enum IzinAksi {
  lihatPengiriman('Melihat data pengiriman'),
  kelolaRencanaPengiriman('Mengelola rencana pengiriman'),
  kelolaMuatanPengiriman('Mengelola muatan pengiriman'),
  pindaiBarcode('Memindai barcode barang'),
  validasiFefo('Memvalidasi urutan FEFO'),
  serahTerima('Melakukan serah terima pengiriman');

  final String deskripsi;
  const IzinAksi(this.deskripsi);
}

class AksesDitolak implements Exception {
  final String pesan;
  final IzinAksi? aksi;

  const AksesDitolak(this.pesan, {this.aksi});

  @override
  String toString() => pesan;
}

class AuthorizationGuard {
  const AuthorizationGuard();

  static const Map<RolePengguna, Set<IzinAksi>> _matriksIzin = {
    RolePengguna.operator: {
      IzinAksi.lihatPengiriman,
      IzinAksi.kelolaRencanaPengiriman,
      IzinAksi.kelolaMuatanPengiriman,
    },
    RolePengguna.petugasGudang: {
      IzinAksi.lihatPengiriman,
      IzinAksi.pindaiBarcode,
      IzinAksi.validasiFefo,
    },
    RolePengguna.pengemudi: {
      IzinAksi.lihatPengiriman,
      IzinAksi.serahTerima,
    },
  };

  /// Mengembalikan daftar izin yang dimiliki suatu role.
  static Set<IzinAksi> izinUntukRole(RolePengguna role) =>
      Set.unmodifiable(_matriksIzin[role] ?? const {});

  /// Memvalidasi string role dari sumber eksternal dan menolak role tidak dikenal.
  RolePengguna validasiRole(String? kodeRole) {
    try {
      return RolePengguna.fromString(kodeRole);
    } on FormatException catch (e) {
      throw AksesDitolak('Akses ditolak: ${e.message}');
    }
  }

  /// Memeriksa apakah sebuah role memiliki izin untuk melakukan [aksi].
  bool bolehUntukRole(RolePengguna role, IzinAksi aksi) =>
      _matriksIzin[role]?.contains(aksi) ?? false;

  /// Memeriksa izin dari string role mentah; role tidak dikenal selalu ditolak.
  bool bolehUntukKodeRole(String? kodeRole, IzinAksi aksi) {
    try {
      final role = RolePengguna.fromString(kodeRole);
      return bolehUntukRole(role, aksi);
    } on FormatException {
      return false;
    }
  }

  /// Memeriksa apakah [pengguna] aktif, token belum kedaluwarsa, dan berizin.
  bool boleh(
    Pengguna? pengguna,
    IzinAksi aksi, {
    DateTime? sekarang,
  }) {
    if (pengguna == null) return false;
    if (pengguna.accessToken.trim().isEmpty) return false;
    if (pengguna.apakahTokenKedaluwarsa(sekarang: sekarang)) return false;
    return bolehUntukRole(pengguna.role, aksi);
  }

  /// Menegakkan otorisasi; melempar [AksesDitolak] bila tidak memenuhi syarat.
  void wajibBoleh(
    Pengguna? pengguna,
    IzinAksi aksi, {
    DateTime? sekarang,
  }) {
    if (pengguna == null || pengguna.accessToken.trim().isEmpty) {
      throw AksesDitolak(
        'Akses ditolak: silakan login terlebih dahulu.',
        aksi: aksi,
      );
    }

    if (pengguna.apakahTokenKedaluwarsa(sekarang: sekarang)) {
      throw AksesDitolak(
        'Akses ditolak: sesi telah kedaluwarsa, silakan login kembali.',
        aksi: aksi,
      );
    }

    if (!bolehUntukRole(pengguna.role, aksi)) {
      throw AksesDitolak(
        'Akses ditolak: peran ${pengguna.role.label} tidak diizinkan untuk '
        '${aksi.deskripsi.toLowerCase()}.',
        aksi: aksi,
      );
    }
  }
}
