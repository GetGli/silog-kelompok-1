import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../model/pengguna.dart';
import 'auth_config.dart';
import 'penyimpanan_token_aman.dart';

enum KodeErrorAuth {
  belumDikonfigurasi,
  inputTidakValid,
  kredensialSalah,
  tidakTerautentikasi,
  aksesDitolak,
  tokenKedaluwarsa,
  tidakDitemukan,
  jaringanError,
  timeout,
  serverError,
  responsTidakValid,
  penyimpananError,
}

class GagalAutentikasi implements Exception {
  final String pesan;
  final KodeErrorAuth kode;
  final int? statusHttp;

  const GagalAutentikasi(
    this.pesan, {
    required this.kode,
    this.statusHttp,
  });

  @override
  String toString() => pesan;
}

/// Layanan autentikasi SiLog FEFO berbasis REST API yang dapat dikonfigurasi.
///
/// Tidak mengarang endpoint atau respons login palsu, tidak mencatat token/kata
/// sandi ke log, dan menyimpan sesi secara terenkripsi (AES-256-GCM) melalui
/// [PenyimpananTokenAman] ([FlutterSecureStorage]).
class AuthService {
  final AuthConfig _config;
  final http.Client _client;
  final bool _pemilikClient;
  final PenyimpananTokenAman _penyimpanan;
  final DateTime Function() _jamSekarang;

  Pengguna? _sesiSaatIni;

  AuthService({
    AuthConfig? config,
    http.Client? client,
    PenyimpananTokenAman? penyimpanan,
    DateTime Function()? jamSekarang,
  })  : _config = config ?? const AuthConfig(),
        _client = client ?? http.Client(),
        _pemilikClient = client == null,
        _penyimpanan = penyimpanan ?? PenyimpananTokenAman(),
        _jamSekarang = jamSekarang ?? DateTime.now;

  bool get backendTerkonfigurasi => _config.sudahDikonfigurasi;

  void _pastikanTerkonfigurasi() {
    if (!_config.sudahDikonfigurasi) {
      throw const GagalAutentikasi(
        'Endpoint autentikasi backend belum dikonfigurasi. '
        'Atur SILOG_API_BASE_URL saat integrasi server.',
        kode: KodeErrorAuth.belumDikonfigurasi,
      );
    }
  }

  Uri _bangunUri(String path) {
    try {
      return _config.buatUri(path);
    } on FormatException catch (e) {
      throw GagalAutentikasi(
        e.message,
        kode: KodeErrorAuth.inputTidakValid,
      );
    }
  }

  GagalAutentikasi _petakanStatusHttp(int statusCode, String aksi) {
    if (statusCode == 400 || statusCode == 422) {
      return GagalAutentikasi(
        'Data permintaan tidak valid, periksa kembali input Anda.',
        kode: KodeErrorAuth.inputTidakValid,
        statusHttp: statusCode,
      );
    }
    if (statusCode == 401) {
      return GagalAutentikasi(
        aksi == 'login'
            ? 'Email atau kata sandi tidak valid.'
            : 'Sesi tidak sah atau token telah kedaluwarsa.',
        kode: aksi == 'login'
            ? KodeErrorAuth.kredensialSalah
            : KodeErrorAuth.tokenKedaluwarsa,
        statusHttp: statusCode,
      );
    }
    if (statusCode == 403) {
      return GagalAutentikasi(
        'Anda tidak memiliki izin untuk mengakses layanan ini.',
        kode: KodeErrorAuth.aksesDitolak,
        statusHttp: statusCode,
      );
    }
    if (statusCode == 404) {
      return GagalAutentikasi(
        'Layanan autentikasi tidak ditemukan di server.',
        kode: KodeErrorAuth.tidakDitemukan,
        statusHttp: statusCode,
      );
    }
    if (statusCode >= 500) {
      return GagalAutentikasi(
        'Server sedang mengalami gangguan, silakan coba beberapa saat lagi.',
        kode: KodeErrorAuth.serverError,
        statusHttp: statusCode,
      );
    }
    return GagalAutentikasi(
      'Gagal melakukan $aksi (kode status: $statusCode).',
      kode: KodeErrorAuth.serverError,
      statusHttp: statusCode,
    );
  }

