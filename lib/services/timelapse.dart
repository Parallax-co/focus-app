// Focus timelapse: the front camera snaps a still every few seconds while a
// focus session runs, and at the end the stills are stitched into a clip
// that always lasts about 15 seconds, however long the session was.
//
// How the length stays fixed: we start with one shot per second. Whenever
// we hit [maxFrames], every other frame is dropped and the interval doubles,
// so the frames are always evenly spread over the whole session and there
// are between maxFrames/2 and maxFrames of them (12–24 fps over 15 s).
//
// Battery: low-ish resolution, no audio, and once the interval reaches
// [closeBetweenShotsMs] the camera is closed between shots instead of
// streaming a preview the whole time. Storage: frames are ~40 KB JPEGs in a
// per-session folder (≤ ~15 MB) that is deleted once the MP4 (~5 MB) is made.
//
// Frames are named by elapsed time, so a session restored after the app
// was closed carries on where it left off.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:gal/gal.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

const timelapseSeconds = 15;
const maxFrames = 360;
const _startIntervalMs = 1000;
const closeBetweenShotsMs = 8000;
const frameW = 576; // both multiples of 16 for the H.264 encoder
const frameH = 1024;
const _maskKey = 'monotask_timelapse_face_mask_v1';
const _channel = MethodChannel('monotask/timelapse');

/// Web has no encoder (and no reliable camera), so the feature is hidden.
bool get timelapseSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// The camera always records a focus session; the only choice is whether
/// (and how) the face is hidden in the clip.
enum FaceMask { none, orbi, blur }

extension FaceMaskLabel on FaceMask {
  String get label => switch (this) {
        FaceMask.none => '가리지 않기',
        FaceMask.orbi => 'Orbi 마스크',
        FaceMask.blur => '모자이크',
      };
}

FaceMask faceMaskFromName(String? n) =>
    FaceMask.values.firstWhere((m) => m.name == n, orElse: () => FaceMask.none);

Future<FaceMask> faceMaskPreferred() async =>
    faceMaskFromName((await SharedPreferences.getInstance()).getString(_maskKey));

Future<void> setFaceMaskPreferred(FaceMask m) async =>
    (await SharedPreferences.getInstance()).setString(_maskKey, m.name);

const orbiMaskAsset = 'assets/orbi/orbi_happy.png';

Future<Directory> _root() async {
  final docs = await getApplicationDocumentsDirectory();
  final d = Directory('${docs.path}/timelapse');
  if (!await d.exists()) await d.create(recursive: true);
  return d;
}

Future<Directory> _framesDir(String sessionId) async =>
    Directory('${(await _root()).path}/frames_$sessionId');

/// The finished clip for a session, if this device made one.
Future<File?> timelapseFile(String sessionId) async {
  if (!timelapseSupported) return null;
  final f = File('${(await _root()).path}/$sessionId.mp4');
  return await f.exists() ? f : null;
}

/// Session ids that have a finished clip on this device.
Future<Set<String>> timelapseIds() async {
  if (!timelapseSupported) return {};
  final out = <String>{};
  await for (final e in (await _root()).list()) {
    final name = e.uri.pathSegments.last;
    if (name.endsWith('.mp4')) out.add(name.substring(0, name.length - 4));
  }
  return out;
}

Future<void> deleteTimelapse(String sessionId) async {
  if (!timelapseSupported) return;
  final f = File('${(await _root()).path}/$sessionId.mp4');
  if (await f.exists()) await f.delete();
  final d = await _framesDir(sessionId);
  if (await d.exists()) await d.delete(recursive: true);
}

/// Saves the clip to the photo library (album "MonoTask").
Future<bool> saveTimelapseToGallery(File f) async {
  try {
    if (!await Gal.hasPermission(toAlbum: true)) {
      if (!await Gal.requestPermission(toAlbum: true)) return false;
    }
    await Gal.putVideo(f.path, album: 'MonoTask');
    return true;
  } catch (e) {
    debugPrint('save timelapse failed: $e');
    return false;
  }
}

Future<void> shareTimelapse(File f, {Rect? origin}) => SharePlus.instance.share(ShareParams(
      files: [XFile(f.path, mimeType: 'video/mp4')],
      text: 'MonoTask 집중 타임랩스',
      sharePositionOrigin: origin,
    ));

// ── Frame processing (runs in an isolate) ──────────────────────────────────

class _FrameJob {
  final String src;
  final String dst;
  final String stamp;
  final bool mirror;
  final FaceMask mask;
  final List<Rect> faces; // in the upright (EXIF-applied) photo's pixels
  final Uint8List? orbi;
  const _FrameJob(this.src, this.dst, this.stamp, this.mirror,
      {this.mask = FaceMask.none, this.faces = const [], this.orbi});
}

