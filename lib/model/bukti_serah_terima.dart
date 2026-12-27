import 'dart:convert';
import 'dart:typed_data';

class BuktiSerahTerima {
  static const String statusMenungguSinkron = 'menunggu_sinkron';
  static const String statusTersinkron = 'tersinkron';

  static const List<String> daftarKondisi = ['Baik & Lengkap', 'Ada Selisih'];

  final int? id;
  final String resi;
  final String namaPenerima;
  final String kondisiBarang;
  final String? catatan;
  final double latitude;
  final double longitude;
  final double? ketelitian;
  final DateTime waktuTerima;
  final Uint8List fotoBytes;
  final String namaFileFoto;
  final String sha256Foto;
  final String statusSinkron;
  final DateTime dibuatPada;

  BuktiSerahTerima({
    this.id,
    required this.resi,
    required this.namaPenerima,
    required this.kondisiBarang,
    this.catatan,
    required this.latitude,
    required this.longitude,
    this.ketelitian,
    required this.waktuTerima,
    required this.fotoBytes,
    required this.namaFileFoto,
    required this.sha256Foto,
    this.statusSinkron = statusMenungguSinkron,
    DateTime? dibuatPada,
  }) : dibuatPada = dibuatPada ?? DateTime.now() {
    if (resi.trim().isEmpty) {
      throw ArgumentError('Nomor resi wajib diisi.');
    }
    if (namaPenerima.trim().isEmpty) {
      throw ArgumentError('Nama penerima wajib diisi.');
    }
    if (fotoBytes.isEmpty) {
      throw ArgumentError('Foto bukti serah terima tidak boleh kosong.');
    }
    if (sha256Foto.trim().isEmpty) {
      throw ArgumentError('Checksum SHA-256 wajib dihitung.');
    }
  }

  bool get sudahTersinkron => statusSinkron == statusTersinkron;

  int get ukuranFotoBytes => fotoBytes.length;

  String get labelStatusSinkron => sudahTersinkron
      ? 'Tersinkron ke Server'
      : 'Tersimpan Lokal • Menunggu Sinkronisasi';

  BuktiSerahTerima salinDengan({
    int? id,
    String? resi,
    String? namaPenerima,
    String? kondisiBarang,
    String? catatan,
    double? latitude,
    double? longitude,
    double? ketelitian,
    DateTime? waktuTerima,
    Uint8List? fotoBytes,
    String? namaFileFoto,
    String? sha256Foto,
    String? statusSinkron,
    DateTime? dibuatPada,
  }) {
    return BuktiSerahTerima(
      id: id ?? this.id,
      resi: resi ?? this.resi,
      namaPenerima: namaPenerima ?? this.namaPenerima,
      kondisiBarang: kondisiBarang ?? this.kondisiBarang,
      catatan: catatan ?? this.catatan,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      ketelitian: ketelitian ?? this.ketelitian,
      waktuTerima: waktuTerima ?? this.waktuTerima,
      fotoBytes: fotoBytes ?? this.fotoBytes,
      namaFileFoto: namaFileFoto ?? this.namaFileFoto,
      sha256Foto: sha256Foto ?? this.sha256Foto,
      statusSinkron: statusSinkron ?? this.statusSinkron,
      dibuatPada: dibuatPada ?? this.dibuatPada,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'resi': resi,
      'namaPenerima': namaPenerima,
      'kondisiBarang': kondisiBarang,
      'catatan': catatan,
      'latitude': latitude,
      'longitude': longitude,
      'ketelitian': ketelitian,
      'waktuTerima': waktuTerima.toIso8601String(),
      'fotoBase64': base64Encode(fotoBytes),
      'namaFileFoto': namaFileFoto,
      'sha256Foto': sha256Foto,
      'statusSinkron': statusSinkron,
      'dibuatPada': dibuatPada.toIso8601String(),
    };
  }

  factory BuktiSerahTerima.fromMap(int id, Map<String, dynamic> map) {
    final fotoBase64 = map['fotoBase64'] as String? ?? '';
    return BuktiSerahTerima(
      id: id,
      resi: map['resi'] as String,
      namaPenerima: map['namaPenerima'] as String,
      kondisiBarang: map['kondisiBarang'] as String? ?? daftarKondisi.first,
      catatan: map['catatan'] as String?,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      ketelitian: (map['ketelitian'] as num?)?.toDouble(),
      waktuTerima: DateTime.parse(map['waktuTerima'] as String),
      fotoBytes: base64Decode(fotoBase64),
      namaFileFoto: map['namaFileFoto'] as String? ?? 'foto_serah_terima.jpg',
      sha256Foto: map['sha256Foto'] as String,
      statusSinkron: map['statusSinkron'] as String? ?? statusMenungguSinkron,
      dibuatPada: map['dibuatPada'] != null
          ? DateTime.parse(map['dibuatPada'] as String)
          : DateTime.now(),
    );
  }
}
