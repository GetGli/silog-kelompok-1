import 'package:flutter/material.dart';

import '../model/pengiriman.dart';

class KartuPengiriman extends StatelessWidget {
  final Pengiriman pengiriman;
  final VoidCallback onTap;

  const KartuPengiriman({
    super.key,
    required this.pengiriman,
    required this.onTap,
  });

  Color _warnaStatus(BuildContext context) {
    switch (pengiriman.status) {
      case 'Diterima':
        return Colors.green;
      case 'Dalam Perjalanan':
        return Colors.orange;
      default:
        return Theme.of(context).colorScheme.outline;
    }
  }

  Color _warnaKapasitas(double persen) {
    if (persen > 100) return Colors.red;
    if (persen >= 80) return Colors.orange;
    return Colors.green;
  }

  String _formatKg(double nilai) {
    return nilai == nilai.roundToDouble()
        ? nilai.toStringAsFixed(0)
        : nilai.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final teks = Theme.of(context).textTheme;
    final armada = pengiriman.armada;
    final persen = pengiriman.persentaseKapasitas;
    final warnaBar = _warnaKapasitas(persen);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: _warnaStatus(context)
                        .withValues(alpha: 0.15),
                    child: Icon(
                      Icons.inventory_2,
                      color: _warnaStatus(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(pengiriman.resi, style: teks.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          '${pengiriman.barang.nama} x ${pengiriman.jumlah}',
                          style: teks.bodyMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${pengiriman.asal.kota} → ${pengiriman.kotaTujuan}',
                          style: teks.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _warnaStatus(context).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      pengiriman.status,
                      style: teks.labelSmall?.copyWith(
                        color: _warnaStatus(context),
                      ),
                    ),
                  ),
                ],
              ),
              if (armada != null) ...[
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.local_shipping_outlined,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${armada.namaKendaraan} (${armada.platNomor})',
                        style: teks.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '${_formatKg(pengiriman.beratMuatanKg)} / '
                      '${_formatKg(armada.kapasitasKg)} kg '
                      '(${persen.toStringAsFixed(1)}%)',
                      style: teks.labelSmall?.copyWith(
                        color: warnaBar,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (persen / 100).clamp(0.0, 1.0),
                    minHeight: 6,
                    color: warnaBar,
                    backgroundColor: Colors.grey.shade300,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
