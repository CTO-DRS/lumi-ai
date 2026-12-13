import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';

enum LumiClip {
  idle,
  greeting,
  attentive,
  thinking,
  writing,
  ready,
  processing,
  sleeping,
  error,
}

/// State animation cut from the owner-approved LUMI clips with the background
/// removed, so LUMI plays directly on the app's own sky. The Lottie files live
/// at assets/lumi_motion/*.json with matching transparent PNG posters; rebuild
/// both with tool/gen_lumi_frames.py + tool/make_lumi_lottie.py when a clip is
/// swapped (e.g. the enhanced desk video).
class LumiMotion extends StatelessWidget {
  const LumiMotion({
    super.key,
    required this.clip,
    required this.arabic,
    this.large = false,
    this.showLabel = true,
  });

  final LumiClip clip;
  final bool arabic;
  final bool large;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final label = switch (clip) {
      LumiClip.idle => arabic ? 'جاهز' : 'Ready',
      LumiClip.greeting => arabic ? 'أهلاً' : 'Hello',
      LumiClip.attentive => arabic ? 'منتبه' : 'Listening',
      LumiClip.thinking => arabic ? 'يفكّر' : 'Thinking',
      LumiClip.writing => arabic ? 'يشرح' : 'Explaining',
      LumiClip.ready => arabic ? 'تم الرد' : 'Reply ready',
      LumiClip.processing => arabic ? 'يقرأ' : 'Reading',
      LumiClip.sleeping => arabic ? 'يرتاح' : 'Resting',
      LumiClip.error => arabic ? 'تعثّر' : 'Stumbled',
    };
    final asset = 'assets/lumi_motion/${clip.name}';
    final still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: arabic ? 'Lumi AI، $label' : 'Lumi AI, $label',
      image: true,
      excludeSemantics: true,
      key: ValueKey('lumi-clip-${clip.name}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final targetWidth = large ? 230.0 : 148.0;
              final targetHeight = large ? 168.0 : 100.0;
              final availableWidth = constraints.hasBoundedWidth
                  ? constraints.maxWidth
                  : MediaQuery.sizeOf(context).width;
              final width = availableWidth < targetWidth
                  ? availableWidth
                  : targetWidth;
              final height = targetHeight * (width / targetWidth);
              return SizedBox(
                width: width,
                height: height,
                child: AnimatedSwitcher(
                  duration: still
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  reverseDuration: still
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: .985, end: 1).animate(animation),
                      child: child,
                    ),
                  ),
                  child: SizedBox.expand(
                    key: ValueKey('lumi-frame-${clip.name}'),
                    child: RepaintBoundary(
                      child: still
                          ? Image.asset(
                              '$asset.png',
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                              excludeFromSemantics: true,
                              errorBuilder: (_, _, _) => Image.asset(
                                'assets/lumi_face.png',
                                fit: BoxFit.contain,
                                excludeFromSemantics: true,
                              ),
                            )
                          : Lottie.asset(
                              '$asset.json',
                              fit: BoxFit.contain,
                              repeat: true,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, _, _) => Image.asset(
                                'assets/lumi_face.png',
                                fit: BoxFit.contain,
                                excludeFromSemantics: true,
                              ),
                            ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (showLabel) ...[
            const SizedBox(height: 2),
            Text(
              'Lumi AI · $label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                height: 1.3,
                fontWeight: FontWeight.w800,
                color: Color(0xFF113B59),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
