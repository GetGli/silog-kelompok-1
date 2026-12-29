import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../data/data_contoh.dart';
import '../data/layanan_lokasi.dart';

class PetaArmadaPage extends StatefulWidget {
  final LatLng? fokusTitik;
  final String? labelFokus;
  final LatLng? titikAsal;
  final String? labelAsal;

  const PetaArmadaPage({
    super.key,
    this.fokusTitik,
    this.labelFokus,
    this.titikAsal,
    this.labelAsal,
  });

  @override
  State<PetaArmadaPage> createState() => _PetaArmadaPageState();
}

class _PetaArmadaPageState extends State<PetaArmadaPage> {
  final _layanan = LayananLokasi();
  final _peta = MapController();

  // Titik acuan: Gudang Utama Bandung
  static const _gudang = LatLng(-6.8842, 107.5731);

  LatLng? _posisiSaya;
  String? _pesanError;
  double? _ketelitian;
  bool _petaGagalMuat = false;

  Future<void> _bacaPosisi() async {
    setState(() => _pesanError = null);
    try {
      final Position p = await _layanan.posisiSekarang();
      final titik = LatLng(p.latitude, p.longitude);
      setState(() {
        _posisiSaya = titik;
        _ketelitian = p.accuracy;
      });
      _peta.move(titik, 14);
    } on LokasiDitolak catch (e) {
      setState(() => _pesanError = e.pesan);
    } catch (e) {
      setState(() => _pesanError = 'Gagal membaca lokasi: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final titikAsal = widget.titikAsal ?? _gudang;
    final jarak = _posisiSaya == null
        ? null
        : _layanan.jarakMeter(
            titikAsal.latitude,
            titikAsal.longitude,
            _posisiSaya!.latitude,
            _posisiSaya!.longitude,
          );

    // Tugas Praktikum 2: Ambil semua titik koordinat pengiriman berstatus Diterima
    final daftarDiterima = dataPengiriman
        .where((p) => p.punyaKoordinatDiterima)
        .toList();

    final pusatAwal = widget.fokusTitik ?? titikAsal;
    final zoomAwal = widget.fokusTitik != null ? 11.0 : 12.0;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.labelFokus ?? 'Posisi Armada'),
      ),
      body: Column(
        children: [
          if (_pesanError != null)
            Container(
              width: double.infinity,
              color: Colors.red.shade50,
              padding: const EdgeInsets.all(12),
              child: Text(
                _pesanError!,
                style: TextStyle(color: Colors.red.shade900),
              ),
            ),
          if (_petaGagalMuat)
            Container(
              width: double.infinity,
              color: Colors.amber.withValues(alpha: 0.16),
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.wifi_off, size: 20, color: Colors.amber.shade900),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.fokusTitik != null
                          ? 'Peta offline tidak tersedia. Koordinat tujuan: '
                                '${widget.fokusTitik!.latitude.toStringAsFixed(6)}, '
                                '${widget.fokusTitik!.longitude.toStringAsFixed(6)}'
                          : 'Peta offline tidak tersedia. Koordinat asal: '
                                '${titikAsal.latitude.toStringAsFixed(6)}, '
                                '${titikAsal.longitude.toStringAsFixed(6)}',
                      style: TextStyle(
                        color: Colors.amber.shade900,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _petaGagalMuat = false),
                    child: const Text('Coba Lagi'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: FlutterMap(
              mapController: _peta,
              options: MapOptions(
                initialCenter: pusatAwal,
                initialZoom: zoomAwal,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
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
                PolylineLayer(
                  polylines: [
                    if (widget.fokusTitik != null)
                      Polyline(
                        points: [titikAsal, widget.fokusTitik!],
                        strokeWidth: 3,
                        color: Colors.blue.shade700,
                      ),
                    if (_posisiSaya != null)
                      Polyline(
                        points: [titikAsal, _posisiSaya!],
                        strokeWidth: 3,
                        color: Colors.indigo,
                      ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: titikAsal,
                      width: 110,
                      height: 58,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.labelAsal != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.brown.shade800,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                widget.labelAsal!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          const Icon(
                            Icons.warehouse,
                            size: 34,
                            color: Colors.brown,
                          ),
                        ],
                      ),
                    ),
                    if (widget.fokusTitik != null)
                      Marker(
                        point: widget.fokusTitik!,
                        width: 120,
                        height: 60,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade800,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                widget.labelFokus ?? 'Tujuan',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(
                              Icons.flag,
                              size: 34,
                              color: Colors.blue.shade700,
                            ),
                          ],
                        ),
                      ),
                    if (_posisiSaya != null)
                      Marker(
                        point: _posisiSaya!,
                        width: 44,
                        height: 44,
                        child: const Icon(
                          Icons.local_shipping,
                          size: 36,
                          color: Colors.indigo,
                        ),
                      ),
                    ...daftarDiterima.map(
                      (p) => Marker(
                        point: LatLng(
                          p.latitudeDiterima!,
                          p.longitudeDiterima!,
                        ),
                        width: 110,
                        height: 58,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green.shade800,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                p.resi,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.location_on,
                              size: 34,
                              color: Colors.green,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                ExpandableAttributionLayer(
                  expandedBuilder: (context) =>
                      Text('© OpenStreetMap contributors'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text(
                  'Titik serah terima (Diterima) tercatat: ${daftarDiterima.length}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                if (_posisiSaya != null) ...[
                  Text(
                    'Koordinat: ${_posisiSaya!.latitude.toStringAsFixed(6)}, ${_posisiSaya!.longitude.toStringAsFixed(6)}',
                  ),
                  Text('Ketelitian: ${_ketelitian?.toStringAsFixed(0)} meter'),
                  Text(
                    'Jarak dari gudang: ${(jarak! / 1000).toStringAsFixed(2)} km',
                  ),
                  const SizedBox(height: 8),
                ],
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _bacaPosisi,
                    icon: const Icon(Icons.my_location),
                    label: const Text('Baca Posisi Saya'),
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
