import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../../core/themes/app_dark_colors.dart';
import '../../../core/widgets/settings_app_bar.dart';

const int payoutMinimumDiamonds = 6000;
const double payoutMinimumAmountUsd = 25;

// Temporary display rate until the withdrawal settings API is available.
const int payoutDiamondsPerDollar = 325;

String formatPayoutDiamonds(int amount) => NumberFormat.decimalPattern(
  Get.locale?.languageCode ?? 'en',
).format(amount);

String payoutInsufficientDiamondsMessage() => 'payout_insufficient_diamonds'
    .trParams({'minimum': formatPayoutDiamonds(payoutMinimumDiamonds)});

String payoutMoney(double amount, {int decimalDigits = 2}) =>
    NumberFormat.currency(
      locale: Get.locale?.languageCode ?? 'en',
      symbol: r'$',
      decimalDigits: decimalDigits,
    ).format(amount);

typedef PayoutDetail = ({Widget icon, String label, String value});

Future<T?> showPayoutForm<T>(
  BuildContext context,
  Widget form,
) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.black54,
  transitionDuration: const Duration(milliseconds: 300),
  pageBuilder: (context, animation, secondaryAnimation) => SafeArea(
    bottom: false,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Align(alignment: Alignment.bottomCenter, child: form),
    ),
  ),
  transitionBuilder: (context, animation, secondaryAnimation, child) =>
      SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
            .animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
        child: child,
      ),
);

class PayoutFormPage extends StatelessWidget {
  const PayoutFormPage({
    super.key,
    required this.title,
    required this.children,
  });
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: 1,
    heightFactor: .85,
    child: Material(
      color: context.shellSurface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: Container(
                  width: 56,
                  height: 6,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 56,
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: SettingsAppBar(
                  title: title,
                  backgroundColor: context.shellSurface,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...children],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PayoutField extends StatelessWidget {
  const PayoutField({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

class PayoutDetails extends StatelessWidget {
  const PayoutDetails({
    super.key,
    required this.rows,
    this.confirmation = false,
  });
  final List<PayoutDetail> rows;
  final bool confirmation;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    decoration: BoxDecoration(
      color: context.themedColor(const Color(0xFFF6F5F9), AppDarkColors.card),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              thickness: .6,
              indent: confirmation ? 32 : 34,
              color: context.themedColor(
                const Color(0xFFE7E5EC),
                AppDarkColors.border,
              ),
            ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: confirmation ? 7 : 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final secondary = context.themedColor(
                  const Color(0xFF4E4E5C),
                  AppDarkColors.textSecondary,
                );
                final label = Text(
                  rows[i].label,
                  style: TextStyle(
                    fontSize: confirmation ? 14 : 13,
                    height: confirmation ? null : 1.25,
                    color: secondary,
                  ),
                );
                final value = Text(
                  rows[i].value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: confirmation ? 14 : 13.5,
                    height: confirmation ? null : 1.25,
                    fontWeight: FontWeight.w700,
                    color: context.shellTextPrimary,
                  ),
                );
                return Row(
                  children: [
                    SizedBox(
                      width: confirmation ? 20 : 18,
                      height: confirmation ? 20 : 18,
                      child: IconTheme(
                        data: IconThemeData(
                          size: confirmation ? 20 : 18,
                          color: secondary,
                        ),
                        child: rows[i].icon,
                      ),
                    ),
                    SizedBox(width: confirmation ? 12 : 16),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * .45,
                      ),
                      child: label,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: value),
                  ],
                );
              },
            ),
          ),
        ],
      ],
    ),
  );
}

