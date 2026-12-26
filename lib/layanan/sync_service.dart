import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../data/antrean_sinkronisasi_repository.dart';
import '../model/antrean_sinkronisasi.dart';
import 'auth_config.dart';
import 'auth_service.dart';

/// Abstraksi pemeriksaan konektivitas jaringan.
///
/// Sengaja tidak mengasumsikan koneksi internet tersedia hanya karena perangkat
/// terhubung ke Wi-Fi atau jaringan seluler. Dapat diisi adapter platform di
/// kemudian hari tanpa menambah dependency pada inti [SyncService].
abstract class PemeriksaKonektivitas {
  Future<bool> kemungkinanTersambung();
}

/// Implementasi default tanpa dependency tambahan: membiarkan proses request
/// HTTP aktual menentukan keberhasilan atau kegagalan jaringan.
class PemeriksaKonektivitasPasif implements PemeriksaKonektivitas {
  const PemeriksaKonektivitasPasif();

  @override
  Future<bool> kemungkinanTersambung() async => true;
}

/// Konteks pengiriman sementara di memori untuk adapter domain.
///
/// [accessToken] hanya hidup selama eksekusi [PengirimSinkronisasi.kirim] dan
/// tidak pernah disimpan ke database Sembast.
class KonteksKirimSinkronisasi {
  final AntreanSinkronisasi item;
  final String idempotencyKey;
  final String accessToken;
  final String baseUrl;
  final Duration batasWaktu;

  const KonteksKirimSinkronisasi({
    required this.item,
    required this.idempotencyKey,
    required this.accessToken,
    required this.baseUrl,
    required this.batasWaktu,
  });
}

enum JenisHasilKirim {
  berhasil,
  gagalSementara,
  gagalAutentikasi,
  gagalPermanen,
}

class HasilKirimSinkronisasi {
  final JenisHasilKirim jenis;
  final int? statusHttp;
  final String? pesanError;

  /// Jeda retry dari header `Retry-After` server bila tersedia dan valid.
  final Duration? retryAfter;

  const HasilKirimSinkronisasi({
    required this.jenis,
    this.statusHttp,
    this.pesanError,
    this.retryAfter,
  });

  factory HasilKirimSinkronisasi.berhasil({int? statusHttp}) =>
      HasilKirimSinkronisasi(
        jenis: JenisHasilKirim.berhasil,
        statusHttp: statusHttp,
      );

  factory HasilKirimSinkronisasi.gagalSementara({
    int? statusHttp,
    String? pesanError,
    Duration? retryAfter,
  }) =>
      HasilKirimSinkronisasi(
        jenis: JenisHasilKirim.gagalSementara,
        statusHttp: statusHttp,
        pesanError: pesanError,
        retryAfter: retryAfter,
      );

  factory HasilKirimSinkronisasi.gagalAutentikasi({
    int? statusHttp = 401,
    String? pesanError,
  }) =>
      HasilKirimSinkronisasi(
        jenis: JenisHasilKirim.gagalAutentikasi,
        statusHttp: statusHttp,
        pesanError: pesanError ?? 'Sesi tidak sah atau token kedaluwarsa.',
      );

  factory HasilKirimSinkronisasi.gagalPermanen({
    int? statusHttp,
    String? pesanError,
  }) =>
      HasilKirimSinkronisasi(
        jenis: JenisHasilKirim.gagalPermanen,
        statusHttp: statusHttp,
        pesanError: pesanError,
      );

  /// Mengklasifikasikan kode status HTTP sesuai kebijakan retry SiLog FEFO:
  /// - 2xx: berhasil
  /// - 401: gagal autentikasi (jeda tanpa menambah percobaan)
  /// - 429 & 5xx: gagal sementara (retry dengan backoff / Retry-After)
  /// - 400, 403, 404, 422 (dan 4xx lain): gagal permanen
  factory HasilKirimSinkronisasi.dariStatusHttp(
    int statusCode, {
    String? pesanError,
    String? headerRetryAfter,
    DateTime? sekarang,
  }) {
    if (statusCode >= 200 && statusCode < 300) {
      return HasilKirimSinkronisasi.berhasil(statusHttp: statusCode);
    }
    if (statusCode == 401) {
      return HasilKirimSinkronisasi.gagalAutentikasi(
        statusHttp: statusCode,
        pesanError: pesanError,
      );
    }
    if (statusCode == 429 || statusCode >= 500) {
      return HasilKirimSinkronisasi.gagalSementara(
        statusHttp: statusCode,
        pesanError: pesanError ?? 'Server bermasalah (HTTP $statusCode).',
        retryAfter: parseRetryAfter(headerRetryAfter, sekarang: sekarang),
      );
    }
    return HasilKirimSinkronisasi.gagalPermanen(
      statusHttp: statusCode,
      pesanError: pesanError ?? 'Permintaan ditolak (HTTP $statusCode).',
    );
  }

