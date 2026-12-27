import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/produk_batch_repository.dart';
import '../layanan/auth_service.dart';
import '../layanan/authorization_guard.dart';
import '../layanan/fefo_validator_service.dart';
import '../model/pengguna.dart';
import '../model/produk_batch.dart';

/// Halaman pemindaian barcode & validasi FEFO (KF-02, KF-05, KNF-04).
///
/// Tetap kompatibel dengan pemanggil lama (`DaftarPengirimanPage`) dengan
/// mengembalikan `List<String>` saat tombol `Selesai` ditekan.
class PindaiPage extends StatefulWidget {
  final String idPengiriman;
  final AuthService? authService;
  final Pengguna? penggunaAktif;
  final FefoValidatorService? fefoService;
  final ProdukBatchRepository? batchRepository;

  const PindaiPage({
    super.key,
    this.idPengiriman = 'DO-DEMO-001',
    this.authService,
    this.penggunaAktif,
    this.fefoService,
    this.batchRepository,
  });

  @override
  State<PindaiPage> createState() => _PindaiPageState();
}

class _PindaiPageState extends State<PindaiPage> {
  final MobileScannerController _kontrol = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  final TextEditingController _barcodeManualC = TextEditingController();

  late final ProdukBatchRepository _batchRepo;
  late final FefoValidatorService _fefoService;

  final List<String> _hasilPindai = [];
  DateTime _terakhir = DateTime.fromMillisecondsSinceEpoch(0);

  Pengguna? _pengguna;
  bool _memuatAwal = true;
  bool _sedangValidasi = false;
  HasilValidasiFefo? _hasilTerakhir;
  String? _pesanAksesError;
  List<ProdukBatch> _daftarBatchDemo = [];

  @override
  void initState() {
    super.initState();
    _batchRepo = widget.batchRepository ?? ProdukBatchRepository.instance;
    _fefoService =
        widget.fefoService ?? FefoValidatorService(batchRepository: _batchRepo);
    _inisialisasi();
  }

  @override
  void dispose() {
    _kontrol.dispose();
    _barcodeManualC.dispose();
    super.dispose();
  }

  Future<void> _inisialisasi() async {
    await _batchRepo.isiDataContohJikaKosong();
    final batchList = await _batchRepo.ambilSemuaBatch();

    Pengguna? sesi = widget.penggunaAktif;
    if (sesi == null && widget.authService != null) {
      sesi = await widget.authService!.sesiAktif();
    }

    if (!mounted) return;
    setState(() {
      _pengguna = sesi;
      _daftarBatchDemo = batchList;
      _memuatAwal = false;
    });
  }

  Future<void> _onDeteksi(BarcodeCapture capture) async {
    final sekarang = DateTime.now();
    if (sekarang.difference(_terakhir) < const Duration(milliseconds: 800)) {
      return; // peredam pengulangan
    }
    _terakhir = sekarang;

    for (final kode in capture.barcodes) {
      final nilai = kode.rawValue;
      if (nilai == null || nilai.trim().isEmpty) continue;
      await _prosesScanBarcode(nilai.trim());
      break;
    }
  }

