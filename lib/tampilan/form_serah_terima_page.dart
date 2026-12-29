import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../data/antrean_sinkronisasi_repository.dart';
import '../data/bukti_repository.dart';
import '../data/layanan_lokasi.dart';
import '../layanan/auth_service.dart';
import '../layanan/authorization_guard.dart';
import '../layanan/bukti_hash.dart';
import '../model/antrean_sinkronisasi.dart';
import '../model/bukti_serah_terima.dart';
import '../model/pengiriman.dart';
import 'kamera_bukti_page.dart';

/// Layar Form Serah Terima & Bukti Foto Offline-First (T-09 / KF-04 / KF-05).
/// Mencakup pengambilan foto, input nama penerima, GPS, checksum SHA-256,
/// penyimpanan lokal ke Sembast, serta pendaftaran ke antrean sinkronisasi.
class FormSerahTerimaPage extends StatefulWidget {
  final Pengiriman pengiriman;
  final BuktiSerahTerima? buktiSebelumnya;
  final BuktiRepository? repository;
  final RepositoriAntreanSinkronisasi? antreanRepository;
  final LayananLokasi? layananLokasi;
  final AuthService? authService;

  const FormSerahTerimaPage({
    super.key,
    required this.pengiriman,
    this.buktiSebelumnya,
    this.repository,
    this.antreanRepository,
    this.layananLokasi,
    this.authService,
  });

  @override
  State<FormSerahTerimaPage> createState() => _FormSerahTerimaPageState();
}