  /// Mengurai nilai header `Retry-After` (delta detik atau format HTTP-date).
  /// Mengembalikan `null` apabila nilai kosong atau tidak valid.
  static Duration? parseRetryAfter(String? nilai, {DateTime? sekarang}) {
    if (nilai == null || nilai.trim().isEmpty) return null;
    final bersih = nilai.trim();

    final detik = int.tryParse(bersih);
    if (detik != null) {
      return detik < 0 ? Duration.zero : Duration(seconds: detik);
    }

    try {
      final target = HttpDate.parse(bersih).toUtc();
      final acuan = (sekarang ?? DateTime.now()).toUtc();
      final selisih = target.difference(acuan);
      return selisih.isNegative ? Duration.zero : selisih;
    } catch (_) {
      return null;
    }
  }
}

/// Kontrak adapter pengiriman per jenis entitas (`pengiriman`, `batch_fefo`,
/// `serah_terima`, `order`, dst.).
///
/// Adapter bertanggung jawab menyertakan `konteks.idempotencyKey` saat kontrak
/// endpoint backend sudah terkonfirmasi. Pencegahan duplikasi *end-to-end*
/// bergantung pada dukungan idempotency key di sisi server.
abstract class PengirimSinkronisasi {
  String get jenisEntitas;
  Future<HasilKirimSinkronisasi> kirim(KonteksKirimSinkronisasi konteks);
}

enum StatusEksekusiSync {
  selesai,
  dilewatiSedangBerjalan,
  dijedaBelumDikonfigurasi,
  dijedaTidakTerautentikasi,
  dijedaOffline,
}

class RingkasanSinkronisasi {
  final StatusEksekusiSync status;
  final int jumlahDiproses;
  final int jumlahBerhasil;
  final int jumlahGagalSementara;
  final int jumlahGagalPermanen;
  final int jumlahDilewati;
  final String? pesan;

  const RingkasanSinkronisasi({
    required this.status,
    this.jumlahDiproses = 0,
    this.jumlahBerhasil = 0,
    this.jumlahGagalSementara = 0,
    this.jumlahGagalPermanen = 0,
    this.jumlahDilewati = 0,
    this.pesan,
  });
}

/// Layanan antrean sinkronisasi offline (Outbox Pattern) SiLog FEFO.
///
/// - Tidak terikat langsung ke endpoint backend tertentu.
/// - Token aktif hanya diambil sementara dari [AuthService.sesiAktif] di memori.
/// - Tidak menyimpan token ke Sembast maupun log.
/// - Tidak menghapus antrean bila base URL belum dikonfigurasi, offline, atau
///   saat sesi belum tersedia/kedaluwarsa.
class SyncService {
  static const List<String> entitasStandar = [
    'pengiriman',
    'batch_fefo',
    'serah_terima',
    'order',
  ];

  final AuthService _authService;
  final RepositoriAntreanSinkronisasi _repositori;
  final AuthConfig _config;
  final PemeriksaKonektivitas _pemeriksaKonektivitas;
  final DateTime Function() _jamSekarang;
  final Duration jedaAwalRetry;
  final Duration jedaMaksRetry;
  final int maksPercobaanDefault;
  final Duration batasWaktuRequest;

  final Map<String, PengirimSinkronisasi> _daftarPengirim = {};
  bool _sedangSinkron = false;

  SyncService({
    required this._authService,
    required this._repositori,
    AuthConfig? config,
    PemeriksaKonektivitas? pemeriksaKonektivitas,
    Map<String, PengirimSinkronisasi>? pengirimAwal,
    DateTime Function()? jamSekarang,
    this.jedaAwalRetry = const Duration(seconds: 5),
    this.jedaMaksRetry = const Duration(minutes: 15),
    this.maksPercobaanDefault = 5,
    this.batasWaktuRequest = const Duration(seconds: 12),
  })  : _config = config ?? const AuthConfig(),
        _pemeriksaKonektivitas =
            pemeriksaKonektivitas ?? const PemeriksaKonektivitasPasif(),
        _jamSekarang = jamSekarang ?? DateTime.now {
    if (pengirimAwal != null) {
      _daftarPengirim.addAll(pengirimAwal);
    }
  }

  bool get sedangSinkron => _sedangSinkron;

  /// Mendaftarkan atau mengganti adapter pengiriman untuk suatu [jenisEntitas].
  void daftarPengirim(PengirimSinkronisasi pengirim) {
    final jenis = pengirim.jenisEntitas.trim();
    if (jenis.isEmpty) {
      throw ArgumentError('jenisEntitas pada adapter tidak boleh kosong.');
    }
    _daftarPengirim[jenis] = pengirim;
  }