  Future<void> _prosesScanBarcode(String rawBarcode) async {
    final bersih = rawBarcode.trim();
    if (bersih.isEmpty || _sedangValidasi) return;

    setState(() {
      _sedangValidasi = true;
      _pesanAksesError = null;
    });

    // Jika sesi aktif belum disuntikkan (mis. dibuka langsung dari demo Modul 10),
    // gunakan mode kompatibilitas lama agar tidak memblokir pengujian baseline.
    if (_pengguna == null && widget.authService == null) {
      if (!_hasilPindai.contains(bersih)) {
        _hasilPindai.insert(0, bersih);
      }
      if (!mounted) return;
      setState(() => _sedangValidasi = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kode terbaca (mode dasar): $bersih')),
      );
      return;
    }

    try {
      final hasil = await _fefoService.validasiBarcodeKeluar(
        kodeBarcode: bersih,
        idPengiriman: widget.idPengiriman,
        pengguna: _pengguna,
      );

      if (hasil.apakahLolos && hasil.batchDipindai != null) {
        await _fefoService.catatKeluarDanAntrekan(
          batch: hasil.batchDipindai!,
          idPengiriman: widget.idPengiriman,
          pengguna: _pengguna,
          jumlahKeluar: 1,
        );
        if (!_hasilPindai.contains(bersih)) {
          _hasilPindai.insert(0, bersih);
        }
      }

      if (!mounted) return;
      final refreshed = await _batchRepo.ambilSemuaBatch();
      if (!mounted) return;
      setState(() {
        _hasilTerakhir = hasil;
        _daftarBatchDemo = refreshed;
      });
    } on AksesDitolak catch (e) {
      if (!mounted) return;
      setState(() {
        _pesanAksesError = e.pesan;
        _hasilTerakhir = null;
      });
    } finally {
      if (mounted) {
        setState(() => _sedangValidasi = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pindai Barcode & Validasi FEFO'),
        actions: [
          IconButton(
            tooltip: 'Senter',
            icon: const Icon(Icons.flash_on),
            onPressed: () => _kontrol.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Ganti Kamera',
            icon: const Icon(Icons.cameraswitch),
            onPressed: () => _kontrol.switchCamera(),
          ),
        ],
      ),
      body: _memuatAwal
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Area kamera pemindai barcode
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: MobileScanner(
                        controller: _kontrol,
                        onDetect: _onDeteksi,
                        errorBuilder: (context, error) => Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'Kamera tidak dapat diakses.\n'
                              'Gunakan input barcode manual di bawah.\n'
                              '${error.errorCode}',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Input barcode manual & simulasi cepat untuk pengujian/demo
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _barcodeManualC,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Input barcode manual',
                            hintText: 'Contoh: 8991234560012',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (v) {
                            _prosesScanBarcode(v);
                            _barcodeManualC.clear();
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _sedangValidasi
                            ? null
                            : () {
                                final nilai = _barcodeManualC.text;
                                _prosesScanBarcode(nilai);
                                _barcodeManualC.clear();
                              },
                        child: const Text('Cek'),
                      ),
                    ],
                  ),
                ),

                if (_daftarBatchDemo.isNotEmpty)
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      scrollDirection: Axis.horizontal,
                      itemCount: _daftarBatchDemo.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (context, i) {
                        final b = _daftarBatchDemo[i];
                        return ActionChip(
                          label: Text(
                            '${b.idBatch} (${b.jumlahStok})',
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: _sedangValidasi
                              ? null
                              : () => _prosesScanBarcode(b.kodeBarcode),
                        );
                      },
                    ),
                  ),

                // Panel status validasi (Memuat / Akses Ditolak / Lolos / Ditolak FEFO)
                if (_sedangValidasi)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 10),
                        Text('Memeriksa urutan tanggal kedaluwarsa batch...'),
                      ],
                    ),
                  )
                else if (_pesanAksesError != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: skema.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _pesanAksesError!,
                      style: TextStyle(color: skema.onErrorContainer),
                    ),
                  )
                else if (_hasilTerakhir != null)
                  _bangunKartuHasilFefo(_hasilTerakhir!)
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Text(
                      'Arahkan kamera ke barcode kemasan batch barang '
                      'atau pilih batch cepat di atas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12),
                    ),
                  ),

                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    'Barang terpindai: ${_hasilPindai.length} '
                    '• Manifest: ${widget.idPengiriman}',
                  ),
                ),
                Expanded(
                  child: _hasilPindai.isEmpty
                      ? const Center(
                          child: Text(
                            'Belum ada barang yang terpindai.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _hasilPindai.length,
                          itemBuilder: (context, i) => ListTile(
                            leading: const Icon(Icons.qr_code_2),
                            title: Text(_hasilPindai[i]),
                            subtitle: Text(
                              'Urutan bongkar muat ke-${_hasilPindai.length - i}',
                            ),
                          ),
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.pop(context, _hasilPindai),
        icon: const Icon(Icons.check),
        label: const Text('Selesai'),
      ),
    );
  }

  Widget _bangunKartuHasilFefo(HasilValidasiFefo hasil) {
    final lolos = hasil.apakahLolos;
    final warnaUtama = lolos ? const Color(0xFF15803D) : const Color(0xFFB91C1C);
    final warnaLatar =
        lolos ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2);
    final ikon = lolos ? Icons.check_circle : Icons.cancel;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warnaLatar,
        border: Border.all(color: warnaUtama, width: 1.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, color: warnaUtama),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lolos
                      ? 'LOLOS VALIDASI FEFO'
                      : 'DITOLAK — PELANGGARAN FEFO!',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: warnaUtama,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasil.pesan,
                  style: const TextStyle(fontSize: 12),
                ),
                if (lolos)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Tersimpan lokal di Sembast & masuk antrean sinkronisasi.',
                      style: TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
