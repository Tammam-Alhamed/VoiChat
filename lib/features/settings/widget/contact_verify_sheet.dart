import 'dart:async';
import 'dart:convert';

import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../../app/di/injection_container.dart';
import '../../../core/country_helper.dart';
import '../../../core/utils/api_status.dart';
import '../../../core/widgets/phone_country_picker_sheet.dart';
import '../../session/presentation/controllers/session_controller.dart';
import '../state/account_setting_provider.dart';

/// Account settings sheet to change the phone number or add an email.
/// Step 1: type the new value → "Send code". Step 2: type the code that
/// arrived (WhatsApp for phone, inbox for email) → "Verify". Same look as
/// the previous edit sheet.
class ContactVerifySheet extends StatefulWidget {
  final bool isPhone;
  final String? initialValue;

  const ContactVerifySheet({
    super.key,
    required this.isPhone,
    this.initialValue,
  });

  static Future<void> show(
    BuildContext context, {
    required bool isPhone,
    String? initialValue,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          ContactVerifySheet(isPhone: isPhone, initialValue: initialValue),
    );
  }

  @override
  State<ContactVerifySheet> createState() => _ContactVerifySheetState();
}

class _ContactVerifySheetState extends State<ContactVerifySheet> {
  static const _resendSeconds = 60;
  static final _countryLookup = Uri.https('api.country.is', '/');
  static final _internationalNumber = RegExp(r'^\+[1-9][0-9]{6,14}$');
  static final _localizedDigits = RegExp(r'[\u0660-\u0669\u06F0-\u06F9]');
  static final _phoneSeparators = RegExp(r'[\s().-]');

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _valueCtrl = TextEditingController(
    text: widget.initialValue ?? '',
  );
  final TextEditingController _codeCtrl = TextEditingController();

