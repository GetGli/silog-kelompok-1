import 'dart:convert';
import 'dart:io';

/// Mock HTTP REST API lokal untuk simulasi autentikasi 3 peran SiLog FEFO
/// tanpa mengubah kode keamanan Flutter (`SILOG_API_BASE_URL`).
///
/// Jalankan dengan:
/// ```powershell
/// dart run tool/mock_server.dart
/// ```
///
/// Akun demo (kata sandi semua akun: `silog123`):
/// - Operator       : operator@silog.id
/// - Petugas Gudang : gudang@silog.id
/// - Pengemudi      : pengemudi@silog.id
Future<void> main(List<String> args) async {
  final port = args.isNotEmpty ? int.tryParse(args.first) ?? 8080 : 8080;

  final akunDemo = <String, Map<String, String>>{
    'operator@silog.id': {
      'id': 'SPV-01',
      'nama': 'Raka Pratama',
      'email': 'operator@silog.id',
      'role': 'operator',
      'password': 'silog123',
    },
    'gudang@silog.id': {
      'id': 'GDG-04',
      'nama': 'Dimas Saputra',
      'email': 'gudang@silog.id',
      'role': 'petugas_gudang',
      'password': 'silog123',
    },
    'pengemudi@silog.id': {
      'id': 'DRV-09',
      'nama': 'Budi Santoso',
      'email': 'pengemudi@silog.id',
      'role': 'pengemudi',
      'password': 'silog123',
    },
  };

  final sesiAktif = <String, Map<String, String>>{};

  String buatTokenJwtPalsu(Map<String, String> user) {
    final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
    final expDetik =
        DateTime.now().toUtc().add(const Duration(hours: 24)).millisecondsSinceEpoch ~/
            1000;
    final payload = base64Url.encode(
      utf8.encode(
        jsonEncode({
          'sub': user['id'],
          'email': user['email'],
          'role': user['role'],
          'exp': expDetik,
        }),
      ),
    );
    return '$header.$payload.mock_signature_${user['id']}';
  }

  void tambahCors(HttpResponse res) {
    res.headers
      ..set('Access-Control-Allow-Origin', '*')
      ..set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
      ..set(
        'Access-Control-Allow-Headers',
        'Content-Type, Accept, Authorization',
      );
  }

  Future<void> kirimJson(
    HttpResponse res,
    int statusCode,
    Map<String, dynamic> body,
  ) async {
    tambahCors(res);
    res.statusCode = statusCode;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('SiLog Mock Auth Server berjalan di http://127.0.0.1:$port');
  stdout.writeln('Akun demo (password: silog123):');
  for (final email in akunDemo.keys) {
    stdout.writeln('  - $email (${akunDemo[email]!['role']})');
  }

  await for (final req in server) {
    tambahCors(req.response);

    if (req.method == 'OPTIONS') {
      req.response.statusCode = HttpStatus.noContent;
      await req.response.close();
      continue;
    }

    final path = req.uri.path;

    if (req.method == 'GET' && path == '/health') {
      await kirimJson(req.response, HttpStatus.ok, {
        'status': 'ok',
        'service': 'silog-mock-auth',
      });
      continue;
    }

    if (req.method == 'POST' && path == '/auth/login') {
      try {
        final rawBody = await utf8.decoder.bind(req).join();
        final decoded = jsonDecode(rawBody);
        if (decoded is! Map<String, dynamic>) {
          await kirimJson(req.response, HttpStatus.badRequest, {
            'pesan': 'Body harus berupa objek JSON.',
          });
          continue;
        }

        final email = (decoded['email'] ?? '').toString().trim().toLowerCase();
        final password = (decoded['password'] ?? '').toString();
        final akun = akunDemo[email];

        if (akun == null || akun['password'] != password) {
          await kirimJson(req.response, HttpStatus.unauthorized, {
            'pesan': 'Email atau kata sandi tidak sesuai.',
          });
          continue;
        }

        final token = buatTokenJwtPalsu(akun);
        sesiAktif[token] = akun;
        stdout.writeln('[LOGIN] ${akun['email']} (${akun['role']})');

        await kirimJson(req.response, HttpStatus.ok, {
          'status': 'sukses',
          'data': {
            'user': {
              'id': akun['id'],
              'nama': akun['nama'],
              'email': akun['email'],
              'role': akun['role'],
            },
            'accessToken': token,
            'expiresIn': 86400,
          },
        });
      } catch (e) {
        await kirimJson(req.response, HttpStatus.badRequest, {
          'pesan': 'Gagal membaca JSON login: $e',
        });
      }
      continue;
    }

    if (req.method == 'GET' && path == '/auth/me') {
      final authHeader = req.headers.value(HttpHeaders.authorizationHeader);
      final token = authHeader != null && authHeader.startsWith('Bearer ')
          ? authHeader.substring(7).trim()
          : '';
      final akun = sesiAktif[token];
      if (akun == null) {
        await kirimJson(req.response, HttpStatus.unauthorized, {
          'pesan': 'Token tidak valid atau sesi sudah berakhir.',
        });
        continue;
      }

      await kirimJson(req.response, HttpStatus.ok, {
        'status': 'sukses',
        'data': {
          'user': {
            'id': akun['id'],
            'nama': akun['nama'],
            'email': akun['email'],
            'role': akun['role'],
          },
          'accessToken': token,
          'expiresIn': 86400,
        },
      });
      continue;
    }

    if (req.method == 'POST' && path == '/auth/logout') {
      final authHeader = req.headers.value(HttpHeaders.authorizationHeader);
      if (authHeader != null && authHeader.startsWith('Bearer ')) {
        final token = authHeader.substring(7).trim();
        sesiAktif.remove(token);
      }
      await kirimJson(req.response, HttpStatus.ok, {
        'status': 'sukses',
        'pesan': 'Logout berhasil.',
      });
      continue;
    }

    await kirimJson(req.response, HttpStatus.notFound, {
      'pesan': 'Endpoint tidak ditemukan: ${req.method} $path',
    });
  }
}
