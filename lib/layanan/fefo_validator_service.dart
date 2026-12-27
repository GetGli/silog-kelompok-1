import '../data/antrean_sinkronisasi_repository.dart';
import '../data/produk_batch_repository.dart';
import '../model/antrean_sinkronisasi.dart';
import '../model/pengguna.dart';
import '../model/produk_batch.dart';
import 'authorization_guard.dart';

enum StatusValidasiFefo {
  lolos,
  ditolakFefo,
  batchTidakDitemukan,
  stokHabis,
  sudahKedaluwarsa,
}

/// Hasil validasi pemindaian barcode barang keluar terhadap aturan FEFO (KF-02).
class HasilValidasiFefo {
  final StatusValidasiFefo status;
  final String pesan;
  final ProdukBatch? batchDipindai;

  /// Diisi apabila [status] adalah [StatusValidasiFefo.ditolakFefo], menunjuk
  /// batch dengan tanggal kedaluwarsa lebih awal yang wajib keluar lebih dulu.
  final ProdukBatch? batchWajibFefo;

  /// Waktu pemrosesan lokal untuk memverifikasi target KNF-04 (< 1 detik).
  final Duration durasiProses;

  const HasilValidasiFefo({
    required this.status,
    required this.pesan,
    this.batchDipindai,
    this.batchWajibFefo,
    this.durasiProses = Duration.zero,
  });

  bool get apakahLolos => status == StatusValidasiFefo.lolos;
}

/// Layanan validasi urutan FEFO dan pencatatan antrean sinkronisasi offline
/// untuk barang keluar gudang (KF-02, KF-05, KF-06, KNF-02, KNF-04).
class FefoValidatorService {
  static const String jenisEntitasValidasiFefo = 'validasi_fefo';

  final RepositoriProdukBatch _batchRepository;
  final RepositoriAntreanSinkronisasi _antreanRepository;
  final AuthorizationGuard _guard;
  final DateTime Function() _jamSekarang;

  FefoValidatorService({
    RepositoriProdukBatch? batchRepository,
    RepositoriAntreanSinkronisasi? antreanRepository,
    AuthorizationGuard? guard,
    DateTime Function()? jamSekarang,
  })  : _batchRepository = batchRepository ?? ProdukBatchRepository.instance,
        _antreanRepository =
            antreanRepository ?? AntreanSinkronisasiRepository.instance,
        _guard = guard ?? const AuthorizationGuard(),
        _jamSekarang = jamSekarang ?? DateTime.now;

  /// Memvalidasi apakah [kodeBarcode] boleh dikeluarkan sesuai aturan FEFO.
  ///
  /// Melempar [AksesDitolak] apabila [pengguna] tidak terautentikasi, sesi
  /// kedaluwarsa, atau tidak memiliki izin [IzinAksi.validasiFefo].
  Future<HasilValidasiFefo> validasiBarcodeKeluar({
    required String kodeBarcode,
    required String idPengiriman,
    required Pengguna? pengguna,
    DateTime? sekarang,
  }) async {
    final stopwatch = Stopwatch()..start();
    final acuanWaktu = (sekarang ?? _jamSekarang()).toUtc();

    _guard.wajibBoleh(
      pengguna,
      IzinAksi.validasiFefo,
      sekarang: acuanWaktu,
    );

    final barcodeBersih = kodeBarcode.trim();
    if (barcodeBersih.isEmpty) {
      stopwatch.stop();
      return HasilValidasiFefo(
        status: StatusValidasiFefo.batchTidakDitemukan,
        pesan: 'Kode barcode kosong. Arahkan kamera ke barcode batch.',
        durasiProses: stopwatch.elapsed,
      );
    }

    final batchDipindai =
        await _batchRepository.cariBerdasarkanBarcode(barcodeBersih);
    if (batchDipindai == null) {
      stopwatch.stop();
      return HasilValidasiFefo(
        status: StatusValidasiFefo.batchTidakDitemukan,
        pesan: 'Batch dengan barcode "$barcodeBersih" tidak ditemukan di gudang.',
        durasiProses: stopwatch.elapsed,
      );
    }

    if (!batchDipindai.tersedia) {
      stopwatch.stop();
      return HasilValidasiFefo(
        status: StatusValidasiFefo.stokHabis,
        pesan:
            'Stok batch ${batchDipindai.idBatch} (${batchDipindai.namaProduk}) sudah habis.',
        batchDipindai: batchDipindai,
        durasiProses: stopwatch.elapsed,
      );
    }

    if (batchDipindai.apakahSudahKedaluwarsa(sekarang: acuanWaktu)) {
      stopwatch.stop();
      return HasilValidasiFefo(
        status: StatusValidasiFefo.sudahKedaluwarsa,
        pesan:
            'Batch ${batchDipindai.idBatch} sudah melewati tanggal kedaluwarsa '
            '(${_formatTanggal(batchDipindai.tanggalKedaluwarsa)}) dan tidak boleh dikirim.',
        batchDipindai: batchDipindai,
        durasiProses: stopwatch.elapsed,
      );
    }

    // Ambil seluruh batch produk sejenis yang masih tersedia (belum kedaluwarsa)
    // untuk memeriksa apakah ada batch dengan tanggal kedaluwarsa lebih awal.
    final kandidat = await _batchRepository.ambilBatchProdukSejenis(
      batchDipindai.namaProduk,
      hanyaTersedia: true,
    );

    final kandidatValid = kandidat
        .where((b) => !b.apakahSudahKedaluwarsa(sekarang: acuanWaktu))
        .toList()
      ..sort(ProdukBatch.bandingkanFefo);

    if (kandidatValid.isNotEmpty) {
      final batchTerlama = kandidatValid.first;
      if (batchDipindai.tanggalKedaluwarsa
          .isAfter(batchTerlama.tanggalKedaluwarsa)) {
        stopwatch.stop();
        return HasilValidasiFefo(
          status: StatusValidasiFefo.ditolakFefo,
          pesan:
              'DITOLAK — PELANGGARAN FEFO! Batch ${batchDipindai.idBatch} '
              '(Exp: ${_formatTanggal(batchDipindai.tanggalKedaluwarsa)}) '
              'tidak dapat dimuat karena masih tersedia Batch '
              '${batchTerlama.idBatch} '
              '(Exp: ${_formatTanggal(batchTerlama.tanggalKedaluwarsa)}).',
          batchDipindai: batchDipindai,
          batchWajibFefo: batchTerlama,
          durasiProses: stopwatch.elapsed,
        );
      }
    }

    stopwatch.stop();
    return HasilValidasiFefo(
      status: StatusValidasiFefo.lolos,
      pesan:
          'LOLOS VALIDASI FEFO — Batch ${batchDipindai.idBatch} '
          '(Exp: ${_formatTanggal(batchDipindai.tanggalKedaluwarsa)}) '
          'adalah prioritas terlama untuk pengiriman $idPengiriman.',
      batchDipindai: batchDipindai,
      durasiProses: stopwatch.elapsed,
    );
  }