  Map<String, dynamic> _uraiJsonMap(String body) {
    final hasil = jsonDecode(body);
    if (hasil is! Map<String, dynamic>) {
      throw const FormatException('Respons server harus berupa objek JSON.');
    }
    return hasil;
  }

  /// Login ke REST API menggunakan [email] dan [password].
  Future<Pengguna> login({
    required String email,
    required String password,
  }) async {
    final emailBersih = email.trim();
    if (emailBersih.isEmpty || password.isEmpty) {
      throw const GagalAutentikasi(
        'Email dan kata sandi wajib diisi.',
        kode: KodeErrorAuth.inputTidakValid,
      );
    }

    _pastikanTerkonfigurasi();
    final url = _bangunUri(_config.loginPath);

    http.Response res;
    try {
      res = await _client
          .post(
            url,
            headers: const {
              'Content-Type': 'application/json; charset=UTF-8',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'email': emailBersih,
              'password': password,
            }),
          )
          .timeout(_config.batasWaktu);
    } on SocketException {
      throw const GagalAutentikasi(
        'Tidak ada koneksi internet.',
        kode: KodeErrorAuth.jaringanError,
      );
    } on http.ClientException {
      throw const GagalAutentikasi(
        'Tidak dapat terhubung ke server autentikasi.',
        kode: KodeErrorAuth.jaringanError,
      );
    } on TimeoutException {
      throw const GagalAutentikasi(
        'Waktu tunggu login habis, periksa koneksi jaringan Anda.',
        kode: KodeErrorAuth.timeout,
      );
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _petakanStatusHttp(res.statusCode, 'login');
    }

    Pengguna pengguna;
    try {
      final json = _uraiJsonMap(res.body);
      pengguna = Pengguna.fromJson(json, acuanWaktu: _jamSekarang());
    } on FormatException catch (e) {
      throw GagalAutentikasi(
        'Respons login tidak valid: ${e.message}',
        kode: KodeErrorAuth.responsTidakValid,
      );
    } on ArgumentError catch (e) {
      throw GagalAutentikasi(
        'Data pengguna tidak valid: ${e.message}',
        kode: KodeErrorAuth.responsTidakValid,
      );
    }

    if (pengguna.apakahTokenKedaluwarsa(sekarang: _jamSekarang())) {
      await hapusSesi();
      throw const GagalAutentikasi(
        'Token yang diterima dari server sudah kedaluwarsa.',
        kode: KodeErrorAuth.tokenKedaluwarsa,
      );
    }

