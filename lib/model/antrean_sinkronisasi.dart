import 'dart:typed_data';

enum StatusSinkronisasi {
  menunggu('menunggu', 'Menunggu'),
  sedangProses('sedang_proses', 'Sedang Diproses'),
  berhasil('berhasil', 'Berhasil'),
  gagalSementara('gagal_sementara', 'Gagal Sementara'),
  gagalPermanen('gagal_permanen', 'Gagal Permanen');

  final String kode;
  final String label;

  const StatusSinkronisasi(this.kode, this.label);

  static StatusSinkronisasi fromString(String? nilai) {
    if (nilai == null || nilai.trim().isEmpty) {
      throw const FormatException('Status sinkronisasi wajib diisi.');
    }
    final normal = nilai.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
    for (final status in StatusSinkronisasi.values) {
      if (status.kode == normal || status.name.toLowerCase() == normal) {
        return status;
      }
    }
    throw FormatException('Status sinkronisasi tidak dikenal: $nilai');
  }
}

enum OperasiSinkronisasi {
  buat('buat', 'Buat'),
  ubah('ubah', 'Ubah'),
  hapus('hapus', 'Hapus');

  final String kode;
  final String label;

  const OperasiSinkronisasi(this.kode, this.label);

  static OperasiSinkronisasi fromString(String? nilai) {
    if (nilai == null || nilai.trim().isEmpty) {
      throw const FormatException('Operasi sinkronisasi wajib diisi.');
    }
    final normal = nilai.trim().toLowerCase();
    for (final op in OperasiSinkronisasi.values) {
      if (op.kode == normal) return op;
    }
    throw FormatException('Operasi sinkronisasi tidak dikenal: $nilai');
  }
}

/// Metadata referensi berkas lokal (mis. foto bukti serah terima) agar payload
/// antrean JSON Sembast tidak menyimpan blob biner/`Uint8List` berukuran besar.
class ReferensiBerkasLokal {
  final String pathLokal;
  final String namaBerkas;
  final String? mimeType;
  final int? ukuranByte;
  final String? checksumSha256;

  ReferensiBerkasLokal({
    required this.pathLokal,
    required this.namaBerkas,
    this.mimeType,
    this.ukuranByte,
    this.checksumSha256,
  }) {
    if (pathLokal.trim().isEmpty) {
      throw ArgumentError('Path berkas lokal tidak boleh kosong.');
    }
    if (namaBerkas.trim().isEmpty) {
      throw ArgumentError('Nama berkas tidak boleh kosong.');
    }
    if (ukuranByte != null && ukuranByte! < 0) {
      throw ArgumentError('Ukuran berkas tidak boleh negatif.');
    }
  }

  Map<String, Object?> toMap() => {
        'pathLokal': pathLokal,
        'namaBerkas': namaBerkas,
        if (mimeType != null) 'mimeType': mimeType,
        if (ukuranByte != null) 'ukuranByte': ukuranByte,
        if (checksumSha256 != null) 'checksumSha256': checksumSha256,
      };

  factory ReferensiBerkasLokal.fromMap(Map<String, Object?> map) {
    final pathLokal = map['pathLokal'];
    final namaBerkas = map['namaBerkas'];
    final mimeType = map['mimeType'];
    final ukuranByte = map['ukuranByte'];
    final checksumSha256 = map['checksumSha256'];

    if (pathLokal is! String || pathLokal.trim().isEmpty) {
      throw const FormatException('pathLokal berkas tidak valid.');
    }
    if (namaBerkas is! String || namaBerkas.trim().isEmpty) {
      throw const FormatException('namaBerkas tidak valid.');
    }
    if (mimeType != null && mimeType is! String) {
      throw const FormatException('mimeType berkas harus berupa teks.');
    }
    if (ukuranByte != null && ukuranByte is! int) {
      throw const FormatException('ukuranByte berkas harus berupa int.');
    }
    if (checksumSha256 != null && checksumSha256 is! String) {
      throw const FormatException('checksumSha256 harus berupa teks.');
    }

    return ReferensiBerkasLokal(
      pathLokal: pathLokal,
      namaBerkas: namaBerkas,
      mimeType: mimeType as String?,
      ukuranByte: ukuranByte as int?,
      checksumSha256: checksumSha256 as String?,
    );
  }
}

