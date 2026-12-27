import 'package:latlong2/latlong.dart';

import '../model/gudang.dart';
import '../model/pengiriman.dart';

/// Referensi koordinat geografis untuk gudang asal dan kota tujuan pengiriman.
/// Dipakai saat objek [Pengiriman] belum membawa koordinat tujuan eksplisit.
class KoordinatTujuan {
  KoordinatTujuan._();

  /// Titik acuan bawaan: Gudang Utama Bandung (selaras dengan PetaArmadaPage).
  static const LatLng gudangUtamaBandung = LatLng(-6.8842, 107.5731);

  static const Map<String, LatLng> _koordinatKota = {
    'bandung': LatLng(-6.8842, 107.5731),
    'surabaya': LatLng(-7.2575, 112.7521),
    'makassar': LatLng(-5.1477, 119.4327),
    'medan': LatLng(3.5952, 98.6722),
    'denpasar': LatLng(-8.6705, 115.2126),
    'jayapura': LatLng(-2.5916, 140.6690),
    'jakarta': LatLng(-6.2088, 106.8456),
    'bogor': LatLng(-6.5971, 106.8060),
    'depok': LatLng(-6.4025, 106.7942),
    'tangerang': LatLng(-6.1702, 106.6403),
    'bekasi': LatLng(-6.2383, 106.9756),
    'cirebon': LatLng(-6.7320, 108.5523),
    'tasikmalaya': LatLng(-7.3274, 108.2207),
    'semarang': LatLng(-6.9667, 110.4167),
    'yogyakarta': LatLng(-7.7956, 110.3695),
    'solo': LatLng(-7.5755, 110.8243),
    'malang': LatLng(-7.9666, 112.6326),
    'palembang': LatLng(-2.9761, 104.7754),
    'balikpapan': LatLng(-1.2379, 116.8529),
  };

  /// Mencari koordinat kota berdasarkan nama (tidak peka huruf besar/kecil).
  static LatLng? berdasarkanKota(String namaKota) {
    final kunci = namaKota.trim().toLowerCase();
    if (kunci.isEmpty) return null;

    if (_koordinatKota.containsKey(kunci)) {
      return _koordinatKota[kunci];
    }

    for (final entry in _koordinatKota.entries) {
      if (kunci.contains(entry.key) || entry.key.contains(kunci)) {
        return entry.value;
      }
    }
    return null;
  }

  /// Mendapatkan koordinat gudang asal pengiriman.
  static LatLng titikGudang(Gudang gudang) {
    return berdasarkanKota(gudang.kota) ?? gudangUtamaBandung;
  }

  /// Mendapatkan koordinat tujuan dari field eksplisit atau kamus kota.
  static LatLng? titikTujuan(Pengiriman pengiriman) {
    if (pengiriman.latitudeTujuan != null &&
        pengiriman.longitudeTujuan != null) {
      return LatLng(pengiriman.latitudeTujuan!, pengiriman.longitudeTujuan!);
    }
    return berdasarkanKota(pengiriman.kotaTujuan);
  }

  /// Menghitung estimasi jarak lurus (km) antara dua titik koordinat.
  static double jarakKm(LatLng awal, LatLng akhir) {
    const distance = Distance();
    return distance.as(LengthUnit.Kilometer, awal, akhir);
  }

  /// Memformat koordinat menjadi teks 6 digit desimal yang konsisten.
  static String formatKoordinat(LatLng titik) {
    return '${titik.latitude.toStringAsFixed(6)}, '
        '${titik.longitude.toStringAsFixed(6)}';
  }
}
