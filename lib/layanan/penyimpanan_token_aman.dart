import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../model/pengguna.dart';

class GagalEnkripsi implements Exception {
  final String pesan;
  const GagalEnkripsi(this.pesan);

  @override
  String toString() => pesan;
}

/// Abstraksi penyimpanan pasangan kunci-nilai aman berbasis keystore/keychain OS.
abstract class SecureKeyValueStorage {
  Future<String?> baca(String kunci);
  Future<void> tulis(String kunci, String nilai);
  Future<void> hapus(String kunci);
}

/// Implementasi produksi menggunakan [FlutterSecureStorage].
/// Tidak menggunakan SharedPreferences maupun Sembast.
class FlutterSecureKeyValueStorage implements SecureKeyValueStorage {
  final FlutterSecureStorage _storage;

  const FlutterSecureKeyValueStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  @override
  Future<String?> baca(String kunci) => _storage.read(key: kunci);

  @override
  Future<void> tulis(String kunci, String nilai) =>
      _storage.write(key: kunci, value: nilai);

  @override
  Future<void> hapus(String kunci) => _storage.delete(key: kunci);
}

/// Utilitas enkripsi terautentikasi AES-256-GCM.
///
/// - Panjang kunci: 256 bit (32 byte), dibuat secara acak (tidak di-hardcode).
/// - Nonce: 96 bit (12 byte) acak baru pada setiap proses enkripsi.
/// - Authentication tag (MAC): 128 bit untuk mendeteksi manipulasi data.
class EnkripsiAesGcm {
  static const int panjangKunciByte = 32;
  static const int panjangNonceByte = 12;
  static const int panjangMacByte = 16;

  final AesGcm _algoritma;

  EnkripsiAesGcm({AesGcm? algoritma})
      : _algoritma = algoritma ?? AesGcm.with256bits();

  /// Membuat kunci rahasia acak 256-bit menggunakan CSPRNG bawaan platform.
  Future<List<int>> buatKunciAcak() async {
    final secretKey = await _algoritma.newSecretKey();
    final bytes = await secretKey.extractBytes();
    if (bytes.length != panjangKunciByte) {
      throw const GagalEnkripsi('Panjang kunci AES-256 tidak valid.');
    }
    return bytes;
  }

  /// Mengenkripsi [plaintext] menggunakan [kunci] 32-byte ke payload JSON base64.
  Future<String> enkripsi(String plaintext, List<int> kunci) async {
    if (kunci.length != panjangKunciByte) {
      throw const GagalEnkripsi('Kunci AES-256-GCM wajib berukuran 32 byte.');
    }

    final secretKey = SecretKey(kunci);
    final nonce = _algoritma.newNonce();
    final secretBox = await _algoritma.encrypt(
      utf8.encode(plaintext),
      secretKey: secretKey,
      nonce: nonce,
    );

    final amplop = <String, dynamic>{
      'v': 1,
      'alg': 'AES-256-GCM',
      'nonce': base64Encode(secretBox.nonce),
      'cipherText': base64Encode(secretBox.cipherText),
      'mac': base64Encode(secretBox.mac.bytes),
    };

    return jsonEncode(amplop);
  }

  /// Mendekripsi payload terenkripsi AES-256-GCM dan memvalidasi tag autentikasi.
  Future<String> dekripsi(String payload, List<int> kunci) async {
    if (kunci.length != panjangKunciByte) {
      throw const GagalEnkripsi('Kunci AES-256-GCM wajib berukuran 32 byte.');
    }

    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) {
        throw const GagalEnkripsi('Format payload terenkripsi tidak valid.');
      }

      if (decoded['alg'] != 'AES-256-GCM' || decoded['v'] != 1) {
        throw const GagalEnkripsi('Skema enkripsi tidak didukung.');
      }

      final nonce = base64Decode(decoded['nonce'] as String);
      final cipherText = base64Decode(decoded['cipherText'] as String);
      final macBytes = base64Decode(decoded['mac'] as String);

