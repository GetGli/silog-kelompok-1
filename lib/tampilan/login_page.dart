import 'package:flutter/material.dart';

import '../layanan/auth_service.dart';
import '../model/pengguna.dart';

class LoginPage extends StatefulWidget {
  final AuthService? authService;
  final ValueChanged<Pengguna>? onLoginBerhasil;

  const LoginPage({
    super.key,
    this.authService,
    this.onLoginBerhasil,
  });

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailC = TextEditingController();
  final _passwordC = TextEditingController();

  late final AuthService _authService;
  late final bool _pemilikService;

  Pengguna? _sesiAktif;
  bool _memuatAwal = true;
  bool _memuatAksi = false;
  bool _sembunyikanPassword = true;
  String? _pesanError;

  @override
  void initState() {
    super.initState();
    _pemilikService = widget.authService == null;
    _authService = widget.authService ?? AuthService();
    _muatSesi();
  }

  @override
  void dispose() {
    _emailC.dispose();
    _passwordC.dispose();
    if (_pemilikService) {
      _authService.tutup();
    }
    super.dispose();
  }

  Future<void> _muatSesi() async {
    final sesi = await _authService.sesiAktif();
    if (!mounted) return;
    setState(() {
      _sesiAktif = sesi;
      _memuatAwal = false;
    });
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _memuatAksi = true;
      _pesanError = null;
    });

    try {
      final pengguna = await _authService.login(
        email: _emailC.text,
        password: _passwordC.text,
      );
      if (!mounted) return;
      setState(() {
        _sesiAktif = pengguna;
        _passwordC.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Berhasil masuk sebagai ${pengguna.role.label}.'),
        ),
      );
      if (widget.onLoginBerhasil != null) {
        widget.onLoginBerhasil!(pengguna);
      }
    } on GagalAutentikasi catch (e) {
      if (!mounted) return;
      setState(() => _pesanError = e.pesan);
    } finally {
      if (mounted) {
        setState(() => _memuatAksi = false);
      }
    }
  }

  Future<void> _logout() async {
    setState(() {
      _memuatAksi = true;
      _pesanError = null;
    });

    await _authService.logout();
    if (!mounted) return;
    setState(() {
      _sesiAktif = null;
      _memuatAksi = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sesi telah dihapus.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Akun & Autentikasi')),
      body: _memuatAwal
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: _sesiAktif != null
                      ? _tampilanSesiAktif(_sesiAktif!)
                      : _tampilanFormLogin(),
                ),
              ),
            ),
    );
  }

  Widget _tampilanSesiAktif(Pengguna pengguna) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.verified_user, size: 48, color: Colors.green),
            const SizedBox(height: 12),
            Text(
              pengguna.nama,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              pengguna.email,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            Center(
              child: Chip(
                avatar: const Icon(Icons.badge_outlined, size: 18),
                label: Text(pengguna.role.label),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Token sesi disimpan terenkripsi menggunakan AES-256-GCM '
              'melalui penyimpanan aman perangkat.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _memuatAksi ? null : _logout,
              icon: _memuatAksi
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout),
              label: const Text('Keluar (Logout)'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tampilanFormLogin() {
    final skema = Theme.of(context).colorScheme;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'SiLog FEFO',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Masuk menggunakan akun REST API terdaftar',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          if (!_authService.backendTerkonfigurasi)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: skema.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Endpoint backend autentikasi belum dikonfigurasi. '
                      'Sertakan --dart-define=SILOG_API_BASE_URL=https://... '
                      'saat server siap diintegrasikan.',
                    ),
                  ),
                ],
              ),
            ),
          if (_pesanError != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: skema.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _pesanError!,
                style: TextStyle(color: skema.onErrorContainer),
              ),
            ),
          TextFormField(
            controller: _emailC,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.email_outlined),
              border: OutlineInputBorder(),
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Email wajib diisi';
              if (!v.contains('@') || !v.contains('.')) {
                return 'Format email tidak valid';
              }
              return null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _passwordC,
            obscureText: _sembunyikanPassword,
            decoration: InputDecoration(
              labelText: 'Kata Sandi',
              prefixIcon: const Icon(Icons.lock_outline),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _sembunyikanPassword
                    ? 'Tampilkan kata sandi'
                    : 'Sembunyikan kata sandi',
                icon: Icon(
                  _sembunyikanPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () {
                  setState(() => _sembunyikanPassword = !_sembunyikanPassword);
                },
              ),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Kata sandi wajib diisi';
              return null;
            },
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _memuatAksi ? null : _login,
            icon: _memuatAksi
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.login),
            label: Text(_memuatAksi ? 'Memverifikasi...' : 'Masuk'),
          ),
          const SizedBox(height: 16),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.security, size: 16),
              SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Penyimpanan token terenkripsi (AES-256-GCM)',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
