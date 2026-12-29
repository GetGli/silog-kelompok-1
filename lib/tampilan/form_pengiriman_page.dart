import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/data_contoh.dart';
import '../layanan/auth_service.dart';
import '../layanan/authorization_guard.dart';
import '../layanan/kapasitas_validator_service.dart';
import '../layanan/warna_kapasitas.dart';
import '../model/armada.dart';
import '../model/barang.dart';
import '../model/pelanggan.dart';
import '../model/pengiriman.dart';

class FormPengirimanPage extends StatefulWidget {
  final List<Pengiriman> daftarSaatIni;
  final AuthService? authService;

  const FormPengirimanPage({
    super.key,
    required this.daftarSaatIni,
    this.authService,
  });

  @override
  State<FormPengirimanPage> createState() => _FormPengirimanPageState();
}

class _FormPengirimanPageState extends State<FormPengirimanPage> {
  final _formKey = GlobalKey<FormState>();

  final _resiC = TextEditingController();
  final _namaBarangC = TextEditingController();
  final _hargaC = TextEditingController();
  final _jumlahC = TextEditingController();
  final _beratC = TextEditingController();

  final _namaPelangganC = TextEditingController();
  final _teleponC = TextEditingController();
  final _alamatC = TextEditingController();

  String _kotaTujuan = 'Surabaya';
  DateTime _tanggalKirim = DateUtils.dateOnly(DateTime.now());
  Armada? _armadaTerpilih;

  @override
  void initState() {
    super.initState();
    if (dataArmada.isNotEmpty) {
      _armadaTerpilih = dataArmada.first;
    }
  }

  @override
  void dispose() {
    _resiC.dispose();
    _namaBarangC.dispose();
    _hargaC.dispose();
    _jumlahC.dispose();
    _beratC.dispose();
    _namaPelangganC.dispose();
    _teleponC.dispose();
    _alamatC.dispose();
    super.dispose();
  }

  double get _totalBeratMuatan {
    final beratSatuan = double.tryParse(_beratC.text.trim()) ?? 0;
    final jumlah = int.tryParse(_jumlahC.text.trim()) ?? 0;
    if (beratSatuan <= 0 || jumlah <= 0) return 0;
    return beratSatuan * jumlah;
  }

  String _formatKg(double nilai) => IndikatorKapasitasHelper.formatKg(nilai);

  Color _warnaKapasitas(double persen) =>
      IndikatorKapasitasHelper.warnaDariPersentase(persen);

  String? _wajib(String? v, String label) {
    if (v == null || v.trim().isEmpty) {
      return '$label wajib diisi';
    }
    return null;
  }

  String? _validasiResi(String? v) {
    final dasar = _wajib(v, 'Nomor resi');
    if (dasar != null) return dasar;

    final resi = v!.trim().toUpperCase();
    final pola = RegExp(r'^SLG-\d{4}-\d{4}$');

    if (!pola.hasMatch(resi)) {
      return 'Format resi harus SLG-TAHUN-NOMOR, contoh SLG-2026-0010';
    }

    final sudahAda = widget.daftarSaatIni.any(
      (p) => p.resi.toUpperCase() == resi,
    );

    if (sudahAda) {
      return 'Nomor resi sudah digunakan';
    }

    return null;
  }

  String? _validasiAngka(String? v, String label, {double min = 1}) {
    final dasar = _wajib(v, label);
    if (dasar != null) return dasar;

    final angka = double.tryParse(v!.trim());

    if (angka == null) {
      return '$label harus berupa angka';
    }

    if (angka < min) {
      return '$label minimal $min';
    }

    return null;
  }

  String? _validasiBerat(String? v) {
    final hasil = _validasiAngka(v, 'Berat barang', min: 0.1);

    if (hasil != null) return hasil;

    final berat = double.parse(v!.trim());

    if (berat > 5000) {
      return 'Berat barang maksimal 5000 kg';
    }

    return null;
  }

