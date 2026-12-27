import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

import 'package:silog_app/data/antrean_sinkronisasi_repository.dart';
import 'package:silog_app/layanan/auth_config.dart';
import 'package:silog_app/layanan/auth_service.dart';
import 'package:silog_app/layanan/penyimpanan_token_aman.dart';
import 'package:silog_app/layanan/sync_service.dart';
import 'package:silog_app/model/antrean_sinkronisasi.dart';
import 'package:silog_app/model/pengguna.dart';

class _MemoriSecureStorage implements SecureKeyValueStorage {
  final Map<String, String> data = {};

  @override
  Future<String?> baca(String kunci) async => data[kunci];

  @override
  Future<void> tulis(String kunci, String nilai) async {
    data[kunci] = nilai;
  }

  @override
  Future<void> hapus(String kunci) async {
    data.remove(kunci);
  }
}

class _PengirimFake implements PengirimSinkronisasi {
  @override
  final String jenisEntitas;
  final Future<HasilKirimSinkronisasi> Function(KonteksKirimSinkronisasi)
      _aksi;

  final List<KonteksKirimSinkronisasi> riwayatKonteks = [];

  _PengirimFake(this.jenisEntitas, this._aksi);

  @override
  Future<HasilKirimSinkronisasi> kirim(KonteksKirimSinkronisasi konteks) {
    riwayatKonteks.add(konteks);
    return _aksi(konteks);
  }
}

Future<AuthService> _buatAuthServiceUji({
  required DateTime Function() jam,
  Pengguna? sesiAwal,
}) async {
  final storage = _MemoriSecureStorage();
  final penyimpanan = PenyimpananTokenAman(storage: storage);
  if (sesiAwal != null) {
    await penyimpanan.simpanSesi(sesiAwal);
  }
  return AuthService(
    config: const AuthConfig(baseUrl: 'https://api.silog.test'),
    penyimpanan: penyimpanan,
    jamSekarang: jam,
  );
}

Pengguna _penggunaAktifUji(DateTime acuan, {String token = 'TOKEN_MEMORI_UJI'}) {
  return Pengguna(
    id: 'USR-01',
    nama: 'Dimas Saputra',
    email: 'dimas@silog.ac.id',
    role: RolePengguna.petugasGudang,
    accessToken: token,
    kedaluwarsaPada: acuan.add(const Duration(hours: 2)),
  );
}

