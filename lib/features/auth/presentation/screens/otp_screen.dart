import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import 'enter_name_screen.dart';
import '../widgets/footer_widget.dart';
import '../helpers/login_success_handler.dart';

import '../../../../core/helpers/toast_helper.dart';
import '../controllers/auth_controller.dart';
import '../models/auth_outcome.dart';
import '../../../session/presentation/controllers/session_controller.dart';

class OTPScreen extends StatefulWidget {
  final String contactInfo;
  final bool isEmail;

  const OTPScreen({super.key, required this.contactInfo, this.isEmail = false});

  @override
  State<OTPScreen> createState() => _OTPScreenState();
}

class _OTPScreenState extends State<OTPScreen> {
  static const _otpLength = 6;
  static const _resendDelay = 30;
  static final _otpDigits = RegExp(r'[0-9\u0660-\u0669\u06F0-\u06F9]');
  static final _localizedOtpDigits = RegExp(r'[\u0660-\u0669\u06F0-\u06F9]');

  final _otpController = TextEditingController();
  final _otpFocus = FocusNode();
  Timer? _timer;
  int _countdown = _resendDelay;
  bool _isResending = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _countdown = _resendDelay);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _countdown--);
      if (_countdown == 0) timer.cancel();
    });
  }

  Future<void> _handleResend() async {
    final authProvider = Get.find<AuthController>();
    if (_countdown > 0 || _isResending || authProvider.isLoading) return;
    setState(() => _isResending = true);

    final success = widget.isEmail
        ? (await authProvider.loginWithEmail(widget.contactInfo)).requiresOtp
        : await authProvider.sendOtp(widget.contactInfo);
    if (!mounted) return;
    setState(() => _isResending = false);

    if (success) {
      _otpController.clear();
      _startTimer();
    } else {
      ToastHelper.showErrorToast(
        message: authProvider.errorMessage ?? 'failed_to_resend_code'.tr,
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  Future<void> _handleVerifyOtp() async {
    final authProvider = Get.find<AuthController>();
    final otp = _otpController.text;
    if (_isResending || authProvider.isLoading || otp.length != _otpLength) {
      return;
    }

    AuthOutcome result;
    if (widget.isEmail) {
      result = await authProvider.verifyEmailOtp(widget.contactInfo, otp);
    } else {
      result = await authProvider.verifyOtp(widget.contactInfo, otp);
    }
    if (!mounted) return;

    final success = result.success;
    final isNewUser = result.isNewUser;

    if (success) {
      if (isNewUser) {
        // New user → go to profile setup (Enter Name)
        Get.off(() => const YourNameScreen());
      } else {
        // Existing user → go straight to home
        await completeLoginAndGoHome(Get.find<SessionController>());
      }
    } else {
      ToastHelper.showErrorToast(
        message: authProvider.errorMessage ?? 'invalid_otp'.tr,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    return Scaffold(
      body: Container(
        width: 1.sw,
        height: 1.sh,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff060912), Color(0xff111032)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 30.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: 20.h),
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 28.sp,
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.only(top: 40.h, bottom: 12.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'enter_verification_code'.tr,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 10.h),
                        Text(
                          'code_sent_via'.trParams({
                            'contact': widget.contactInfo,
                            'method': widget.isEmail ? 'email'.tr : 'sms'.tr,
                          }),
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 15.sp,
                          ),
                        ),
                        SizedBox(height: 40.h),
                        _buildOtpInput(),
                        SizedBox(height: 40.h),
                        _buildActions(),
                      ],
                    ),
                  ),
                ),
                if (!isKeyboardOpen) ...[
                  FooterWidget(),
                  SizedBox(height: 30.h),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActions() {
    return GetBuilder<AuthController>(
      builder: (auth) {
        final canResend = _countdown == 0 && !_isResending && !auth.isLoading;
        final resendColor = canResend
            ? const Color(0xff7247EF)
            : const Color(0xff31266A);

        return Column(
          children: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _otpController,
              builder: (context, value, _) {
                final canVerify =
                    value.text.length == _otpLength &&
                    !_isResending &&
                    !auth.isLoading;
                final isVerifying = auth.isLoading && !_isResending;
                final showGradient = canVerify || isVerifying;
                final shape = RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30.r),
                );
                return SizedBox(
                  width: double.infinity,
                  height: 55.h,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: shape,
                      gradient: showGradient
                          ? GradientHelper.primaryButton
                          : null,
                      color: showGradient ? null : const Color(0xFF565660),
                    ),
                    child: FixedButtonLayout(
                      child: TextButton(
                        onPressed: canVerify ? _handleVerifyOtp : null,
                        style: TextButton.styleFrom(
                          shape: shape,
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white70,
                          textStyle: TextStyle(
                            fontSize: 18.sp,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: isVerifying
                            ? const SizedBox.square(
                                dimension: 24,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : ButtonLabel('verify'.tr),
                      ),
                    ),
                  ),
                );
              },
            ),
            SizedBox(height: 30.h),
            FixedButtonLayout(
              child: TextButton(
                onPressed: canResend ? _handleResend : null,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white38,
                  backgroundColor: resendColor.withValues(alpha: 0.2),
                  disabledBackgroundColor: resendColor.withValues(alpha: 0.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20.r),
                    side: BorderSide(color: resendColor),
                  ),
                  textStyle: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: canResend ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                child: ButtonLabel(
                  _countdown > 0
                      ? 'resend_in'.trParams({
                          'time': '00:${_countdown.toString().padLeft(2, '0')}',
                        })
                      : 'resend_code'.tr,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOtpInput() {
    final digitStyle = TextStyle(
      color: Colors.white,
      fontSize: 24.sp,
      fontWeight: FontWeight.bold,
    );
    final inputStyle = digitStyle.copyWith(
      color: Colors.transparent,
      fontFamily: 'monospace',
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: 55.h,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cellWidth = constraints.maxWidth / _otpLength;
            final glyph = TextPainter(
              text: TextSpan(text: '0', style: inputStyle),
              textDirection: TextDirection.ltr,
              textScaler: MediaQuery.textScalerOf(context),
            )..layout();
            // Align the editable text's hit targets with the visual cells.
            final letterSpacing = cellWidth - glyph.width;
            glyph.dispose();

            return Stack(
              fit: StackFit.expand,
              children: [
                ExcludeSemantics(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([_otpController, _otpFocus]),
                    builder: (context, _) {
                      final value = _otpController.value;
                      final cursor = value.selection.extentOffset.clamp(
                        0,
                        _otpLength - 1,
                      );
                      return Row(
                        children: List.generate(_otpLength, (index) {
                          final digit = index < value.text.length
                              ? value.text[index]
                              : '';
                          final selected =
                              _otpFocus.hasFocus &&
                              index >= value.selection.start &&
                              index < value.selection.end;
                          final active =
                              _otpFocus.hasFocus &&
                              (index == cursor || selected);
                          return Expanded(
                            child: Container(
                              margin: EdgeInsets.symmetric(horizontal: 3.w),
                              decoration: BoxDecoration(
                                color: selected
                                    ? const Color(0x337247EF)
                                    : null,
                                borderRadius: BorderRadius.circular(15.r),
                                border: Border.all(
                                  color: active || digit.isNotEmpty
                                      ? const Color(0xFFB862E1)
                                      : const Color(0xFF31266A),
                                  width: active ? 2 : 1.5,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(digit, style: digitStyle),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ),
                Semantics(
                  label: 'enter_verification_code'.tr,
                  child: TextField(
                    controller: _otpController,
                    focusNode: _otpFocus,
                    showCursor: false,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    autocorrect: false,
                    maxLength: _otpLength,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(_otpDigits),
                      TextInputFormatter.withFunction((_, value) {
                        return value.copyWith(
                          text: value.text.replaceAllMapped(
                            _localizedOtpDigits,
                            (match) {
                              final digit = match[0]!.codeUnitAt(0);
                              final zero = digit >= 0x06F0 ? 0x06F0 : 0x0660;
                              return (digit - zero).toString();
                            },
                          ),
                        );
                      }),
                    ],
                    style: inputStyle.copyWith(letterSpacing: letterSpacing),
                    textAlignVertical: TextAlignVertical.center,
                    decoration: const InputDecoration(
                      counterText: '',
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
