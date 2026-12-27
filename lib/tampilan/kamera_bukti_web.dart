import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'kamera_bukti_stub.dart' show HasilFotoKamera;
export 'kamera_bukti_stub.dart' show HasilFotoKamera;

/// Membuka halaman kamera langsung (WebRTC `getUserMedia`) pada browser.
Future<HasilFotoKamera?> bukaKameraBuktiWebImpl(BuildContext context) {
  return Navigator.push<HasilFotoKamera>(
    context,
    MaterialPageRoute(builder: (_) => const _KameraBuktiWebPage()),
  );
}

class _KameraBuktiWebPage extends StatefulWidget {
  const _KameraBuktiWebPage();

  @override
  State<_KameraBuktiWebPage> createState() => _KameraBuktiWebPageState();
}

class _KameraBuktiWebPageState extends State<_KameraBuktiWebPage> {
  static int _urutanView = 0;

  late final String _viewType;
  late final web.HTMLVideoElement _video;

  web.MediaStream? _stream;
  String _modeKamera = 'environment';
  bool _sedangMemuat = true;
  bool _sedangMemotret = false;
  String? _pesanError;

  @override
  void initState() {
    super.initState();
    _urutanView++;
    _viewType = 'silog-kamera-bukti-$_urutanView';

    _video = web.HTMLVideoElement()
      ..autoplay = true
      ..muted = true
      ..playsInline = true
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      ..style.backgroundColor = '#000000';

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _video,
    );

    _mulaiKamera();
  }

  void _hentikanStream() {
    final aktif = _stream;
    if (aktif != null) {
      for (final track in aktif.getTracks().toDart) {
        track.stop();
      }
      _stream = null;
    }
    _video.srcObject = null;
  }

  String _terjemahkanError(Object error) {
    final teks = error.toString();
    if (teks.contains('NotAllowedError') || teks.contains('PermissionDenied')) {
      return 'Izin akses kamera ditolak browser.\n'
          'Aktifkan izin kamera pada ikon gembok di address bar lalu coba lagi.';
    }
    if (teks.contains('NotFoundError') || teks.contains('DevicesNotFound')) {
      return 'Perangkat kamera tidak ditemukan pada komputer ini.';
    }
    if (teks.contains('NotReadableError') || teks.contains('TrackStartError')) {
      return 'Kamera sedang digunakan aplikasi lain. Tutup aplikasi tersebut lalu coba lagi.';
    }
    return 'Gagal membuka kamera: $teks';
  }

  Future<void> _mulaiKamera() async {
    _hentikanStream();
    if (mounted) {
      setState(() {
        _sedangMemuat = true;
        _pesanError = null;
      });
    }

    try {
      final constraints = web.MediaStreamConstraints(
        video: {'facingMode': _modeKamera}.jsify()!,
        audio: false.toJS,
      );
      final stream = await web.window.navigator.mediaDevices
          .getUserMedia(constraints)
          .toDart;

      if (!mounted) {
        for (final track in stream.getTracks().toDart) {
          track.stop();
        }
        return;
      }

      _stream = stream;
      _video.srcObject = stream;
      await _video.play().toDart;

      if (!mounted) return;
      setState(() {
        _sedangMemuat = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sedangMemuat = false;
        _pesanError = _terjemahkanError(e);
      });
    }
  }

  Future<void> _gantiKamera() async {
    _modeKamera = _modeKamera == 'environment' ? 'user' : 'environment';
    await _mulaiKamera();
  }

  Future<void> _ambilGambar() async {
    if (_sedangMemuat || _sedangMemotret || _stream == null) return;

    final lebar = _video.videoWidth;
    final tinggi = _video.videoHeight;
    if (lebar <= 0 || tinggi <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kamera belum siap. Tunggu sejenak lalu coba lagi.'),
        ),
      );
      return;
    }

    setState(() => _sedangMemotret = true);
    try {
      final canvas = web.HTMLCanvasElement()
        ..width = lebar
        ..height = tinggi;

      final ctx = canvas.context2D;
      ctx.drawImage(_video, 0, 0, lebar.toDouble(), tinggi.toDouble());

      final dataUrl = canvas.toDataURL('image/jpeg', 0.85.toJS);
      final bagian = dataUrl.split(',');
      if (bagian.length < 2) {
        throw StateError('Format hasil tangkapan kamera tidak valid.');
      }

      final bytes = base64Decode(bagian[1]);
      final namaFile =
          'bukti_kamera_${DateTime.now().millisecondsSinceEpoch}.jpg';

      _hentikanStream();
      if (!mounted) return;
      Navigator.pop(context, HasilFotoKamera(bytes: bytes, namaFile: namaFile));
    } catch (e) {
      if (!mounted) return;
      setState(() => _sedangMemotret = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal memotret dari kamera: $e')));
    }
  }

  @override
  void dispose() {
    _hentikanStream();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skema = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kamera Bukti Pengiriman'),
        actions: [
          IconButton(
            tooltip: 'Ganti Kamera',
            onPressed: _sedangMemuat ? null : _gantiKamera,
            icon: const Icon(Icons.cameraswitch),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              color: Colors.black,
              child: _pesanError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.videocam_off_outlined,
                              size: 56,
                              color: Colors.white70,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _pesanError!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: _mulaiKamera,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Coba Lagi'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 720),
                            child: HtmlElementView(viewType: _viewType),
                          ),
                        ),
                        if (_sedangMemuat)
                          const ColoredBox(
                            color: Colors.black54,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(
                                    color: Colors.white,
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'Membuka kamera perangkat...',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              color: skema.surface,
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      _hentikanStream();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.close),
                    label: const Text('Batal'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed:
                          (_sedangMemuat ||
                              _sedangMemotret ||
                              _pesanError != null)
                          ? null
                          : _ambilGambar,
                      icon: _sedangMemotret
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.camera_alt),
                      label: Text(
                        _sedangMemotret ? 'Memproses Foto...' : 'Ambil Foto',
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