  PengirimSinkronisasi? ambilPengirim(String jenisEntitas) =>
      _daftarPengirim[jenisEntitas];

  /// Memulihkan item `sedangProses` menjadi `menunggu` setelah restart aplikasi.
  Future<int> pulihkanSesiTerhenti() =>
      _repositori.pulihkanSedangProses(sekarang: _jamSekarang());

  /// Menambahkan transaksi baru ke antrean offline dengan validasi payload aman.
  Future<AntreanSinkronisasi> antrekan({
    required String id,
    required String idempotencyKey,
    required String jenisEntitas,
    required OperasiSinkronisasi operasi,
    required Map<String, dynamic> payload,
    List<ReferensiBerkasLokal> referensiBerkas = const [],
    int? maksPercobaan,
  }) {
    final waktu = _jamSekarang().toUtc();
    final item = AntreanSinkronisasi(
      id: id,
      idempotencyKey: idempotencyKey,
      jenisEntitas: jenisEntitas,
      operasi: operasi,
      payload: payload,
      status: StatusSinkronisasi.menunggu,
      jumlahPercobaan: 0,
      maksPercobaan: maksPercobaan ?? maksPercobaanDefault,
      dibuatPada: waktu,
      diperbaruiPada: waktu,
      referensiBerkas: referensiBerkas,
    );
    return _repositori.tambahAntrean(item);
  }

  Duration hitungJedaBackoff(int jumlahPercobaan) {
    final eksponen = jumlahPercobaan <= 1 ? 0 : jumlahPercobaan - 1;
    final pengali = 1 << eksponen.clamp(0, 20);
    final kandidatMs = jedaAwalRetry.inMilliseconds * pengali;
    if (kandidatMs >= jedaMaksRetry.inMilliseconds || kandidatMs < 0) {
      return jedaMaksRetry;
    }
    return Duration(milliseconds: kandidatMs);
  }