  /// Mencatat pengeluaran stok lokal dan memasukkannya ke antrean sinkronisasi
  /// offline (`silog_sync_queue.db`) sesuai pola Outbox Anggota 1 (KF-05).
  Future<ProdukBatch> catatKeluarDanAntrekan({
    required ProdukBatch batch,
    required String idPengiriman,
    required Pengguna? pengguna,
    int jumlahKeluar = 1,
    DateTime? sekarang,
  }) async {
    final acuanWaktu = (sekarang ?? _jamSekarang()).toUtc();
    _guard.wajibBoleh(
      pengguna,
      IzinAksi.validasiFefo,
      sekarang: acuanWaktu,
    );

    final batchTerbaru = await _batchRepository.kurangiStokBatch(
      idBatch: batch.idBatch,
      jumlahKeluar: jumlahKeluar,
    );

    final timestampMs = acuanWaktu.millisecondsSinceEpoch;
    final idUnik = 'fefo-$idPengiriman-${batch.idBatch}-$timestampMs';
    final idempotencyKey =
        'validasi_fefo:$idPengiriman:${batch.idBatch}:$jumlahKeluar:$timestampMs';

    final antrean = AntreanSinkronisasi(
      id: idUnik,
      idempotencyKey: idempotencyKey,
      jenisEntitas: jenisEntitasValidasiFefo,
      operasi: OperasiSinkronisasi.buat,
      payload: {
        'idPengiriman': idPengiriman,
        'idBatch': batch.idBatch,
        'kodeBarcode': batch.kodeBarcode,
        'namaProduk': batch.namaProduk,
        'jumlahKeluar': jumlahKeluar,
        'tanggalKedaluwarsa':
            batch.tanggalKedaluwarsa.toUtc().toIso8601String(),
        'divalidasiPada': acuanWaktu.toIso8601String(),
      },
      dibuatPada: acuanWaktu,
      diperbaruiPada: acuanWaktu,
    );

    await _antreanRepository.tambahAntrean(antrean);
    return batchTerbaru;
  }

  /// Helper KF-06: mengambil batch tersedia yang kedaluwarsa `< 14 hari` lagi.
  Future<List<ProdukBatch>> ambilBatchMendekatiKedaluwarsa({
    int batasHari = 14,
    DateTime? sekarang,
  }) async {
    final semua = await _batchRepository.ambilSemuaBatch(hanyaTersedia: true);
    return semua
        .where(
          (b) => b.isMendekatiKedaluwarsa(
            batasHari: batasHari,
            sekarang: sekarang,
          ),
        )
        .toList();
  }

  static String _formatTanggal(DateTime dt) {
    final d = dt.toUtc();
    const bulan = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    return '${d.day} ${bulan[d.month - 1]} ${d.year}';
  }
}
