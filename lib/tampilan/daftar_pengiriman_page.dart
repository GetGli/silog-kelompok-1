import 'package:flutter/material.dart';

import '../data/data_contoh.dart';
import '../data/stok_repository.dart';
import '../layanan/auth_service.dart';
import '../layanan/authorization_guard.dart';
import '../layanan/warna_kapasitas.dart';
import '../model/armada.dart';
import '../model/pengiriman.dart';
import '../widget/kartu_pengiriman.dart';
import '../widget/ringkasan_pengiriman.dart';
import 'detail_pengiriman_page.dart';
import 'form_pengiriman_page.dart';
import 'login_page.dart';
import 'order_page.dart';
import 'peta_armada_page.dart';
import 'pindai_page.dart';
import 'stok_page.dart';

class DaftarPengirimanPage extends StatefulWidget {
  final bool modeGelap;
  final ValueChanged<bool> onModeGelapChanged;
  final AuthService? authService;

  const DaftarPengirimanPage({
    super.key,
    required this.modeGelap,
    required this.onModeGelapChanged,
    this.authService,
  });

  @override
  State<DaftarPengirimanPage> createState() => _DaftarPengirimanPageState();
}

class _DaftarPengirimanPageState extends State<DaftarPengirimanPage> {
  late List<Pengiriman> _daftar;
  String _filterStatus = 'Semua';

  @override
  void initState() {
    super.initState();
    _daftar = List<Pengiriman>.from(dataPengiriman);
  }

  List<Pengiriman> get _hasilSaring => _filterStatus == 'Semua'
      ? _daftar
      : _daftar.where((p) => p.status == _filterStatus).toList();

  Color _warnaKapasitas(double persen) =>
      IndikatorKapasitasHelper.warnaDariPersentase(persen);

  String _formatKg(double nilai) => IndikatorKapasitasHelper.formatKg(nilai);

