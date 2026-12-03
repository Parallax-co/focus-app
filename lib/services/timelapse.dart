// Focus timelapse: the front camera records video for the whole focus
// session, and at the end it becomes a clip that lasts at most about 15
// seconds, however long the session was.
//
// Recording runs in short segments (about 90 s each). When a segment
// closes, frames are pulled out of it on our time grid (one every
// [TimelapseRecorder.intervalMs] of real time), masked and stamped, and the
// segment file is deleted, so storage stays small even for long sessions.
// We start with a frame every half second; whenever we hit [maxFrames],
// every other frame is dropped and the interval doubles, so the frames are
// always spread evenly over the whole session.
//
// Faces: on iOS the native side finds faces with Apple's Vision framework
// while it pulls the frames out (ML Kit's iOS build needs extra model
// bundles, and without them it crashes the app). Android uses ML Kit.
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
const timelapseFps = 24;
const maxFrames = timelapseSeconds * timelapseFps; // 360
const _startIntervalMs = 500;
const _segmentMs = 90 * 1000;
const _extractBatch = 24;
const frameW = 576; // both multiples of 16 for the H.264 encoder
const frameH = 1024;
const _maskKey = 'monotask_timelapse_face_mask_v1';
const _channel = MethodChannel('monotask/timelapse');

/// Web has no encoder (and no reliable camera), so the feature is hidden.
bool get timelapseSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// The camera always records a focus session; the only choice is whether
/// (and how) the face is hidden in the clip.
enum FaceMask { none, blur }

extension FaceMaskLabel on FaceMask {
  String get label => switch (this) {
    FaceMask.none => '가리지 않기',
    FaceMask.blur => '모자이크',
  };
}

/// Turns a saved name like 'blur' back into a [FaceMask].
FaceMask faceMaskFromName(String? name) {
  // The old Orbi mask was removed; people who picked it still want their
  // face hidden, so they get the mosaic.
  if (name == 'orbi') return FaceMask.blur;
  for (final mask in FaceMask.values) {
    if (mask.name == name) return mask;
  }
  return FaceMask.none;
}

Future<FaceMask> faceMaskPreferred() async {
  final prefs = await SharedPreferences.getInstance();
  return faceMaskFromName(prefs.getString(_maskKey));
}

Future<void> setFaceMaskPreferred(FaceMask mask) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_maskKey, mask.name);
}


/// The app's timelapse folder (created the first time it's needed).
Future<Directory> _root() async {
  final documents = await getApplicationDocumentsDirectory();
  final folder = Directory('${documents.path}/timelapse');
  if (!await folder.exists()) await folder.create(recursive: true);
  return folder;
}

/// Where a session's frames (JPEG pictures) are kept until the clip is made.
Future<Directory> _framesDir(String sessionId) async {
  final root = await _root();
  return Directory('${root.path}/frames_$sessionId');
}

Future<File> _clipFile(String sessionId) async {
  final root = await _root();
  return File('${root.path}/$sessionId.mp4');
}

/// The finished clip for a session, if this device made one.
Future<File?> timelapseFile(String sessionId) async {
  if (!timelapseSupported) return null;
  final clip = await _clipFile(sessionId);
  if (await clip.exists()) return clip;
  return null;
}

/// Session ids that have a finished clip on this device.
Future<Set<String>> timelapseIds() async {
  if (!timelapseSupported) return {};
  final sessionIds = <String>{};
  final root = await _root();
  await for (final entry in root.list()) {
    final fileName = entry.uri.pathSegments.last;
    if (fileName.endsWith('.mp4')) {
      // "abc123.mp4" -> "abc123"
      sessionIds.add(fileName.substring(0, fileName.length - '.mp4'.length));
    }
  }
  return sessionIds;
}

Future<void> deleteTimelapse(String sessionId) async {
  if (!timelapseSupported) return;
  final clip = await _clipFile(sessionId);
  if (await clip.exists()) await clip.delete();
  final framesFolder = await _framesDir(sessionId);
  if (await framesFolder.exists()) await framesFolder.delete(recursive: true);
}

