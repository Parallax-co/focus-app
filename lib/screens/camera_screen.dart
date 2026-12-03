// app/camera.tsx — live camera with a shutter, a gallery picker and a
// "n / 6" counter. Returns the merged photo list to study-end via pop().
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../services/photo.dart';
import 'study_end_screen.dart' show maxPhotos;

class CameraScreen extends StatefulWidget {
  final List<String> existing;
  const CameraScreen({super.key, required this.existing});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _ctl;
  bool? _hasPermission;
  bool _busy = false;

  int get _remaining =>
      (maxPhotos - widget.existing.length).clamp(0, maxPhotos);

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw CameraException('none', 'No camera');
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final ctl = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await ctl.initialize();
      if (!mounted) {
        ctl.dispose();
        return;
      }
      setState(() {
        _ctl = ctl;
        _hasPermission = true;
      });
    } catch (e) {
      debugPrint('camera init failed: $e');
      if (mounted) setState(() => _hasPermission = false);
    }
  }

  @override
  void dispose() {
    _ctl?.dispose();
    super.dispose();
  }

  void _returnWith(List<String> newUris) {
    final merged = [...widget.existing, ...newUris].take(maxPhotos).toList();
    context.pop(merged);
  }

  Future<void> _takePhoto() async {
    final ctl = _ctl;
    if (ctl == null || _remaining == 0 || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await ctl.takePicture();
      final bytes = await file.readAsBytes();
      // Normalise to a ≤1280px JPEG (what the AI summary receives).
      final jpeg = await resizeJpeg(bytes, width: 1280, quality: 80) ?? bytes;
      if (mounted) _returnWith([bytesToJpegDataUrl(jpeg)]);
    } catch (e) {
      debugPrint('takePicture failed: $e');
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_remaining == 0 || _busy) return;
    final picker = ImagePicker();
    final files = await picker.pickMultiImage(
      maxWidth: 1280,
      imageQuality: 80,
      limit: _remaining > 1 ? _remaining : null,
    );
    if (files.isEmpty) return;
    setState(() => _busy = true);
    final uris = <String>[];
    for (final f in files.take(_remaining)) {
      final bytes = await f.readAsBytes();
      final jpeg = await resizeJpeg(bytes, width: 1280, quality: 80) ?? bytes;
      uris.add(bytesToJpegDataUrl(jpeg));
    }
    if (mounted) _returnWith(uris);
  }

  void _close() => context.pop(widget.existing);

  @override
  Widget build(BuildContext context) {
    if (_hasPermission == null || _hasPermission == false) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Center(
              child: Text(
                _hasPermission == null
                    ? 'Requesting permission...'
                    : 'No access to camera',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            if (_hasPermission == false) ...[
              _closeButton(),
              Positioned(
                bottom: 50,
                left: 0,
                right: 0,
                child: Center(child: _galleryButton()),
              ),
            ],
          ],
        ),
      );
    }

    final disabled = _remaining == 0;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: _ctl!.value.previewSize?.height ?? 1,
                height: _ctl!.value.previewSize?.width ?? 1,
                child: CameraPreview(_ctl!),
              ),
            ),
          ),
          _closeButton(),
          Positioned(
            top: 60,
            left: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color.fromRGBO(0, 0, 0, 0.55),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${widget.existing.length} / $maxPhotos',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 50,
            left: 0,
            right: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _galleryButton(),
                  Opacity(
                    opacity: disabled || _busy ? 0.35 : 1,
                    child: GestureDetector(
                      onTap: disabled ? null : _takePhoto,
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: const BoxDecoration(
                          color: Color.fromRGBO(255, 255, 255, 0.3),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 60,
                          height: 60,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 56),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _closeButton() => Positioned(
    top: 60,
    right: 20,
    child: GestureDetector(
      onTap: _close,
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(
          color: Color.fromRGBO(0, 0, 0, 0.45),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const Text(
          '✕',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );

  Widget _galleryButton() => Opacity(
    opacity: _remaining == 0 ? 0.35 : 1,
    child: GestureDetector(
      onTap: _remaining == 0 ? null : _pickFromGallery,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: const Color.fromRGBO(255, 255, 255, 0.15),
          border: Border.all(
            color: const Color.fromRGBO(255, 255, 255, 0.3),
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: const Text(
          '⊞',
          style: TextStyle(fontSize: 26, color: Colors.white),
        ),
      ),
    ),
  );
}