  Future<void> _bukaFormulir() async {
    if (widget.authService != null) {
      final sesi = await widget.authService!.sesiAktif();
      try {
        const AuthorizationGuard().wajibBoleh(
          sesi,
          IzinAksi.kelolaRencanaPengiriman,
        );
      } on AksesDitolak catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.pesan)),
        );
        return;
      }
    }

    if (!mounted) return;
    final hasil = await Navigator.push<Pengiriman>(
      context,
      MaterialPageRoute(
        builder: (_) => FormPengirimanPage(
          daftarSaatIni: _daftar,
          authService: widget.authService,
        ),
      ),
    );

    if (!mounted) return;

    if (hasil != null) {
      setState(() => _daftar.insert(0, hasil));
      dataPengiriman.insert(0, hasil);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pengiriman ${hasil.resi} berhasil ditambahkan'),
        ),
      );
    }
  }

  Widget _daftarPengiriman(BuildContext context) {
    final daftar = _hasilSaring;

    if (daftar.isEmpty) {
      return const Center(child: Text('Tidak ada data pengiriman'));
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: daftar.length,
      itemBuilder: (context, index) {
        final item = daftar[index];

        return KartuPengiriman(
          pengiriman: item,
          onTap: () async {
            final dihapus = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => DetailPengirimanPage(
                  pengiriman: item,
                  authService: widget.authService,
                ),
              ),
            );

            if (!mounted || !context.mounted) return;

            if (dihapus == true) {
              setState(() {
                _daftar.removeWhere((p) => p.resi == item.resi);
              });

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Pengiriman ${item.resi} berhasil dihapus'),
                ),
              );
            } else {
              setState(() {});
            }
          },
        );
      },
    );
  }

  Widget _tabPengiriman(BuildContext context) {
    const opsi = ['Semua', 'Menunggu Pickup', 'Dalam Perjalanan', 'Diterima'];

    final totalNilaiBarang = _daftar.fold<double>(
      0,
      (total, item) => total + item.nilaiBarang,
    );

    return Column(
      children: [
        RingkasanPengiriman(
          jumlahPengiriman: _daftar.length,
          totalNilaiBarang: totalNilaiBarang,
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: opsi.map((o) {
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(o),
                  selected: _filterStatus == o,
                  onSelected: (_) {
                    setState(() => _filterStatus = o);
                  },
                ),
              );
            }).toList(),
          ),
        ),
        Text('Menampilkan ${_hasilSaring.length} dari ${_daftar.length} data'),
        Expanded(child: _daftarPengiriman(context)),
      ],
    );
  }

  Widget _kartuArmada(BuildContext context, Armada armada) {
    final teks = Theme.of(context).textTheme;
    final pengirimanAktif = _daftar
        .where(
          (p) =>
              p.armada?.idArmada == armada.idArmada && p.status != 'Diterima',
        )
        .toList();

    final Pengiriman? muatanTerbesar = pengirimanAktif.isEmpty
        ? null
        : pengirimanAktif.reduce(
            (a, b) => a.beratMuatanKg >= b.beratMuatanKg ? a : b,
          );
    final double persenTertinggi = muatanTerbesar?.persentaseKapasitas ?? 0;
    final Color warnaBar = _warnaKapasitas(persenTertinggi);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                  child: Icon(
                    Icons.local_shipping,
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(armada.namaKendaraan, style: teks.titleMedium),
                      Text(
                        '${armada.jenis} • ${armada.platNomor}',
                        style: teks.bodySmall,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (armada.tersedia ? Colors.green : Colors.grey)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    armada.tersedia ? 'Tersedia' : 'Tidak Tersedia',
                    style: teks.labelSmall?.copyWith(
                      color: armada.tersedia ? Colors.green : Colors.grey,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Kapasitas Maksimal: ${_formatKg(armada.kapasitasKg)} kg',
              style: teks.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              muatanTerbesar == null
                  ? 'Belum ada pengiriman aktif pada kendaraan ini.'
                  : 'Pengiriman aktif: ${pengirimanAktif.length} resi • '
                        'Muatan tertinggi: '
                        '${_formatKg(muatanTerbesar.beratMuatanKg)} / '
                        '${_formatKg(armada.kapasitasKg)} kg '
                        '(${persenTertinggi.toStringAsFixed(1)}%)',
              style: teks.bodySmall,
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (persenTertinggi / 100).clamp(0.0, 1.0),
                minHeight: 7,
                color: muatanTerbesar == null ? Colors.grey : warnaBar,
                backgroundColor: Colors.grey.shade300,
              ),
            ),
            if (pengirimanAktif.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: pengirimanAktif.map((p) {
                  return Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${p.resi} (${p.persentaseKapasitas.toStringAsFixed(1)}%)',
                      style: teks.labelSmall,
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tabArmada(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 88),
      itemCount: dataArmada.length,
      itemBuilder: (context, index) => _kartuArmada(context, dataArmada[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Daftar Pengiriman'),
          actions: [
            IconButton(
              tooltip: 'Pindai Kode Barang',
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: () async {
                final hasil = await Navigator.push<List<String>>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PindaiPage(authService: widget.authService),
                  ),
                );
                if (!context.mounted || hasil == null || hasil.isEmpty) return;

                final gudang = await StokRepository.instance
                    .tambahDariPemindaian(hasil);
                if (!context.mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '${hasil.length} barang terpindai ditambahkan (+1 unit) ke gudang $gudang',
                    ),
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'Posisi Armada',
              icon: const Icon(Icons.map),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PetaArmadaPage()),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.cloud_download),
              tooltip: 'Order Layanan Web',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const OrderPage()),
                );
              },
            ),
            IconButton(
              tooltip: widget.modeGelap
                  ? 'Aktifkan Mode Terang'
                  : 'Aktifkan Mode Gelap',
              icon: Icon(widget.modeGelap ? Icons.light_mode : Icons.dark_mode),
              onPressed: () {
                widget.onModeGelapChanged(!widget.modeGelap);
              },
            ),
            IconButton(
              tooltip: 'Manajemen Stok Gudang',
              icon: const Icon(Icons.warehouse),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const StokPage()),
                );
              },
            ),
            IconButton(
              tooltip: 'Akun & Autentikasi',
              icon: const Icon(Icons.person_outline),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => LoginPage(authService: widget.authService),
                  ),
                );
              },
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Pengiriman'),
              Tab(icon: Icon(Icons.local_shipping_outlined), text: 'Armada'),
            ],
          ),
        ),
        body: TabBarView(
          children: [_tabPengiriman(context), _tabArmada(context)],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _bukaFormulir,
          icon: const Icon(Icons.add),
          label: const Text('Pengiriman Baru'),
        ),
      ),
    );
  }
}
