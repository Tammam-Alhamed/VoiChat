import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/themes/app_dark_colors.dart';

Future<void> showProfileLikesDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (context) => const _ProfileLikesDialog(),
  );
}

class _ProfileLikesDialog extends StatelessWidget {
  const _ProfileLikesDialog();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final foreground = context.shellTextPrimary;

    return Dialog(
      backgroundColor: context.shellSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 18,
      insetPadding: const EdgeInsets.all(30),
      constraints: const BoxConstraints(maxWidth: 340),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(22)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final illustrationSize = width * .44;

          return Stack(
            children: [
              SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: width),
                  child: SizedBox(
                    width: width,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        width * .09,
                        16,
                        width * .19,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Transform.translate(
                            offset: Offset(width * .025, 0),
                            child: ExcludeSemantics(
                              child: CustomPaint(
                                size: Size.square(illustrationSize),
                                painter: const _LikesIllustration(),
                              ),
                            ),
                          ),
                          SizedBox(height: width * .038),
                          Text(
                            'profile_total_likes'.tr,
                            textAlign: TextAlign.center,
                            style: textTheme.headlineSmall?.copyWith(
                              color: foreground,
                            ),
                          ),
                          SizedBox(height: width * .031),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: width * .63),
                            child: Text(
                              'profile_total_likes_summary'.trParams({
                                'count': '—',
                              }),
                              textAlign: TextAlign.center,
                              style: textTheme.bodyLarge?.copyWith(
                                color: context.shellTextSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              PositionedDirectional(
                top: 5,
                end: 5,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.pop(context),
                  iconSize: 28,
                  icon: Icon(Icons.close_rounded, color: foreground),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LikesIllustration extends CustomPainter {
  const _LikesIllustration();

  static const _canvasSize = 500.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _canvasSize, size.height / _canvasSize);
    _paintPerson(canvas);
    _paintMainHeart(canvas);
    _paintOutlineHeart(canvas, const Offset(203, 54), -.35, 1);
    _paintOutlineHeart(canvas, const Offset(443, 294), .42, .88);
    canvas.restore();
  }

  void _paintPerson(Canvas canvas) {
    final outline = Paint()
      ..color = const Color(0xFF0753E6)
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 13;
    final head = Rect.fromCircle(center: const Offset(113, 265), radius: 85);
    final headFill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF9FCFF), Color(0xFF99BCFC)],
      ).createShader(head);

    canvas.drawOval(head, headFill);
    canvas.drawOval(head, outline);

    final torso = Path()
      ..moveTo(10, 478)
      ..cubicTo(16, 410, 58, 346, 124, 345)
      ..cubicTo(184, 349, 222, 336, 263, 293)
      ..cubicTo(279, 276, 296, 281, 291, 297)
      ..cubicTo(290, 311, 320, 301, 328, 301)
      ..cubicTo(352, 299, 345, 337, 279, 347)
      ..cubicTo(259, 374, 223, 399, 195, 408)
      ..cubicTo(188, 430, 185, 453, 185, 481);
    final torsoFill = Path.from(torso)
      ..quadraticBezierTo(107, 490, 10, 478)
      ..close();
    canvas.drawPath(
      torsoFill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-.7, -.1),
          end: Alignment.bottomRight,
          colors: [Color(0xFFF4F9FF), Color(0xFF83AAFB)],
        ).createShader(torso.getBounds()),
    );
    canvas.drawPath(torso, outline);
  }

  void _paintMainHeart(Canvas canvas) {
    final heart = Path()
      ..moveTo(346, 119)
      ..cubicTo(325, 88, 288, 78, 258, 94)
      ..cubicTo(222, 111, 208, 147, 224, 184)
      ..cubicTo(237, 217, 287, 258, 326, 279)
      ..cubicTo(340, 286, 351, 281, 365, 272)
      ..cubicTo(401, 246, 453, 205, 460, 169)
      ..cubicTo(468, 139, 446, 109, 418, 94)
      ..cubicTo(390, 79, 363, 94, 346, 119)
      ..close();

    canvas.drawPath(
      heart,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.38, -.74),
          radius: .9,
          colors: [Color(0xFFE9A1FB), Color(0xFFCE49F3), Color(0xFFAD00E5)],
          stops: [0, .62, 1],
        ).createShader(heart.getBounds()),
    );
  }

  void _paintOutlineHeart(
    Canvas canvas,
    Offset center,
    double angle,
    double scale,
  ) {
    final heart = Path()
      ..moveTo(0, -18)
      ..cubicTo(-18, -47, -47, -36, -46, -12)
      ..cubicTo(-45, 9, -18, 30, 0, 47)
      ..cubicTo(18, 30, 45, 9, 46, -12)
      ..cubicTo(47, -36, 18, -47, 0, -18)
      ..close();
    final outline = Paint()
      ..color = const Color(0xFFA400E1)
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 11;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.scale(scale);
    canvas.drawPath(heart, outline);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LikesIllustration oldDelegate) => false;
}
