import 'dart:async';

import 'package:flutter/material.dart';

import '../data/antrean_sinkronisasi_repository.dart';
import '../data/data_contoh.dart';
import '../data/produk_batch_repository.dart';
import '../layanan/auth_service.dart';
import '../layanan/warna_kapasitas.dart';
import '../model/pengguna.dart';
import '../model/pengiriman.dart';
import '../model/produk_batch.dart';
import '../widget/kartu_pengiriman.dart';
import 'daftar_pengiriman_page.dart';
import 'detail_pengiriman_page.dart';
import 'form_pengiriman_page.dart';
import 'landing_page.dart';
import 'peta_armada_page.dart';
import 'pindai_page.dart';
import 'stok_page.dart';

/// Beranda terpisah sesuai peran aktif (`Operator`, `Petugas Gudang`, `Pengemudi`).
///
/// Setiap peran hanya melihat menu dan ringkasan yang relevan dengan hak aksesnya.
class BerandaPeranPage extends StatefulWidget {
  final Pengguna pengguna;
  final AuthService authService;
  final bool modeGelap;
  final ValueChanged<bool> onModeGelapChanged;

  const BerandaPeranPage({
    super.key,
    required this.pengguna,
    required this.authService,
    required this.modeGelap,
    required this.onModeGelapChanged,
  });

  @override
  State<BerandaPeranPage> createState() => _BerandaPeranPageState();
}

class _BerandaPeranPageState extends State<BerandaPeranPage> {
  int _jumlahAntreanSync = 0;
  int _jumlahBatchDekatExp = 0;
  List<ProdukBatch> _daftarBatch = [];

  @override
  void initState() {
    super.initState();
    unawaited(_muatRingkasanLokal());
  }

  Future<void> _muatRingkasanLokal() async {
    int antrean = 0;
    List<ProdukBatch> batch = [];
    try {
      final listAntrean =
          await AntreanSinkronisasiRepository.instance.ambilAntreanMenunggu();
      antrean = listAntrean.length;
    } catch (_) {
      antrean = 0;
    }

    try {
      await ProdukBatchRepository.instance.isiDataContohJikaKosong();
      batch = await ProdukBatchRepository.instance.ambilSemuaBatch();
    } catch (_) {
      batch = [];
    }

    final dekatExp = batch.where((b) => b.isMendekatiKedaluwarsa()).length;

    if (!mounted) return;
    setState(() {
      _jumlahAntreanSync = antrean;
      _daftarBatch = batch;
      _jumlahBatchDekatExp = dekatExp;
    });
  }