/// Saves the clip to the photo library (album "Orbit").
Future<bool> saveTimelapseToGallery(File clip) async {
  try {
    if (!await Gal.hasPermission(toAlbum: true)) {
      if (!await Gal.requestPermission(toAlbum: true)) return false;
    }
    await Gal.putVideo(clip.path, album: 'Orbit');
    return true;
  } catch (e) {
    debugPrint('save timelapse failed: $e');
    return false;
  }
}

/// Opens the share menu. [origin] is where the menu points from on iPad.
Future<void> shareTimelapse(File clip, {Rect? origin}) {
  return SharePlus.instance.share(
    ShareParams(
      files: [XFile(clip.path, mimeType: 'video/mp4')],
      text: 'Orbit 집중 타임랩스',
      sharePositionOrigin: origin,
    ),
  );
}

// ── Frame processing (runs in an isolate) ──────────────────────────────────

/// Everything needed to turn one raw camera picture into a clip frame.
/// (It's a plain object so it can be sent to a background isolate.)
class _FrameJob {
  /// The raw picture to read.
  final String sourcePath;

  /// Where to write the finished frame.
  final String outputPath;

  /// The elapsed-time text drawn on the frame, like "00:25:10".
  final String stamp;

  /// Flip left-to-right, so the clip looks like a mirror.
  final bool mirror;
  final FaceMask mask;

  /// Faces, in the upright (EXIF-rotated) picture's pixels.
  final List<Rect> faces;

  const _FrameJob(
    this.sourcePath,
    this.outputPath,
    this.stamp,
    this.mirror, {
    this.mask = FaceMask.none,
    this.faces = const [],
  });
}

/// Covers each face with a coarse mosaic.
void _maskFaces(img.Image picture, _FrameJob job) {
  if (job.mask == FaceMask.none) return;
  for (final face in job.faces) {
    _pixelateFace(picture, face);
  }
}

/// Shrinks the face area to 1/10 size and blows it back up with big
/// square pixels: a mosaic.
void _pixelateFace(img.Image picture, Rect face) {
  final padding = math.max(face.width, face.height) * 0.25;
  final left = (face.left - padding).clamp(0, picture.width - 1).round();
  final top = (face.top - padding * 1.4).clamp(0, picture.height - 1).round();
  final width = (face.width + padding * 2)
      .clamp(1, picture.width - left)
      .round();
  final height = (face.height + padding * 2.4)
      .clamp(1, picture.height - top)
      .round();

  final region = img.copyCrop(
    picture,
    x: left,
    y: top,
    width: width,
    height: height,
  );
  final tiny = img.copyResize(
    region,
    width: math.max(1, width ~/ 10),
    interpolation: img.Interpolation.average,
  );
  final blocky = img.copyResize(
    tiny,
    width: width,
    height: height,
    interpolation: img.Interpolation.nearest,
  );
  img.compositeImage(picture, blocky, dstX: left, dstY: top);
}

