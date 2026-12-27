import 'dart:convert';

enum RolePengguna {
  operator('operator', 'Operator'),
  petugasGudang('petugas_gudang', 'Petugas Gudang'),
  pengemudi('pengemudi', 'Pengemudi');

  final String kode;
  final String label;

  const RolePengguna(this.kode, this.label);

  /// Mengonversi teks role dari backend menjadi [RolePengguna].
  /// Melempar [FormatException] jika nilai kosong atau role tidak dikenal.
  static RolePengguna fromString(String? nilai) {
    if (nilai == null || nilai.trim().isEmpty) {
      throw const FormatException('Role pengguna wajib tersedia.');
    }

    final normal = nilai.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

    switch (normal) {
      case 'operator':
        return RolePengguna.operator;
      case 'petugas_gudang':
      case 'petugasgudang':
        return RolePengguna.petugasGudang;
      case 'pengemudi':
        return RolePengguna.pengemudi;
      default:
        throw FormatException('Role pengguna tidak dikenal: $nilai');
    }
  }
}

class Pengguna {
  final String id;
  final String nama;
  final String email;
  final RolePengguna role;
  final String accessToken;

  /// Hanya diisi apabila backend mengembalikan refresh token.
  final String? refreshToken;

  /// Waktu kedaluwarsa access token (opsional, dari respons API atau klaim JWT exp).
  final DateTime? kedaluwarsaPada;

  Pengguna({
    required this.id,
    required this.nama,
    required this.email,
    required this.role,
    required this.accessToken,
    String? refreshToken,
    this.kedaluwarsaPada,
  }) : refreshToken = _normalisasiOpsional(refreshToken) {
    if (id.trim().isEmpty) {
      throw ArgumentError('ID pengguna tidak boleh kosong.');
    }
    if (nama.trim().isEmpty) {
      throw ArgumentError('Nama pengguna tidak boleh kosong.');
    }
    if (!_emailValid(email)) {
      throw ArgumentError('Format email pengguna tidak valid.');
    }
    if (accessToken.trim().isEmpty) {
      throw ArgumentError('Access token tidak boleh kosong.');
    }
  }

  static String? _normalisasiOpsional(String? nilai) {
    if (nilai == null) return null;
    final bersih = nilai.trim();
    return bersih.isEmpty ? null : bersih;
  }

  static bool _emailValid(String email) {
    final bersih = email.trim();
    if (bersih.isEmpty) return false;
    final pola = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    return pola.hasMatch(bersih);
  }

  static String _wajibString(Map<String, dynamic> map, List<String> kunci) {
    for (final k in kunci) {
      final nilai = map[k];
      if (nilai is String && nilai.trim().isNotEmpty) {
        return nilai.trim();
      }
      if (nilai is int || nilai is num) {
        final teks = nilai.toString().trim();
        if (teks.isNotEmpty) return teks;
      }
    }
    throw FormatException('Field ${kunci.first} tidak ditemukan atau kosong.');
  }

  static String? _opsionalString(Map<String, dynamic> map, List<String> kunci) {
    for (final k in kunci) {
      final nilai = map[k];
      if (nilai == null) continue;
      if (nilai is String && nilai.trim().isNotEmpty) {
        return nilai.trim();
      }
      if (nilai is! String) {
        throw FormatException('Field $k harus berupa teks.');
      }
    }
    return null;
  }

  static DateTime? _bacaKedaluwarsa(
    Map<String, dynamic> sumber,
    String accessToken, {
    DateTime? acuanWaktu,
  }) {
    for (final k in ['kedaluwarsaPada', 'expiresAt', 'expires_at']) {
      final nilai = sumber[k];
      if (nilai == null) continue;
      if (nilai is String && nilai.trim().isNotEmpty) {
        final hasil = DateTime.tryParse(nilai.trim());
        if (hasil == null) {
          throw FormatException('Format waktu kedaluwarsa $k tidak valid.');
        }
        return hasil.toUtc();
      }
      throw FormatException('Format waktu kedaluwarsa $k tidak valid.');
    }

    for (final k in ['expiresIn', 'expires_in']) {
      final nilai = sumber[k];
      if (nilai == null) continue;
      final detik = nilai is int
          ? nilai
          : nilai is num
              ? nilai.toInt()
              : int.tryParse(nilai.toString());
      if (detik == null || detik < 0) {
        throw FormatException('Nilai $k tidak valid.');
      }
      return (acuanWaktu ?? DateTime.now()).toUtc().add(
            Duration(seconds: detik),
          );
    }

    return bacaExpJwt(accessToken);
  }

