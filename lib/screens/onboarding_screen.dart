// First-launch onboarding. It shows once, right after the splash:
//
//   0. Welcome      (Orbit blue, the three steps of the loop)
//   1. 01 집중      screenshot of 집중 준비
//   2. 02 정리      screenshot of the AI summary
//   3. 03 확인      screenshot of the 객관식 quiz
// The screenshots are real captures of the app, in assets/onboarding/.
//   4. Camera       ask for the camera and show your live preview
//
// Finishing or skipping saves a flag (services/onboarding.dart) and opens home.
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../app_info.dart';
import '../services/onboarding.dart';
import '../theme/themes.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/motion.dart';
import '../widgets/onboarding_parts.dart';

const _welcomePage = 0;
const _cameraPage = 4;

/// Same blue as the splash, so the welcome page carries straight on from it.
const _orbitBlue = Color(0xFF2350C8);

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pageController = PageController();
  int _page = _welcomePage;

  // Camera page state.
  CameraController? _camera;
  bool _askingForCamera = false;
  bool _cameraDenied = false;

  @override
  void dispose() {
    _pageController.dispose();
    _camera?.dispose();
    super.dispose();
  }

  void _goToPage(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  /// Opening the front camera is what makes the phone show its
  /// "allow camera?" prompt.
  Future<void> _askForCamera() async {
    setState(() => _askingForCamera = true);
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('none', 'No camera');
      final front = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } catch (error) {
      debugPrint('onboarding camera failed: $error');
      if (mounted) setState(() => _cameraDenied = true);
    } finally {
      if (mounted) setState(() => _askingForCamera = false);
    }
  }

  Future<void> _finish() async {
    await markOnboardingSeen();
    if (mounted) context.go('/');
  }

  void _onMainButton() {
    if (_page < _cameraPage) {
      _goToPage(_page + 1);
    } else if (_camera == null && !_cameraDenied) {
      _askForCamera();
    } else {
      _finish();
    }
  }

  String get _mainButtonLabel {
    if (_page == _welcomePage) return '시작하기';
    if (_page < _cameraPage) return '다음';
    if (_askingForCamera) return '기다려 주세요';
    if (_camera == null && !_cameraDenied) return '카메라 허용하기';
    return '홈으로 가기';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    final onWelcome = _page == _welcomePage;
    final isStepPage = _page > _welcomePage && _page < _cameraPage;
    final showLaterButton =
        _page == _cameraPage && _camera == null && !_cameraDenied;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: onWelcome || colors.text == Colors.white
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 420),
        color: onWelcome ? _orbitBlue : colors.bg,
        child: Material(
          type: MaterialType.transparency,
          child: SafeArea(
            child: Column(
              children: [
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 250),
                  opacity: isStepPage ? 1 : 0,
                  child: IgnorePointer(
                    ignoring: !isStepPage,
                    child: _TopBar(
                      currentStep: (_page - 1).clamp(0, 2),
                      onSkip: () => _goToPage(_cameraPage),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    onPageChanged: (page) => setState(() => _page = page),
                    children: [
                      const _WelcomePage(),
                      _StepPage(
                        panelColor: colors.primary,
                        screenshot: 'assets/onboarding/focus.png',
                        title: '집중하는 동안\n공부 모습을 남겨요',
                        body:
                            '세션이 끝나면 15초 타임랩스 영상이 돼요.\n얼굴은 모자이크로 가릴 수 있어요.',
                      ),
                      _StepPage(
                        panelColor: colors.tintStrong,
                        screenshot: 'assets/onboarding/summary.png',
                        title: '공부한 내용을\nAI가 짧게 정리해요',
                        body: '세션이 끝나면 노트를 적거나 사진을 올려요.\n핵심만 골라서 요약해 줘요.',
                      ),
                      _StepPage(
                        panelColor: colors.secondary,
                        screenshot: 'assets/onboarding/quiz.png',
                        title: '객관식 퀴즈로\n바로 확인해요',
                        body: '요약으로 문제를 만들어요.\n머리에 잘 남았는지 바로 알 수 있어요.',
                      ),
                      _CameraPage(camera: _camera, denied: _cameraDenied),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    scaled(20),
                    scaled(8),
                    scaled(20),
                    scaled(showLaterButton ? 4 : 16),
                  ),
                  child: OnboardingButton(
                    label: _mainButtonLabel,
                    onTap: _askingForCamera ? () {} : _onMainButton,
                    background: onWelcome ? colors.secondary : colors.primary,
                    foreground: onWelcome
                        ? colors.onSecondary
                        : colors.onPrimary,
                  ),
                ),
                if (showLaterButton)
                  Tap(
                    onTap: _finish,
                    child: Padding(
                      padding: EdgeInsets.all(scaled(12)),
                      child: Text(
                        '나중에 할게요',
                        style: TextStyle(
                          fontSize: scaled(15),
                          fontWeight: FontWeight.w700,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Top bar: step strip + 건너뛰기 ─────────────────────────────────────────

class _TopBar extends StatelessWidget {
  final int currentStep;
  final VoidCallback onSkip;
  const _TopBar({required this.currentStep, required this.onSkip});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(scaled(20), scaled(10), scaled(8), 0),
      child: Row(
        children: [
          StepStrip(current: currentStep),
          const Spacer(),
          Tap(
            onTap: onSkip,
            child: Padding(
              padding: EdgeInsets.all(scaled(12)),
              child: Text(
                '건너뛰기',
                style: TextStyle(
                  fontSize: scaled(15),
                  fontWeight: FontWeight.w700,
                  color: colors.textMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── 0. Welcome ─────────────────────────────────────────────────────────────

class _WelcomePage extends StatelessWidget {
  const _WelcomePage();

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: scaled(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: staggered([
          SizedBox(height: scaled(70)),
          Text(
            appName,
            style: TextStyle(
              fontFamily: 'Syne',
              fontVariations: const [FontVariation('wght', 800)],
              fontWeight: FontWeight.w800,
              fontSize: scaled(80),
              letterSpacing: -1.6,
              height: 1,
              color: Colors.white,
            ),
          ),
          SizedBox(height: scaled(20)),
          Text(
            '한 번에 하나만,\n깊게 집중해요.',
            style: TextStyle(
              fontSize: scaled(30),
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              height: 1.3,
              color: Colors.white,
            ),
          ),
          SizedBox(height: scaled(12)),
          Text(
            '집중하고, 정리하고, 확인하는\n세 단계로 공부해요.',
            style: TextStyle(
              fontSize: scaled(17),
              fontWeight: FontWeight.w600,
              height: 1.5,
              color: const Color(0xFFDCE6FF),
            ),
          ),
          SizedBox(height: scaled(36)),
          const _LoopBlocks(),
        ]),
      ),
    );
  }
}

/// Three big colour blocks: 01 집중 / 02 정리 / 03 확인.
class _LoopBlocks extends StatelessWidget {
  const _LoopBlocks();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    final blockColors = [Colors.white, colors.tintStrong, colors.secondary];
    return Row(
      children: [
        for (var index = 0; index < onboardingSteps.length; index++) ...[
          if (index > 0) SizedBox(width: scaled(8)),
          Expanded(
            child: Container(
              height: scaled(104),
              padding: EdgeInsets.all(scaled(14)),
              decoration: BoxDecoration(
                color: blockColors[index],
                borderRadius: BorderRadius.circular(kSharp),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '0${index + 1}',
                    style: stepNumberStyle(scaled(16), colors.onSecondary),
                  ),
                  Text(
                    onboardingSteps[index],
                    style: TextStyle(
                      fontSize: scaled(20),
                      fontWeight: FontWeight.w800,
                      color: colors.onSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ── 1–3. Step pages: a colour panel on top, text underneath ─────────────────

class _StepPage extends StatelessWidget {
  final Color panelColor;
  final String screenshot;
  final String title;
  final String body;
  const _StepPage({
    required this.panelColor,
    required this.screenshot,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return _PanelAndText(
      panel: ScreenshotPanel(color: panelColor, screenshot: screenshot),
      text: StepText(title: title, body: body),
    );
  }
}

/// Panel with the text right under it, sitting a little above the middle of
/// the page. On a short phone where they don't fit, the page scrolls instead.
class _PanelAndText extends StatelessWidget {
  final Widget panel;
  final Widget text;
  const _PanelAndText({required this.panel, required this.text});

  @override
  Widget build(BuildContext context) {
    final scaled = ScreenScale.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(scaled(20), scaled(14), scaled(20), 0),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.maxHeight - scaled(14),
          ),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                FadeSlideIn(child: panel),
                SizedBox(height: scaled(28)),
                FadeSlideIn(
                  index: 1,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      scaled(4),
                      0,
                      scaled(4),
                      scaled(20),
                    ),
                    child: text,
                  ),
                ),
                const Spacer(flex: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── 4. Camera ──────────────────────────────────────────────────────────────

class _CameraPage extends StatelessWidget {
  final CameraController? camera;
  final bool denied;
  const _CameraPage({required this.camera, required this.denied});

  @override
  Widget build(BuildContext context) {
    final String title;
    final String body;
    if (camera != null) {
      title = '준비됐어요!\n이렇게 기록돼요';
      body = '영상은 내 휴대폰에만 저장되고,\n얼굴은 언제든 가릴 수 있어요.';
    } else if (denied) {
      title = '카메라는 나중에\n켜도 괜찮아요';
      body = '설정 앱에서 Orbit의 카메라를 허용하면\n타임랩스를 만들 수 있어요.';
    } else {
      title = '마지막으로,\n카메라를 허용해 주세요';
      body = '타임랩스는 카메라가 있어야 만들 수 있어요.\n영상은 내 휴대폰에만 저장돼요.';
    }
    return _PanelAndText(
      panel: _CameraPanel(camera: camera),
      text: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        child: StepText(key: ValueKey(title), title: title, body: body),
      ),
    );
  }
}

/// Before permission: a dark block with a camera icon. After: your live
/// front-camera preview with a "REC" label, the way a focus session looks.
class _CameraPanel extends StatelessWidget {
  final CameraController? camera;
  const _CameraPanel({required this.camera});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    final controller = camera;
    return ClipRRect(
      borderRadius: BorderRadius.circular(scaled(16)),
      child: Container(
        height: scaled(340),
        color: colors.surfaceDark,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: controller == null
              ? Center(
                  key: const ValueKey('no-camera'),
                  child: Icon(
                    Icons.videocam_rounded,
                    size: scaled(64),
                    color: colors.primary,
                  ),
                )
              : Stack(
                  key: const ValueKey('camera'),
                  fit: StackFit.expand,
                  children: [
                    FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: 300,
                        height: 300 * controller.value.aspectRatio,
                        child: CameraPreview(controller),
                      ),
                    ),
                    Positioned(
                      left: scaled(12),
                      top: scaled(12),
                      child: const _RecLabel(),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _RecLabel extends StatelessWidget {
  const _RecLabel();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final scaled = ScreenScale.of(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: scaled(10),
        vertical: scaled(6),
      ),
      decoration: BoxDecoration(
        color: colors.secondary,
        borderRadius: BorderRadius.circular(scaled(8)),
      ),
      child: Text(
        'REC · 15초 영상',
        style: TextStyle(
          fontSize: scaled(13),
          fontWeight: FontWeight.w800,
          color: colors.onSecondary,
        ),
      ),
    );
  }
}
