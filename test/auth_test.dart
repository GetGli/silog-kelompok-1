import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:silog_app/layanan/auth_config.dart';
import 'package:silog_app/layanan/auth_service.dart';
import 'package:silog_app/layanan/authorization_guard.dart';
import 'package:silog_app/layanan/penyimpanan_token_aman.dart';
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

String _buatJwtUji(DateTime exp) {
  String b64(Map<String, dynamic> map) =>
      base64Url.encode(utf8.encode(jsonEncode(map))).replaceAll('=', '');

  final header = b64({'alg': 'HS256', 'typ': 'JWT'});
  final payload = b64({
    'sub': 'user-01',
    'exp': exp.toUtc().millisecondsSinceEpoch ~/ 1000,
  });
  return '$header.$payload.tanda_tangan_uji';
}

Pengguna _buatPenggunaUji({
  RolePengguna role = RolePengguna.operator,
  String? accessToken,
  String? refreshToken,
  DateTime? kedaluwarsaPada,
}) {
  return Pengguna(
    id: 'USR-01',
    nama: 'Pengguna Uji',
    email: 'uji@silog.ac.id',
    role: role,
    accessToken: accessToken ?? 'token-uji-rahasia-12345',
    refreshToken: refreshToken,
    kedaluwarsaPada: kedaluwarsaPada,
  );
}