  /// Membaca klaim `exp` dari token JWT untuk deteksi kedaluwarsa di sisi klien.
  /// Validasi kriptografis tanda tangan tetap menjadi tanggung jawab backend.
  static DateTime? bacaExpJwt(String token) {
    final bagian = token.split('.');
    if (bagian.length != 3) return null;

    try {
      final payloadBase64 = base64Url.normalize(bagian[1]);
      final payloadJson = utf8.decode(base64Url.decode(payloadBase64));
      final payload = jsonDecode(payloadJson);
      if (payload is! Map<String, dynamic>) return null;
      final exp = payload['exp'];
      if (exp is num) {
        return DateTime.fromMillisecondsSinceEpoch(
          (exp * 1000).round(),
          isUtc: true,
        );
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  /// Memvalidasi dan memetakan respons JSON API menjadi [Pengguna].
  /// Mendukung format datar maupun bersarang (`user` / `pengguna` / `data`).
  factory Pengguna.fromJson(
    Map<String, dynamic> json, {
    String? fallbackAccessToken,
    String? fallbackRefreshToken,
    DateTime? acuanWaktu,
  }) {
    final pembungkus = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final dataPengguna = pembungkus['user'] is Map<String, dynamic>
        ? pembungkus['user'] as Map<String, dynamic>
        : pembungkus['pengguna'] is Map<String, dynamic>
            ? pembungkus['pengguna'] as Map<String, dynamic>
            : pembungkus;

    final id = _wajibString(dataPengguna, ['id', 'idPengguna', 'userId']);
    final nama = _wajibString(dataPengguna, ['nama', 'name', 'fullName']);
    final email = _wajibString(dataPengguna, ['email']);
    if (!_emailValid(email)) {
      throw const FormatException('Format email dari respons API tidak valid.');
    }

    final roleMentah = _wajibString(dataPengguna, ['role', 'peran']);
    final role = RolePengguna.fromString(roleMentah);

    final tokenDariJson = _opsionalString(
      pembungkus,
      ['accessToken', 'access_token', 'token'],
    );
    final accessToken = tokenDariJson ?? _normalisasiOpsional(fallbackAccessToken);
    if (accessToken == null || accessToken.isEmpty) {
      throw const FormatException('Access token tidak ditemukan pada respons API.');
    }

    final refreshToken = _opsionalString(
          pembungkus,
          ['refreshToken', 'refresh_token'],
        ) ??
        _normalisasiOpsional(fallbackRefreshToken);

    final kedaluwarsaPada = _bacaKedaluwarsa(
      pembungkus,
      accessToken,
      acuanWaktu: acuanWaktu,
    );

    return Pengguna(
      id: id,
      nama: nama,
      email: email,
      role: role,
      accessToken: accessToken,
      refreshToken: refreshToken,
      kedaluwarsaPada: kedaluwarsaPada,
    );
  }

  bool get punyaRefreshToken =>
      refreshToken != null && refreshToken!.isNotEmpty;

  bool apakahTokenKedaluwarsa({DateTime? sekarang}) {
    if (accessToken.trim().isEmpty) return true;
    final batas = kedaluwarsaPada ?? bacaExpJwt(accessToken);
    if (batas == null) return false;
    final waktu = (sekarang ?? DateTime.now()).toUtc();
    return !waktu.isBefore(batas.toUtc());
  }

  /// Secara bawaan token TIDAK disertakan agar tidak mudah bocor ke log/UI.
  /// Gunakan `sertakanToken: true` hanya di dalam lapisan penyimpanan terenkripsi.
  Map<String, dynamic> toJson({bool sertakanToken = false}) => {
        'id': id,
        'nama': nama,
        'email': email,
        'role': role.kode,
        if (sertakanToken) 'accessToken': accessToken,
        if (sertakanToken && punyaRefreshToken) 'refreshToken': refreshToken,
        if (kedaluwarsaPada != null)
          'kedaluwarsaPada': kedaluwarsaPada!.toUtc().toIso8601String(),
      };

  Pengguna salinDengan({
    String? id,
    String? nama,
    String? email,
    RolePengguna? role,
    String? accessToken,
    String? refreshToken,
    bool hapusRefreshToken = false,
    DateTime? kedaluwarsaPada,
  }) =>
      Pengguna(
        id: id ?? this.id,
        nama: nama ?? this.nama,
        email: email ?? this.email,
        role: role ?? this.role,
        accessToken: accessToken ?? this.accessToken,
        refreshToken: hapusRefreshToken ? null : (refreshToken ?? this.refreshToken),
        kedaluwarsaPada: kedaluwarsaPada ?? this.kedaluwarsaPada,
      );

  @override
  String toString() =>
      'Pengguna(id: $id, nama: $nama, email: $email, role: ${role.kode})';
}