  bool _codeSent = false;
  bool _phoneInputChanged = false;
  Country? _phoneCountry;
  String? _phoneSendErrorKey;
  String _sentTo = '';
  int _resendIn = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!widget.isPhone) return;

    final userCountry = Get.find<SessionController>().session?.user?.country;
    final deviceCountry =
        WidgetsBinding.instance.platformDispatcher.locale.countryCode;
    final preferred =
        _countryForCode(userCountry) ?? _countryForCode(deviceCountry);
    final initial = _normalizePhone(_valueCtrl.text);
    if (initial.isEmpty) {
      _phoneCountry = preferred;
      unawaited(_selectCountryFromIp());
      return;
    }

    // Older accounts may store an international number without the leading +.
    final number = initial.startsWith('+') ? initial : '+$initial';
    _phoneCountry = _countryForPhone(number, preferred);
    final dial = _phoneCountry?.dial;
    _valueCtrl.text = dial == null ? number : number.substring(dial.length);
  }

  Country? _countryForCode(String? code) {
    final normalized = code?.trim().toUpperCase();
    for (final country in CountryHelper.countries) {
      if (country.code == normalized) return country;
    }
    return null;
  }

  Country? _countryForPhone(String number, Country? preferred) {
    Country? longestMatch;
    for (final country in CountryHelper.countries) {
      if (!number.startsWith(country.dial)) continue;
      if (longestMatch == null ||
          country.dial.length > longestMatch.dial.length) {
        longestMatch = country;
      }
    }
    final dial = longestMatch?.dial;
    if (preferred != null && preferred.dial == dial) return preferred;
    if (dial == '+1') return _countryForCode('US');
    return longestMatch;
  }

  Future<void> _selectCountryFromIp() async {
    try {
      final response = await sl<http.Client>()
          .get(_countryLookup)
          .timeout(const Duration(seconds: 4));
      if (!mounted || _phoneInputChanged || response.statusCode != 200) return;
      final body = jsonDecode(response.body);
      if (body is! Map || body['country'] is! String) return;
      final country = _countryForCode(body['country'] as String);
      if (country != null) setState(() => _phoneCountry = country);
    } catch (_) {
      // The form already has a locale/account fallback and a manual picker.
    }
  }

  Future<void> _openPhoneCountryPicker() async {
    _phoneInputChanged = true;
    FocusScope.of(context).unfocus();
    final country = await PhoneCountryPickerSheet.show(
      context,
      selected: _phoneCountry,
    );
    if (!mounted || country == null) return;

    final number = _normalizePhone(_valueCtrl.text);
    final currentDial = number.startsWith('+')
        ? _countryForPhone(number, _phoneCountry)?.dial
        : null;
    if (currentDial != null) {
      _valueCtrl.text = number.substring(currentDial.length);
    }
    setState(() {
      _phoneCountry = country;
      _phoneSendErrorKey = null;
    });
  }

  String _normalizePhone(String value) {
    final digits = value.replaceAll(_phoneSeparators, '').replaceAllMapped(
      _localizedDigits,
      (match) {
        final digit = match[0]!.codeUnitAt(0);
        final zero = digit >= 0x06F0 ? 0x06F0 : 0x0660;
        return (digit - zero).toString();
      },
    );
    return digits.startsWith('00') ? '+${digits.substring(2)}' : digits;
  }

  String? _phoneNumber(String input) {
    final number = _normalizePhone(input);
    if (number.startsWith('+')) {
      return _internationalNumber.hasMatch(number) ? number : null;
    }
    final country = _phoneCountry;
    if (country == null || number.isEmpty) return null;

    // The leading zero remains part of numbers using the Italian numbering plan.
    final keepLeadingZero =
        country.code == 'IT' || country.code == 'VA' || country.code == 'SM';
    final local = !keepLeadingZero && number.startsWith('0')
        ? number.substring(1)
        : number;
    final international = '${country.dial}$local';
    return _internationalNumber.hasMatch(international) ? international : null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _valueCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _timer?.cancel();
    setState(() => _resendIn = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn -= 1);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _sendCode() async {
    _clearPhoneSendError();
    if (!_codeSent && !(_formKey.currentState?.validate() ?? false)) return;
    final input = _valueCtrl.text.trim();
    final value = _codeSent
        ? _sentTo
        : (widget.isPhone ? _phoneNumber(input) : input);
    if (value == null) return;
    final ok = await context.read<AccountSettingProvider>().sendContactCode(
      isPhone: widget.isPhone,
      value: value,
      onFailure: widget.isPhone ? _showPhoneSendError : null,
    );
    if (!ok || !mounted) return;
    setState(() {
      _codeSent = true;
      _sentTo = value;
      _codeCtrl.clear();
    });
    _startResendTimer();
  }

  void _clearPhoneSendError() {
    if (_phoneSendErrorKey == null) return;
    setState(() => _phoneSendErrorKey = null);
  }

  void _showPhoneSendError(Failure failure) {
    if (!mounted) return;
    final message = failure.errorResponse.toString().toLowerCase();
    final invalidNumber = message.contains('invalid phone') ||
        message.contains('invalid mobile') ||
        message.contains('invalid number') ||
        message.contains('valid phone number');
    final key = failure.code == 429
        ? 'otp_too_many_requests'
        : invalidNumber
            ? 'enter_valid_phone_number'
            : 'failed_to_send_otp';
    setState(() => _phoneSendErrorKey = key);
  }

  Future<void> _verify() async {
    final code = _codeCtrl.text.trim();
    if (code.length < 4) return;
    final ok = await context.read<AccountSettingProvider>().verifyContactCode(
      context: context,
      isPhone: widget.isPhone,
      value: _sentTo,
      otp: code,
    );
    if (ok && mounted) Navigator.pop(context);
  }

  InputDecoration _decoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF7A7A7A), fontSize: 16),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFBBBBBB)),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Color(0xFF7247EF)),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: Colors.redAccent, width: 2),
      ),
    );
  }

  Widget _phoneCountryButton({required bool enabled}) {
    final country = _phoneCountry;
    return Tooltip(
      message: country == null ? 'select_country'.tr : country.name,
      child: FixedButtonLayout(
        child: TextButton(
          onPressed: enabled ? _openPhoneCountryPicker : null,
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xFF452B76),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(0, 48),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (country == null)
                const Icon(Icons.public, size: 20)
              else
                ClipOval(
                  child: CountryFlag.fromCountryCode(
                    country.code,
                    theme: const ImageTheme(width: 20, height: 20),
                  ),
                ),
              const SizedBox(width: 6),
              ButtonLabel(
                country?.dial ?? '+',
                textDirection: TextDirection.ltr,
              ),
              const Icon(Icons.arrow_drop_down, size: 19),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPhone = widget.isPhone;
    final loading = context.watch<AccountSettingProvider>().isUpdating;

    return Container(
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(15),
          topRight: Radius.circular(15),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Text(
              isPhone ? "update_phone_number".tr : 'Add email',
              style: const TextStyle(
                fontSize: 20,
                fontFamily: 'Open Sans',
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _codeSent
                  ? (isPhone
                        ? 'Enter the code we sent on WhatsApp to $_sentTo'
                        : 'Enter the code we sent to $_sentTo')
                  : (isPhone
                        ? "We'll send a code on WhatsApp to confirm your new number."
                        : "We'll send a code to confirm this email. Once added, it can't be changed."),
              style: const TextStyle(
                fontSize: 14,
                fontFamily: 'Open Sans',
                color: Color(0xFF7A7A7A),
              ),
            ),
            const SizedBox(height: 25),
            TextFormField(
              controller: _valueCtrl,
              enabled: !_codeSent && (!isPhone || !loading),
              keyboardType:
                  isPhone ? TextInputType.phone : TextInputType.emailAddress,
              textDirection: isPhone ? TextDirection.ltr : null,
              autovalidateMode: isPhone
                  ? AutovalidateMode.onUserInteractionIfError
                  : AutovalidateMode.disabled,
              onChanged: isPhone
                  ? (value) {
                      if (_phoneCountry != null ||
                          _normalizePhone(value).startsWith('+')) {
                        _phoneInputChanged = true;
                      }
                      _clearPhoneSendError();
                    }
                  : null,
              decoration: isPhone
                  ? _decoration('phone_number'.tr).copyWith(
                      errorText: _codeSent ? null : _phoneSendErrorKey?.tr,
                      errorMaxLines: 4,
                      prefixIcon: _phoneCountryButton(
                        enabled: !_codeSent && !loading,
                      ),
                      prefixIconConstraints: const BoxConstraints(minHeight: 48),
                    )
                  : _decoration('email_hint_example'.tr),
              validator: (value) {
                final v = value?.trim() ?? '';
                if (v.isEmpty) return "field_cannot_be_empty".tr;
                if (!isPhone && !GetUtils.isEmail(v)) {
                  return "enter_valid_email_address".tr;
                }
                if (isPhone && _phoneNumber(v) == null) {
                  return _phoneCountry == null && !_normalizePhone(v).startsWith('+')
                      ? 'select_country'.tr
                      : 'enter_valid_phone_number'.tr;
                }
                return null;
              },
            ),
            if (_codeSent) ...[
              const SizedBox(height: 14),
              TextField(
                controller: _codeCtrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(8),
                ],
                onChanged: (_) => setState(() => _phoneSendErrorKey = null),
                onSubmitted: (_) => _verify(),
                style: const TextStyle(fontSize: 20, letterSpacing: 6),
                decoration: _decoration('Code').copyWith(
                  errorText: _phoneSendErrorKey?.tr,
                  errorMaxLines: 4,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  FixedButtonLayout(
                    child: TextButton(
                      onPressed: loading
                          ? null
                          : () => setState(() {
                              _codeSent = false;
                            _phoneSendErrorKey = null;
                              _timer?.cancel();
                              _resendIn = 0;
                            }),
                      child: ButtonLabel(
                        isPhone ? 'Change number' : 'Change email',
                        style: const TextStyle(color: Color(0xFF7A7A7A)),
                      ),
                    ),
                  ),
                  const Spacer(),
                  FixedButtonLayout(
                    child: TextButton(
                      onPressed: (loading || _resendIn > 0) ? null : _sendCode,
                      child: ButtonLabel(
                        _resendIn > 0 ? 'Resend in ${_resendIn}s' : 'Resend code',
                        style: TextStyle(
                          color: _resendIn > 0
                              ? const Color(0xFFBBBBBB)
                              : const Color(0xFF7247EF),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            _gradientButton(
              label: _codeSent ? 'Verify' : 'Send code',
              loading: loading,
              enabled: !_codeSent || _codeCtrl.text.trim().length >= 4,
              onPressed: _codeSent ? _verify : _sendCode,
            ),
            const SizedBox(height: 10),
          ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _gradientButton({
    required String label,
    required bool loading,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    final active = enabled && !loading;
    return SizedBox(
      width: double.infinity,
      height: 60,
      child: FixedButtonLayout(
        child: ElevatedButton(
          onPressed: active ? onPressed : null,
          style: ElevatedButton.styleFrom(
            padding: EdgeInsets.zero,
            backgroundColor: Colors.transparent,
            disabledBackgroundColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(50),
            ),
          ),
          child: Ink(
            decoration: BoxDecoration(
              gradient: active
                  ? GradientHelper.primaryButton
                  : GradientHelper.disabledButton,
              borderRadius: const BorderRadius.all(Radius.circular(50)),
            ),
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : ButtonLabel(
                      label,
                      style: const TextStyle(
                        fontSize: 20,
                        fontFamily: 'Open Sans',
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
