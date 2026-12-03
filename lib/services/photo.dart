// Photo helpers. Photos are kept as data: URLs (or http URLs once saved), the
// same representation the RN app stores in Firestore.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

String bytesToJpegDataUrl(Uint8List bytes) =>
    'data:image/jpeg;base64,${base64Encode(bytes)}';

Uint8List? dataUrlBytes(String uri) {
  if (!uri.startsWith('data:')) return null;
  final comma = uri.indexOf(',');
  if (comma < 0) return null;
  try {
    return base64Decode(uri.substring(comma + 1));
  } catch (_) {
    return null;
  }
}

class _ResizeJob {
  final Uint8List bytes;
  final int width;
  final int quality;
  const _ResizeJob(this.bytes, this.width, this.quality);
}

Uint8List? _resize(_ResizeJob job) {
  final decoded = img.decodeImage(job.bytes);
  if (decoded == null) return null;
  final oriented = img.bakeOrientation(decoded);
  final resized = oriented.width > job.width
      ? img.copyResize(oriented, width: job.width)
      : oriented;
  return Uint8List.fromList(img.encodeJpg(resized, quality: job.quality));
}

Future<Uint8List?> resizeJpeg(
  Uint8List bytes, {
  required int width,
  required int quality,
}) => compute(_resize, _ResizeJob(bytes, width, quality));

/// Shrinks a photo to a small JPEG data URL so it fits inside the Firestore
/// session document (mirrors utils/photo.ts: 400px @ 0.4, then 300px @ 0.3
/// if still over 200KB). http(s) URLs pass through unchanged.
Future<String> uploadPhoto(String uri) async {
  if (uri.isEmpty) return '';
  if (uri.startsWith('http://') || uri.startsWith('https://')) return uri;
  final bytes = dataUrlBytes(uri);
  if (bytes == null) return uri;
  try {
    final small = await resizeJpeg(bytes, width: 400, quality: 40);
    if (small == null) return uri;
    if (small.lengthInBytes / 1024 > 200) {
      final smaller = await resizeJpeg(bytes, width: 300, quality: 30);
      if (smaller != null) return bytesToJpegDataUrl(smaller);
    }
    return bytesToJpegDataUrl(small);
  } catch (e) {
    debugPrint('uploadPhoto failed: $e');
    return uri;
  }
}

Future<List<String>> uploadPhotos(List<String> uris) =>
    Future.wait(uris.map(uploadPhoto));