/// Reads one raw picture, hides faces, crops it to 9:16, adds the time
/// stamp and saves it as a JPEG. Returns false if the picture can't be read.
bool _processFrame(_FrameJob job) {
  final bytes = File(job.sourcePath).readAsBytesSync();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return false;

  // Phones save pictures sideways with a "rotate me" note (EXIF);
  // bakeOrientation actually rotates the pixels.
  var picture = img.bakeOrientation(decoded);
  _maskFaces(picture, job);

  // Crop the middle to 9:16 portrait, then scale to the video size.
  const targetRatio = frameW / frameH;
  final ratio = picture.width / picture.height;
  if (ratio > targetRatio) {
    // Too wide: cut off the left and right.
    final newWidth = (picture.height * targetRatio).round();
    picture = img.copyCrop(
      picture,
      x: (picture.width - newWidth) ~/ 2,
      y: 0,
      width: newWidth,
      height: picture.height,
    );
  } else if (ratio < targetRatio) {
    // Too tall: cut off the top and bottom.
    final newHeight = (picture.width / targetRatio).round();
    picture = img.copyCrop(
      picture,
      x: 0,
      y: (picture.height - newHeight) ~/ 2,
      width: picture.width,
      height: newHeight,
    );
  }
  picture = img.copyResize(
    picture,
    width: frameW,
    height: frameH,
    interpolation: img.Interpolation.average,
  );
  if (job.mirror) picture = img.flipHorizontal(picture);

  // Elapsed-time stamp in a navy pill, bottom left.
  final pillWidth = job.stamp.length * 13 + 28;
  const pillLeft = 24;
  const pillTop = frameH - 72;
  img.fillRect(
    picture,
    x1: pillLeft,
    y1: pillTop,
    x2: pillLeft + pillWidth,
    y2: pillTop + 40,
    radius: 20,
    color: img.ColorRgba8(30, 63, 143, 200),
  );
  img.drawString(
    picture,
    job.stamp,
    font: img.arial24,
    x: pillLeft + 14,
    y: pillTop + 8,
    color: img.ColorRgb8(255, 255, 255),
  );

  File(job.outputPath).writeAsBytesSync(img.encodeJpg(picture, quality: 78));
  return true;
}