      if (nonce.length != panjangNonceByte) {
        throw const GagalEnkripsi('Ukuran nonce AES-GCM tidak valid.');
      }
      if (macBytes.length != panjangMacByte) {
        throw const GagalEnkripsi('Ukuran authentication tag AES-GCM tidak valid.');
      }

      final secretBox = SecretBox(
        cipherText,
        nonce: nonce,
        mac: Mac(macBytes),
      );

      final hasil = await _algoritma.decrypt(
        secretBox,
        secretKey: SecretKey(kunci),
      );

      return utf8.decode(hasil);
    } on GagalEnkripsi {
      rethrow;
    } on SecretBoxAuthenticationError {
      throw const GagalEnkripsi(
        'Verifikasi integritas token terenkripsi gagal.',
      );
    } catch (_) {
      throw const GagalEnkripsi('Gagal mendekripsi data sesi.');
    }
  }
}

/// Penyimpanan sesi dan token terenkripsi AES-256-GCM dengan kunci di
/// [FlutterSecureStorage]. Tidak menulis token ke log, SharedPreferences, atau Sembast.
class PenyimpananTokenAman {
  static const String kunciMasterStorage = 'silog_aes256_master_key';
  static const String kunciSesiStorage = 'silog_sesi_terenkripsi';

  final SecureKeyValueStorage _storage;
  final EnkripsiAesGcm _enkripsi;

  PenyimpananTokenAman({
    SecureKeyValueStorage? storage,
    EnkripsiAesGcm? enkripsi,
  })  : _storage = storage ?? const FlutterSecureKeyValueStorage(),
        _enkripsi = enkripsi ?? EnkripsiAesGcm();

  Future<List<int>> _ambilAtauBuatKunciMaster() async {
    final tersimpan = await _storage.baca(kunciMasterStorage);
    if (tersimpan != null && tersimpan.isNotEmpty) {
      try {
        final bytes = base64Decode(tersimpan);
        if (bytes.length == EnkripsiAesGcm.panjangKunciByte) {
          return bytes;
        }
      } on FormatException {
        // Kunci tersimpan rusak; buat kunci baru agar penyimpanan sesi pulih.
      }
    }

    final kunciBaru = await _enkripsi.buatKunciAcak();
    await _storage.tulis(kunciMasterStorage, base64Encode(kunciBaru));
    return kunciBaru;
  }

  Future<void> simpanSesi(Pengguna pengguna) async {
    final kunci = await _ambilAtauBuatKunciMaster();
    final jsonSesi = jsonEncode(pengguna.toJson(sertakanToken: true));
    final terenkripsi = await _enkripsi.enkripsi(jsonSesi, kunci);
    await _storage.tulis(kunciSesiStorage, terenkripsi);
  }

  Future<Pengguna?> bacaSesi() async {
    final payload = await _storage.baca(kunciSesiStorage);
    if (payload == null || payload.trim().isEmpty) {
      return null;
    }

    final kunciRaw = await _storage.baca(kunciMasterStorage);
    if (kunciRaw == null || kunciRaw.trim().isEmpty) {
      await hapusSesi();
      return null;
    }

    try {
      final kunci = base64Decode(kunciRaw);
      final plaintext = await _enkripsi.dekripsi(payload, kunci);
      final map = jsonDecode(plaintext);
      if (map is! Map<String, dynamic>) {
        await hapusSesi();
        return null;
      }
      return Pengguna.fromJson(map);
    } on GagalEnkripsi {
      await hapusSesi();
      return null;
    } on FormatException {
      await hapusSesi();
      return null;
    } on ArgumentError {
      await hapusSesi();
      return null;
    }
  }

  /// Menghapus payload sesi terenkripsi sekaligus kunci master (crypto-shredding).
  Future<void> hapusSesi() async {
    await _storage.hapus(kunciSesiStorage);
    await _storage.hapus(kunciMasterStorage);
  }
}
