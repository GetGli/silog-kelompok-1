import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../data/bukti_repository.dart';
import '../data/koordinat_tujuan.dart';
import '../layanan/auth_service.dart';
import '../layanan/authorization_guard.dart';
import '../layanan/bukti_hash.dart';
import '../layanan/warna_kapasitas.dart';
import '../model/bukti_serah_terima.dart';
import '../model/pengiriman.dart';
import 'form_serah_terima_page.dart';
import 'peta_armada_page.dart';
import 'pindai_page.dart';

/// Layar Detail Pengiriman, Muatan & Peta Titik Tujuan (T-08).
/// Terhubung dengan Form Serah Terima Offline-First & Bukti SHA-256 (T-09)
/// serta tombol Scan Barcode FEFO (T-10).
class DetailPengirimanPage extends StatefulWidget {
  final Pengiriman pengiriman;
  final BuktiRepository? repository;
  final AuthService? authService;

  const DetailPengirimanPage({
    super.key,
    required this.pengiriman,
    this.repository,
    this.authService,
  });

  @override
  State<DetailPengirimanPage> createState() => _DetailPengirimanPageState();
}

class _DetailPengirimanPageState extends State<DetailPengirimanPage> {
  late final BuktiRepository _repository;

  BuktiSerahTerima? _buktiLokal;
  bool _memuatBukti = true;
  bool _petaGagalMuat = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? BuktiRepository.instance;
    unawaited(_muatBuktiLokal());
  }

  Future<void> _muatBuktiLokal() async {
    try {
      final tersimpan = await _repository.ambilBerdasarkanResi(
        widget.pengiriman.resi,
      );
      if (!mounted) return;

      setState(() {
        _buktiLokal = tersimpan;
        if (tersimpan != null) {
          widget.pengiriman.terapkanBukti(tersimpan);
        }
        _memuatBukti = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _memuatBukti = false);
    }
  }

  String _formatTanggal(DateTime tgl) {
    final hari = tgl.day.toString().padLeft(2, '0');
    final bulan = tgl.month.toString().padLeft(2, '0');
    return '$hari/$bulan/${tgl.year}';
  }

  String _formatWaktu(DateTime waktu) {
    final jam = waktu.hour.toString().padLeft(2, '0');
    final mnt = waktu.minute.toString().padLeft(2, '0');
    return '${_formatTanggal(waktu)} $jam:$mnt';
  }

  String _formatRupiah(double nominal) {
    final bulat = nominal.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < bulat.length; i++) {
      final dariBelakang = bulat.length - i;
      buffer.write(bulat[i]);
      if (dariBelakang > 1 && dariBelakang % 3 == 1) {
        buffer.write('.');
      }
    }
    return 'Rp$buffer';
  }

  Color _warnaStatus(String status, ColorScheme skema) {
    switch (status) {
      case 'Diterima':
        return Colors.green;
      case 'Dalam Perjalanan':
        return Colors.orange.shade800;
      case 'Tiba di Kota Tujuan':
        return Colors.blue.shade700;
      default:
        return skema.outline;
    }
  }

  Widget _baris(String label, String nilai, {bool tebal = false}) {
    final skema = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 126,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: skema.onSurfaceVariant),
            ),
          ),
          const Text(': '),
          Expanded(
            child: Text(
              nilai,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: tebal ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _bukaFormSerahTerima() async {
    if (widget.authService != null) {
      final sesi = await widget.authService!.sesiAktif();
      try {
        const AuthorizationGuard().wajibBoleh(sesi, IzinAksi.serahTerima);
      } on AksesDitolak catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.pesan)),
        );
        return;
      }
    }

    if (!mounted) return;
    final hasil = await Navigator.push<BuktiSerahTerima>(
      context,
      MaterialPageRoute(
        builder: (_) => FormSerahTerimaPage(
          pengiriman: widget.pengiriman,
          buktiSebelumnya: _buktiLokal,
          repository: _repository,
          authService: widget.authService,
        ),
      ),
    );

    if (!mounted || hasil == null) return;
    setState(() {
      _buktiLokal = hasil;
      widget.pengiriman.terapkanBukti(hasil);
    });
  }

  Future<void> _bukaPindaiFefo() async {
    if (widget.authService != null) {
      final sesi = await widget.authService!.sesiAktif();
      try {
        const AuthorizationGuard().wajibBoleh(sesi, IzinAksi.validasiFefo);
      } on AksesDitolak catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.pesan)),
        );
        return;
      }
    }

    if (!mounted) return;
    await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(
        builder: (_) => PindaiPage(
          idPengiriman: widget.pengiriman.resi,
          authService: widget.authService,
        ),
      ),
    );
  }

  void _bukaPetaLayarPenuh(LatLng titikAsal, LatLng? titikTujuan) {
    final p = widget.pengiriman;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PetaArmadaPage(
          titikAsal: titikAsal,
          labelAsal: p.asal.kota,
          fokusTitik: p.punyaKoordinatDiterima
              ? LatLng(p.latitudeDiterima!, p.longitudeDiterima!)
              : titikTujuan,
          labelFokus: p.punyaKoordinatDiterima
              ? '${p.resi} (Diterima)'
              : 'Tujuan: ${p.kotaTujuan}',
        ),
      ),
    );
  }

  Future<void> _salinHash(String hash) async {
    await Clipboard.setData(ClipboardData(text: hash));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Checksum SHA-256 disalin ke clipboard.')),
    );
  }

  Future<void> _konfirmasiHapus() async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Pengiriman?'),
          content: Text(
            'Apakah Anda yakin ingin menghapus pengiriman '
            '${widget.pengiriman.resi}? Bukti serah terima lokal terkait juga akan dihapus.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );

    if (konfirmasi == true && mounted) {
      await _repository.hapusBerdasarkanResi(widget.pengiriman.resi);
      if (!mounted) return;
      Navigator.pop(context, true);
    }
  }

  Widget _kartuPetaTujuan(
    ColorScheme skema,
    LatLng titikAsal,
    LatLng? titikTujuan,
  ) {
    final p = widget.pengiriman;
    final titikTerima = p.punyaKoordinatDiterima
        ? LatLng(p.latitudeDiterima!, p.longitudeDiterima!)
        : null;
    final jarakKm = titikTujuan != null
        ? KoordinatTujuan.jarakKm(titikAsal, titikTujuan)
        : null;

    final pusatPeta = titikTujuan != null
        ? LatLng(
            (titikAsal.latitude + titikTujuan.latitude) / 2,
            (titikAsal.longitude + titikTujuan.longitude) / 2,
          )
        : (titikTerima ?? titikAsal);

    final zoomAwal = jarakKm == null
        ? 11.0
        : (jarakKm > 1500
              ? 3.8
              : (jarakKm > 700
                    ? 4.8
                    : (jarakKm > 250 ? 5.8 : (jarakKm > 50 ? 7.5 : 11.0))));

    final teksKoordinat = titikTerima != null
        ? 'Terima: ${KoordinatTujuan.formatKoordinat(titikTerima)}'
        : (titikTujuan != null
              ? 'Tujuan: ${KoordinatTujuan.formatKoordinat(titikTujuan)}'
              : 'Koordinat tujuan belum tersedia');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_petaGagalMuat)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              color: Colors.amber.withValues(alpha: 0.16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.wifi_off, size: 20, color: Colors.amber.shade900),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Peta Offline Tidak Tersedia',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: Colors.amber.shade900,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Koordinat tetap tersimpan lokal. $teksKoordinat',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _petaGagalMuat = false),
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 210,
              width: double.infinity,
              child: Stack(
                children: [
                  FlutterMap(
                    options: MapOptions(
                      initialCenter: pusatPeta,
                      initialZoom: zoomAwal,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'id.ac.ulbi.silog',
                        errorTileCallback: (tile, error, stackTrace) {
                          if (!_petaGagalMuat && mounted) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted && !_petaGagalMuat) {
                                setState(() => _petaGagalMuat = true);
                              }
                            });
                          }
                        },
                      ),
                      if (titikTujuan != null)
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: [titikAsal, titikTujuan],
                              strokeWidth: 3.5,
                              color: skema.primary,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: titikAsal,
                            width: 96,
                            height: 54,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _labelPin(p.asal.kota, Colors.brown.shade800),
                                const Icon(
                                  Icons.warehouse,
                                  size: 28,
                                  color: Colors.brown,
                                ),
                              ],
                            ),
                          ),
                          if (titikTujuan != null)
                            Marker(
                              point: titikTujuan,
                              width: 110,
                              height: 54,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _labelPin(p.kotaTujuan, Colors.blue.shade800),
                                  Icon(
                                    Icons.flag,
                                    size: 28,
                                    color: Colors.blue.shade700,
                                  ),
                                ],
                              ),
                            ),
                          if (titikTerima != null)
                            Marker(
                              point: titikTerima,
                              width: 110,
                              height: 54,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _labelPin('Diterima', Colors.green.shade800),
                                  const Icon(
                                    Icons.location_on,
                                    size: 30,
                                    color: Colors.green,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (jarakKm != null)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: skema.surface.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: skema.outlineVariant),
                        ),
                        child: Text(
                          'Estimasi: ${jarakKm.toStringAsFixed(0)} km',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p.asal.kota} → ${p.kotaTujuan}',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        teksKoordinat,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: skema.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _bukaPetaLayarPenuh(titikAsal, titikTujuan),
                  icon: const Icon(Icons.open_in_full, size: 16),
                  label: const Text('Layar Penuh'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _labelPin(String teks, Color warna) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: warna,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        teks,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _kartuInformasiPengiriman(ColorScheme skema, LatLng? titikTujuan) {
    final p = widget.pengiriman;
    final warnaStatus = _warnaStatus(p.status, skema);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Informasi Pengiriman',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: warnaStatus.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    p.status,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: warnaStatus,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _baris('Nomor Resi', p.resi, tebal: true),
            _baris('Gudang Asal', '${p.asal.nama} (${p.asal.kota})'),
            _baris('Kota Tujuan', p.kotaTujuan),
            if (titikTujuan != null)
              _baris(
                'Koordinat Tujuan',
                KoordinatTujuan.formatKoordinat(titikTujuan),
              ),
            _baris('Tanggal Kirim', _formatTanggal(p.tanggalKirim)),
            _baris('Pelanggan', p.pelanggan.nama, tebal: true),
            _baris('No. Telepon', p.pelanggan.nomorTelepon),
            _baris('Alamat Tujuan', p.pelanggan.alamat),
          ],
        ),
      ),
    );
  }

  Widget _kartuRincianBarang(ColorScheme skema) {
    final p = widget.pengiriman;
    final beratTotal = p.barang.beratKg * p.jumlah;
    final armada = p.armada;
    final persen = p.persentaseKapasitas;
    final warnaKapasitas = IndikatorKapasitasHelper.warnaDariPersentase(persen);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.inventory_2_outlined,
                  size: 20,
                  color: skema.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Rincian Barang & Muatan',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const Divider(height: 20),
            _baris('Kode Barang', p.barang.kode),
            _baris('Nama Barang', p.barang.nama, tebal: true),
            _baris('Jumlah Muatan', '${p.jumlah} ${p.barang.satuan}'),
            if (p.barang.beratKg > 0)
              _baris(
                'Berat Total',
                '${beratTotal.toStringAsFixed(1)} kg '
                    '(${p.barang.beratKg.toStringAsFixed(1)} kg/${p.barang.satuan})',
              ),
            _baris('Harga Satuan', _formatRupiah(p.barang.hargaSatuan)),
            _baris('Nilai Total', _formatRupiah(p.nilaiBarang), tebal: true),
            if (armada != null) ...[
              const Divider(height: 20),
              _baris(
                'Kendaraan',
                '${armada.namaKendaraan} (${armada.platNomor})',
                tebal: true,
              ),
              _baris(
                'Persentase Isi Muatan',
                '${IndikatorKapasitasHelper.formatKg(p.beratMuatanKg)} / '
                    '${IndikatorKapasitasHelper.formatKg(armada.kapasitasKg)} kg '
                    '(${persen.toStringAsFixed(1)}%)',
                tebal: true,
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (persen / 100).clamp(0.0, 1.0),
                  minHeight: 7,
                  color: warnaKapasitas,
                  backgroundColor: Colors.grey.shade300,
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _bukaPindaiFefo,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Scan Barcode FEFO'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kartuBuktiSerahTerima(ColorScheme skema) {
    if (_memuatBukti) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final bukti = _buktiLokal;
    final p = widget.pengiriman;
    final punyaDataBukti = bukti != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.verified_outlined, size: 20, color: skema.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Bukti Serah Terima (Offline-First)',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            if (punyaDataBukti) ...[
              _badgeSinkronisasi(bukti),
              const SizedBox(height: 12),
              _baris('Nama Penerima', bukti.namaPenerima, tebal: true),
              _baris('Kondisi Barang', bukti.kondisiBarang),
              if (bukti.catatan != null && bukti.catatan!.isNotEmpty)
                _baris('Catatan', bukti.catatan!),
              _baris(
                'Koordinat GPS',
                '${bukti.latitude.toStringAsFixed(6)}, '
                    '${bukti.longitude.toStringAsFixed(6)}',
              ),
              if (bukti.ketelitian != null)
                _baris(
                  'Ketelitian GPS',
                  '${bukti.ketelitian!.toStringAsFixed(0)} meter',
                ),
              _baris('Waktu Terima', _formatWaktu(bukti.waktuTerima)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 280),
                  color: skema.surfaceContainerHighest,
                  child: Image.memory(bukti.fotoBytes, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 10),
              _panelChecksumSha256(bukti, skema),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _bukaFormSerahTerima,
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Perbarui Bukti Serah Terima'),
                ),
              ),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: skema.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: skema.outlineVariant),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.assignment_outlined,
                      size: 36,
                      color: skema.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      p.status == 'Diterima'
                          ? 'Pengiriman berstatus Diterima, namun bukti foto & SHA-256 lokal belum tercatat.'
                          : 'Belum ada bukti serah terima yang disimpan secara lokal.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: skema.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _bukaFormSerahTerima,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Konfirmasi Serah Terima Barang'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _badgeSinkronisasi(BuktiSerahTerima bukti) {
    final tersinkron = bukti.sudahTersinkron;
    final warna = tersinkron ? Colors.green : Colors.amber.shade900;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: warna.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(
            tersinkron ? Icons.cloud_done : Icons.offline_pin,
            size: 18,
            color: warna,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              bukti.labelStatusSinkron,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: warna, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _panelChecksumSha256(BuktiSerahTerima bukti, ColorScheme skema) {
    final valid = BuktiHash.verifikasiSha256(bukti.fotoBytes, bukti.sha256Foto);
    final warna = valid ? Colors.green : skema.error;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: warna.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                valid ? Icons.verified_user : Icons.error_outline,
                size: 16,
                color: warna,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  valid
                      ? 'Integritas SHA-256 Terverifikasi '
                            '(${BuktiHash.formatUkuran(bukti.ukuranFotoBytes)})'
                      : 'Peringatan: Checksum SHA-256 tidak cocok!',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: warna, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                tooltip: 'Salin SHA-256',
                visualDensity: VisualDensity.compact,
                onPressed: () => _salinHash(bukti.sha256Foto),
                icon: const Icon(Icons.copy, size: 18),
              ),
            ],
          ),
          Text(
            bukti.namaFileFoto,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: skema.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          SelectableText(
            bukti.sha256Foto,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontFamily: 'monospace', fontSize: 11),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pengiriman;
    final skema = Theme.of(context).colorScheme;
    final titikAsal = KoordinatTujuan.titikGudang(p.asal);
    final titikTujuan = KoordinatTujuan.titikTujuan(p);

    return Scaffold(
      appBar: AppBar(title: Text('Detail ${p.resi}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _kartuPetaTujuan(skema, titikAsal, titikTujuan),
          const SizedBox(height: 12),
          _kartuInformasiPengiriman(skema, titikTujuan),
          const SizedBox(height: 12),
          _kartuRincianBarang(skema),
          const SizedBox(height: 12),
          _kartuBuktiSerahTerima(skema),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _konfirmasiHapus,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Hapus Pengiriman'),
              style: OutlinedButton.styleFrom(foregroundColor: skema.error),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Kembali ke Daftar'),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