/// Covers each face: Orbi's head drawn over it, or a coarse mosaic.
void _maskFaces(img.Image im, _FrameJob job) {
  if (job.mask == FaceMask.none || job.faces.isEmpty) return;
  final orbi = job.mask == FaceMask.orbi && job.orbi != null ? img.decodePng(job.orbi!) : null;
  for (final f in job.faces) {
    if (job.mask == FaceMask.orbi && orbi != null) {
      // Square a bit larger than the face so hair and chin are covered too.
      final side = (math.max(f.width, f.height) * 2.1).round();
      final cx = f.center.dx.round(), cy = (f.center.dy - f.height * 0.05).round();
      img.compositeImage(im, orbi,
          dstX: cx - side ~/ 2, dstY: cy - side ~/ 2, dstW: side, dstH: side * orbi.height ~/ orbi.width);
    } else {
      final pad = math.max(f.width, f.height) * 0.25;
      final x = (f.left - pad).clamp(0, im.width - 1).round();
      final y = (f.top - pad * 1.4).clamp(0, im.height - 1).round();
      final w = (f.width + pad * 2).clamp(1, im.width - x).round();
      final h = (f.height + pad * 2.4).clamp(1, im.height - y).round();
      final region = img.copyCrop(im, x: x, y: y, width: w, height: h);
      final tiny = img.copyResize(region, width: math.max(1, w ~/ 10), interpolation: img.Interpolation.average);
      final block = img.copyResize(tiny, width: w, height: h, interpolation: img.Interpolation.nearest);
      img.compositeImage(im, block, dstX: x, dstY: y);
    }
  }
}

bool _processFrame(_FrameJob job) {
  final bytes = File(job.src).readAsBytesSync();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return false;
  var im = img.bakeOrientation(decoded);
  _maskFaces(im, job);
  // Center-crop to 9:16 portrait, then scale to the video size.
  const target = frameW / frameH;
  final ratio = im.width / im.height;
  if (ratio > target) {
    final w = (im.height * target).round();
    im = img.copyCrop(im, x: (im.width - w) ~/ 2, y: 0, width: w, height: im.height);
  } else if (ratio < target) {
    final h = (im.width / target).round();
    im = img.copyCrop(im, x: 0, y: (im.height - h) ~/ 2, width: im.width, height: h);
  }
  im = img.copyResize(im, width: frameW, height: frameH, interpolation: img.Interpolation.average);
  if (job.mirror) im = img.flipHorizontal(im);
  // Elapsed-time stamp in a navy pill, bottom left.
  final font = img.arial24;
  final tw = job.stamp.length * 13 + 28;
  const x = 24, y = frameH - 72;
  img.fillRect(im, x1: x, y1: y, x2: x + tw, y2: y + 40, radius: 20, color: img.ColorRgba8(30, 63, 143, 200));
  img.drawString(im, job.stamp, font: font, x: x + 14, y: y + 8, color: img.ColorRgb8(255, 255, 255));
  File(job.dst).writeAsBytesSync(img.encodeJpg(im, quality: 78));
  return true;
}

String _stamp(int ms) {
  final t = ms ~/ 1000;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t ~/ 3600)}:${two(t % 3600 ~/ 60)}:${two(t % 60)}';
}

// ── Recorder ───────────────────────────────────────────────────────────────

enum TimelapseStatus { off, starting, recording, paused, denied, error }

class _Frame {
  final int elapsedMs;
  final String path;
  const _Frame(this.elapsedMs, this.path);
}

class TimelapseRecorder extends ChangeNotifier with WidgetsBindingObserver {
  TimelapseRecorder._();
  static final instance = TimelapseRecorder._();

  TimelapseStatus status = TimelapseStatus.off;
  CameraController? controller;
  String? _sessionId;
  int _startTime = 0;
  int intervalMs = _startIntervalMs;
  final List<_Frame> _frames = [];
  Timer? _timer;
  bool _shooting = false;
  CameraDescription? _camera;
  bool _observing = false;
  FaceMask mask = FaceMask.none;
  FaceDetector? _detector;
  Uint8List? _orbiBytes;
  List<Rect> _lastFaces = const [];
  int _lastFacesAge = 0;

  int get frameCount => _frames.length;
  bool get active => status == TimelapseStatus.recording || status == TimelapseStatus.starting;
  String? get sessionId => _sessionId;