class _FormSerahTerimaPageState extends State<FormSerahTerimaPage> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();

  late final TextEditingController _namaPenerimaC;
  late final TextEditingController _catatanC;
  late final BuktiRepository _repository;
  late final RepositoriAntreanSinkronisasi _antreanRepository;
  late final LayananLokasi _layananLokasi;

  String _kondisiBarang = BuktiSerahTerima.daftarKondisi.first;
  Uint8List? _fotoBytes;
  String? _namaFileFoto;
  String? _sha256Foto;

  double? _latitude;
  double? _longitude;
  double? _ketelitian;
  DateTime? _waktuGps;

  bool _sedangAmbilGps = false;
  bool _sedangSimpan = false;
  String? _pesanErrorGps;
  String? _pesanErrorFoto;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? BuktiRepository.instance;
    _antreanRepository =
        widget.antreanRepository ?? AntreanSinkronisasiRepository.instance;
    _layananLokasi = widget.layananLokasi ?? LayananLokasi();

    final lama = widget.buktiSebelumnya;
    _namaPenerimaC = TextEditingController(
      text: lama?.namaPenerima ?? widget.pengiriman.namaPenerima ?? '',
    );
    _catatanC = TextEditingController(
      text: lama?.catatan ?? widget.pengiriman.catatanDiterima ?? '',
    );

    if (lama != null) {
      _kondisiBarang = lama.kondisiBarang;
      _fotoBytes = lama.fotoBytes;
      _namaFileFoto = lama.namaFileFoto;
      _sha256Foto = lama.sha256Foto;
      _latitude = lama.latitude;
      _longitude = lama.longitude;
      _ketelitian = lama.ketelitian;
      _waktuGps = lama.waktuTerima;
    } else {
      final p = widget.pengiriman;
      if (p.fotoBuktiBytes != null && p.fotoBuktiBytes!.isNotEmpty) {
        _fotoBytes = p.fotoBuktiBytes;
        _namaFileFoto = p.namaFileFoto ?? 'foto_serah_terima.jpg';
        _sha256Foto = p.sha256Foto ?? BuktiHash.hitungSha256(p.fotoBuktiBytes!);
      }
      if (p.punyaKoordinatDiterima) {
        _latitude = p.latitudeDiterima;
        _longitude = p.longitudeDiterima;
        _ketelitian = p.ketelitianDiterima;
        _waktuGps = p.waktuDiterima;
      }
    }
  }

  @override
  void dispose() {
    _namaPenerimaC.dispose();
    _catatanC.dispose();
    super.dispose();
  }

  bool get _punyaFoto => _fotoBytes != null && _fotoBytes!.isNotEmpty;
  bool get _punyaGps => _latitude != null && _longitude != null;

  String _formatWaktu(DateTime waktu) {
    final tgl = waktu.day.toString().padLeft(2, '0');
    final bln = waktu.month.toString().padLeft(2, '0');
    final jam = waktu.hour.toString().padLeft(2, '0');
    final mnt = waktu.minute.toString().padLeft(2, '0');
    return '$tgl/$bln/${waktu.year} $jam:$mnt';
  }

  Future<void> _ambilFoto(ImageSource sumber) async {
    setState(() => _pesanErrorFoto = null);
    try {
      Uint8List bytes;
      String namaFile;

      // Pada browser desktop/web, `image_picker` dengan `ImageSource.camera`
      // umumnya hanya membuka file explorer. Gunakan kamera langsung WebRTC.
      if (kIsWeb && sumber == ImageSource.camera) {
        final hasilKamera = await bukaKameraBuktiWeb(context);
        if (hasilKamera == null) return;
        bytes = hasilKamera.bytes;
        namaFile = hasilKamera.namaFile;
      } else {
        final XFile? foto = await _picker.pickImage(
          source: sumber,
          imageQuality: 80,
        );
        if (foto == null) return;
        bytes = await foto.readAsBytes();
        namaFile = foto.name;
      }

      if (bytes.isEmpty) {
        if (!mounted) return;
        setState(() {
          _pesanErrorFoto = 'Berkas foto kosong. Silakan ambil ulang.';
        });
        return;
      }

      final hash = BuktiHash.hitungSha256(bytes);
      if (!mounted) return;

      setState(() {
        _fotoBytes = bytes;
        _namaFileFoto = namaFile;
        _sha256Foto = hash;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Foto bukti berhasil dilampirkan & checksum SHA-256 dihitung.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pesanErrorFoto = 'Gagal mengambil foto: $e';
      });
    }
  }

  void _hapusFoto() {
    setState(() {
      _fotoBytes = null;
      _namaFileFoto = null;
      _sha256Foto = null;
    });
  }

  Future<void> _ambilKoordinatGps() async {
    setState(() {
      _sedangAmbilGps = true;
      _pesanErrorGps = null;
    });

    try {
      final posisi = await _layananLokasi.posisiSekarang();
      if (!mounted) return;

      setState(() {
        _latitude = posisi.latitude;
        _longitude = posisi.longitude;
        _ketelitian = posisi.accuracy;
        _waktuGps = DateTime.now();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Koordinat GPS dicatat: '
            '${posisi.latitude.toStringAsFixed(6)}, '
            '${posisi.longitude.toStringAsFixed(6)}',
          ),
        ),
      );
    } on LokasiDitolak catch (e) {
      if (!mounted) return;
      setState(() => _pesanErrorGps = e.pesan);
    } catch (e) {
      if (!mounted) return;
      setState(() => _pesanErrorGps = 'Gagal membaca koordinat GPS: $e');
    } finally {
      if (mounted) {
        setState(() => _sedangAmbilGps = false);
      }
    }
  }

  Future<void> _salinHash() async {
    final hash = _sha256Foto;
    if (hash == null || hash.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: hash));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Checksum SHA-256 disalin ke clipboard.')),
    );
  }

  Future<void> _simpanBukti() async {
    final formValid = _formKey.currentState?.validate() ?? false;

    if (!_punyaFoto) {
      setState(() {
        _pesanErrorFoto = 'Foto bukti serah terima wajib dilampirkan.';
      });
    }
    if (!_punyaGps) {
      setState(() {
        _pesanErrorGps = 'Koordinat GPS wajib dicatat sebelum menyimpan.';
      });
    }

    if (!formValid || !_punyaFoto || !_punyaGps) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Lengkapi foto bukti, koordinat GPS, dan nama penerima.',
          ),
        ),
      );
      return;
    }

    if (widget.authService != null) {
      final sesi = await widget.authService!.sesiAktif();
      try {
        const AuthorizationGuard().wajibBoleh(sesi, IzinAksi.serahTerima);
      } on AksesDitolak catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.pesan)));
        return;
      }
    }

    setState(() => _sedangSimpan = true);
    try {
      final bytes = _fotoBytes!;
      final hash = _sha256Foto ?? BuktiHash.hitungSha256(bytes);
      final waktu = _waktuGps ?? DateTime.now();

      final bukti = BuktiSerahTerima(
        resi: widget.pengiriman.resi,
        namaPenerima: _namaPenerimaC.text.trim(),
        kondisiBarang: _kondisiBarang,
        catatan: _catatanC.text.trim().isEmpty ? null : _catatanC.text.trim(),
        latitude: _latitude!,
        longitude: _longitude!,
        ketelitian: _ketelitian,
        waktuTerima: waktu,
        fotoBytes: bytes,
        namaFileFoto: _namaFileFoto ?? 'foto_serah_terima.jpg',
        sha256Foto: hash,
        statusSinkron: BuktiSerahTerima.statusMenungguSinkron,
      );

      final idTersimpan = await _repository.simpan(bukti);
      final buktiFinal = bukti.salinDengan(id: idTersimpan);

      // Daftarkan ke antrean sinkronisasi offline Anggota 1 (jenisEntitas: 'serah_terima')
      // tanpa menyimpan blob biner Uint8List di dalam payload JSON.
      final ts = waktu.toUtc().millisecondsSinceEpoch;
      final antrean = AntreanSinkronisasi(
        id: 'bst-${buktiFinal.resi}-$ts',
        idempotencyKey: 'serah_terima:${buktiFinal.resi}:$ts',
        jenisEntitas: 'serah_terima',
        operasi: OperasiSinkronisasi.buat,
        payload: {
          'resi': buktiFinal.resi,
          'idBuktiLokal': idTersimpan,
          'namaPenerima': buktiFinal.namaPenerima,
          'kondisiBarang': buktiFinal.kondisiBarang,
          if (buktiFinal.catatan != null) 'catatan': buktiFinal.catatan,
          'latitude': buktiFinal.latitude,
          'longitude': buktiFinal.longitude,
          if (buktiFinal.ketelitian != null)
            'ketelitian': buktiFinal.ketelitian,
          'waktuTerima': buktiFinal.waktuTerima.toUtc().toIso8601String(),
          'sha256Foto': buktiFinal.sha256Foto,
          'statusBuktiLokal': buktiFinal.statusSinkron,
        },
        referensiBerkas: [
          ReferensiBerkasLokal(
            pathLokal: 'silog_bukti.db#bukti_serah_terima/$idTersimpan',
            namaBerkas: buktiFinal.namaFileFoto,
            ukuranByte: buktiFinal.ukuranFotoBytes,
            checksumSha256: buktiFinal.sha256Foto,
          ),
        ],
        dibuatPada: waktu,
        diperbaruiPada: waktu,
      );
      try {
        await _antreanRepository.tambahAntrean(antrean);
      } on IdempotencyDuplikatException {
        // Enqueue sebelumnya berhasil; gunakan item antrean yang sudah ada.
      } catch (e) {
        widget.pengiriman.terapkanBukti(buktiFinal);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bukti tersimpan lokal, tetapi gagal masuk antrean sinkronisasi: $e',
            ),
          ),
        );
        return;
      }

      widget.pengiriman.terapkanBukti(buktiFinal);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Bukti ${buktiFinal.resi} tersimpan lokal (antre sinkronisasi).',
          ),
        ),
      );
      Navigator.pop(context, buktiFinal);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan bukti lokal: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _sedangSimpan = false);
      }
    }
  }

  Widget _kartuRingkasanPaket(ColorScheme skema) {
    final p = widget.pengiriman;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: skema.primaryContainer,
              foregroundColor: skema.onPrimaryContainer,
              child: const Icon(Icons.inventory_2_outlined),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p.resi} — ${p.jumlah} ${p.barang.satuan}',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${p.barang.nama} • ${p.pelanggan.nama}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    p.pelanggan.alamat,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: skema.onSurfaceVariant),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bagianFotoBukti(ColorScheme skema) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.camera_alt_outlined, color: skema.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  '1. Foto Bukti & Checksum SHA-256',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_punyaFoto) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 260),
                  color: skema.surfaceContainerHighest,
                  child: Image.memory(_fotoBytes!, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: skema.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: skema.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          size: 16,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${_namaFileFoto ?? 'foto_serah_terima.jpg'} '
                            '(${BuktiHash.formatUkuran(_fotoBytes!.length)})',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Salin SHA-256',
                          visualDensity: VisualDensity.compact,
                          onPressed: _salinHash,
                          icon: const Icon(Icons.copy, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'SHA-256:',
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(color: skema.onSurfaceVariant),
                    ),
                    SelectableText(
                      _sha256Foto ?? '-',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontFamily: 'monospace', fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ] else ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 24,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: skema.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _pesanErrorFoto != null
                        ? skema.error
                        : skema.outlineVariant,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.add_a_photo_outlined,
                      size: 36,
                      color: skema.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Belum ada foto bukti kemasan di lokasi tujuan.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: skema.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_pesanErrorFoto != null) ...[
              Text(
                _pesanErrorFoto!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: skema.error),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => _ambilFoto(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: Text(_punyaFoto ? 'Foto Ulang' : 'Ambil Kamera'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _ambilFoto(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Pilih Galeri'),
                  ),
                ),
                if (_punyaFoto) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Hapus Foto',
                    onPressed: _hapusFoto,
                    icon: Icon(Icons.delete_outline, color: skema.error),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bagianGps(ColorScheme skema) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  color: skema.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  '2. Koordinat GPS Penerimaan',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_punyaGps)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.green.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle,
                          size: 16,
                          color: Colors.green,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${_latitude!.toStringAsFixed(6)}, '
                          '${_longitude!.toStringAsFixed(6)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ketelitian: '
                      '${_ketelitian != null ? '${_ketelitian!.toStringAsFixed(0)} meter' : '-'}'
                      ' • Waktu: '
                      '${_waktuGps != null ? _formatWaktu(_waktuGps!) : '-'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: skema.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _pesanErrorGps != null
                        ? skema.error
                        : skema.outlineVariant,
                  ),
                ),
                child: Text(
                  'Belum ada koordinat GPS tercatat.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: skema.onSurfaceVariant),
                ),
              ),
            if (_pesanErrorGps != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: skema.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: skema.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _pesanErrorGps!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: skema.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _sedangAmbilGps ? null : _ambilKoordinatGps,
                icon: _sedangAmbilGps
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location),
                label: Text(
                  _sedangAmbilGps
                      ? 'Membaca Koordinat GPS...'
                      : (_punyaGps
                            ? 'Perbarui Koordinat GPS'
                            : 'Ambil Koordinat GPS Sekarang'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bagianPenerima(ColorScheme skema) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.person_outline, color: skema.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  '3. Data Penerima & Kondisi Barang',
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _namaPenerimaC,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama Penerima di Lokasi *',
                hintText: 'Contoh: Ibu Ratna - Kepala Toko',
                prefixIcon: Icon(Icons.badge_outlined),
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Nama penerima wajib diisi';
                }
                if (v.trim().length < 2) {
                  return 'Nama penerima terlalu singkat';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            Text(
              'Kondisi Barang Saat Diterima',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: skema.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: BuktiSerahTerima.daftarKondisi.map((opsi) {
                final dipilih = _kondisiBarang == opsi;
                final warna = opsi == 'Baik & Lengkap'
                    ? Colors.green
                    : Colors.amber.shade800;
                return ChoiceChip(
                  label: Text(opsi),
                  selected: dipilih,
                  avatar: Icon(
                    opsi == 'Baik & Lengkap'
                        ? Icons.check_circle_outline
                        : Icons.report_problem_outlined,
                    size: 18,
                    color: dipilih ? warna : null,
                  ),
                  selectedColor: warna.withValues(alpha: 0.16),
                  onSelected: (_) {
                    setState(() => _kondisiBarang = opsi);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _catatanC,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Catatan Tambahan (Opsional)',
                hintText: 'Misal: diterima di pos keamanan / segel utuh',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Form Serah Terima')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _kartuRingkasanPaket(skema),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: skema.secondaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.offline_pin_outlined,
                    color: skema.onSecondaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Offline-First: Bukti foto, koordinat GPS, dan hash SHA-256 '
                      'disimpan ke penyimpanan lokal Sembast sehingga aman meski tanpa internet.',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: skema.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _bagianFotoBukti(skema),
            const SizedBox(height: 12),
            _bagianGps(skema),
            const SizedBox(height: 12),
            _bagianPenerima(skema),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _sedangSimpan ? null : _simpanBukti,
                icon: _sedangSimpan
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(
                  _sedangSimpan
                      ? 'Menyimpan Bukti Lokal...'
                      : 'Simpan Bukti Serah Terima',
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
