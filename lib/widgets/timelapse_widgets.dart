// Timelapse UI: the recording card on the focus screen, the looping player,
// the "만드는 중" placeholder, and the save/share buttons used on study-end
// and in the 기록 detail sheet.
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/timelapse.dart';
import '../theme/themes.dart';
import 'common.dart';
import '../utils/format.dart';

// ── Focus screen card ──────────────────────────────────────────────────────

class TimelapseFocusCard extends StatefulWidget {
  final ScreenScale scaled;
  final String sessionId;
  final int startTime;
  const TimelapseFocusCard({
    super.key,
    required this.scaled,
    required this.sessionId,
    required this.startTime,
  });

  @override
  State<TimelapseFocusCard> createState() => _TimelapseFocusCardState();
}

class _TimelapseFocusCardState extends State<TimelapseFocusCard>
    with SingleTickerProviderStateMixin {
  final _rec = TimelapseRecorder.instance;
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scaled = widget.scaled;
    final colors = context.colors;
    return ListenableBuilder(
      listenable: _rec,
      builder: (context, _) {
        final mine = _rec.sessionId == widget.sessionId;
        final status = mine ? _rec.status : TimelapseStatus.off;
        final isRecording =
            status == TimelapseStatus.recording ||
            status == TimelapseStatus.starting ||
            status == TimelapseStatus.paused;
        final faint = wordmarkColor.withValues(alpha: 0.6);

        final String title;
        final String sub;
        Color subColor = faint;
        switch (status) {
          case TimelapseStatus.recording:
            title = '타임랩스 녹화 중';
            sub =
                '영상으로 기록하고 있어요${_rec.mask == FaceMask.none ? '' : ' · ${_rec.mask.label}'}';
          case TimelapseStatus.starting:
            title = '카메라 준비 중…';
            sub = '잠시만 기다려 주세요';
          case TimelapseStatus.paused:
            title = '타임랩스 일시정지';
            sub = '앱으로 돌아오면 이어서 녹화해요';
          case TimelapseStatus.denied:
            title = '카메라 권한이 필요해요';
            sub = '설정에서 Orbit의 카메라를 허용해 주세요';
            subColor = colors.heat[2];
          case TimelapseStatus.error:
            title = '카메라를 열 수 없어요';
            sub = '다른 앱이 카메라를 쓰고 있는지 확인해 주세요';
            subColor = colors.heat[2];
          case TimelapseStatus.off:
            title = '카메라 준비 중…';
            sub = '잠시만 기다려 주세요';
        }

        final ctl = mine ? _rec.controller : null;
        final previewW = scaled(54), previewH = scaled(72);
        Widget preview;
        if (ctl != null &&
            ctl.value.isInitialized &&
            status == TimelapseStatus.recording) {
          // CameraPreview sizes itself to the sensor's aspect ratio; give it
          // a matching portrait box and let FittedBox cover the thumbnail.
          final aspectRatio = ctl.value.aspectRatio;
          preview = FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: 100,
              height: 100 * aspectRatio,
              child: CameraPreview(ctl),
            ),
          );
        } else if (isRecording) {
          // Paused or starting: a pause sign until the camera is back.
          preview = Center(
            child: Icon(
              Icons.pause_rounded,
              size: scaled(28),
              color: wordmarkColor.withValues(alpha: 0.7),
            ),
          );
        } else {
          preview = Center(
            child: Icon(
              Icons.videocam_rounded,
              size: scaled(24),
              color: wordmarkColor.withValues(alpha: 0.7),
            ),
          );
        }

        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          margin: EdgeInsets.only(bottom: scaled(10)),
          padding: EdgeInsets.all(scaled(12)),
          decoration: BoxDecoration(
            color: isRecording
                ? colors.primary.withValues(alpha: 0.22)
                : Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(kSharp),
            border: Border.all(
              color: isRecording
                  ? colors.primary.withValues(alpha: 0.55)
                  : Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(kSharp),
                child: Container(
                  width: previewW,
                  height: previewH,
                  color: Colors.black.withValues(alpha: 0.35),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 350),
                        child: KeyedSubtree(
                          key: ValueKey(ctl != null),
                          child: preview,
                        ),
                      ),
                      if (status == TimelapseStatus.recording)
                        Positioned(
                          top: scaled(6),
                          left: scaled(6),
                          child: FadeTransition(
                            opacity: Tween(begin: 1.0, end: 0.25).animate(
                              CurvedAnimation(
                                parent: _pulse,
                                curve: Curves.easeInOut,
                              ),
                            ),
                            child: Container(
                              width: scaled(8),
                              height: scaled(8),
                              decoration: const BoxDecoration(
                                color: Color(0xFFFF5A5F),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: scaled(12)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(
                        title,
                        key: ValueKey(title),
                        style: TextStyle(
                          fontSize: scaled(14),
                          fontWeight: FontWeight.w700,
                          color: wordmarkColor,
                        ),
                      ),
                    ),
                    SizedBox(height: scaled(3)),
                    Text(
                      sub,
                      style: TextStyle(
                        fontSize: scaled(11),
                        color: subColor,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: scaled(8)),
              // Locked for the whole session: chosen before starting.
              Icon(
                Icons.lock_rounded,
                size: scaled(16),
                color: wordmarkColor.withValues(alpha: 0.35),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Player ─────────────────────────────────────────────────────────────────

class TimelapsePlayer extends StatefulWidget {
  final File file;
  final double height;
  const TimelapsePlayer({super.key, required this.file, required this.height});

  @override
  State<TimelapsePlayer> createState() => _TimelapsePlayerState();
}

class _TimelapsePlayerState extends State<TimelapsePlayer> {
  late final VideoPlayerController _c = VideoPlayerController.file(widget.file);
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _c
        .initialize()
        .then((_) async {
          await _c.setLooping(true);
          await _c.setVolume(0);
          await _c.play();
          if (mounted) setState(() => _ready = true);
        })
        .catchError((Object e) {
          debugPrint('timelapse player failed: $e');
        });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final height = widget.height;
    final width = height * frameW / frameH;
    return GestureDetector(
      onTap: () {
        if (!_ready) return;
        setState(() => _c.value.isPlaying ? _c.pause() : _c.play());
      },
      onLongPress: () => showTimelapseFullscreen(context, widget.file),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: width,
          height: height,
          color: colors.primaryDark,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedOpacity(
                opacity: _ready ? 1 : 0,
                duration: const Duration(milliseconds: 400),
                child: _ready ? VideoPlayer(_c) : const SizedBox(),
              ),
              if (!_ready)
                const Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white54,
                  ),
                ),
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timelapse_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                      SizedBox(width: 4),
                      Text(
                        '타임랩스',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_ready)
                ValueListenableBuilder(
                  valueListenable: _c,
                  builder: (_, v, _) => AnimatedOpacity(
                    opacity: v.isPlaying ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Center(
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                ),
              if (_ready)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: VideoProgressIndicator(
                    _c,
                    allowScrubbing: false,
                    padding: EdgeInsets.zero,
                    colors: VideoProgressColors(
                      playedColor: Colors.white,
                      bufferedColor: Colors.white24,
                      backgroundColor: Colors.white10,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showTimelapseFullscreen(BuildContext context, File file) =>
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'close',
      barrierColor: const Color.fromRGBO(0, 0, 0, 0.92),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, _) => Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            Center(
              child: LayoutBuilder(
                builder: (_, box) =>
                    TimelapsePlayer(file: file, height: box.maxHeight * 0.82),
              ),
            ),
            Positioned(
              top: 54,
              right: 20,
              child: GestureDetector(
                onTap: () => Navigator.of(ctx).pop(),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    color: Color.fromRGBO(255, 255, 255, 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 22),
                ),
              ),
            ),
          ],
        ),
      ),
    );

// ── "만드는 중" placeholder ────────────────────────────────────────────────

class TimelapseRendering extends StatefulWidget {
  final double height;
  final bool failed;
  final VoidCallback? onRetry;
  const TimelapseRendering({
    super.key,
    required this.height,
    this.failed = false,
    this.onRetry,
  });

  @override
  State<TimelapseRendering> createState() => _TimelapseRenderingState();
}

class _TimelapseRenderingState extends State<TimelapseRendering>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final height = widget.height;
    final width = height * frameW / frameH;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors.primary, colors.primaryDark],
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            widget.failed
                ? Icon(
                    Icons.error_outline_rounded,
                    size: height * 0.16,
                    color: Colors.white,
                  )
                : SizedBox(
                    width: height * 0.12,
                    height: height * 0.12,
                    child: const CircularProgressIndicator(
                      strokeWidth: 4,
                      color: Colors.white,
                    ),
                  ),
            const SizedBox(height: 12),
            Text(
              widget.failed ? '영상을 만들지 못했어요' : '타임랩스를\n만드는 중이에요',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            if (widget.failed)
              Tap(
                onTap: widget.onRetry,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    '다시 시도',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                width: width * 0.5,
                height: 4,
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => CustomPaint(painter: _SweepBar(_c.value)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SweepBar extends CustomPainter {
  final double t;
  _SweepBar(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final corner = Radius.circular(size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, corner),
      Paint()..color = Colors.white24,
    );
    final stripeWidth = size.width * 0.35;
    final stripeLeft =
        (size.width + stripeWidth) * Curves.easeInOut.transform(t) -
        stripeWidth;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, corner));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(stripeLeft, 0, stripeWidth, size.height),
        corner,
      ),
      Paint()..color = Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SweepBar old) => old.t != t;
}

// ── Save / share ───────────────────────────────────────────────────────────

class TimelapseActions extends StatefulWidget {
  final File file;
  const TimelapseActions({super.key, required this.file});
  @override
  State<TimelapseActions> createState() => _TimelapseActionsState();
}

class _TimelapseActionsState extends State<TimelapseActions> {
  bool _saved = false;
  bool _saving = false;

  Future<void> _save() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);
    final saved = await saveTimelapseToGallery(widget.file);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _saved = saved;
    });
    if (!saved) showAlert(context, '저장하지 못했어요', '사진 접근 권한을 허용했는지 확인해 주세요.');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    Widget btn({
      required IconData icon,
      required String label,
      required bool primary,
      required VoidCallback onTap,
    }) => Expanded(
      child: Tap(
        activeOpacity: 0.85,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: EdgeInsets.symmetric(vertical: scaled(13)),
          decoration: BoxDecoration(
            color: primary ? colors.primary : colors.primarySoft,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (c, a) =>
                    ScaleTransition(scale: a, child: c),
                child: Icon(
                  icon,
                  key: ValueKey(icon),
                  size: scaled(17),
                  color: primary ? colors.onPrimary : colors.primary,
                ),
              ),
              SizedBox(width: scaled(6)),
              Text(
                label,
                style: TextStyle(
                  fontSize: scaled(13),
                  fontWeight: FontWeight.w700,
                  color: primary ? colors.onPrimary : colors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      children: [
        btn(
          icon: _saved ? Icons.check_rounded : Icons.download_rounded,
          label: _saved ? '앨범에 저장됨' : (_saving ? '저장 중…' : '앨범에 저장'),
          primary: true,
          onTap: _save,
        ),
        SizedBox(width: scaled(8)),
        Expanded(
          child: Builder(
            builder: (bctx) => Tap(
              activeOpacity: 0.85,
              onTap: () {
                final box = bctx.findRenderObject() as RenderBox?;
                final origin = box == null
                    ? null
                    : box.localToGlobal(Offset.zero) & box.size;
                shareTimelapse(widget.file, origin: origin);
              },
              child: Container(
                padding: EdgeInsets.symmetric(vertical: scaled(13)),
                decoration: BoxDecoration(
                  color: colors.primarySoft,
                  borderRadius: BorderRadius.circular(kSharp),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.ios_share_rounded,
                      size: scaled(17),
                      color: colors.primary,
                    ),
                    SizedBox(width: scaled(6)),
                    Text(
                      '공유하기',
                      style: TextStyle(
                        fontSize: scaled(13),
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Study-end card ─────────────────────────────────────────────────────────

/// Shows the clip for [sessionId] as it renders, then plays it.
class TimelapseResultCard extends StatelessWidget {
  final String sessionId;
  const TimelapseResultCard({super.key, required this.sessionId});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    return ListenableBuilder(
      listenable: TimelapseRenders.instance,
      builder: (context, _) {
        final job = TimelapseRenders.instance[sessionId];
        if (job == null) return const SizedBox.shrink();
        final height = scaled(300).clamp(220.0, 380.0);
        final Widget media = switch (job.state) {
          RenderState.ready => TimelapsePlayer(
            key: const ValueKey('play'),
            file: job.file!,
            height: height,
          ),
          RenderState.rendering => TimelapseRendering(
            key: const ValueKey('wait'),
            height: height,
          ),
          RenderState.failed => TimelapseRendering(
            key: const ValueKey('fail'),
            height: height,
            failed: true,
            onRetry: () => TimelapseRenders.instance.retry(sessionId),
          ),
        };
        return Container(
          margin: EdgeInsets.only(top: scaled(16)),
          padding: EdgeInsets.all(scaled(18)),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(kSharp),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.timelapse_rounded,
                    size: scaled(16),
                    color: colors.primary,
                  ),
                  SizedBox(width: scaled(6)),
                  Text(
                    '오늘의 집중 타임랩스',
                    style: TextStyle(
                      fontSize: scaled(11),
                      color: colors.textFaint,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
              SizedBox(height: scaled(14)),
              Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 450),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(
                      scale: Tween(begin: 0.96, end: 1.0).animate(a),
                      child: c,
                    ),
                  ),
                  child: media,
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
                child: job.state == RenderState.ready
                    ? Padding(
                        padding: EdgeInsets.only(top: scaled(14)),
                        child: TimelapseActions(file: job.file!),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── 기록 detail section ───────────────────────────────────────────────────

/// Loads this device's clip for a session (or a running render) and shows it
/// with save/share. Renders nothing when there is none.
class TimelapseHistorySection extends StatefulWidget {
  final String sessionId;
  final Widget Function(Widget body) wrap;
  const TimelapseHistorySection({
    super.key,
    required this.sessionId,
    required this.wrap,
  });

  @override
  State<TimelapseHistorySection> createState() =>
      _TimelapseHistorySectionState();
}

class _TimelapseHistorySectionState extends State<TimelapseHistorySection> {
  File? _file;

  @override
  void initState() {
    super.initState();
    timelapseFile(widget.sessionId).then((f) {
      if (mounted) setState(() => _file = f);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return ListenableBuilder(
      listenable: TimelapseRenders.instance,
      builder: (context, _) {
        final job = TimelapseRenders.instance[widget.sessionId];
        final file = job?.state == RenderState.ready ? job!.file : _file;
        final height = scaled(320).clamp(220.0, 400.0);
        Widget? media;
        if (file != null) {
          media = TimelapsePlayer(file: file, height: height);
        } else if (job?.state == RenderState.rendering) {
          media = TimelapseRendering(height: height);
        }
        if (media == null) return const SizedBox.shrink();
        return widget.wrap(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: media),
              if (file != null) ...[
                SizedBox(height: scaled(12)),
                TimelapseActions(file: file),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Focus screen's main view: the live front camera, big, in a sharp frame,
/// with tags laid over it. Falls back to [fallback] while the camera is
/// starting, paused, or unavailable.
class FocusCameraView extends StatelessWidget {
  final String sessionId;
  final Widget fallback;
  final Widget? topRight;
  final Widget? bottomLeft;
  const FocusCameraView({
    super.key,
    required this.sessionId,
    required this.fallback,
    this.topRight,
    this.bottomLeft,
  });

  @override
  Widget build(BuildContext context) {
    final rec = TimelapseRecorder.instance;
    return ListenableBuilder(
      listenable: rec,
      builder: (context, _) {
        final ctl = rec.sessionId == sessionId ? rec.controller : null;
        final live =
            ctl != null &&
            ctl.value.isInitialized &&
            rec.status == TimelapseStatus.recording;
        return ClipRRect(
          borderRadius: BorderRadius.circular(kSharp),
          child: Container(
            color: const Color(0xFF0B1028),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  child: live
                      ? SizedBox.expand(
                          key: const ValueKey('cam'),
                          child: FittedBox(
                            fit: BoxFit.cover,
                            clipBehavior: Clip.hardEdge,
                            // previewSize is landscape (w > h); the preview
                            // is shown upright, so swap it for the box.
                            child: SizedBox(
                              width: ctl.value.previewSize?.height ?? 300,
                              height: ctl.value.previewSize?.width ?? 400,
                              child: CameraPreview(ctl),
                            ),
                          ),
                        )
                      : KeyedSubtree(
                          key: const ValueKey('fallback'),
                          child: fallback,
                        ),
                ),
                if (topRight != null)
                  Positioned(top: 12, right: 12, child: topRight!),
                if (bottomLeft != null)
                  Positioned(left: 12, bottom: 12, child: bottomLeft!),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Small "● 타임랩스 녹화 중" status pill for the focus screen's top bar.
class TimelapseStatusPill extends StatelessWidget {
  final String sessionId;
  const TimelapseStatusPill({super.key, required this.sessionId});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rec = TimelapseRecorder.instance;
    return ListenableBuilder(
      listenable: rec,
      builder: (context, _) {
        final status = rec.sessionId == sessionId
            ? rec.status
            : TimelapseStatus.off;
        final (label, dot) = switch (status) {
          TimelapseStatus.recording => ('타임랩스 녹화 중', const Color(0xFFE5484D)),
          TimelapseStatus.paused => ('타임랩스 일시정지', colors.textFaint),
          TimelapseStatus.denied => ('카메라 권한이 필요해요', colors.danger),
          TimelapseStatus.error => ('카메라를 열 수 없어요', colors.danger),
          _ => ('카메라 준비 중…', colors.textFaint),
        };
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colors.text,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