class PayoutButton extends StatelessWidget {
  const PayoutButton({
    super.key,
    required this.label,
    this.onPressed,
    this.busy = false,
    this.solid = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final bool solid;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(solid ? 14 : 40),
      color: solid ? const Color(0xFF6900C8) : null,
      gradient: solid ? null : GradientHelper.primaryButton,
    ),
    child: FixedButtonLayout(
      child: TextButton(
        onPressed: busy ? null : onPressed,
        style: TextButton.styleFrom(
          minimumSize: Size(double.infinity, solid ? 44 : 50),
          tapTargetSize: solid ? MaterialTapTargetSize.shrinkWrap : null,
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white60,
          splashFactory: NoSplash.splashFactory,
          overlayColor: Colors.transparent,
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: solid ? 10 : 12,
          ),
        ),
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : ButtonLabel(
                label,
                style: TextStyle(
                  fontSize: solid ? 18 : 20,
                  fontFamily: solid && Get.locale?.languageCode != 'ar'
                      ? 'Roboto'
                      : null,
                  height: solid ? 1.2 : null,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    ),
  );
}

Future<bool> confirmPayout(
  BuildContext context, {
  required bool bank,
  required List<PayoutDetail> rows,
}) async {
  FocusScope.of(context).unfocus();
  return await showDialog<bool>(
        context: context,
        barrierColor: Colors.black45,
        builder: (context) {
          final secondary = context.themedColor(
            const Color(0xFF50515E),
            AppDarkColors.textSecondary,
          );
          final fontFamily = Get.locale?.languageCode == 'ar' ? null : 'Roboto';
          return Dialog(
            alignment: Alignment.bottomCenter,
            insetPadding: const EdgeInsets.fromLTRB(12, 24, 12, 20),
            backgroundColor: context.shellSurface,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            clipBehavior: Clip.antiAlias,
            child: DefaultTextStyle.merge(
              style: TextStyle(fontFamily: fontFamily),
              child: Stack(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEBD7FF),
                            borderRadius: BorderRadius.circular(17),
                          ),
                          alignment: Alignment.center,
                          child: PayoutOutlineIcon(
                            bank ? PayoutIconType.bank : PayoutIconType.wallet,
                            size: 32,
                            color: const Color(0xFF8000D5),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          (bank
                                  ? 'payout_confirm_bank'
                                  : 'payout_confirm_request')
                              .tr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 21,
                            height: 1.2,
                            color: context.shellTextPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 290),
                          child: Text(
                            (bank
                                    ? 'payout_confirm_bank_message'
                                    : 'payout_confirm_message')
                                .tr,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.3,
                              color: secondary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        PayoutDetails(rows: rows, confirmation: true),
                        const SizedBox(height: 26),
                        Row(
                          children: [
                            Expanded(
                              child: FixedButtonLayout(
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: secondary,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 10,
                                    ),
                                    side: BorderSide(color: secondary, width: .8),
                                    shape: const StadiumBorder(),
                                    textStyle: TextStyle(
                                      fontFamily: fontFamily,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  onPressed: () => Navigator.pop(context, false),
                                  child: ButtonLabel('cancel'.tr),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(40),
                                  color: const Color(0xFF8000D5),
                                ),
                                child: FixedButtonLayout(
                                  child: TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      minimumSize: const Size(0, 44),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 10,
                                      ),
                                      shape: const StadiumBorder(),
                                      splashFactory: NoSplash.splashFactory,
                                      overlayColor: Colors.transparent,
                                      textStyle: TextStyle(
                                        fontFamily: fontFamily,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    onPressed: () => Navigator.pop(context, true),
                                    child: ButtonLabel('payout_confirm'.tr),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  PositionedDirectional(
                    top: 0,
                    end: 0,
                    child: IconButton(
                      tooltip: MaterialLocalizations.of(
                        context,
                      ).closeButtonTooltip,
                      onPressed: () => Navigator.pop(context, false),
                      icon: Icon(Icons.close, size: 24, color: secondary),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ) ??
      false;
}

enum PayoutIconType { bank, wallet, coins, identity, user }

class PayoutOutlineIcon extends StatelessWidget {
  const PayoutOutlineIcon(this.type, {super.key, this.size = 22, this.color});
  final PayoutIconType type;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _PayoutIconPainter(
        type,
        color ?? IconTheme.of(context).color ?? context.shellTextSecondary,
      ),
    ),
  );
}

class _PayoutIconPainter extends CustomPainter {
  const _PayoutIconPainter(this.type, this.color);
  final PayoutIconType type;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (type) {
      case PayoutIconType.bank:
        canvas.drawPath(
          Path()
            ..moveTo(3, 8)
            ..lineTo(12, 3)
            ..lineTo(21, 8)
            ..close(),
          paint,
        );
        canvas.drawLine(const Offset(4, 10), const Offset(20, 10), paint);
        for (final x in [6.0, 12.0, 18.0]) {
          canvas.drawLine(Offset(x, 12), Offset(x, 18), paint);
        }
        canvas.drawLine(const Offset(5, 20), const Offset(19, 20), paint);
        canvas.drawLine(const Offset(3, 22), const Offset(21, 22), paint);
      case PayoutIconType.wallet:
        canvas.drawPath(
          Path()
            ..moveTo(3, 8)
            ..lineTo(17, 4)
            ..quadraticBezierTo(20, 3, 20, 6)
            ..lineTo(20, 8),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(3, 8, 22, 22),
            const Radius.circular(2),
          ),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(16, 13, 24, 18),
            const Radius.circular(1.4),
          ),
          paint,
        );
        canvas.drawCircle(const Offset(18.5, 15.5), .6, Paint()..color = color);
      case PayoutIconType.coins:
        canvas.drawOval(const Rect.fromLTRB(12, 3, 23, 8), paint);
        canvas.drawLine(const Offset(12, 5.5), const Offset(12, 14), paint);
        canvas.drawLine(const Offset(23, 5.5), const Offset(23, 14), paint);
        canvas.drawArc(
          const Rect.fromLTRB(12, 7, 23, 12),
          0,
          3.141593,
          false,
          paint,
        );
        canvas.drawArc(
          const Rect.fromLTRB(12, 11, 23, 16),
          0,
          3.141593,
          false,
          paint,
        );
        canvas.drawOval(const Rect.fromLTRB(2, 11, 13, 16), paint);
        canvas.drawLine(const Offset(2, 13.5), const Offset(2, 20), paint);
        canvas.drawLine(const Offset(13, 13.5), const Offset(13, 20), paint);
        canvas.drawArc(
          const Rect.fromLTRB(2, 14, 13, 19),
          0,
          3.141593,
          false,
          paint,
        );
        canvas.drawArc(
          const Rect.fromLTRB(2, 17, 13, 22),
          0,
          3.141593,
          false,
          paint,
        );
      case PayoutIconType.identity:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(2, 5, 22, 20),
            const Radius.circular(1.5),
          ),
          paint,
        );
        canvas.drawCircle(const Offset(8, 11), 2, paint);
        canvas.drawPath(
          Path()
            ..moveTo(4.5, 17)
            ..quadraticBezierTo(4.5, 13.5, 8, 13.5)
            ..quadraticBezierTo(11.5, 13.5, 11.5, 17),
          paint,
        );
        for (final y in [9.0, 12.0, 15.0]) {
          canvas.drawLine(Offset(14, y), Offset(19, y), paint);
        }
      case PayoutIconType.user:
        canvas.drawCircle(const Offset(12, 7), 3.5, paint);
        canvas.drawPath(
          Path()
            ..moveTo(4, 21)
            ..lineTo(4, 19)
            ..quadraticBezierTo(4, 13, 12, 13)
            ..quadraticBezierTo(20, 13, 20, 19)
            ..lineTo(20, 21)
            ..close(),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(_PayoutIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
