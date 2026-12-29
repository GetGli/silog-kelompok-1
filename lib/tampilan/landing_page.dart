import 'dart:async';

import 'package:flutter/material.dart';

import '../layanan/auth_service.dart';
import '../model/pengguna.dart';
import 'beranda_peran_page.dart';
import 'login_page.dart';

/// Beranda awal (Landing Page) sebelum pengguna masuk ke `LoginPage`.
///
/// Jika sesi terenkripsi masih valid di perangkat, otomatis mengarahkan
/// pengguna ke [BerandaPeranPage] sesuai perannya.
class LandingPage extends StatefulWidget {
  final AuthService authService;
  final bool modeGelap;
  final ValueChanged<bool> onModeGelapChanged;

  const LandingPage({
    super.key,
    required this.authService,
    required this.modeGelap,
    required this.onModeGelapChanged,
  });

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  bool _memeriksaSesi = true;

  @override
  void initState() {
    super.initState();
    unawaited(_periksaSesiAwal());
  }

  Future<void> _periksaSesiAwal() async {
    final sesi = await widget.authService.sesiAktif();
    if (!mounted) return;
    if (sesi != null) {
      _bukaBerandaPeran(sesi);
      return;
    }
    setState(() => _memeriksaSesi = false);
  }

  void _bukaBerandaPeran(Pengguna pengguna) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => BerandaPeranPage(
          pengguna: pengguna,
          authService: widget.authService,
          modeGelap: widget.modeGelap,
          onModeGelapChanged: widget.onModeGelapChanged,
        ),
      ),
    );
  }

  void _bukaLogin() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LoginPage(
          authService: widget.authService,
          onLoginBerhasil: (pengguna) {
            if (!mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (_) => BerandaPeranPage(
                  pengguna: pengguna,
                  authService: widget.authService,
                  modeGelap: widget.modeGelap,
                  onModeGelapChanged: widget.onModeGelapChanged,
                ),
              ),
              (_) => false,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    final teks = Theme.of(context).textTheme;

    if (_memeriksaSesi) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('SiLog FEFO'),
        actions: [
          IconButton(
            tooltip: widget.modeGelap
                ? 'Aktifkan Mode Terang'
                : 'Aktifkan Mode Gelap',
            icon: Icon(widget.modeGelap ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => widget.onModeGelapChanged(!widget.modeGelap),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: skema.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      Icons.local_shipping_rounded,
                      size: 40,
                      color: skema.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'SiLog FEFO',
                  textAlign: TextAlign.center,
                  style: teks.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Sistem Distribusi Produk Perishable Berbasis FEFO, '
                  'Kapasitas Muatan Kendaraan & Offline-First',
                  textAlign: TextAlign.center,
                  style: teks.bodyMedium?.copyWith(
                    color: skema.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 24),
                _kartuFitur(
                  skema: skema,
                  ikon: Icons.speed_outlined,
                  judul: 'Operator • Batas Muatan Kendaraan',
                  deskripsi:
                      'Rencanakan pengiriman & pantau persentase isi muatan '
                      'agar kendaraan tidak overload (KF-01, KF-03).',
                ),
                const SizedBox(height: 10),
                _kartuFitur(
                  skema: skema,
                  ikon: Icons.qr_code_scanner,
                  judul: 'Petugas Gudang • Validasi FEFO',
                  deskripsi:
                      'Pindai barcode batch barang keluar dan tolak otomatis '
                      'bila ada batch kedaluwarsa lebih awal (KF-02).',
                ),
                const SizedBox(height: 10),
                _kartuFitur(
                  skema: skema,
                  ikon: Icons.verified_user_outlined,
                  judul: 'Pengemudi • Serah Terima Offline-First',
                  deskripsi:
                      'Catat foto bukti, GPS, dan checksum SHA-256 yang tetap '
                      'aman saat tanpa sinyal (KF-04, KF-05).',
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _bukaLogin,
                  icon: const Icon(Icons.login),
                  label: const Text('Masuk ke Aplikasi'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Kelompok 1 • Pemrograman IV (ULBI)',
                  textAlign: TextAlign.center,
                  style: teks.bodySmall?.copyWith(
                    color: skema.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _kartuFitur({
    required ColorScheme skema,
    required IconData ikon,
    required String judul,
    required String deskripsi,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: skema.secondaryContainer,
              foregroundColor: skema.onSecondaryContainer,
              child: Icon(ikon, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    judul,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    deskripsi,
                    style: TextStyle(
                      fontSize: 12,
                      color: skema.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