void main() {
  final waktuAcuan = DateTime.utc(2026, 12, 26, 12, 0, 0);
  const configAktif = AuthConfig(baseUrl: 'https://api.silog.test');

  group('Model AntreanSinkronisasi & Validasi Payload', () {
    test('serialisasi dan deserialisasi model termasuk referensi berkas lokal',
        () {
      final item = AntreanSinkronisasi(
        id: 'Q-001',
        idempotencyKey: 'idem-serah-001',
        jenisEntitas: 'serah_terima',
        operasi: OperasiSinkronisasi.buat,
        payload: {
          'resi': 'SLG-2026-0001',
          'penerima': 'Ibu Ratna',
          'koordinat': {'lat': -6.9174, 'lng': 107.6191},
        },
        status: StatusSinkronisasi.gagalSementara,
        jumlahPercobaan: 1,
        maksPercobaan: 5,
        dibuatPada: waktuAcuan,
        diperbaruiPada: waktuAcuan.add(const Duration(seconds: 10)),
        jadwalRetryBerikutnya: waktuAcuan.add(const Duration(seconds: 30)),
        pesanErrorTerakhir: 'Timeout jaringan',
        referensiBerkas: [
          ReferensiBerkasLokal(
            pathLokal: '/data/bukti/slg_0001.jpg',
            namaBerkas: 'slg_0001.jpg',
            mimeType: 'image/jpeg',
            ukuranByte: 245760,
            checksumSha256: 'abc123sha256',
          ),
        ],
      );

      final map = item.toMap();
      final pulih = AntreanSinkronisasi.fromMap(map);

      expect(pulih.id, 'Q-001');
      expect(pulih.idempotencyKey, 'idem-serah-001');
      expect(pulih.jenisEntitas, 'serah_terima');
      expect(pulih.operasi, OperasiSinkronisasi.buat);
      expect(pulih.status, StatusSinkronisasi.gagalSementara);
      expect(pulih.jumlahPercobaan, 1);
      expect(pulih.maksPercobaan, 5);
      expect(pulih.dibuatPada, waktuAcuan);
      expect(
        pulih.jadwalRetryBerikutnya,
        waktuAcuan.add(const Duration(seconds: 30)),
      );
      expect(pulih.pesanErrorTerakhir, 'Timeout jaringan');
      expect(pulih.referensiBerkas.length, 1);
      expect(pulih.referensiBerkas.first.namaBerkas, 'slg_0001.jpg');
    });

    test('menolak key sensitif pada Map dan List bersarang serta Uint8List', () {
      expect(
        () => validasiPayloadAman({'accessToken': 'abc'}),
        throwsArgumentError,
      );
      expect(
        () => validasiPayloadAman({
          'header': {'ACCESS_TOKEN': 'abc'},
        }),
        throwsArgumentError,
      );
      expect(
        () => validasiPayloadAman({
          'daftar': [
            {'refresh-token': 'def'},
          ],
        }),
        throwsArgumentError,
      );
      expect(
        () => validasiPayloadAman({
          'meta': {
            'items': [
              {
                'nested': {'Password': 'rahasia'},
              },
            ],
          },
        }),
        throwsArgumentError,
      );
      expect(
        () => validasiPayloadAman({
          'req': {'Authorization': 'Bearer xyz'},
        }),
        throwsArgumentError,
      );
      expect(
        () => validasiPayloadAman({
          'form': {'kata_sandi': '123456'},
        }),
        throwsArgumentError,
      );
      expect(
        () => validasiPayloadAman({
          'foto': Uint8List.fromList([1, 2, 3]),
        }),
        throwsArgumentError,
      );
    });
  });

  group('AntreanSinkronisasiRepository (Sembast)', () {
    late DatabaseFactory factory;
    late AntreanSinkronisasiRepository repo;

    setUp(() {
      factory = newDatabaseFactoryMemory();
      repo = AntreanSinkronisasiRepository(
        namaDatabase: 'silog_sync_queue_test.db',
        databaseFactoryOverride: factory,
      );
    });

    tearDown(() async {
      await repo.tutupDatabase();
    });

    test('menambah antrean dan mencegah idempotencyKey duplikat secara atomik',
        () async {
      final item = AntreanSinkronisasi(
        id: 'Q-1',
        idempotencyKey: 'idem-unik-1',
        jenisEntitas: 'pengiriman',
        operasi: OperasiSinkronisasi.buat,
        payload: {'resi': 'SLG-2026-0010'},
        dibuatPada: waktuAcuan,
        diperbaruiPada: waktuAcuan,
      );

      final duplikat = AntreanSinkronisasi(
        id: 'Q-2',
        idempotencyKey: 'idem-unik-1',
        jenisEntitas: 'pengiriman',
        operasi: OperasiSinkronisasi.buat,
        payload: {'resi': 'SLG-2026-0010'},
        dibuatPada: waktuAcuan,
        diperbaruiPada: waktuAcuan,
      );

      await repo.tambahAntrean(item);

      await expectLater(
        () => repo.tambahAntrean(duplikat),
        throwsA(isA<IdempotencyDuplikatException>()),
      );

      final semua = await repo.ambilSemuaAntrean();
      expect(semua.length, 1);
      expect(semua.first.id, 'Q-1');
    });

    test('perubahan status dan pembersihan riwayat berhasil terpisah',
        () async {
      final item = AntreanSinkronisasi(
        id: 'Q-10',
        idempotencyKey: 'idem-10',
        jenisEntitas: 'order',
        operasi: OperasiSinkronisasi.ubah,
        payload: {'judul': 'Order revisi'},
        dibuatPada: waktuAcuan,
        diperbaruiPada: waktuAcuan,
      );
      await repo.tambahAntrean(item);

      final diperbarui = await repo.perbaruiStatus(
        id: 'Q-10',
        status: StatusSinkronisasi.berhasil,
        diperbaruiPada: waktuAcuan.add(const Duration(minutes: 1)),
      );
      expect(diperbarui.status, StatusSinkronisasi.berhasil);

      // Item berhasil tetap dipertahankan dalam riwayat.
      expect((await repo.ambilSemuaAntrean()).length, 1);
      expect((await repo.ambilAntreanMenunggu(sekarang: waktuAcuan)).isEmpty, isTrue);

      // Pembersihan hanya terjadi bila dipanggil secara eksplisit.
      final dihapus = await repo.bersihkanRiwayatBerhasil();
      expect(dihapus, 1);
      expect((await repo.ambilSemuaAntrean()).isEmpty, isTrue);
    });
  });

  group('SyncService (Outbox Pattern)', () {
    late DatabaseFactory factory;
    late AntreanSinkronisasiRepository repo;
    late DateTime waktu;

    setUp(() {
      waktu = waktuAcuan;
      factory = newDatabaseFactoryMemory();
      repo = AntreanSinkronisasiRepository(
        namaDatabase: 'silog_sync_service_test.db',
        databaseFactoryOverride: factory,
      );
    });

    tearDown(() async {
      await repo.tutupDatabase();
    });

    test('sinkronisasi sukses meneruskan idempotencyKey & token di memori tanpa menyimpannya di Sembast',
        () async {
      const tokenRahasia = 'JWT_TRANSIEN_TIDAK_DISIMPAN_999';
      final auth = await _buatAuthServiceUji(
        jam: () => waktu,
        sesiAwal: _penggunaAktifUji(waktu, token: tokenRahasia),
      );
      final pengirim = _PengirimFake(
        'batch_fefo',
        (_) async => HasilKirimSinkronisasi.dariStatusHttp(200),
      );

      final sync = SyncService(
        authService: auth,
        repositori: repo,
        config: configAktif,
        pengirimAwal: {'batch_fefo': pengirim},
        jamSekarang: () => waktu,
      );

      await sync.antrekan(
        id: 'Q-FEFO-1',
        idempotencyKey: 'idem-fefo-1',
        jenisEntitas: 'batch_fefo',
        operasi: OperasiSinkronisasi.buat,
        payload: {'kodeBatch': 'BCH-2026-08A', 'jumlah': 10},
      );

      final ringkasan = await sync.sinkronkan();
      expect(ringkasan.status, StatusEksekusiSync.selesai);
      expect(ringkasan.jumlahBerhasil, 1);
      expect(pengirim.riwayatKonteks.length, 1);
      expect(pengirim.riwayatKonteks.first.idempotencyKey, 'idem-fefo-1');
      expect(pengirim.riwayatKonteks.first.accessToken, tokenRahasia);

      final tersimpan = await repo.ambilAntreanBerdasarkanId('Q-FEFO-1');
      expect(tersimpan, isNotNull);
      expect(tersimpan!.status, StatusSinkronisasi.berhasil);
      expect(tersimpan.toMap().toString(), isNot(contains(tokenRahasia)));
    });

    test('retry eksponensial, Retry-After, dan batas maksPercobaan untuk kegagalan sementara',
        () async {
      final auth = await _buatAuthServiceUji(
        jam: () => waktu,
        sesiAwal: _penggunaAktifUji(waktu),
      );

      var mode = '429';
      final pengirim = _PengirimFake('pengiriman', (_) async {
        if (mode == '429') {
          return HasilKirimSinkronisasi.dariStatusHttp(
            429,
            headerRetryAfter: '30',
            sekarang: waktu,
          );
        }
        if (mode == 'net') {
          throw const SocketException('offline');
        }
        return HasilKirimSinkronisasi.dariStatusHttp(503);
      });

      final sync = SyncService(
        authService: auth,
        repositori: repo,
        config: configAktif,
        pengirimAwal: {'pengiriman': pengirim},
        jamSekarang: () => waktu,
        jedaAwalRetry: const Duration(seconds: 5),
        jedaMaksRetry: const Duration(minutes: 5),
        maksPercobaanDefault: 3,
      );

      await sync.antrekan(
        id: 'Q-RETRY-1',
        idempotencyKey: 'idem-retry-1',
        jenisEntitas: 'pengiriman',
        operasi: OperasiSinkronisasi.buat,
        payload: {'resi': 'SLG-2026-0099'},
      );

      // Percobaan 1: HTTP 429 dengan Retry-After: 30 detik
      final r1 = await sync.sinkronkan();
      expect(r1.jumlahGagalSementara, 1);
      var item = (await repo.ambilAntreanBerdasarkanId('Q-RETRY-1'))!;
      expect(item.status, StatusSinkronisasi.gagalSementara);
      expect(item.jumlahPercobaan, 1);
      expect(
        item.jadwalRetryBerikutnya,
        waktu.add(const Duration(seconds: 30)),
      );

      // Belum waktunya retry -> dilewati
      waktu = waktu.add(const Duration(seconds: 10));
      final rBelum = await sync.sinkronkan();
      expect(rBelum.jumlahDiproses, 0);

      // Percobaan 2: lewat 30 detik -> SocketException -> backoff 10 detik
      mode = 'net';
      waktu = waktu.add(const Duration(seconds: 25));
      final r2 = await sync.sinkronkan();
      expect(r2.jumlahGagalSementara, 1);
      item = (await repo.ambilAntreanBerdasarkanId('Q-RETRY-1'))!;
      expect(item.jumlahPercobaan, 2);
      expect(
        item.jadwalRetryBerikutnya,
        waktu.add(const Duration(seconds: 10)),
      );

      // Percobaan 3: batas maksimum tercapai -> gagalPermanen
      mode = '503';
      waktu = waktu.add(const Duration(seconds: 15));
      final r3 = await sync.sinkronkan();
      expect(r3.jumlahGagalPermanen, 1);
      item = (await repo.ambilAntreanBerdasarkanId('Q-RETRY-1'))!;
      expect(item.status, StatusSinkronisasi.gagalPermanen);
      expect(item.jumlahPercobaan, 3);
      expect(item.jadwalRetryBerikutnya, isNull);
    });

    test('kegagalan permanen (400/403/404/422) tidak di-retry otomatis',
        () async {
      final auth = await _buatAuthServiceUji(
        jam: () => waktu,
        sesiAwal: _penggunaAktifUji(waktu),
      );
      final pengirim = _PengirimFake(
        'order',
        (ctx) async => HasilKirimSinkronisasi.dariStatusHttp(
          ctx.item.payload['kode'] as int,
        ),
      );

      final sync = SyncService(
        authService: auth,
        repositori: repo,
        config: configAktif,
        pengirimAwal: {'order': pengirim},
        jamSekarang: () => waktu,
      );

      for (final kode in [400, 403, 404, 422]) {
        await sync.antrekan(
          id: 'Q-$kode',
          idempotencyKey: 'idem-$kode',
          jenisEntitas: 'order',
          operasi: OperasiSinkronisasi.buat,
          payload: {'kode': kode},
        );
      }

      final r1 = await sync.sinkronkan();
      expect(r1.jumlahGagalPermanen, 4);

      for (final kode in [400, 403, 404, 422]) {
        final item = await repo.ambilAntreanBerdasarkanId('Q-$kode');
        expect(item!.status, StatusSinkronisasi.gagalPermanen);
        expect(item.jadwalRetryBerikutnya, isNull);
      }

      // Tidak di-retry otomatis pada sinkronisasi berikutnya.
      final r2 = await sync.sinkronkan();
      expect(r2.jumlahDiproses, 0);
    });

    test('sesi tidak tersedia dan HTTP 401 menjeda sinkronisasi tanpa menambah percobaan',
        () async {
      final authTanpaSesi = await _buatAuthServiceUji(jam: () => waktu);
      final pengirim = _PengirimFake(
        'pengiriman',
        (_) async => HasilKirimSinkronisasi.dariStatusHttp(401),
      );

      final syncTanpaSesi = SyncService(
        authService: authTanpaSesi,
        repositori: repo,
        config: configAktif,
        pengirimAwal: {'pengiriman': pengirim},
        jamSekarang: () => waktu,
      );

      await syncTanpaSesi.antrekan(
        id: 'Q-AUTH-1',
        idempotencyKey: 'idem-auth-1',
        jenisEntitas: 'pengiriman',
        operasi: OperasiSinkronisasi.buat,
        payload: {'resi': 'SLG-2026-0050'},
      );

      final hasilTanpaSesi = await syncTanpaSesi.sinkronkan();
      expect(
        hasilTanpaSesi.status,
        StatusEksekusiSync.dijedaTidakTerautentikasi,
      );
      expect(pengirim.riwayatKonteks, isEmpty);
      var item = (await repo.ambilAntreanBerdasarkanId('Q-AUTH-1'))!;
      expect(item.status, StatusSinkronisasi.menunggu);
      expect(item.jumlahPercobaan, 0);

      // Saat login ada tetapi server mengembalikan HTTP 401.
      final authAktif = await _buatAuthServiceUji(
        jam: () => waktu,
        sesiAwal: _penggunaAktifUji(waktu),
      );
      final sync401 = SyncService(
        authService: authAktif,
        repositori: repo,
        config: configAktif,
        pengirimAwal: {'pengiriman': pengirim},
        jamSekarang: () => waktu,
      );

      final hasil401 = await sync401.sinkronkan();
      expect(hasil401.status, StatusEksekusiSync.dijedaTidakTerautentikasi);
      expect(await authAktif.sudahLogin(), isFalse);
      item = (await repo.ambilAntreanBerdasarkanId('Q-AUTH-1'))!;
      expect(item.status, StatusSinkronisasi.menunggu);
      expect(item.jumlahPercobaan, 0);
    });

    test('base URL kosong tidak mengirim request dan tidak menghapus antrean',
        () async {
      final auth = await _buatAuthServiceUji(
        jam: () => waktu,
        sesiAwal: _penggunaAktifUji(waktu),
      );
      final pengirim = _PengirimFake(
        'pengiriman',
        (_) async => HasilKirimSinkronisasi.berhasil(),
      );

      final sync = SyncService(
        authService: auth,
        repositori: repo,
        config: const AuthConfig(baseUrl: ''),
        pengirimAwal: {'pengiriman': pengirim},
        jamSekarang: () => waktu,
      );

      await sync.antrekan(
        id: 'Q-NO-URL',
        idempotencyKey: 'idem-no-url',
        jenisEntitas: 'pengiriman',
        operasi: OperasiSinkronisasi.buat,
        payload: {'resi': 'SLG-2026-0077'},
      );

      final hasil = await sync.sinkronkan();
      expect(hasil.status, StatusEksekusiSync.dijedaBelumDikonfigurasi);
      expect(pengirim.riwayatKonteks, isEmpty);
      expect((await repo.ambilSemuaAntrean()).length, 1);
    });

    test('single-flight lock mencegah dua sinkronisasi berjalan tumpang tindih',
        () async {
      final auth = await _buatAuthServiceUji(
        jam: () => waktu,
        sesiAwal: _penggunaAktifUji(waktu),
      );
      final completer = Completer<HasilKirimSinkronisasi>();
      final pengirim = _PengirimFake('order', (_) => completer.future);

      final sync = SyncService(
        authService: auth,
        repositori: repo,
        config: configAktif,
        pengirimAwal: {'order': pengirim},
        jamSekarang: () => waktu,
      );

      await sync.antrekan(
        id: 'Q-LOCK-1',
        idempotencyKey: 'idem-lock-1',
        jenisEntitas: 'order',
        operasi: OperasiSinkronisasi.buat,
        payload: {'judul': 'Test lock'},
      );

      final proses1 = sync.sinkronkan();
      await Future<void>.delayed(Duration.zero);
      final proses2 = await sync.sinkronkan();

      expect(proses2.status, StatusEksekusiSync.dilewatiSedangBerjalan);

      completer.complete(HasilKirimSinkronisasi.berhasil(statusHttp: 201));
      final hasil1 = await proses1;

      expect(hasil1.status, StatusEksekusiSync.selesai);
      expect(hasil1.jumlahBerhasil, 1);
      expect(pengirim.riwayatKonteks.length, 1);
    });

    test('item sedangProses dipulihkan menjadi menunggu setelah aplikasi restart',
        () async {
      await repo.tambahAntrean(
        AntreanSinkronisasi(
          id: 'Q-CRASH-1',
          idempotencyKey: 'idem-crash-1',
          jenisEntitas: 'serah_terima',
          operasi: OperasiSinkronisasi.buat,
          payload: {'resi': 'SLG-2026-0088'},
          status: StatusSinkronisasi.sedangProses,
          dibuatPada: waktu,
          diperbaruiPada: waktu,
        ),
      );

      // Simulasi instance aplikasi baru membuka ulang store yang sama.
      final repoBaru = AntreanSinkronisasiRepository(
        namaDatabase: 'silog_sync_service_test.db',
        databaseFactoryOverride: factory,
      );
      final auth = await _buatAuthServiceUji(
        jam: () => waktu,
        sesiAwal: _penggunaAktifUji(waktu),
      );
      final pengirim = _PengirimFake(
        'serah_terima',
        (_) async => HasilKirimSinkronisasi.berhasil(statusHttp: 200),
      );
      final syncBaru = SyncService(
        authService: auth,
        repositori: repoBaru,
        config: configAktif,
        pengirimAwal: {'serah_terima': pengirim},
        jamSekarang: () => waktu,
      );

      final hasil = await syncBaru.sinkronkan();
      expect(hasil.status, StatusEksekusiSync.selesai);
      expect(hasil.jumlahBerhasil, 1);

      final item = await repoBaru.ambilAntreanBerdasarkanId('Q-CRASH-1');
      expect(item!.status, StatusSinkronisasi.berhasil);
    });
  });
}
