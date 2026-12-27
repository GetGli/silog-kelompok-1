import 'package:flutter/material.dart';

import 'kamera_bukti_stub.dart'
    if (dart.library.js_interop) 'kamera_bukti_web.dart';

export 'kamera_bukti_stub.dart' show HasilFotoKamera;

/// Membuka kamera langsung pada Flutter Web (mengembalikan `null` jika dibatalkan
/// atau tidak didukung pada platform non-web).
Future<HasilFotoKamera?> bukaKameraBuktiWeb(BuildContext context) {
  return bukaKameraBuktiWebImpl(context);
}