  /// Begins (or resumes, after an app restart) recording for a session.
  Future<void> start(String sessionId, int startTime, {FaceMask mask = FaceMask.none}) async {
    if (!timelapseSupported) return;
    if (_sessionId == sessionId && active) return;
    this.mask = mask;
    _lastFaces = const [];
    if (mask != FaceMask.none) {
      _detector ??= FaceDetector(options: FaceDetectorOptions(performanceMode: FaceDetectorMode.fast, minFaceSize: 0.08));
      if (mask == FaceMask.orbi && _orbiBytes == null) {
        _orbiBytes = (await rootBundle.load(orbiMaskAsset)).buffer.asUint8List();
      }
    }
    _sessionId = sessionId;
    _startTime = startTime;
    _frames.clear();
    intervalMs = _startIntervalMs;
    status = TimelapseStatus.starting;
    notifyListeners();
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }

    // Pick up frames from before an app restart.
    final dir = await _framesDir(sessionId);
    if (await dir.exists()) {
      await for (final e in dir.list()) {
        final m = RegExp(r'f_(\d+)\.jpg$').firstMatch(e.path);
        if (m != null) _frames.add(_Frame(int.parse(m.group(1)!), e.path));
      }
      _frames.sort((a, b) => a.elapsedMs.compareTo(b.elapsedMs));
      final elapsed = DateTime.now().millisecondsSinceEpoch - startTime;
      while (intervalMs * maxFrames ~/ 2 < elapsed) {
        intervalMs *= 2;
      }
    } else {
      await dir.create(recursive: true);
    }

    final ok = await _openCamera();
    if (_sessionId != sessionId) return;
    if (!ok) return;
    status = TimelapseStatus.recording;
    notifyListeners();
    _shoot();
  }

  Future<bool> _openCamera() async {
    try {
      if (_camera == null) {
        final cams = await availableCameras();
        if (cams.isEmpty) throw CameraException('none', 'No camera');
        _camera = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.front, orElse: () => cams.first);
      }
      final ctl = CameraController(_camera!, ResolutionPreset.high, enableAudio: false);
      await ctl.initialize();
      try {
        await ctl.setFlashMode(FlashMode.off);
      } catch (_) {}
      controller = ctl;
      notifyListeners();
      return true;
    } on CameraException catch (e) {
      debugPrint('timelapse camera failed: ${e.code} ${e.description}');
      final denied = e.code.contains('Denied') || e.code.contains('denied') || e.code.contains('Permission');
      status = denied ? TimelapseStatus.denied : TimelapseStatus.error;
      notifyListeners();
      return false;
    } catch (e) {
      debugPrint('timelapse camera failed: $e');
      status = TimelapseStatus.error;
      notifyListeners();
      return false;
    }
  }

  Future<void> _closeCamera() async {
    final c = controller;
    controller = null;
    notifyListeners();
    await c?.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    if (status != TimelapseStatus.recording) return;
    final elapsed = DateTime.now().millisecondsSinceEpoch - _startTime;
    final last = _frames.isEmpty ? -intervalMs : _frames.last.elapsedMs;
    final wait = (last + intervalMs - elapsed).clamp(0, intervalMs);
    // Closed between shots: reopen a little early so the shot is on time.
    final early = controller == null ? 1200 : 0;
    _timer = Timer(Duration(milliseconds: (wait - early).clamp(0, intervalMs)), _shoot);
  }

  Future<void> _shoot() async {
    if (status != TimelapseStatus.recording || _shooting) return;
    final sid = _sessionId!;
    _shooting = true;
    try {
      if (controller == null && !await _openCamera()) return;
      final ctl = controller!;
      final elapsed = DateTime.now().millisecondsSinceEpoch - _startTime;
      final shot = await ctl.takePicture();
      final dir = await _framesDir(sid);
      final dst = '${dir.path}/f_${elapsed.toString().padLeft(10, '0')}.jpg';
      final mirror = ctl.description.lensDirection == CameraLensDirection.front;
      final faces = await _detectFaces(shot.path);
      final ok = await compute(
        _processFrame,
        _FrameJob(shot.path, dst, _stamp(elapsed), mirror, mask: mask, faces: faces, orbi: _orbiBytes),
      );
      try {
        await File(shot.path).delete();
      } catch (_) {}
      if (_sessionId != sid) return;
      if (ok) {
        _frames.add(_Frame(elapsed, dst));
        if (_frames.length >= maxFrames) await _thin();
      }
      if (intervalMs >= closeBetweenShotsMs && status == TimelapseStatus.recording) await _closeCamera();
      notifyListeners();
    } catch (e) {
      debugPrint('timelapse shot failed: $e');
    } finally {
      _shooting = false;
      _schedule();
    }
  }

  /// Faces to hide in this shot. If detection misses (turned head, blur),
  /// keep covering where the face last was for a few shots, so a single
  /// miss never leaves the face showing.
  Future<List<Rect>> _detectFaces(String path) async {
    final d = _detector;
    if (mask == FaceMask.none || d == null) return const [];
    try {
      final found = await d.processImage(InputImage.fromFilePath(path));
      if (found.isNotEmpty) {
        _lastFaces = [for (final f in found) f.boundingBox];
        _lastFacesAge = 0;
        return _lastFaces;
      }
    } catch (e) {
      debugPrint('face detection failed: $e');
    }
    if (_lastFaces.isNotEmpty && ++_lastFacesAge <= 5) return _lastFaces;
    return const [];
  }

  /// Drop every other frame and double the interval.
  Future<void> _thin() async {
    final keep = <_Frame>[];
    for (var i = 0; i < _frames.length; i++) {
      if (i.isEven) {
        keep.add(_frames[i]);
      } else {
        try {
          await File(_frames[i].path).delete();
        } catch (_) {}
      }
    }
    _frames
      ..clear()
      ..addAll(keep);
    intervalMs *= 2;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_sessionId == null) return;
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      if (status == TimelapseStatus.recording) {
        status = TimelapseStatus.paused;
        _timer?.cancel();
        _closeCamera();
        notifyListeners();
      }
    } else if (state == AppLifecycleState.resumed && status == TimelapseStatus.paused) {
      status = TimelapseStatus.recording;
      notifyListeners();
      if (intervalMs < closeBetweenShotsMs) {
        _openCamera().then((_) => _schedule());
      } else {
        _schedule();
      }
    }
  }

  /// Turns recording off for this session and throws the frames away.
  Future<void> cancel() async {
    final sid = _sessionId;
    await _stop();
    if (sid != null) await deleteTimelapse(sid);
  }

  Future<List<_Frame>> _stop() async {
    _timer?.cancel();
    _timer = null;
    final frames = List<_Frame>.of(_frames);
    _frames.clear();
    _sessionId = null;
    status = TimelapseStatus.off;
    intervalMs = _startIntervalMs;
    await _closeCamera();
    notifyListeners();
    return frames;
  }

  /// Stops recording and builds the clip in the background. Progress and the
  /// result are published on [TimelapseRenders].
  Future<void> finish(String sessionId, {required bool keep}) async {
    if (_sessionId != sessionId) return;
    // Let an in-flight shot land.
    for (var i = 0; i < 40 && _shooting; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final frames = await _stop();
    if (!keep || frames.length < 2) {
      await deleteTimelapse(sessionId);
      return;
    }
    TimelapseRenders.instance._render(sessionId, frames.map((f) => f.path).toList());
  }
}