/// Kunci sensitif yang dilarang tersimpan di dalam payload antrean Sembast
/// setelah dinormalisasi (huruf kecil tanpa karakter pemisah `_`, `-`, spasi).
const Set<String> _kunciSensitifNormal = {
  'accesstoken',
  'refreshtoken',
  'idtoken',
  'bearertoken',
  'authtoken',
  'token',
  'password',
  'passwd',
  'pwd',
  'katasandi',
  'passphrase',
  'authorization',
  'proxyauthorization',
  'authheader',
  'apikey',
  'clientsecret',
  'secret',
  'credential',
  'credentials',
  'cookie',
  'setcookie',
};

String _normalisasiKunci(String kunci) =>
    kunci.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

bool apakahKunciSensitif(String kunci) =>
    _kunciSensitifNormal.contains(_normalisasiKunci(kunci));

/// Memvalidasi payload secara rekursif agar tidak mengandung kunci autentikasi/
/// rahasia maupun data biner mentah (`Uint8List` / `TypedData`).
void validasiPayloadAman(Map<String, dynamic> payload) {
  _validasiMapRekursif(payload, 'payload');
}

void _validasiMapRekursif(Map<dynamic, dynamic> map, String jalur) {
  for (final entry in map.entries) {
    final kunci = entry.key;
    if (kunci is! String || kunci.trim().isEmpty) {
      throw FormatException('Key pada $jalur harus berupa teks tidak kosong.');
    }
    if (apakahKunciSensitif(kunci)) {
      throw ArgumentError(
        'Payload antrean dilarang mengandung key sensitif: "$kunci" '
        '(pada $jalur).',
      );
    }
    _validasiNilaiRekursif(entry.value, '$jalur.$kunci');
  }
}

void _validasiNilaiRekursif(Object? nilai, String jalur) {
  if (nilai == null || nilai is bool || nilai is num || nilai is String) {
    return;
  }
  if (nilai is TypedData || nilai is Uint8List) {
    throw ArgumentError(
      'Payload antrean tidak boleh menyimpan data biner mentah ($jalur). '
      'Gunakan referensiBerkas lokal.',
    );
  }
  if (nilai is Map) {
    _validasiMapRekursif(nilai, jalur);
    return;
  }
  if (nilai is List) {
    for (var i = 0; i < nilai.length; i++) {
      _validasiNilaiRekursif(nilai[i], '$jalur[$i]');
    }
    return;
  }
  throw FormatException(
    'Tipe data tidak didukung dalam payload antrean pada $jalur.',
  );
}

Map<String, dynamic> _salinMapAman(Map<String, dynamic> sumber) {
  final hasil = <String, dynamic>{};
  for (final entry in sumber.entries) {
    hasil[entry.key] = _salinNilaiAman(entry.value);
  }
  return Map.unmodifiable(hasil);
}

dynamic _salinNilaiAman(Object? nilai) {
  if (nilai is Map) {
    return Map<String, dynamic>.unmodifiable({
      for (final e in nilai.entries) e.key as String: _salinNilaiAman(e.value),
    });
  }
  if (nilai is List) {
    return List<dynamic>.unmodifiable(nilai.map(_salinNilaiAman));
  }
  return nilai;
}

class AntreanSinkronisasi {
  final String id;
  final String idempotencyKey;
  final String jenisEntitas;
  final OperasiSinkronisasi operasi;
  final Map<String, dynamic> payload;
  final StatusSinkronisasi status;
  final int jumlahPercobaan;
  final int maksPercobaan;
  final DateTime dibuatPada;
  final DateTime diperbaruiPada;
  final DateTime? jadwalRetryBerikutnya;
  final String? pesanErrorTerakhir;
  final List<ReferensiBerkasLokal> referensiBerkas;

