import '../model/armada.dart';
import '../model/barang.dart';
import '../model/gudang.dart';
import '../model/pelanggan.dart';
import '../model/pengiriman.dart';

// Data gudang asal
final gudangBandung = Gudang(
  kode: 'GD-BDG',
  nama: 'Gudang Utama Bandung',
  kota: 'Bandung',
);

// Data pelanggan
final pelangganSurabaya = Pelanggan(
  kode: 'PLG-0001',
  nama: 'Andi Pratama',
  nomorTelepon: '081234567801',
  alamat: 'Jl. Diponegoro No. 10, Surabaya',
);

final pelangganMakassar = Pelanggan(
  kode: 'PLG-0002',
  nama: 'Budi Santoso',
  nomorTelepon: '081234567802',
  alamat: 'Jl. Ahmad Yani No. 25, Makassar',
);

final pelangganMedan = Pelanggan(
  kode: 'PLG-0003',
  nama: 'Citra Lestari',
  nomorTelepon: '081234567803',
  alamat: 'Jl. Gatot Subroto No. 15, Medan',
);

final pelangganDenpasar = Pelanggan(
  kode: 'PLG-0004',
  nama: 'Dewi Kartika',
  nomorTelepon: '081234567804',
  alamat: 'Jl. Teuku Umar No. 22, Denpasar',
);

// Anggota 2: Data daftar kendaraan / armada
final List<Armada> dataArmada = [
  Armada(
    idArmada: 'ARM-01',
    namaKendaraan: 'L300 Pickup',
    platNomor: 'D 8123 AB',
    jenis: 'Pickup',
    kapasitasKg: 500,
  ),
  Armada(
    idArmada: 'ARM-02',
    namaKendaraan: 'Isuzu Traga Box',
    platNomor: 'D 9045 CD',
    jenis: 'Box',
    kapasitasKg: 1500,
  ),
  Armada(
    idArmada: 'ARM-03',
    namaKendaraan: 'Canter Engkel',
    platNomor: 'D 7312 EF',
    jenis: 'Truk Engkel',
    kapasitasKg: 3000,
  ),
];

// Data contoh pengiriman
final List<Pengiriman> dataPengiriman = [
  Pengiriman(
    resi: 'SLG-2026-0001',
    asal: gudangBandung,
    kotaTujuan: 'Surabaya',
    barang: Barang(
      kode: 'B-1024',
      nama: 'Sepatu Lari Pria',
      hargaSatuan: 450000,
      beratKg: 1.5,
    ),
    pelanggan: pelangganSurabaya,
    jumlah: 10,
    tanggalKirim: DateTime(2026, 9, 8),
    armada: dataArmada[0], // 15 / 500 kg (3.0%)
    beratMuatanKg: 15,
    status: 'Dalam Perjalanan',
  ),
  Pengiriman(
    resi: 'SLG-2026-0002',
    asal: gudangBandung,
    kotaTujuan: 'Makassar',
    barang: Barang(
      kode: 'B-2048',
      nama: 'Kaos Katun',
      hargaSatuan: 85000,
      beratKg: 0.5,
    ),
    pelanggan: pelangganMakassar,
    jumlah: 120,
    tanggalKirim: DateTime(2026, 9, 9),
    armada: dataArmada[0], // 60 / 500 kg (12.0%)
    beratMuatanKg: 60,
    status: 'Menunggu Pickup',
  ),
  Pengiriman(
    resi: 'SLG-2026-0003',
    asal: gudangBandung,
    kotaTujuan: 'Medan',
    barang: Barang(
      kode: 'B-3072',
      nama: 'Tas Ransel',
      hargaSatuan: 275000,
      beratKg: 2.0,
    ),
    pelanggan: pelangganMedan,
    jumlah: 35,
    tanggalKirim: DateTime(2026, 9, 10),
    armada: dataArmada[1], // 70 / 1500 kg (4.7%)
    beratMuatanKg: 70,
    status: 'Diterima',
  ),
  Pengiriman(
    resi: 'SLG-2026-0004',
    asal: gudangBandung,
    kotaTujuan: 'Denpasar',
    barang: Barang(
      kode: 'B-4096',
      nama: 'Paket Logistik Koli',
      hargaSatuan: 320000,
      beratKg: 30,
    ),
    pelanggan: pelangganDenpasar,
    jumlah: 14,
    tanggalKirim: DateTime(2026, 9, 11),
    armada: dataArmada[0], // 420 / 500 kg (84.0%)
    beratMuatanKg: 420,
    status: 'Menunggu Pickup',
  ),
];