// ── Rendering ──────────────────────────────────────────────────────────────

enum RenderState { rendering, ready, failed }

class TimelapseRender {
  final RenderState state;
  final File? file;
  const TimelapseRender(this.state, [this.file]);
}

class TimelapseRenders extends ChangeNotifier {
  TimelapseRenders._();
  static final instance = TimelapseRenders._();
  final Map<String, TimelapseRender> _jobs = {};

  TimelapseRender? operator [](String sessionId) => _jobs[sessionId];

  /// Tries again with the frames still on disk (they're kept on failure).
  Future<void> retry(String sessionId) async {
    final d = await _framesDir(sessionId);
    if (!await d.exists()) return;
    final frames = <String>[];
    await for (final e in d.list()) {
      if (e.path.endsWith('.jpg')) frames.add(e.path);
    }
    frames.sort();
    if (frames.length >= 2) await _render(sessionId, frames);
  }

  Future<void> _render(String sessionId, List<String> frames) async {
    _jobs[sessionId] = const TimelapseRender(RenderState.rendering);
    notifyListeners();
    try {
      final out = '${(await _root()).path}/$sessionId.mp4';
      // Short sessions: don't stretch a handful of frames over 15 s.
      final seconds = (frames.length / 8).clamp(1.0, timelapseSeconds.toDouble());
      await _channel.invokeMethod<String>('encode', {
        'frames': frames,
        'output': out,
        'width': frameW,
        'height': frameH,
        'durationUs': (seconds * 1e6).round(),
      });
      final d = await _framesDir(sessionId);
      if (await d.exists()) await d.delete(recursive: true);
      _jobs[sessionId] = TimelapseRender(RenderState.ready, File(out));
    } catch (e) {
      debugPrint('timelapse encode failed: $e');
      _jobs[sessionId] = const TimelapseRender(RenderState.failed);
    }
    notifyListeners();
  }
}


/// Runs the frame pipeline on one photo (for tests and previews).
@visibleForTesting
bool processFrameForTest(String src, String dst, int elapsedMs, FaceMask mask, List<Rect> faces, Uint8List? orbi) =>
    _processFrame(_FrameJob(src, dst, _stamp(elapsedMs), false, mask: mask, faces: faces, orbi: orbi));