  Future<void> _logout() async {
    await widget.authService.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => LandingPage(
          authService: widget.authService,
          modeGelap: widget.modeGelap,
          onModeGelapChanged: widget.onModeGelapChanged,
        ),
      ),
      (_) => false,
    );
  }

  double get _rataRataIsiMuatan {
    final denganArmada =
        dataPengiriman.where((p) => p.armada != null).toList();
    if (denganArmada.isEmpty) return 0;
    final total = denganArmada.fold<double>(
      0,
      (acc, p) => acc + p.persentaseKapasitas,
    );
    return total / denganArmada.length;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pengguna;

    return Scaffold(
      appBar: AppBar(
        title: Text('Beranda ${p.role.label}'),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang Ringkasan',
            icon: const Icon(Icons.refresh),
            onPressed: _muatRingkasanLokal,
          ),
          IconButton(
            tooltip: widget.modeGelap
                ? 'Aktifkan Mode Terang'
                : 'Aktifkan Mode Gelap',
            icon: Icon(widget.modeGelap ? Icons.light_mode : Icons.dark_mode),
            onPressed: () => widget.onModeGelapChanged(!widget.modeGelap),
          ),
          IconButton(
            tooltip: 'Keluar (Logout)',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _muatRingkasanLokal,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _kartuProfilAktif(context),
            const SizedBox(height: 12),
            _bannerAntreanOffline(context),
            const SizedBox(height: 16),
            switch (p.role) {
              RolePengguna.operator => _tampilanOperator(context),
              RolePengguna.petugasGudang => _tampilanPetugasGudang(context),
              RolePengguna.pengemudi => _tampilanPengemudi(context),
            },
          ],
        ),
      ),
    );
  }

  Widget _kartuProfilAktif(BuildContext context) {
    final skema = Theme.of(context).colorScheme;
    final p = widget.pengguna;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: skema.primaryContainer,
              foregroundColor: skema.onPrimaryContainer,
              child: const Icon(Icons.person),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.nama,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    p.email,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: skema.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Chip(
              label: Text(
                p.role.label,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bannerAntreanOffline(BuildContext context) {
    final adaAntrean = _jumlahAntreanSync > 0;
    final warna = adaAntrean ? Colors.orange.shade800 : Colors.green.shade700;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: warna.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            adaAntrean ? Icons.sync_problem : Icons.verified_outlined,
            size: 18,
            color: warna,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              adaAntrean
                  ? '$_jumlahAntreanSync transaksi tersimpan lokal menunggu sinkronisasi'
                  : 'Tidak ada antrean sinkronisasi lokal yang tertunda',
              style: TextStyle(
                color: warna,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kartuMetrik(
    BuildContext context, {
    required String label,
    required String nilai,
    required IconData ikon,
    Color? warna,
  }) {
    final skema = Theme.of(context).colorScheme;
    final warnaIkon = warna ?? skema.primary;

    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(ikon, color: warnaIkon, size: 22),
              const SizedBox(height: 8),
              Text(
                nilai,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold, color: warnaIkon),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: skema.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tampilanOperator(BuildContext context) {
    final avgPersen = _rataRataIsiMuatan;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _kartuMetrik(
              context,
              label: 'Total Pengiriman',
              nilai: '${dataPengiriman.length}',
              ikon: Icons.inventory_2_outlined,
            ),
            const SizedBox(width: 8),
            _kartuMetrik(
              context,
              label: 'Rata-rata Isi Muatan',
              nilai: '${avgPersen.toStringAsFixed(0)}%',
              ikon: Icons.speed_outlined,
              warna: IndikatorKapasitasHelper.warnaDariPersentase(avgPersen),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_jumlahBatchDekatExp > 0)
          Card(
            color: Colors.amber.withValues(alpha: 0.14),
            child: ListTile(
              leading: Icon(
                Icons.warning_amber_rounded,
                color: Colors.amber.shade900,
              ),
              title: const Text('Peringatan Kedaluwarsa (KF-06)'),
              subtitle: Text(
                '$_jumlahBatchDekatExp batch mendekati kedaluwarsa (< 14 hari).',
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          'Menu Operator',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () async {
            final hasil = await Navigator.push<Pengiriman>(
              context,
              MaterialPageRoute(
                builder: (_) => FormPengirimanPage(
                  daftarSaatIni: dataPengiriman,
                  authService: widget.authService,
                ),
              ),
            );
            if (!mounted || hasil == null) return;
            setState(() => dataPengiriman.insert(0, hasil));
          },
          icon: const Icon(Icons.add),
          label: const Text('Buat Rencana Pengiriman (KF-01)'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DaftarPengirimanPage(
                  modeGelap: widget.modeGelap,
                  onModeGelapChanged: widget.onModeGelapChanged,
                  authService: widget.authService,
                ),
              ),
            );
            if (mounted) {
              unawaited(_muatRingkasanLokal());
            }
          },
          icon: const Icon(Icons.list_alt),
          label: const Text('Daftar Pengiriman & Armada (KF-03)'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }

  Widget _tampilanPetugasGudang(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _kartuMetrik(
              context,
              label: 'Total Batch Gudang',
              nilai: '${_daftarBatch.length}',
              ikon: Icons.qr_code_2,
            ),
            const SizedBox(width: 8),
            _kartuMetrik(
              context,
              label: 'Exp < 14 Hari',
              nilai: '$_jumlahBatchDekatExp',
              ikon: Icons.event_busy_outlined,
              warna: _jumlahBatchDekatExp > 0
                  ? Colors.orange.shade800
                  : Colors.green,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Menu Petugas Gudang',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () async {
            final manifestAktif =
                dataPengiriman.isNotEmpty ? dataPengiriman.first.resi : 'DO-001';
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PindaiPage(
                  idPengiriman: manifestAktif,
                  authService: widget.authService,
                  penggunaAktif: widget.pengguna,
                ),
              ),
            );
            if (mounted) {
              unawaited(_muatRingkasanLokal());
            }
          },
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Mulai Scan Barcode FEFO (KF-02)'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StokPage()),
            );
          },
          icon: const Icon(Icons.warehouse_outlined),
          label: const Text('Manajemen Stok Gudang'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Prioritas Batch Keluar (Urut FEFO)',
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        ..._daftarBatch.map(
          (b) => Card(
            child: ListTile(
              leading: Icon(
                b.isMendekatiKedaluwarsa()
                    ? Icons.warning_amber_rounded
                    : Icons.inventory_2_outlined,
                color: b.isMendekatiKedaluwarsa()
                    ? Colors.orange.shade800
                    : Colors.green,
              ),
              title: Text('${b.idBatch} • ${b.namaProduk}'),
              subtitle: Text(
                'Barcode: ${b.kodeBarcode} • '
                'Exp: ${b.tanggalKedaluwarsa.day}/'
                '${b.tanggalKedaluwarsa.month}/'
                '${b.tanggalKedaluwarsa.year}',
              ),
              trailing: Text(
                '${b.jumlahStok} unit',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tampilanPengemudi(BuildContext context) {
    final pengirimanAktif =
        dataPengiriman.where((p) => p.status != 'Draft').toList();
    final selesai =
        pengirimanAktif.where((p) => p.status == 'Diterima').length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _kartuMetrik(
              context,
              label: 'Tugas Pengiriman',
              nilai: '${pengirimanAktif.length}',
              ikon: Icons.local_shipping_outlined,
            ),
            const SizedBox(width: 8),
            _kartuMetrik(
              context,
              label: 'Sudah Diterima',
              nilai: '$selesai',
              ikon: Icons.check_circle_outline,
              warna: Colors.green,
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PetaArmadaPage()),
            );
          },
          icon: const Icon(Icons.map_outlined),
          label: const Text('Buka Peta Armada & Rute'),
        ),
        const SizedBox(height: 16),
        Text(
          'Daftar Pengiriman Anda',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        ...pengirimanAktif.map(
          (item) => KartuPengiriman(
            pengiriman: item,
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => DetailPengirimanPage(
                    pengiriman: item,
                    authService: widget.authService,
                  ),
                ),
              );
              if (mounted) {
                unawaited(_muatRingkasanLokal());
                setState(() {});
              }
            },
          ),
        ),
      ],
    );
  }
}