void main() {
  final waktuAcuan = DateTime.utc(2026, 12, 24, 12, 0, 0);
  const configUji = AuthConfig(baseUrl: 'https://api.silog.test');

  group('Model Pengguna & Validasi JSON', () {
    test('memetakan respons login datar dengan refreshToken opsional', () {
      final token = _buatJwtUji(waktuAcuan.add(const Duration(hours: 1)));
      final pengguna = Pengguna.fromJson({
        'id': 'SPV-01',
        'nama': 'Raka Pratama',
        'email': 'raka@silog.ac.id',
        'role': 'operator',
        'accessToken': token,
        'refreshToken': 'refresh-uji-abc',
      });

      expect(pengguna.id, 'SPV-01');
      expect(pengguna.nama, 'Raka Pratama');
      expect(pengguna.role, RolePengguna.operator);
      expect(pengguna.accessToken, token);
      expect(pengguna.punyaRefreshToken, isTrue);
      expect(pengguna.apakahTokenKedaluwarsa(sekarang: waktuAcuan), isFalse);
    });

    test('memetakan respons bersarang user tanpa refreshToken', () {
      final pengguna = Pengguna.fromJson({
        'data': {
          'user': {
            'id': 'GDG-04',
            'name': 'Dimas Saputra',
            'email': 'dimas@silog.ac.id',
            'role': 'petugas_gudang',
          },
          'access_token': 'akses-tanpa-refresh',
        },
      });

      expect(pengguna.role, RolePengguna.petugasGudang);
      expect(pengguna.punyaRefreshToken, isFalse);
      expect(pengguna.refreshToken, isNull);
    });

    test('toJson default dan toString tidak membocorkan token', () {
      final pengguna = _buatPenggunaUji(
        accessToken: 'TOKEN_RAHASIA_XYZ',
        refreshToken: 'REFRESH_RAHASIA_ABC',
      );

      final jsonPublik = pengguna.toJson();
      expect(jsonPublik.containsKey('accessToken'), isFalse);
      expect(jsonPublik.containsKey('refreshToken'), isFalse);
      expect(pengguna.toString(), isNot(contains('TOKEN_RAHASIA_XYZ')));
      expect(pengguna.toString(), isNot(contains('REFRESH_RAHASIA_ABC')));

      final jsonAman = pengguna.toJson(sertakanToken: true);
      expect(jsonAman['accessToken'], 'TOKEN_RAHASIA_XYZ');
      expect(jsonAman['refreshToken'], 'REFRESH_RAHASIA_ABC');
    });

    test('menolak role tidak dikenal, email tidak valid, dan token kosong', () {
      expect(
        () => Pengguna.fromJson({
          'id': '1',
          'nama': 'Anonim',
          'email': 'anon@silog.ac.id',
          'role': 'super_admin',
          'accessToken': 'token-valid',
        }),
        throwsFormatException,
      );

      expect(
        () => Pengguna.fromJson({
          'id': '1',
          'nama': 'Anonim',
          'email': 'bukan-email',
          'role': 'operator',
          'accessToken': 'token-valid',
        }),
        throwsFormatException,
      );

      expect(
        () => Pengguna.fromJson({
          'id': '1',
          'nama': 'Anonim',
          'email': 'anon@silog.ac.id',
          'role': 'pengemudi',
          'accessToken': '   ',
        }),
        throwsFormatException,
      );
    });
  });

  group('Enkripsi AES-256-GCM & PenyimpananTokenAman', () {
    test('menyimpan token dalam bentuk terenkripsi tanpa plaintext', () async {
      final storage = _MemoriSecureStorage();
      final penyimpanan = PenyimpananTokenAman(storage: storage);
      const tokenRahasia = 'JWT_SUPER_RAHASIA_987654321';
      final pengguna = _buatPenggunaUji(
        role: RolePengguna.petugasGudang,
        accessToken: tokenRahasia,
        refreshToken: 'REFRESH_TERENKRIPSI_111',
      );

      await penyimpanan.simpanSesi(pengguna);

      final kunciMaster = storage.data[PenyimpananTokenAman.kunciMasterStorage];
      final payload = storage.data[PenyimpananTokenAman.kunciSesiStorage];

      expect(kunciMaster, isNotNull);
      expect(base64Decode(kunciMaster!).length, 32); // 256-bit key
      expect(payload, isNotNull);
      expect(payload, isNot(contains(tokenRahasia)));
      expect(payload, isNot(contains('REFRESH_TERENKRIPSI_111')));

      final amplop = jsonDecode(payload!) as Map<String, dynamic>;
      expect(amplop['alg'], 'AES-256-GCM');
      expect(base64Decode(amplop['nonce'] as String).length, 12);

      final dibaca = await penyimpanan.bacaSesi();
      expect(dibaca, isNotNull);
      expect(dibaca!.accessToken, tokenRahasia);
      expect(dibaca.refreshToken, 'REFRESH_TERENKRIPSI_111');
      expect(dibaca.role, RolePengguna.petugasGudang);
    });

    test('enkripsi ulang menghasilkan nonce dan ciphertext berbeda', () async {
      final enkripsi = EnkripsiAesGcm();
      final kunci = await enkripsi.buatKunciAcak();
      const teks = 'data-sesi-sensitif';

      final hasil1 = await enkripsi.enkripsi(teks, kunci);
      final hasil2 = await enkripsi.enkripsi(teks, kunci);

      expect(hasil1, isNot(equals(hasil2)));
      expect(await enkripsi.dekripsi(hasil1, kunci), teks);
      expect(await enkripsi.dekripsi(hasil2, kunci), teks);
    });

    test('manipulasi ciphertext ditolak dan membersihkan sesi rusak', () async {
      final storage = _MemoriSecureStorage();
      final penyimpanan = PenyimpananTokenAman(storage: storage);
      await penyimpanan.simpanSesi(_buatPenggunaUji());

      final payload = jsonDecode(
        storage.data[PenyimpananTokenAman.kunciSesiStorage]!,
      ) as Map<String, dynamic>;
      final cipherBytes = base64Decode(payload['cipherText'] as String);
      cipherBytes[0] = cipherBytes[0] ^ 0xFF;
      payload['cipherText'] = base64Encode(cipherBytes);
      storage.data[PenyimpananTokenAman.kunciSesiStorage] = jsonEncode(payload);

      final hasil = await penyimpanan.bacaSesi();
      expect(hasil, isNull);
      expect(storage.data.isEmpty, isTrue);
    });

    test('hapusSesi menghapus ciphertext dan kunci master', () async {
      final storage = _MemoriSecureStorage();
      final penyimpanan = PenyimpananTokenAman(storage: storage);
      await penyimpanan.simpanSesi(_buatPenggunaUji());

      await penyimpanan.hapusSesi();

      expect(storage.data[PenyimpananTokenAman.kunciSesiStorage], isNull);
      expect(storage.data[PenyimpananTokenAman.kunciMasterStorage], isNull);
    });

    test('manipulasi atau pemotongan authentication tag (MAC) ditolak',
        () async {
      final storage = _MemoriSecureStorage();
      final penyimpanan = PenyimpananTokenAman(storage: storage);
      await penyimpanan.simpanSesi(_buatPenggunaUji());

      final payload = jsonDecode(
        storage.data[PenyimpananTokenAman.kunciSesiStorage]!,
      ) as Map<String, dynamic>;
      final macBytes = base64Decode(payload['mac'] as String);
      payload['mac'] = base64Encode(macBytes.sublist(0, 8));
      storage.data[PenyimpananTokenAman.kunciSesiStorage] = jsonEncode(payload);

      final hasil = await penyimpanan.bacaSesi();
      expect(hasil, isNull);
      expect(storage.data.isEmpty, isTrue);
    });

    test('sesi dipulihkan setelah instance aplikasi dibuat ulang', () async {
      final storagePersisten = _MemoriSecureStorage();
      final token = _buatJwtUji(waktuAcuan.add(const Duration(hours: 1)));

      final authSebelumRestart = AuthService(
        config: configUji,
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'id': 'DRV-09',
              'nama': 'Budi Santoso',
              'email': 'budi@silog.ac.id',
              'role': 'pengemudi',
              'accessToken': token,
            }),
            200,
          ),
        ),
        penyimpanan: PenyimpananTokenAman(storage: storagePersisten),
        jamSekarang: () => waktuAcuan,
      );

      await authSebelumRestart.login(
        email: 'budi@silog.ac.id',
        password: 'password-uji',
      );

      // Simulasi aplikasi dimulai ulang dengan instance layanan baru.
      final authSetelahRestart = AuthService(
        config: configUji,
        client: MockClient((_) async => http.Response('{}', 200)),
        penyimpanan: PenyimpananTokenAman(storage: storagePersisten),
        jamSekarang: () => waktuAcuan,
      );

      final dipulihkan = await authSetelahRestart.sesiAktif();
      expect(dipulihkan, isNotNull);
      expect(dipulihkan!.id, 'DRV-09');
      expect(dipulihkan.role, RolePengguna.pengemudi);
      expect(dipulihkan.accessToken, token);
      expect(await authSetelahRestart.sudahLogin(), isTrue);
    });
  });

  group('AuthService', () {
    test('menolak login bila endpoint backend belum dikonfigurasi', () async {
      final auth = AuthService(
        config: const AuthConfig(baseUrl: ''),
        penyimpanan: PenyimpananTokenAman(storage: _MemoriSecureStorage()),
      );

      await expectLater(
        () => auth.login(email: 'raka@silog.ac.id', password: 'rahasia'),
        throwsA(
          isA<GagalAutentikasi>().having(
            (e) => e.kode,
            'kode',
            KodeErrorAuth.belumDikonfigurasi,
          ),
        ),
      );
    });

    test('login berhasil menyimpan sesi terenkripsi dan sudahLogin bernilai true',
        () async {
      final storage = _MemoriSecureStorage();
      final token = _buatJwtUji(waktuAcuan.add(const Duration(hours: 2)));

      final client = MockClient((req) async {
        expect(req.method, 'POST');
        expect(req.url.toString(), 'https://api.silog.test/auth/login');
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body['email'], 'raka@silog.ac.id');

        return http.Response(
          jsonEncode({
            'id': 'SPV-01',
            'nama': 'Raka Pratama',
            'email': 'raka@silog.ac.id',
            'role': 'operator',
            'accessToken': token,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final auth = AuthService(
        config: configUji,
        client: client,
        penyimpanan: PenyimpananTokenAman(storage: storage),
        jamSekarang: () => waktuAcuan,
      );

      final pengguna = await auth.login(
        email: 'raka@silog.ac.id',
        password: 'password-uji',
      );

      expect(pengguna.role, RolePengguna.operator);
      expect(pengguna.punyaRefreshToken, isFalse);
      expect(await auth.sudahLogin(), isTrue);
      expect(
        storage.data[PenyimpananTokenAman.kunciSesiStorage],
        isNot(contains(token)),
      );
    });

    test('login gagal 401 mengembalikan kredensialSalah', () async {
      final client = MockClient(
        (_) async => http.Response('{"message":"Unauthorized"}', 401),
      );
      final auth = AuthService(
        config: configUji,
        client: client,
        penyimpanan: PenyimpananTokenAman(storage: _MemoriSecureStorage()),
      );

      await expectLater(
        () => auth.login(email: 'salah@silog.ac.id', password: 'salah'),
        throwsA(
          isA<GagalAutentikasi>().having(
            (e) => e.kode,
            'kode',
            KodeErrorAuth.kredensialSalah,
          ),
        ),
      );
      expect(await auth.sudahLogin(), isFalse);
    });

    test('login gagal server 500, jaringan, dan timeout ditangani', () async {
      final client500 = MockClient((_) async => http.Response('error', 500));
      final auth500 = AuthService(
        config: configUji,
        client: client500,
        penyimpanan: PenyimpananTokenAman(storage: _MemoriSecureStorage()),
      );
      await expectLater(
        () => auth500.login(email: 'a@b.com', password: 'x'),
        throwsA(
          isA<GagalAutentikasi>()
              .having((e) => e.kode, 'kode', KodeErrorAuth.serverError),
        ),
      );

      final clientNet = MockClient((_) async => throw const SocketException('off'));
      final authNet = AuthService(
        config: configUji,
        client: clientNet,
        penyimpanan: PenyimpananTokenAman(storage: _MemoriSecureStorage()),
      );
      await expectLater(
        () => authNet.login(email: 'a@b.com', password: 'x'),
        throwsA(
          isA<GagalAutentikasi>()
              .having((e) => e.kode, 'kode', KodeErrorAuth.jaringanError),
        ),
      );

      final clientTimeout = MockClient(
        (_) async => throw TimeoutException('timeout'),
      );
      final authTimeout = AuthService(
        config: configUji,
        client: clientTimeout,
        penyimpanan: PenyimpananTokenAman(storage: _MemoriSecureStorage()),
      );
      await expectLater(
        () => authTimeout.login(email: 'a@b.com', password: 'x'),
        throwsA(
          isA<GagalAutentikasi>()
              .having((e) => e.kode, 'kode', KodeErrorAuth.timeout),
        ),
      );
    });

    test('login menolak token kedaluwarsa dari server', () async {
      final tokenLama = _buatJwtUji(waktuAcuan.subtract(const Duration(minutes: 5)));
      final storage = _MemoriSecureStorage();
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'id': 'SPV-01',
            'nama': 'Raka',
            'email': 'raka@silog.ac.id',
            'role': 'operator',
            'accessToken': tokenLama,
          }),
          200,
        ),
      );

      final auth = AuthService(
        config: configUji,
        client: client,
        penyimpanan: PenyimpananTokenAman(storage: storage),
        jamSekarang: () => waktuAcuan,
      );

      await expectLater(
        () => auth.login(email: 'raka@silog.ac.id', password: 'x'),
        throwsA(
          isA<GagalAutentikasi>()
              .having((e) => e.kode, 'kode', KodeErrorAuth.tokenKedaluwarsa),
        ),
      );
      expect(storage.data.isEmpty, isTrue);
    });

    test('login menolak role tidak dikenal dari server', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'id': 'X-01',
            'nama': 'Asing',
            'email': 'asing@silog.ac.id',
            'role': 'tamu_tidak_dikenal',
            'accessToken': 'token-xyz',
          }),
          200,
        ),
      );
      final auth = AuthService(
        config: configUji,
        client: client,
        penyimpanan: PenyimpananTokenAman(storage: _MemoriSecureStorage()),
      );

      await expectLater(
        () => auth.login(email: 'asing@silog.ac.id', password: 'x'),
        throwsA(
          isA<GagalAutentikasi>()
              .having((e) => e.kode, 'kode', KodeErrorAuth.responsTidakValid),
        ),
      );
    });

    test('logout menghapus sesi lokal meskipun request server gagal', () async {
      final storage = _MemoriSecureStorage();
      final penyimpanan = PenyimpananTokenAman(storage: storage);
      await penyimpanan.simpanSesi(_buatPenggunaUji());

      var logoutDipanggil = false;
      final client = MockClient((req) async {
        if (req.url.path == '/auth/logout') {
          logoutDipanggil = true;
          throw const SocketException('jaringan putus');
        }
        return http.Response('{}', 200);
      });

      final auth = AuthService(
        config: configUji,
        client: client,
        penyimpanan: penyimpanan,
        jamSekarang: () => waktuAcuan,
      );

      expect(await auth.sudahLogin(), isTrue);
      await auth.logout();

      expect(logoutDipanggil, isTrue);
      expect(await auth.sudahLogin(), isFalse);
      expect(storage.data.isEmpty, isTrue);
    });

    test('sesi kedaluwarsa otomatis dihapus saat pemeriksaan autentikasi',
        () async {
      final storage = _MemoriSecureStorage();
      final penyimpanan = PenyimpananTokenAman(storage: storage);
      var waktu = waktuAcuan;

      await penyimpanan.simpanSesi(
        _buatPenggunaUji(
          accessToken: _buatJwtUji(waktuAcuan.add(const Duration(minutes: 10))),
        ),
      );

      final auth = AuthService(
        config: configUji,
        client: MockClient((_) async => http.Response('{}', 200)),
        penyimpanan: penyimpanan,
        jamSekarang: () => waktu,
      );

      expect(await auth.sudahLogin(), isTrue);

      waktu = waktuAcuan.add(const Duration(minutes: 15));
      expect(await auth.sudahLogin(), isFalse);
      expect(storage.data.isEmpty, isTrue);
    });

    test('ambilProfil mengirim Bearer token dan menghapus sesi jika 401',
        () async {
      final storage = _MemoriSecureStorage();
      final penyimpanan = PenyimpananTokenAman(storage: storage);
      const tokenAktif = 'token-profil-valid';
      await penyimpanan.simpanSesi(
        _buatPenggunaUji(
          role: RolePengguna.pengemudi,
          accessToken: tokenAktif,
          kedaluwarsaPada: waktuAcuan.add(const Duration(hours: 1)),
        ),
      );

      final clientOk = MockClient((req) async {
        expect(req.url.path, '/auth/me');
        expect(req.headers['Authorization'], 'Bearer $tokenAktif');
        return http.Response(
          jsonEncode({
            'id': 'USR-01',
            'nama': 'Budi Santoso',
            'email': 'budi@silog.ac.id',
            'role': 'pengemudi',
          }),
          200,
        );
      });

      final authOk = AuthService(
        config: configUji,
        client: clientOk,
        penyimpanan: penyimpanan,
        jamSekarang: () => waktuAcuan,
      );
      final profil = await authOk.ambilProfil();
      expect(profil.nama, 'Budi Santoso');
      expect(profil.accessToken, tokenAktif);

      final client401 = MockClient(
        (_) async => http.Response('{"error":"expired"}', 401),
      );
      final auth401 = AuthService(
        config: configUji,
        client: client401,
        penyimpanan: penyimpanan,
        jamSekarang: () => waktuAcuan,
      );
      await expectLater(
        () => auth401.ambilProfil(),
        throwsA(
          isA<GagalAutentikasi>()
              .having((e) => e.kode, 'kode', KodeErrorAuth.tokenKedaluwarsa),
        ),
      );
      expect(storage.data.isEmpty, isTrue);
    });
  });

  group('RBAC & AuthorizationGuard', () {
    const guard = AuthorizationGuard();

    test('Operator hanya boleh mengelola rencana/muatan dan melihat pengiriman',
        () {
      final op = _buatPenggunaUji(role: RolePengguna.operator);

      expect(guard.boleh(op, IzinAksi.lihatPengiriman), isTrue);
      expect(guard.boleh(op, IzinAksi.kelolaRencanaPengiriman), isTrue);
      expect(guard.boleh(op, IzinAksi.kelolaMuatanPengiriman), isTrue);

      expect(guard.boleh(op, IzinAksi.pindaiBarcode), isFalse);
      expect(guard.boleh(op, IzinAksi.validasiFefo), isFalse);
      expect(guard.boleh(op, IzinAksi.serahTerima), isFalse);
      expect(
        () => guard.wajibBoleh(op, IzinAksi.validasiFefo),
        throwsA(isA<AksesDitolak>()),
      );
    });

    test('Petugas Gudang hanya boleh scan barcode, validasi FEFO, dan melihat',
        () {
      final gdg = _buatPenggunaUji(role: RolePengguna.petugasGudang);

      expect(guard.boleh(gdg, IzinAksi.lihatPengiriman), isTrue);
      expect(guard.boleh(gdg, IzinAksi.pindaiBarcode), isTrue);
      expect(guard.boleh(gdg, IzinAksi.validasiFefo), isTrue);

      expect(guard.boleh(gdg, IzinAksi.kelolaRencanaPengiriman), isFalse);
      expect(guard.boleh(gdg, IzinAksi.kelolaMuatanPengiriman), isFalse);
      expect(guard.boleh(gdg, IzinAksi.serahTerima), isFalse);
      expect(
        () => guard.wajibBoleh(gdg, IzinAksi.serahTerima),
        throwsA(isA<AksesDitolak>()),
      );
    });

    test('Pengemudi hanya boleh melihat pengiriman dan melakukan serah terima',
        () {
      final drv = _buatPenggunaUji(role: RolePengguna.pengemudi);

      expect(guard.boleh(drv, IzinAksi.lihatPengiriman), isTrue);
      expect(guard.boleh(drv, IzinAksi.serahTerima), isTrue);

      expect(guard.boleh(drv, IzinAksi.kelolaRencanaPengiriman), isFalse);
      expect(guard.boleh(drv, IzinAksi.kelolaMuatanPengiriman), isFalse);
      expect(guard.boleh(drv, IzinAksi.pindaiBarcode), isFalse);
      expect(guard.boleh(drv, IzinAksi.validasiFefo), isFalse);
      expect(
        () => guard.wajibBoleh(drv, IzinAksi.kelolaMuatanPengiriman),
        throwsA(isA<AksesDitolak>()),
      );
    });

    test('menolak role tidak dikenal, belum login, dan token kedaluwarsa', () {
      expect(
        guard.bolehUntukKodeRole('admin', IzinAksi.lihatPengiriman),
        isFalse,
      );
      expect(
        guard.bolehUntukKodeRole(null, IzinAksi.lihatPengiriman),
        isFalse,
      );
      expect(
        () => guard.validasiRole('mandor'),
        throwsA(isA<AksesDitolak>()),
      );

      expect(guard.boleh(null, IzinAksi.lihatPengiriman), isFalse);
      expect(
        () => guard.wajibBoleh(null, IzinAksi.lihatPengiriman),
        throwsA(isA<AksesDitolak>()),
      );

      final kedaluwarsa = _buatPenggunaUji(
        role: RolePengguna.operator,
        kedaluwarsaPada: waktuAcuan.subtract(const Duration(seconds: 1)),
      );
      expect(
        guard.boleh(
          kedaluwarsa,
          IzinAksi.kelolaRencanaPengiriman,
          sekarang: waktuAcuan,
        ),
        isFalse,
      );
      expect(
        () => guard.wajibBoleh(
          kedaluwarsa,
          IzinAksi.kelolaRencanaPengiriman,
          sekarang: waktuAcuan,
        ),
        throwsA(isA<AksesDitolak>()),
      );
    });
  });
}
