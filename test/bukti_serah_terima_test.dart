import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:silog_app/data/antrean_sinkronisasi_repository.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:silog_app/data/bukti_repository.dart';
import 'package:silog_app/data/koordinat_tujuan.dart';
import 'package:silog_app/layanan/bukti_hash.dart';
import 'package:silog_app/model/antrean_sinkronisasi.dart';
import 'package:silog_app/model/barang.dart';
import 'package:silog_app/model/bukti_serah_terima.dart';
import 'package:silog_app/model/gudang.dart';
import 'package:silog_app/model/pelanggan.dart';
import 'package:silog_app/model/pengiriman.dart';
import 'package:silog_app/tampilan/detail_pengiriman_page.dart';
import 'package:silog_app/tampilan/form_serah_terima_page.dart';

class _AntreanSinkronisasiGagal implements RepositoriAntreanSinkronisasi {
  @override
  Future<AntreanSinkronisasi> tambahAntrean(AntreanSinkronisasi item) async {
    throw StateError('database antrean tidak tersedia');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Gambar PNG 1x1 transparan valid untuk pengujian tampilan Image.memory.
final Uint8List _pngContoh = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

Pengiriman _buatPengirimanContoh({
  String resi = 'SLG-2026-0099',
  String kotaTujuan = 'Surabaya',
}) {
  return Pengiriman(
    resi: resi,
    asal: Gudang(kode: 'GD-BDG', nama: 'Gudang Utama Bandung', kota: 'Bandung'),
    kotaTujuan: kotaTujuan,
    barang: Barang(
      kode: 'B-1024',
      nama: 'Susu UHT Full Cream 1L',
      hargaSatuan: 120000,
      satuan: 'karton',
      beratKg: 12,
    ),
    pelanggan: Pelanggan(
      kode: 'PLG-0099',
      nama: 'Andi Pratama',
      nomorTelepon: '081234567890',
      alamat: 'Jl. Diponegoro No. 10, Surabaya',
    ),
    jumlah: 10,
    tanggalKirim: DateTime(2026, 12, 27),
    status: 'Dalam Perjalanan',
  );
}

BuktiSerahTerima _buatBuktiContoh({
  String resi = 'SLG-2026-0099',
  String namaPenerima = 'Ibu Ratna',
  String statusSinkron = BuktiSerahTerima.statusMenungguSinkron,
}) {
  return BuktiSerahTerima(
    resi: resi,
    namaPenerima: namaPenerima,
    kondisiBarang: 'Baik & Lengkap',
    catatan: 'Segel utuh, diterima di gudang toko.',
    latitude: -7.257512,
    longitude: 112.752098,
    ketelitian: 8.0,
    waktuTerima: DateTime(2026, 12, 27, 10, 15),
    fotoBytes: _pngContoh,
    namaFileFoto: 'bukti_0099.png',
    sha256Foto: BuktiHash.hitungSha256(_pngContoh),
    statusSinkron: statusSinkron,
  );
}

void main() {
  group('BuktiHash (SHA-256)', () {
    test('menghitung hash SHA-256 sesuai standar untuk teks "abc"', () {
      final bytes = Uint8List.fromList(utf8.encode('abc'));
      expect(
        BuktiHash.hitungSha256(bytes),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('verifikasiSha256 lolos untuk data asli dan gagal jika berubah', () {
      final hash = BuktiHash.hitungSha256(_pngContoh);
      expect(BuktiHash.verifikasiSha256(_pngContoh, hash), isTrue);

      final rusak = Uint8List.fromList(_pngContoh);
      rusak[0] = rusak[0] ^ 0xFF;
      expect(BuktiHash.verifikasiSha256(rusak, hash), isFalse);
    });

    test('formatUkuran memformat B, KB, dan MB secara tepat', () {
      expect(BuktiHash.formatUkuran(512), '512 B');
      expect(BuktiHash.formatUkuran(2048), '2.0 KB');
      expect(BuktiHash.formatUkuran(2 * 1024 * 1024), '2.00 MB');
    });
  });

  group('KoordinatTujuan', () {
    test('mengenali seluruh kota tujuan bawaan dan menghitung jarak', () {
      final pengiriman = _buatPengirimanContoh(kotaTujuan: 'Surabaya');
      final asal = KoordinatTujuan.titikGudang(pengiriman.asal);
      final tujuan = KoordinatTujuan.titikTujuan(pengiriman);

      expect(tujuan, isNotNull);
      expect(KoordinatTujuan.berdasarkanKota('Jayapura'), isNotNull);
      expect(KoordinatTujuan.jarakKm(asal, tujuan!), greaterThan(500));
    });

    test('memprioritaskan koordinat eksplisit dari Pengiriman', () {
      final pengiriman = _buatPengirimanContoh(kotaTujuan: 'Kota Fiktif');
      pengiriman.latitudeTujuan = -6.917464;
      pengiriman.longitudeTujuan = 107.619123;

      final tujuan = KoordinatTujuan.titikTujuan(pengiriman);
      expect(tujuan, isNotNull);
      expect(tujuan!.latitude, closeTo(-6.917464, 0.000001));
      expect(tujuan.longitude, closeTo(107.619123, 0.000001));
    });
  });

  group('BuktiRepository (Sembast offline-first)', () {
    late BuktiRepository repo;

    setUp(() {
      repo = BuktiRepository.untukPengujian(
        newDatabaseFactoryMemory(),
        namaDb: 'test_bukti_${DateTime.now().microsecondsSinceEpoch}.db',
      );
    });

    tearDown(() async {
      await repo.tutup();
    });

    test('simpan, ambil, dan verifikasi round-trip bytes + SHA-256', () async {
      final bukti = _buatBuktiContoh();
      final id = await repo.simpan(bukti);
      expect(id, isPositive);

      final hasil = await repo.ambilBerdasarkanResi(bukti.resi);
      expect(hasil, isNotNull);
      expect(hasil!.namaPenerima, 'Ibu Ratna');
      expect(hasil.kondisiBarang, 'Baik & Lengkap');
      expect(hasil.latitude, closeTo(-7.257512, 0.000001));
      expect(hasil.longitude, closeTo(112.752098, 0.000001));
      expect(hasil.fotoBytes, equals(_pngContoh));
      expect(hasil.sha256Foto, equals(bukti.sha256Foto));
      expect(hasil.sudahTersinkron, isFalse);
      expect(
        BuktiHash.verifikasiSha256(hasil.fotoBytes, hasil.sha256Foto),
        isTrue,
      );
    });

    test('upsert mengganti bukti lama untuk resi yang sama', () async {
      await repo.simpan(_buatBuktiContoh(namaPenerima: 'Penerima Awal'));
      await repo.simpan(_buatBuktiContoh(namaPenerima: 'Penerima Baru'));

      final semua = await repo.ambilSemua();
      expect(semua, hasLength(1));
      expect(semua.first.namaPenerima, 'Penerima Baru');
    });

    test('tandaiTersinkron mengeluarkan bukti dari antrean offline', () async {
      await repo.simpan(_buatBuktiContoh(resi: 'SLG-2026-0001'));
      await repo.simpan(_buatBuktiContoh(resi: 'SLG-2026-0002'));

      expect(await repo.ambilMenungguSinkron(), hasLength(2));

      await repo.tandaiTersinkron('SLG-2026-0001');
      final antre = await repo.ambilMenungguSinkron();
      expect(antre, hasLength(1));
      expect(antre.first.resi, 'SLG-2026-0002');
    });

    test('hapusBerdasarkanResi menghapus bukti lokal terkait', () async {
      await repo.simpan(_buatBuktiContoh(resi: 'SLG-2026-0099'));
      await repo.hapusBerdasarkanResi('SLG-2026-0099');
      expect(await repo.ambilBerdasarkanResi('SLG-2026-0099'), isNull);
    });
  });

  group('Pengiriman.terapkanBukti', () {
    test('memperbarui status Diterima, GPS, foto, dan SHA-256', () {
      final pengiriman = _buatPengirimanContoh();
      final bukti = _buatBuktiContoh();

      pengiriman.terapkanBukti(bukti);

      expect(pengiriman.status, 'Diterima');
      expect(pengiriman.namaPenerima, 'Ibu Ratna');
      expect(pengiriman.kondisiDiterima, 'Baik & Lengkap');
      expect(pengiriman.punyaKoordinatDiterima, isTrue);
      expect(pengiriman.sha256Foto, bukti.sha256Foto);
      expect(pengiriman.fotoBuktiBytes, equals(_pngContoh));
    });
  });

  group('Widget tests T-08 & T-09', () {
    const channelPathProvider = MethodChannel(
      'plugins.flutter.io/path_provider',
    );

    setUpAll(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channelPathProvider, (call) async {
            return Directory.systemTemp.path;
          });
    });

    tearDownAll(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channelPathProvider, null);
    });

    testWidgets(
      'DetailPengirimanPage menampilkan rincian muatan & bukti lokal',
      (tester) async {
        final repo = BuktiRepository.untukPengujian(
          newDatabaseFactoryMemory(),
          namaDb: 'widget_detail_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(repo.tutup);

        final bukti = _buatBuktiContoh();
        await tester.runAsync(() => repo.simpan(bukti));

        final pengiriman = _buatPengirimanContoh();
        await tester.pumpWidget(
          MaterialApp(
            home: DetailPengirimanPage(
              pengiriman: pengiriman,
              repository: repo,
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();

        expect(find.text('Informasi Pengiriman'), findsOneWidget);
        expect(find.text('Andi Pratama'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Rincian Barang & Muatan'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump();
        expect(find.text('Susu UHT Full Cream 1L'), findsOneWidget);
        expect(find.text('10 karton'), findsOneWidget);
        expect(find.text('120.0 kg (12.0 kg/karton)'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Perbarui Bukti Serah Terima'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump();

        expect(find.text('Ibu Ratna'), findsOneWidget);
        expect(
          find.text('Tersimpan Lokal • Menunggu Sinkronisasi'),
          findsOneWidget,
        );
        expect(find.text(bukti.sha256Foto), findsOneWidget);
      },
    );

    testWidgets(
      'FormSerahTerimaPage memvalidasi foto, GPS, dan nama penerima',
      (tester) async {
        final repo = BuktiRepository.untukPengujian(
          newDatabaseFactoryMemory(),
          namaDb: 'widget_form_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(repo.tutup);

        final pengiriman = _buatPengirimanContoh();
        await tester.pumpWidget(
          MaterialApp(
            home: FormSerahTerimaPage(pengiriman: pengiriman, repository: repo),
          ),
        );
        await tester.pump();

        final tombolSimpan = find.text('Simpan Bukti Serah Terima');
        await tester.scrollUntilVisible(
          tombolSimpan,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(tombolSimpan);
        await tester.pump();

        expect(find.text('Nama penerima wajib diisi'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Koordinat GPS wajib dicatat sebelum menyimpan.'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('Koordinat GPS wajib dicatat sebelum menyimpan.'),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('Foto bukti serah terima wajib dilampirkan.'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('Foto bukti serah terima wajib dilampirkan.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'FormSerahTerimaPage menyimpan metadata bukti ke antrean tanpa blob foto',
      (tester) async {
        final buktiRepo = BuktiRepository.untukPengujian(
          newDatabaseFactoryMemory(),
          namaDb:
              'widget_queue_bukti_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        final antreanRepo = AntreanSinkronisasiRepository(
          databaseFactoryOverride: newDatabaseFactoryMemory(),
        );
        addTearDown(buktiRepo.tutup);
        addTearDown(antreanRepo.tutupDatabase);

        final pengiriman = _buatPengirimanContoh();
        final bukti = _buatBuktiContoh(resi: pengiriman.resi);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FormSerahTerimaPage(
                          pengiriman: pengiriman,
                          buktiSebelumnya: bukti,
                          repository: buktiRepo,
                          antreanRepository: antreanRepo,
                        ),
                      ),
                    );
                  },
                  child: const Text('Buka Form'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Buka Form'));
        await tester.pumpAndSettle();

        final tombolSimpan = find.text('Simpan Bukti Serah Terima');
        await tester.scrollUntilVisible(
          tombolSimpan,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(tombolSimpan);
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        final semuaAntrean = await tester.runAsync(
          antreanRepo.ambilSemuaAntrean,
        );
        final itemAntrean = semuaAntrean!.single;
        expect(itemAntrean.jenisEntitas, 'serah_terima');
        expect(itemAntrean.payload['resi'], pengiriman.resi);
        expect(itemAntrean.payload.containsKey('fotoBytes'), isFalse);
        expect(itemAntrean.referensiBerkas, hasLength(1));
        expect(
          itemAntrean.referensiBerkas.single.checksumSha256,
          bukti.sha256Foto,
        );
        final buktiTersimpan = await tester.runAsync(
          () => buktiRepo.ambilBerdasarkanResi(pengiriman.resi),
        );
        expect(buktiTersimpan, isNotNull);
      },
    );

    testWidgets(
      'FormSerahTerimaPage menampilkan kegagalan enqueue tetapi menyimpan bukti lokal',
      (tester) async {
        final buktiRepo = BuktiRepository.untukPengujian(
          newDatabaseFactoryMemory(),
          namaDb:
              'widget_queue_failure_${DateTime.now().microsecondsSinceEpoch}.db',
        );
        addTearDown(buktiRepo.tutup);

        final pengiriman = _buatPengirimanContoh();
        final bukti = _buatBuktiContoh(resi: pengiriman.resi);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FormSerahTerimaPage(
                          pengiriman: pengiriman,
                          buktiSebelumnya: bukti,
                          repository: buktiRepo,
                          antreanRepository: _AntreanSinkronisasiGagal(),
                        ),
                      ),
                    );
                  },
                  child: const Text('Buka Form'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Buka Form'));
        await tester.pumpAndSettle();

        final tombolSimpan = find.text('Simpan Bukti Serah Terima');
        await tester.scrollUntilVisible(
          tombolSimpan,
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(tombolSimpan);
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('gagal masuk antrean sinkronisasi'),
          findsOneWidget,
        );
        final buktiTersimpan = await tester.runAsync(
          () => buktiRepo.ambilBerdasarkanResi(pengiriman.resi),
        );
        expect(buktiTersimpan, isNotNull);
      },
    );
  });
}