  String? _validasiTanggal() {
    final hariIni = DateUtils.dateOnly(DateTime.now());

    if (_tanggalKirim.isBefore(hariIni)) {
      return 'Tanggal kirim tidak boleh sebelum hari ini';
    }

    return null;
  }

  Future<void> _pilihTanggal() async {
    final hariIni = DateUtils.dateOnly(DateTime.now());

    final hasil = await showDatePicker(
      context: context,
      initialDate: _tanggalKirim,
      firstDate: hariIni,
      lastDate: hariIni.add(const Duration(days: 90)),
    );

    if (hasil != null) {
      setState(() => _tanggalKirim = hasil);
    }
  }

  Future<void> _simpan() async {
    if (widget.authService != null) {
      final sesi = await widget.authService!.sesiAktif();
      try {
        const AuthorizationGuard().wajibBoleh(
          sesi,
          IzinAksi.kelolaRencanaPengiriman,
        );
      } on AksesDitolak catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.pesan)));
        return;
      }
    }

    if (!mounted) return;
    final pesanTanggal = _validasiTanggal();

    if (!_formKey.currentState!.validate() || pesanTanggal != null) {
      if (pesanTanggal != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(pesanTanggal)));
      }
      return;
    }

    final armada = _armadaTerpilih;
    if (armada == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pilih armada terlebih dahulu')),
      );
      return;
    }

    final beratSatuan = double.parse(_beratC.text.trim());
    final jumlah = int.parse(_jumlahC.text.trim());
    final totalBerat = beratSatuan * jumlah;

    // Validasi penolakan overload (KF-01)
    final hasilValidasi = KapasitasValidatorService.validasi(
      armada: armada,
      totalBeratKg: totalBerat,
    );

    if (!hasilValidasi.valid) {
      showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(
            Icons.warning_amber_rounded,
            color: Colors.red,
            size: 36,
          ),
          title: const Text('Overload Ditolak (KF-01)'),
          content: Text(hasilValidasi.pesan),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
      return;
    }

    final waktuSekarang = DateTime.now();

    final pengiriman = Pengiriman(
      resi: _resiC.text.trim().toUpperCase(),
      asal: gudangBandung,
      kotaTujuan: _kotaTujuan,
      barang: Barang(
        kode: 'B-${waktuSekarang.microsecondsSinceEpoch % 10000}',
        nama: _namaBarangC.text.trim(),
        hargaSatuan: double.parse(_hargaC.text.trim()),
        beratKg: beratSatuan,
      ),
      pelanggan: Pelanggan(
        kode: 'PLG-${waktuSekarang.microsecondsSinceEpoch % 1000000}',
        nama: _namaPelangganC.text.trim(),
        nomorTelepon: _teleponC.text.trim(),
        alamat: _alamatC.text.trim(),
      ),
      jumlah: jumlah,
      tanggalKirim: _tanggalKirim,
      armada: armada,
      beratMuatanKg: totalBerat,
      status: 'Menunggu Pickup',
    );

    Navigator.pop(context, pengiriman);
  }

  Widget _kartuEstimasiKapasitas(BuildContext context) {
    final armada = _armadaTerpilih;
    if (armada == null) return const SizedBox.shrink();

    final totalBerat = _totalBeratMuatan;
    final persen = armada.hitungPersentaseMuatan(totalBerat);
    final overload = armada.apakahOverload(totalBerat);
    final warna = totalBerat == 0 ? Colors.grey : _warnaKapasitas(persen);
    final teks = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: overload
          ? Colors.red.withValues(alpha: 0.08)
          : Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Estimasi Kapasitas — ${armada.namaKendaraan} (${armada.platNomor})',
              style: teks.labelLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${_formatKg(totalBerat)} / ${_formatKg(armada.kapasitasKg)} kg '
              '(${persen.toStringAsFixed(1)}%)',
              style: teks.bodyMedium?.copyWith(
                color: warna,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (persen / 100).clamp(0.0, 1.0),
                minHeight: 7,
                color: warna,
                backgroundColor: Colors.grey.shade300,
              ),
            ),
            if (overload) ...[
              const SizedBox(height: 6),
              Text(
                'Kelebihan ${_formatKg(totalBerat - armada.kapasitasKg)} kg — '
                'akan ditolak saat disimpan (KF-01).',
                style: teks.bodySmall?.copyWith(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const kota = ['Surabaya', 'Makassar', 'Medan', 'Denpasar', 'Jayapura'];

    return Scaffold(
      appBar: AppBar(title: const Text('Pengiriman Baru')),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _resiC,
              decoration: const InputDecoration(
                labelText: 'Nomor Resi',
                hintText: 'SLG-2026-0010',
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.characters,
              validator: _validasiResi,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _namaBarangC,
              decoration: const InputDecoration(
                labelText: 'Nama Barang',
                border: OutlineInputBorder(),
              ),
              validator: (v) => _wajib(v, 'Nama barang'),
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _hargaC,
              decoration: const InputDecoration(
                labelText: 'Harga Satuan (Rp)',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (v) => _validasiAngka(v, 'Harga satuan', min: 1000),
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _beratC,
              decoration: const InputDecoration(
                labelText: 'Berat Barang per Unit (kg)',
                hintText: 'Contoh: 2.5',
                helperText: 'Total muatan = berat per unit × jumlah',
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              onChanged: (_) => setState(() {}),
              validator: _validasiBerat,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _jumlahC,
              decoration: const InputDecoration(
                labelText: 'Jumlah',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              validator: (v) => _validasiAngka(v, 'Jumlah'),
            ),
            const SizedBox(height: 12),

            DropdownButtonFormField<Armada>(
              initialValue: _armadaTerpilih,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pilih Armada / Kendaraan',
                border: OutlineInputBorder(),
              ),
              items: dataArmada.map((armada) {
                return DropdownMenuItem(
                  value: armada,
                  child: Text(
                    '${armada.namaKendaraan} (${_formatKg(armada.kapasitasKg)} kg)',
                  ),
                );
              }).toList(),
              onChanged: (nilai) => setState(() => _armadaTerpilih = nilai),
              validator: (nilai) =>
                  nilai == null ? 'Pilih armada terlebih dahulu' : null,
            ),
            _kartuEstimasiKapasitas(context),
            const SizedBox(height: 20),

            Text(
              'Informasi Pelanggan',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _namaPelangganC,
              decoration: const InputDecoration(
                labelText: 'Nama Pelanggan',
                border: OutlineInputBorder(),
              ),
              validator: (v) => _wajib(v, 'Nama pelanggan'),
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _teleponC,
              decoration: const InputDecoration(
                labelText: 'Nomor Telepon',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.phone,
              validator: (v) => _wajib(v, 'Nomor telepon'),
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _alamatC,
              decoration: const InputDecoration(
                labelText: 'Alamat Pelanggan',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
              validator: (v) => _wajib(v, 'Alamat pelanggan'),
            ),
            const SizedBox(height: 12),

            DropdownButtonFormField<String>(
              initialValue: _kotaTujuan,
              decoration: const InputDecoration(
                labelText: 'Kota Tujuan',
                border: OutlineInputBorder(),
              ),
              items: kota
                  .map((k) => DropdownMenuItem(value: k, child: Text(k)))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  setState(() => _kotaTujuan = v);
                }
              },
            ),
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _pilihTanggal,
              icon: const Icon(Icons.calendar_today),
              label: Text(
                'Tanggal Kirim: '
                '${_tanggalKirim.day}/'
                '${_tanggalKirim.month}/'
                '${_tanggalKirim.year}',
              ),
            ),
            const SizedBox(height: 24),

            FilledButton(
              onPressed: _simpan,
              child: const Text('Simpan Pengiriman'),
            ),
          ],
        ),
      ),
    );
  }
}