  /// Menjalankan sinkronisasi manual seluruh item yang siap diproses.
  /// Dilindungi *single-flight lock* agar tidak berjalan tumpang tindih.
  Future<RingkasanSinkronisasi> sinkronkan({
    bool pulihkanSebelumMulai = true,
  }) async {
    if (_sedangSinkron) {
      return const RingkasanSinkronisasi(
        status: StatusEksekusiSync.dilewatiSedangBerjalan,
        pesan: 'Sinkronisasi sedang berjalan.',
      );
    }

    _sedangSinkron = true;
    try {
      if (pulihkanSebelumMulai) {
        await pulihkanSesiTerhenti();
      }

      if (!_config.sudahDikonfigurasi) {
        return const RingkasanSinkronisasi(
          status: StatusEksekusiSync.dijedaBelumDikonfigurasi,
          pesan: 'Base URL backend (SILOG_API_BASE_URL) belum dikonfigurasi. '
              'Antrean tetap tersimpan aman.',
        );
      }

      final tersambung = await _pemeriksaKonektivitas.kemungkinanTersambung();
      if (!tersambung) {
        return const RingkasanSinkronisasi(
          status: StatusEksekusiSync.dijedaOffline,
          pesan: 'Perangkat sedang offline. Sinkronisasi ditunda.',
        );
      }

      final sesi = await _authService.sesiAktif();
      if (sesi == null || sesi.accessToken.trim().isEmpty) {
        return const RingkasanSinkronisasi(
          status: StatusEksekusiSync.dijedaTidakTerautentikasi,
          pesan: 'Sesi tidak tersedia atau token kedaluwarsa. '
              'Silakan login kembali untuk melanjutkan sinkronisasi.',
        );
      }

      final sekarang = _jamSekarang().toUtc();
      final daftarSiap = await _repositori.ambilAntreanMenunggu(
        sekarang: sekarang,
      );

      var jumlahDiproses = 0;
      var jumlahBerhasil = 0;
      var jumlahGagalSementara = 0;
      var jumlahGagalPermanen = 0;
      var jumlahDilewati = 0;

      for (final item in daftarSiap) {
        final pengirim = _daftarPengirim[item.jenisEntitas];
        if (pengirim == null) {
          jumlahDilewati++;
          continue;
        }

        jumlahDiproses++;
        final waktuMulai = _jamSekarang().toUtc();
        await _repositori.perbaruiStatus(
          id: item.id,
          status: StatusSinkronisasi.sedangProses,
          diperbaruiPada: waktuMulai,
        );

        final konteks = KonteksKirimSinkronisasi(
          item: item,
          idempotencyKey: item.idempotencyKey,
          accessToken: sesi.accessToken,
          baseUrl: _config.baseUrl,
          batasWaktu: batasWaktuRequest,
        );

        HasilKirimSinkronisasi hasil;
        try {
          hasil = await pengirim.kirim(konteks);
        } on SocketException {
          hasil = HasilKirimSinkronisasi.gagalSementara(
            pesanError: 'Koneksi jaringan gagal saat sinkronisasi.',
          );
        } on http.ClientException {
          hasil = HasilKirimSinkronisasi.gagalSementara(
            pesanError: 'Gagal terhubung ke server saat sinkronisasi.',
          );
        } on TimeoutException {
          hasil = HasilKirimSinkronisasi.gagalSementara(
            pesanError: 'Waktu tunggu sinkronisasi habis.',
          );
        } catch (_) {
          hasil = HasilKirimSinkronisasi.gagalSementara(
            pesanError: 'Terjadi kesalahan sementara saat mengirim data.',
          );
        }

        final waktuSelesai = _jamSekarang().toUtc();

        switch (hasil.jenis) {
          case JenisHasilKirim.berhasil:
            await _repositori.perbaruiStatus(
              id: item.id,
              status: StatusSinkronisasi.berhasil,
              diperbaruiPada: waktuSelesai,
              hapusJadwalRetry: true,
              hapusPesanError: true,
            );
            jumlahBerhasil++;
            break;

          case JenisHasilKirim.gagalAutentikasi:
            // Hentikan sementara tanpa menambah jumlahPercobaan dan hapus sesi usang.
            await _repositori.perbaruiStatus(
              id: item.id,
              status: StatusSinkronisasi.menunggu,
              diperbaruiPada: waktuSelesai,
              pesanErrorTerakhir:
                  hasil.pesanError ?? 'Sesi tidak sah atau token kedaluwarsa.',
            );
            await _authService.hapusSesi();
            return RingkasanSinkronisasi(
              status: StatusEksekusiSync.dijedaTidakTerautentikasi,
              jumlahDiproses: jumlahDiproses,
              jumlahBerhasil: jumlahBerhasil,
              jumlahGagalSementara: jumlahGagalSementara,
              jumlahGagalPermanen: jumlahGagalPermanen,
              jumlahDilewati: jumlahDilewati,
              pesan: 'Sinkronisasi dijeda karena sesi tidak sah (HTTP 401). '
                  'Silakan login kembali.',
            );

          case JenisHasilKirim.gagalSementara:
            final percobaanBaru = item.jumlahPercobaan + 1;
            if (percobaanBaru >= item.maksPercobaan) {
              await _repositori.perbaruiStatus(
                id: item.id,
                status: StatusSinkronisasi.gagalPermanen,
                jumlahPercobaan: percobaanBaru,
                diperbaruiPada: waktuSelesai,
                hapusJadwalRetry: true,
                pesanErrorTerakhir: hasil.pesanError ??
                    'Batas maksimum percobaan sinkronisasi tercapai.',
              );
              jumlahGagalPermanen++;
            } else {
              final jeda = hasil.retryAfter != null && !hasil.retryAfter!.isNegative
                  ? hasil.retryAfter!
                  : hitungJedaBackoff(percobaanBaru);
              await _repositori.perbaruiStatus(
                id: item.id,
                status: StatusSinkronisasi.gagalSementara,
                jumlahPercobaan: percobaanBaru,
                diperbaruiPada: waktuSelesai,
                jadwalRetryBerikutnya: waktuSelesai.add(jeda),
                pesanErrorTerakhir:
                    hasil.pesanError ?? 'Gagal sementara, dijadwalkan ulang.',
              );
              jumlahGagalSementara++;
            }
            break;

          case JenisHasilKirim.gagalPermanen:
            await _repositori.perbaruiStatus(
              id: item.id,
              status: StatusSinkronisasi.gagalPermanen,
              jumlahPercobaan: item.jumlahPercobaan + 1,
              diperbaruiPada: waktuSelesai,
              hapusJadwalRetry: true,
              pesanErrorTerakhir:
                  hasil.pesanError ?? 'Permintaan ditolak secara permanen.',
            );
            jumlahGagalPermanen++;
            break;
        }
      }

      return RingkasanSinkronisasi(
        status: StatusEksekusiSync.selesai,
        jumlahDiproses: jumlahDiproses,
        jumlahBerhasil: jumlahBerhasil,
        jumlahGagalSementara: jumlahGagalSementara,
        jumlahGagalPermanen: jumlahGagalPermanen,
        jumlahDilewati: jumlahDilewati,
      );
    } finally {
      _sedangSinkron = false;
    }
  }
}
