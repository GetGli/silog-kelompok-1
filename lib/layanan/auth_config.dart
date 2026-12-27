/// Konfigurasi endpoint REST API autentikasi SiLog FEFO.
///
/// Secara bawaan [baseUrl] kosong (tidak mengarang backend) dan dapat
/// disuntikkan saat build melalui `--dart-define=SILOG_API_BASE_URL=https://...`
/// atau diberikan secara eksplisit melalui konstruktor saat integrasi/pengujian.
class AuthConfig {
  final String baseUrl;
  final String loginPath;
  final String logoutPath;
  final String profilPath;

  /// Hanya diisi apabila backend menyediakan endpoint refresh token.
  final String? refreshPath;

  final Duration batasWaktu;
  final bool izinkanHttpNonLokal;

  const AuthConfig({
    this.baseUrl = const String.fromEnvironment('SILOG_API_BASE_URL'),
    this.loginPath = '/auth/login',
    this.logoutPath = '/auth/logout',
    this.profilPath = '/auth/me',
    this.refreshPath,
    this.batasWaktu = const Duration(seconds: 12),
    this.izinkanHttpNonLokal = false,
  });

  bool get sudahDikonfigurasi => baseUrl.trim().isNotEmpty;

  bool get dukungRefreshToken =>
      refreshPath != null && refreshPath!.trim().isNotEmpty;

  Uri buatUri(String path) {
    final bersihBase = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final bersihPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.tryParse('$bersihBase$bersihPath');

    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      throw const FormatException('Alamat API autentikasi tidak valid.');
    }

    if (uri.scheme == 'http') {
      final host = uri.host.toLowerCase();
      final lokal = host == 'localhost' || host == '127.0.0.1' || host == '10.0.2.2';
      if (!lokal && !izinkanHttpNonLokal) {
        throw const FormatException(
          'Koneksi autentikasi wajib menggunakan HTTPS untuk keamanan token.',
        );
      }
    } else if (uri.scheme != 'https') {
      throw const FormatException(
        'Skema URL autentikasi harus https://.',
      );
    }

    return uri;
  }
}
