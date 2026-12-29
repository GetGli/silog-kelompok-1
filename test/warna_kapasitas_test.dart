import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:silog_app/layanan/warna_kapasitas.dart';

void main() {
  group('IndikatorKapasitasHelper', () {
    test('memakai batas hijau/oranye/merah secara konsisten', () {
      expect(IndikatorKapasitasHelper.warnaDariPersentase(84), Colors.green);
      expect(IndikatorKapasitasHelper.warnaDariPersentase(85), Colors.orange);
      expect(IndikatorKapasitasHelper.warnaDariPersentase(100), Colors.orange);
      expect(IndikatorKapasitasHelper.warnaDariPersentase(100.1), Colors.red);
    });

    test('formatKg tidak menampilkan desimal nol yang tidak perlu', () {
      expect(IndikatorKapasitasHelper.formatKg(500), '500');
      expect(IndikatorKapasitasHelper.formatKg(15.5), '15.5');
    });
  });
}