    try {
      await _penyimpanan.simpanSesi(pengguna);
      _sesiSaatIni = pengguna;
      return pengguna;
    } catch (_) {
      throw const GagalAutentikasi(
        'Gagal menyimpan sesi terenkripsi secara aman.',
        kode: KodeErrorAuth.penyimpananError,
      );
    }
  }

  /// Mengambil sesi aktif dari memori atau penyimpanan terenkripsi.
  /// Mengembalikan `null` dan membersihkan sesi jika token kosong/kedaluwarsa.
  Future<Pengguna?> sesiAktif() async {
    Pengguna? sesi = _sesiSaatIni;
    if (sesi == null) {
      try {
        sesi = await _penyimpanan.bacaSesi();
      } catch (_) {
        await hapusSesi();
        return null;
      }
    }

    if (sesi == null) return null;

    if (sesi.accessToken.trim().isEmpty ||
        sesi.apakahTokenKedaluwarsa(sekarang: _jamSekarang())) {
      await hapusSesi();
      return null;
    }

    _sesiSaatIni = sesi;
    return sesi;
  }

  /// Memeriksa apakah pengguna masih terautentikasi dengan token valid.
  Future<bool> sudahLogin() async => (await sesiAktif()) != null;

  /// Mengambil profil pengguna aktif dari REST API menggunakan Bearer token.
  Future<Pengguna> ambilProfil() async {
    final sesi = await sesiAktif();
    if (sesi == null) {
      throw const GagalAutentikasi(
        'Sesi tidak ditemukan atau token telah kedaluwarsa. Silakan login kembali.',
        kode: KodeErrorAuth.tokenKedaluwarsa,
      );
    }

    _pastikanTerkonfigurasi();
    final url = _bangunUri(_config.profilPath);

    http.Response res;
    try {
      res = await _client
          .get(
            url,
            headers: {
              'Accept': 'application/json',
              'Authorization': 'Bearer ${sesi.accessToken}',
            },
          )
          .timeout(_config.batasWaktu);
    } on SocketException {
      throw const GagalAutentikasi(
        'Tidak ada koneksi internet.',
        kode: KodeErrorAuth.jaringanError,
      );
    } on http.ClientException {
      throw const GagalAutentikasi(
        'Tidak dapat terhubung ke server saat memuat profil.',
        kode: KodeErrorAuth.jaringanError,
      );
    } on TimeoutException {
      throw const GagalAutentikasi(
        'Waktu tunggu habis saat memuat profil.',
        kode: KodeErrorAuth.timeout,
      );
    }

    if (res.statusCode == 401) {
      await hapusSesi();
      throw _petakanStatusHttp(res.statusCode, 'mengambil profil');
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _petakanStatusHttp(res.statusCode, 'mengambil profil');
    }

    Pengguna profil;
    try {
      final json = _uraiJsonMap(res.body);
      profil = Pengguna.fromJson(
        json,
        fallbackAccessToken: sesi.accessToken,
        fallbackRefreshToken: sesi.refreshToken,
        acuanWaktu: _jamSekarang(),
      );
      if (profil.kedaluwarsaPada == null && sesi.kedaluwarsaPada != null) {
        profil = profil.salinDengan(kedaluwarsaPada: sesi.kedaluwarsaPada);
      }
    } on FormatException catch (e) {
      throw GagalAutentikasi(
        'Respons profil tidak valid: ${e.message}',
        kode: KodeErrorAuth.responsTidakValid,
      );
    } on ArgumentError catch (e) {
      throw GagalAutentikasi(
        'Data profil tidak valid: ${e.message}',
        kode: KodeErrorAuth.responsTidakValid,
      );
    }

    if (profil.apakahTokenKedaluwarsa(sekarang: _jamSekarang())) {
      await hapusSesi();
      throw const GagalAutentikasi(
        'Token dari respons profil sudah kedaluwarsa.',
        kode: KodeErrorAuth.tokenKedaluwarsa,
      );
    }

    try {
      await _penyimpanan.simpanSesi(profil);
      _sesiSaatIni = profil;
      return profil;
    } catch (_) {
      throw const GagalAutentikasi(
        'Gagal memperbarui sesi terenkripsi.',
        kode: KodeErrorAuth.penyimpananError,
      );
    }
  }

  /// Melakukan logout dari server (jika terkonfigurasi) dan selalu menghapus
  /// sesi terenkripsi lokal.
  Future<void> logout({bool panggilServer = true}) async {
    try {
      final sesi = _sesiSaatIni ?? await _penyimpanan.bacaSesi();
      if (panggilServer &&
          _config.sudahDikonfigurasi &&
          sesi != null &&
          sesi.accessToken.trim().isNotEmpty) {
        final url = _bangunUri(_config.logoutPath);
        await _client
            .post(
              url,
              headers: {
                'Accept': 'application/json',
                'Authorization': 'Bearer ${sesi.accessToken}',
              },
            )
            .timeout(_config.batasWaktu);
      }
    } catch (_) {
      // Logout lokal tetap wajib berhasil meskipun jaringan/server gagal.
    } finally {
      await hapusSesi();
    }
  }

  /// Menghapus seluruh data sesi terenkripsi dari memori dan keystore aman.
  Future<void> hapusSesi() async {
    _sesiSaatIni = null;
    await _penyimpanan.hapusSesi();
  }

  void tutup() {
    if (_pemilikClient) {
      _client.close();
    }
  }
}