  AntreanSinkronisasi({
    required this.id,
    required this.idempotencyKey,
    required this.jenisEntitas,
    required this.operasi,
    required Map<String, dynamic> payload,
    this.status = StatusSinkronisasi.menunggu,
    this.jumlahPercobaan = 0,
    this.maksPercobaan = 5,
    required DateTime dibuatPada,
    required DateTime diperbaruiPada,
    DateTime? jadwalRetryBerikutnya,
    this.pesanErrorTerakhir,
    List<ReferensiBerkasLokal> referensiBerkas = const [],
  })  : payload = _validasiDanSalinPayload(payload),
        dibuatPada = dibuatPada.toUtc(),
        diperbaruiPada = diperbaruiPada.toUtc(),
        jadwalRetryBerikutnya = jadwalRetryBerikutnya?.toUtc(),
        referensiBerkas = List.unmodifiable(referensiBerkas) {
    if (id.trim().isEmpty) {
      throw ArgumentError('ID antrean tidak boleh kosong.');
    }
    if (idempotencyKey.trim().isEmpty) {
      throw ArgumentError('idempotencyKey tidak boleh kosong.');
    }
    if (jenisEntitas.trim().isEmpty) {
      throw ArgumentError('jenisEntitas tidak boleh kosong.');
    }
    if (jumlahPercobaan < 0) {
      throw ArgumentError('jumlahPercobaan tidak boleh negatif.');
    }
    if (maksPercobaan < 1) {
      throw ArgumentError('maksPercobaan minimal 1.');
    }
  }

  static Map<String, dynamic> _validasiDanSalinPayload(
    Map<String, dynamic> payload,
  ) {
    validasiPayloadAman(payload);
    return _salinMapAman(payload);
  }

  bool siapDiproses({DateTime? sekarang}) {
    if (status == StatusSinkronisasi.menunggu) return true;
    if (status != StatusSinkronisasi.gagalSementara) return false;
    if (jumlahPercobaan >= maksPercobaan) return false;
    if (jadwalRetryBerikutnya == null) return true;
    final waktu = (sekarang ?? DateTime.now()).toUtc();
    return !waktu.isBefore(jadwalRetryBerikutnya!);
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'idempotencyKey': idempotencyKey,
        'jenisEntitas': jenisEntitas,
        'operasi': operasi.kode,
        'payload': payload,
        'status': status.kode,
        'jumlahPercobaan': jumlahPercobaan,
        'maksPercobaan': maksPercobaan,
        'dibuatPada': dibuatPada.toUtc().toIso8601String(),
        'diperbaruiPada': diperbaruiPada.toUtc().toIso8601String(),
        if (jadwalRetryBerikutnya != null)
          'jadwalRetryBerikutnya':
              jadwalRetryBerikutnya!.toUtc().toIso8601String(),
        if (pesanErrorTerakhir != null)
          'pesanErrorTerakhir': pesanErrorTerakhir,
        if (referensiBerkas.isNotEmpty)
          'referensiBerkas': referensiBerkas.map((r) => r.toMap()).toList(),
      };

  factory AntreanSinkronisasi.fromMap(Map<String, Object?> map) {
    final id = _wajibString(map, 'id');
    final idempotencyKey = _wajibString(map, 'idempotencyKey');
    final jenisEntitas = _wajibString(map, 'jenisEntitas');
    final operasi = OperasiSinkronisasi.fromString(_wajibString(map, 'operasi'));
    final status = StatusSinkronisasi.fromString(_wajibString(map, 'status'));

    final payloadRaw = map['payload'];
    if (payloadRaw is! Map) {
      throw const FormatException('Field payload harus berupa objek Map.');
    }
    final payload = <String, dynamic>{};
    for (final entry in payloadRaw.entries) {
      if (entry.key is! String) {
        throw const FormatException('Semua key payload harus berupa teks.');
      }
      payload[entry.key as String] = entry.value;
    }

    final jumlahPercobaan = _wajibInt(map, 'jumlahPercobaan');
    final maksPercobaan = _wajibInt(map, 'maksPercobaan');
    final dibuatPada = _wajibDateTime(map, 'dibuatPada');
    final diperbaruiPada = _wajibDateTime(map, 'diperbaruiPada');
    final jadwalRetry = _opsionalDateTime(map, 'jadwalRetryBerikutnya');
    final pesanError = _opsionalString(map, 'pesanErrorTerakhir');

    final referensiRaw = map['referensiBerkas'];
    final referensi = <ReferensiBerkasLokal>[];
    if (referensiRaw != null) {
      if (referensiRaw is! List) {
        throw const FormatException('Field referensiBerkas harus berupa List.');
      }
      for (final item in referensiRaw) {
        if (item is! Map) {
          throw const FormatException(
            'Setiap item referensiBerkas harus berupa Map.',
          );
        }
        referensi.add(
          ReferensiBerkasLokal.fromMap(
            item.map((k, v) => MapEntry(k.toString(), v)),
          ),
        );
      }
    }

    return AntreanSinkronisasi(
      id: id,
      idempotencyKey: idempotencyKey,
      jenisEntitas: jenisEntitas,
      operasi: operasi,
      payload: payload,
      status: status,
      jumlahPercobaan: jumlahPercobaan,
      maksPercobaan: maksPercobaan,
      dibuatPada: dibuatPada,
      diperbaruiPada: diperbaruiPada,
      jadwalRetryBerikutnya: jadwalRetry,
      pesanErrorTerakhir: pesanError,
      referensiBerkas: referensi,
    );
  }

