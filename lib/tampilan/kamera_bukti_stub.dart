import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Hasil pengambilan foto langsung dari kamera web.
class HasilFotoKamera {
  final Uint8List bytes;
  final String namaFile;

  const HasilFotoKamera({required this.bytes, required this.namaFile});
}

/// Implementasi non-web (Android/iOS/Desktop memakai `image_picker` bawaan).
Future<HasilFotoKamera?> bukaKameraBuktiWebImpl(BuildContext context) async {
  return null;
}
