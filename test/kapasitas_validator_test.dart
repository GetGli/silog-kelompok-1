import 'package:flutter_test/flutter_test.dart';
import 'package:silog_app/layanan/kapasitas_validator_service.dart';
import 'package:silog_app/model/armada.dart';
import 'package:silog_app/model/detail_muatan.dart';

void main() {
  final armada500 = Armada(
    idArmada: 'ARM-01',
    namaKendaraan: 'L300 Pickup',
    platNomor: 'D 8123 AB',
    kapasitasKg: 500,
  );

  group('Model Armada', () {
    test('Menghitung sisa kapasitas positif dan negatif dengan benar', () {
      expect(armada500.sisaKapasitasKg(420), closeTo(80.0, 0.01));
      expect(armada500.sisaKapasitasKg(560), closeTo(-60.0, 0.01));
    });

    test('Melempar ArgumentError jika kapasitas <= 0', () {
      expect(
        () => Armada(
          idArmada: 'ARM-ERR',
          namaKendaraan: 'Pickup',
          platNomor: 'D 0000 XX',
          kapasitasKg: 0,
        ),
        throwsArgumentError,
      );
    });
  });

  group('Validasi Kapasitas & Overload (KF-01)', () {
    test('Menolak muatan 560 kg pada armada 500 kg', () {
      final hasil = KapasitasValidatorService.validasi(
        armada: armada500,
        totalBeratKg: 560,
      );

      expect(hasil.valid, isFalse);
      expect(hasil.kelebihanKg, closeTo(60.0, 0.01));
      expect(hasil.persentase, closeTo(112.0, 0.01));
      expect(hasil.pesan, contains('Overload ditolak (KF-01)'));
    });

    test('Menerima muatan 420 kg pada armada 500 kg (84%)', () {
      final hasil = KapasitasValidatorService.validasi(
        armada: armada500,
        totalBeratKg: 420,
      );

      expect(hasil.valid, isTrue);
      expect(hasil.kelebihanKg, 0);
      expect(hasil.persentase, closeTo(84.0, 0.01));
      expect(hasil.pesan, contains('84.0%'));
    });

    test('Menerima muatan pas 500 kg pada armada 500 kg (100%)', () {
      final hasil = KapasitasValidatorService.validasi(
        armada: armada500,
        totalBeratKg: 500,
      );

      expect(hasil.valid, isTrue);
      expect(hasil.kelebihanKg, 0);
      expect(hasil.persentase, closeTo(100.0, 0.01));
    });

    test('Menolak muatan bernilai 0 atau negatif', () {
      final hasilNol = KapasitasValidatorService.validasi(
        armada: armada500,
        totalBeratKg: 0,
      );
      final hasilNegatif = KapasitasValidatorService.validasi(
        armada: armada500,
        totalBeratKg: -10,
      );

      expect(hasilNol.valid, isFalse);
      expect(hasilNegatif.valid, isFalse);
      expect(hasilNol.persentase, 0);
      expect(hasilNegatif.persentase, 0);
    });

    test('Menolak gabungan DetailMuatan yang melebihi kapasitas (560 kg)', () {
      final daftarMuatan = [
        DetailMuatan.buat(
          idDetail: 'DM-01',
          idPengiriman: 'SLG-001',
          idBatch: 'BCH-01',
          jumlahUnit: 30,
          beratSatuanKg: 10, // 300 kg
        ),
        DetailMuatan.buat(
          idDetail: 'DM-02',
          idPengiriman: 'SLG-001',
          idBatch: 'BCH-02',
          jumlahUnit: 26,
          beratSatuanKg: 10, // 260 kg (total 560 kg)
        ),
      ];

      final hasil = KapasitasValidatorService.validasiDaftarMuatan(
        armada: armada500,
        daftarMuatan: daftarMuatan,
      );

      expect(hasil.valid, isFalse);
      expect(hasil.totalBeratKg, closeTo(560.0, 0.01));
      expect(hasil.kelebihanKg, closeTo(60.0, 0.01));
    });

    test('Menerima gabungan DetailMuatan yang masih aman (420 kg)', () {
      final daftarMuatan = [
        DetailMuatan.buat(
          idDetail: 'DM-03',
          idPengiriman: 'SLG-002',
          idBatch: 'BCH-01',
          jumlahUnit: 20,
          beratSatuanKg: 10, // 200 kg
        ),
        DetailMuatan.buat(
          idDetail: 'DM-04',
          idPengiriman: 'SLG-002',
          idBatch: 'BCH-02',
          jumlahUnit: 22,
          beratSatuanKg: 10, // 220 kg (total 420 kg)
        ),
      ];

      final hasil = KapasitasValidatorService.validasiDaftarMuatan(
        armada: armada500,
        daftarMuatan: daftarMuatan,
      );

      expect(hasil.valid, isTrue);
      expect(hasil.totalBeratKg, closeTo(420.0, 0.01));
      expect(hasil.persentase, closeTo(84.0, 0.01));
    });
  });
}