  AntreanSinkronisasi salinDengan({
    StatusSinkronisasi? status,
    int? jumlahPercobaan,
    int? maksPercobaan,
    DateTime? diperbaruiPada,
    DateTime? jadwalRetryBerikutnya,
    bool hapusJadwalRetry = false,
    String? pesanErrorTerakhir,
    bool hapusPesanError = false,
  }) =>
      AntreanSinkronisasi(
        id: id,
        idempotencyKey: idempotencyKey,
        jenisEntitas: jenisEntitas,
        operasi: operasi,
        payload: payload,
        status: status ?? this.status,
        jumlahPercobaan: jumlahPercobaan ?? this.jumlahPercobaan,
        maksPercobaan: maksPercobaan ?? this.maksPercobaan,
        dibuatPada: dibuatPada,
        diperbaruiPada: (diperbaruiPada ?? this.diperbaruiPada).toUtc(),
        jadwalRetryBerikutnya: hapusJadwalRetry
            ? null
            : (jadwalRetryBerikutnya ?? this.jadwalRetryBerikutnya)?.toUtc(),
        pesanErrorTerakhir: hapusPesanError
            ? null
            : (pesanErrorTerakhir ?? this.pesanErrorTerakhir),
        referensiBerkas: referensiBerkas,
      );

  static String _wajibString(Map<String, Object?> map, String key) {
    final nilai = map[key];
    if (nilai is String && nilai.trim().isNotEmpty) return nilai.trim();
    throw FormatException('Field $key wajib berupa teks tidak kosong.');
  }

  static String? _opsionalString(Map<String, Object?> map, String key) {
    final nilai = map[key];
    if (nilai == null) return null;
    if (nilai is String) return nilai;
    throw FormatException('Field $key harus berupa teks.');
  }

  static int _wajibInt(Map<String, Object?> map, String key) {
    final nilai = map[key];
    if (nilai is int) return nilai;
    throw FormatException('Field $key wajib berupa bilangan bulat (int).');
  }

  static DateTime _wajibDateTime(Map<String, Object?> map, String key) {
    final nilai = map[key];
    if (nilai is String && nilai.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(nilai.trim());
      if (parsed != null) return parsed.toUtc();
    }
    throw FormatException('Field $key wajib berupa timestamp ISO-8601 valid.');
  }

  static DateTime? _opsionalDateTime(Map<String, Object?> map, String key) {
    final nilai = map[key];
    if (nilai == null) return null;
    if (nilai is String && nilai.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(nilai.trim());
      if (parsed != null) return parsed.toUtc();
    }
    throw FormatException('Field $key harus berupa timestamp ISO-8601 valid.');
  }

  @override
  String toString() =>
      'AntreanSinkronisasi(id: $id, entitas: $jenisEntitas, '
      'operasi: ${operasi.kode}, status: ${status.kode}, '
      'percobaan: $jumlahPercobaan/$maksPercobaan)';
}