/// "HH:MM:SS" for the time stamp on each frame.
String _stamp(int elapsedMs) {
  final totalSeconds = elapsedMs ~/ 1000;
  final hours = totalSeconds ~/ 3600;
  final minutes = totalSeconds % 3600 ~/ 60;
  final seconds = totalSeconds % 60;
  return '${_twoDigits(hours)}:${_twoDigits(minutes)}:${_twoDigits(seconds)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

// ── Recorder ───────────────────────────────────────────────────────────────

enum TimelapseStatus { off, starting, recording, paused, denied, error }

class _Frame {
  final int elapsedMs;
  final String path;
  const _Frame(this.elapsedMs, this.path);
}

/// One recorded piece of video, with when it started and ended (ms since
/// the session started).
class _Segment {
  final String path;
  final int startMs;
  final int endMs;
  const _Segment(this.path, this.startMs, this.endMs);
}

/// Everything about one session's recording. Kept apart from the recorder
/// so a session that is still turning its last segment into frames never
/// mixes with the next one.
class _Run {
  final String sessionId;
  final int startTime;
  final FaceMask mask;
  final List<_Frame> frames = [];
  int intervalMs = _startIntervalMs;
  bool cancelled = false;
  List<Rect> lastFaces = const [];
  int lastFacesAge = 0;
  Future<void> work = Future<void>.value();
  _Run(this.sessionId, this.startTime, this.mask);

  int get elapsed => DateTime.now().millisecondsSinceEpoch - startTime;
}

/// The camera plugin mirrors the front camera's recording on iOS but not on
/// Android, so only Android frames are flipped to look like a mirror.
bool get _mirrorFrames => Platform.isAndroid;

class TimelapseRecorder extends ChangeNotifier with WidgetsBindingObserver {
  TimelapseRecorder._();
  static final instance = TimelapseRecorder._();

  TimelapseStatus status = TimelapseStatus.off;
  CameraController? controller;
  _Run? _run;
  CameraDescription? _camera;
  bool _observing = false;
  FaceDetector? _detector;

  // Current segment.
  Timer? _segTimer;
  int? _segStart;
  // Camera operations (open, close, start/stop recording) run one at a time.
  Future<void> _camOps = Future<void>.value();

  int get frameCount => _run?.frames.length ?? 0;
  int get intervalMs => _run?.intervalMs ?? _startIntervalMs;
  FaceMask get mask => _run?.mask ?? FaceMask.none;
  bool get active =>
      status == TimelapseStatus.recording || status == TimelapseStatus.starting;
  String? get sessionId => _run?.sessionId;

  /// Runs [operation] after every camera operation queued before it, so
  /// two of them never run at the same time.
  Future<void> _serial(Future<void> Function() operation) {
    final next = _camOps.then((_) => operation()).catchError((Object error) {
      debugPrint('timelapse camera op failed: $error');
    });
    _camOps = next;
    return next;
  }

  /// Begins (or resumes, after an app restart) recording for a session.
  Future<void> start(
    String sessionId,
    int startTime, {
    FaceMask mask = FaceMask.none,
  }) async {
    if (!timelapseSupported) return;
    if (_run?.sessionId == sessionId && active) return;
    final old = _run;
    if (old != null) {
      if (old.sessionId == sessionId) {
        // Same session (camera had failed or paused): keep its frames.
        await _stopCamera(old);
        await old.work;
      } else {
        await cancel();
      }
    }
    final run = _Run(sessionId, startTime, mask);
    _run = run;
    if (mask != FaceMask.none) {
      // iOS finds faces natively (Apple Vision); ML Kit only runs on Android.
      if (Platform.isAndroid) {
        _detector ??= FaceDetector(
          options: FaceDetectorOptions(
            performanceMode: FaceDetectorMode.fast,
            minFaceSize: 0.08,
          ),
        );
      }
    }
    status = TimelapseStatus.starting;
    notifyListeners();
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }

    // Pick up frames from before an app restart.
    final dir = await _framesDir(sessionId);
    if (await dir.exists()) {
      // Frame files are named like f_0000012500.jpg (12.5 s in).
      final frameName = RegExp(r'f_(\d+)\.jpg$');
      await for (final entry in dir.list()) {
        final match = frameName.firstMatch(entry.path);
        if (match != null) {
          final elapsedMs = int.parse(match.group(1)!);
          run.frames.add(_Frame(elapsedMs, entry.path));
        }
      }
      run.frames.sort((a, b) => a.elapsedMs.compareTo(b.elapsedMs));
      // Space frames out enough for the time that has already passed.
      final elapsed = run.elapsed;
      while (run.intervalMs * maxFrames ~/ 2 < elapsed) {
        run.intervalMs *= 2;
      }
    } else {
      await dir.create(recursive: true);
    }

    await _serial(() async {
      if (_run != run) return;
      if (!await _openCamera()) return;
      if (_run != run) return;
      status = TimelapseStatus.recording;
      notifyListeners();
      await _beginSegment(run);
    });
  }

  Future<bool> _openCamera() async {
    try {
      if (_camera == null) {
        final cameras = await availableCameras();
        if (cameras.isEmpty) throw CameraException('none', 'No camera');
        _camera = cameras.firstWhere(
          (camera) => camera.lensDirection == CameraLensDirection.front,
          orElse: () => cameras.first,
        );
      }
      // 720p, no sound: plenty for a 576×1024 clip and light on battery.
      final newController = CameraController(
        _camera!,
        ResolutionPreset.high,
        enableAudio: false,
        fps: 30,
        videoBitrate: 2500000,
      );
      await newController.initialize();
      try {
        await newController.lockCaptureOrientation(
          DeviceOrientation.portraitUp,
        );
      } catch (_) {
        // Some devices can't lock orientation; that's fine.
      }
      controller = newController;
      notifyListeners();
      return true;
    } on CameraException catch (error) {
      debugPrint('timelapse camera failed: ${error.code} ${error.description}');
      final code = error.code;
      final denied =
          code.contains('Denied') ||
          code.contains('denied') ||
          code.contains('Permission');
      status = denied ? TimelapseStatus.denied : TimelapseStatus.error;
      notifyListeners();
      return false;
    } catch (error) {
      debugPrint('timelapse camera failed: $error');
      status = TimelapseStatus.error;
      notifyListeners();
      return false;
    }
  }

  Future<void> _closeCamera() async {
    final oldController = controller;
    controller = null;
    notifyListeners();
    await oldController?.dispose();
  }

  /// Starts recording a new segment. Call inside [_serial].
  Future<void> _beginSegment(_Run run) async {
    final camera = controller;
    if (camera == null || _run != run || status != TimelapseStatus.recording) {
      return;
    }
    try {
      await camera.startVideoRecording();
      _segStart = run.elapsed;
      _segTimer?.cancel();
      _segTimer = Timer(const Duration(milliseconds: _segmentMs), () {
        _serial(() async {
          if (_run != run) return;
          await _endSegment(run);
          await _beginSegment(run);
        });
      });
    } catch (error) {
      debugPrint('timelapse recording failed to start: $error');
      status = TimelapseStatus.error;
      notifyListeners();
    }
  }

  /// Stops the current segment and queues it to be turned into frames.
  /// Call inside [_serial].
  Future<void> _endSegment(_Run run) async {
    _segTimer?.cancel();
    _segTimer = null;
    final start = _segStart;
    _segStart = null;
    final camera = controller;
    if (camera == null || start == null || !camera.value.isRecordingVideo) {
      return;
    }
    final end = run.elapsed;
    try {
      final file = await camera.stopVideoRecording();
      _queue(run, _Segment(file.path, start, end));
    } catch (error) {
      debugPrint('timelapse recording failed to stop: $error');
    }
  }

  /// Segments are turned into frames one after another, in order.
  void _queue(_Run run, _Segment segment) {
    run.work = run.work.then((_) => _processSegment(run, segment)).catchError((
      Object error,
    ) {
      debugPrint('timelapse segment failed: $error');
    });
  }

  /// Pulls frames out of a finished segment on the run's time grid, masks
  /// and stamps them, then deletes the segment.
  Future<void> _processSegment(_Run run, _Segment segment) async {
    Directory? rawFolder;
    try {
      if (run.cancelled) return;

      // Which moments (ms into the session) we want a frame for.
      var nextFrameMs = segment.startMs;
      if (run.frames.isNotEmpty) {
        nextFrameMs = run.frames.last.elapsedMs + run.intervalMs;
      }
      if (nextFrameMs < segment.startMs) nextFrameMs = segment.startMs;
      final frameTimes = <int>[];
      while (nextFrameMs < segment.endMs) {
        frameTimes.add(nextFrameMs);
        nextFrameMs += run.intervalMs;
      }
      if (frameTimes.isEmpty) return;

      final framesFolder = await _framesDir(run.sessionId);
      rawFolder = Directory('${framesFolder.path}/raw');
      if (!await rawFolder.exists()) await rawFolder.create(recursive: true);
      // On iOS the native code finds the faces while it pulls the frames out.
      final facesFromNative = run.mask != FaceMask.none && Platform.isIOS;

      // Ask the native code for the pictures, a batch at a time.
      for (
        var batchStart = 0;
        batchStart < frameTimes.length && !run.cancelled;
        batchStart += _extractBatch
      ) {
        final batchEnd = math.min(
          batchStart + _extractBatch,
          frameTimes.length,
        );
        final batch = frameTimes.sublist(batchStart, batchEnd);
        final results =
            await _channel.invokeListMethod<Object?>('extractFrames', {
              'video': segment.path,
              'dir': rawFolder.path,
              'offsetsMs': [for (final time in batch) time - segment.startMs],
              'maxSize': 1280,
              'faces': facesFromNative,
            }) ??
            const [];

        for (
          var index = 0;
          index < results.length && index < batch.length;
          index++
        ) {
          final result = results[index];
          final rawPath = result is Map ? result['path'] as String? : null;
          if (rawPath == null) continue;
          await _makeFrame(
            run,
            frameMs: batch[index],
            rawPath: rawPath,
            framesFolder: framesFolder,
            nativeFaces: facesFromNative && result is Map
                ? _rectsFrom(result['faces'])
                : null,
          );
          try {
            await File(rawPath).delete();
          } catch (_) {
            // Already gone; nothing to do.
          }
        }
      }
    } catch (error) {
      debugPrint('timelapse frames failed: $error');
    } finally {
      try {
        await File(segment.path).delete();
      } catch (_) {}
      try {
        if (rawFolder != null && await rawFolder.exists()) {
          await rawFolder.delete(recursive: true);
        }
      } catch (_) {}
    }
  }

  /// Turns one raw picture into a finished frame (unless it's too close to
  /// the last frame). [nativeFaces] is null when ML Kit should find the faces.
  Future<void> _makeFrame(
    _Run run, {
    required int frameMs,
    required String rawPath,
    required Directory framesFolder,
    required List<Rect>? nativeFaces,
  }) async {
    if (run.cancelled) return;
    final tooSoon =
        run.frames.isNotEmpty &&
        frameMs - run.frames.last.elapsedMs < run.intervalMs;
    if (tooSoon) return;

    final found = nativeFaces ?? await _mlkitFaces(run, rawPath);
    final faces = _withMemory(run, found);
    // Zero-padded, so the files sort in time order.
    final outputPath =
        '${framesFolder.path}/f_${frameMs.toString().padLeft(10, '0')}.jpg';
    // compute() runs the slow picture work on a background isolate,
    // so the app doesn't stutter.
    final ok = await compute(
      _processFrame,
      _FrameJob(
        rawPath,
        outputPath,
        _stamp(frameMs),
        _mirrorFrames,
        mask: run.mask,
        faces: faces,
      ),
    );
    if (ok && !run.cancelled) {
      run.frames.add(_Frame(frameMs, outputPath));
      if (run.frames.length >= maxFrames) await _thin(run);
      if (_run == run) notifyListeners();
    }
  }

  /// Faces sent from iOS as lists of [left, top, width, height].
  static List<Rect> _rectsFrom(Object? value) {
    if (value is! List) return const [];
    final rects = <Rect>[];
    for (final face in value) {
      if (face is List && face.length == 4) {
        final left = (face[0] as num).toDouble();
        final top = (face[1] as num).toDouble();
        final width = (face[2] as num).toDouble();
        final height = (face[3] as num).toDouble();
        rects.add(Rect.fromLTWH(left, top, width, height));
      }
    }
    return rects;
  }

  Future<List<Rect>> _mlkitFaces(_Run run, String path) async {
    final detector = _detector;
    if (run.mask == FaceMask.none || detector == null) return const [];
    try {
      final input = InputImage.fromFilePath(path);
      final found = await detector.processImage(input);
      return [for (final face in found) face.boundingBox];
    } catch (error) {
      debugPrint('face detection failed: $error');
      return const [];
    }
  }

  /// If detection misses (turned head, blur), keep covering where the face
  /// last was for a few frames, so a single miss never leaves it showing.
  List<Rect> _withMemory(_Run run, List<Rect> found) {
    if (run.mask == FaceMask.none) return const [];
    if (found.isNotEmpty) {
      run.lastFaces = found;
      run.lastFacesAge = 0;
      return found;
    }
    if (run.lastFaces.isEmpty) return const [];
    run.lastFacesAge++;
    if (run.lastFacesAge <= 10) return run.lastFaces;
    return const [];
  }

  /// Drop every other frame and double the interval.
  Future<void> _thin(_Run run) async {
    final kept = <_Frame>[];
    for (var index = 0; index < run.frames.length; index++) {
      if (index.isEven) {
        kept.add(run.frames[index]);
      } else {
        try {
          await File(run.frames[index].path).delete();
        } catch (_) {}
      }
    }
    run.frames.clear();
    run.frames.addAll(kept);
    run.intervalMs *= 2;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final run = _run;
    if (run == null) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      if (status == TimelapseStatus.recording) {
        status = TimelapseStatus.paused;
        notifyListeners();
        _serial(() async {
          await _endSegment(run);
          await _closeCamera();
        });
      }
    } else if (state == AppLifecycleState.resumed &&
        status == TimelapseStatus.paused) {
      _serial(() async {
        if (_run != run || status != TimelapseStatus.paused) return;
        if (!await _openCamera()) return;
        status = TimelapseStatus.recording;
        notifyListeners();
        await _beginSegment(run);
      });
    }
  }

  /// Turns recording off for this session and throws the frames away.
  Future<void> cancel() async {
    final run = _run;
    if (run == null) return;
    run.cancelled = true;
    await _stopCamera(run);
    await run.work;
    await deleteTimelapse(run.sessionId);
  }

  /// Ends the last segment, closes the camera and forgets the run.
  Future<void> _stopCamera(_Run run) async {
    await _serial(() async {
      await _endSegment(run);
      await _closeCamera();
    });
    if (_run == run) {
      _run = null;
      status = TimelapseStatus.off;
      notifyListeners();
    }
  }

  /// Stops recording and builds the clip in the background. Progress and the
  /// result are published on [TimelapseRenders].
  Future<void> finish(String sessionId, {required bool keep}) async {
    final run = _run;
    if (run == null || run.sessionId != sessionId) return;
    if (keep) TimelapseRenders.instance._markRendering(sessionId);
    await _stopCamera(run);
    // The last segment still has to become frames.
    await run.work;
    final frames = run.frames.map((frame) => frame.path).toList();
    if (!keep || frames.length < 2) {
      await deleteTimelapse(sessionId);
      TimelapseRenders.instance._forget(sessionId);
      return;
    }
    await TimelapseRenders.instance._render(sessionId, frames);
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

  void _markRendering(String sessionId) {
    _jobs[sessionId] = const TimelapseRender(RenderState.rendering);
    notifyListeners();
  }

  void _forget(String sessionId) {
    if (_jobs.remove(sessionId) != null) notifyListeners();
  }

  /// Tries again with the frames still on disk (they're kept on failure).
  Future<void> retry(String sessionId) async {
    final framesFolder = await _framesDir(sessionId);
    if (!await framesFolder.exists()) return;
    final frames = <String>[];
    await for (final entry in framesFolder.list()) {
      if (entry.path.endsWith('.jpg')) frames.add(entry.path);
    }
    frames.sort();
    if (frames.length >= 2) await _render(sessionId, frames);
  }

  Future<void> _render(String sessionId, List<String> frames) async {
    _jobs[sessionId] = const TimelapseRender(RenderState.rendering);
    notifyListeners();
    try {
      final clipPath = (await _clipFile(sessionId)).path;
      // Played at ~24 fps; short sessions give a shorter clip instead of
      // stretching a handful of frames over 15 s.
      final seconds = (frames.length / timelapseFps).clamp(
        2.0,
        timelapseSeconds.toDouble(),
      );
      await _channel.invokeMethod<String>('encode', {
        'frames': frames,
        'output': clipPath,
        'width': frameW,
        'height': frameH,
        'durationUs': (seconds * 1e6).round(),
      });
      final framesFolder = await _framesDir(sessionId);
      if (await framesFolder.exists()) {
        await framesFolder.delete(recursive: true);
      }
      _jobs[sessionId] = TimelapseRender(RenderState.ready, File(clipPath));
    } catch (error) {
      debugPrint('timelapse encode failed: $error');
      _jobs[sessionId] = const TimelapseRender(RenderState.failed);
    }
    notifyListeners();
  }
}

/// Runs the frame pipeline on one photo (for tests and previews).
@visibleForTesting
bool processFrameForTest(
  String sourcePath,
  String outputPath,
  int elapsedMs,
  FaceMask mask,
  List<Rect> faces,
) {
  final job = _FrameJob(
    sourcePath,
    outputPath,
    _stamp(elapsedMs),
    false,
    mask: mask,
    faces: faces,
  );
  return _processFrame(job);
}
