import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/themes/app_dark_colors.dart';
import 'payout_widgets.dart';
import '../../session/presentation/controllers/session_controller.dart';
import 'package:shoeebapk/core/country_helper.dart';
import 'package:shoeebapk/core/widgets/app_search_field.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
// Note: Ensure you have your CountryFlag package imported if you are using it.
// import 'package:country_flag/country_flag.dart';

import '../../../core/helpers/store_helper.dart';
import '../../../core/helpers/toast_helper.dart';
import '../../../core/helpers/wallet_helper.dart';
import '../../../core/network/service_helper.dart';
import '../../../core/utils/api_status.dart';
import 'payout_success_screen.dart';
import '../../../app/di/injection_container.dart';

// (Truncated list for brevity - keep your full _kCountries list here)
List<Country> _kCountries = CountryHelper.countries;

// ─────────────────────────────────────────────────────────────
// Bottom sheet — Main Bank Transfer Form
// ─────────────────────────────────────────────────────────────
class BankTransferBottomSheet extends StatefulWidget {
  final double amount;
  final String? amountText;
  final Future<String?> Function(double amount) validateAmount;

  const BankTransferBottomSheet({
    super.key,
    required this.amount,
    this.amountText,
    required this.validateAmount,
  });

  @override
  State<BankTransferBottomSheet> createState() =>
      _BankTransferBottomSheetState();
}

class _BankTransferBottomSheetState extends State<BankTransferBottomSheet> {
  final ServiceHelper _serviceHelper = sl<ServiceHelper>();
  final StoreHelper _storeHelper = sl<StoreHelper>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _ibanController = TextEditingController();

  // Replaced controller with a strong typed state variable
  Country? _selectedCountry;

  bool _isButtonActive = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_validateFields);
    _ibanController.addListener(_validateFields);
  }

  void _validateFields() {
    final bool isFilled =
        _nameController.text.trim().isNotEmpty &&
        _ibanController.text.trim().isNotEmpty &&
        _selectedCountry != null;

    if (isFilled != _isButtonActive) {
      setState(() {
        _isButtonActive = isFilled;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ibanController.dispose();
    super.dispose();
  }

  // Method to open the Country Picker
  Future<void> _openCountryPicker() async {
    // Unfocus keyboard before opening sheet
    FocusScope.of(context).unfocus();

    final Country? result = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _CountryPickerSheet(selected: _selectedCountry),
    );

    if (mounted && result != null) {
      setState(() {
        _selectedCountry = result;
      });
      _validateFields();
    }
  }

  Future<void> _submit() async {
    if (!_isButtonActive || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    final userId = Get.find<SessionController>().session?.user?.id;
    final paymentDetails = <String, dynamic>{
      'fullName': _nameController.text.trim(),
      'country': _selectedCountry!.name,
      'iban': _ibanController.text.trim(),
    };
    final rows = <PayoutDetail>[
      (
        icon: const PayoutOutlineIcon(PayoutIconType.user),
        label: 'payout_full_name'.tr,
        value: paymentDetails['fullName'] as String,
      ),
      (
        icon: ClipOval(
          child: CountryFlag.fromCountryCode(
            _selectedCountry!.code,
            theme: const ImageTheme(width: 24, height: 24),
          ),
        ),
        label: 'payout_country'.tr,
        value: _selectedCountry!.name,
      ),
      (
        icon: const PayoutOutlineIcon(PayoutIconType.bank),
        label: 'payout_iban'.tr,
        value: paymentDetails['iban'] as String,
      ),
    ];

    try {
      final confirmed = await confirmPayout(
        context,
        bank: true,
        rows: [
          ...rows,
          (
            icon: const PayoutOutlineIcon(PayoutIconType.coins),
            label: 'payout_confirm_amount'.tr,
            value: WalletHelper.formatUsd(widget.amountText ?? widget.amount),
          ),
        ],
      );
      if (!mounted || !confirmed) return;
      final error = await widget.validateAmount(widget.amount);
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (error != null) {
        ToastHelper.showErrorToast(message: error);
        return;
      }
      final token = _storeHelper.getAccessToken();
      final response = await _serviceHelper.postHelper(
        target: '/v1/wallet/withdraw',
        token: token,
        data: {
          'amount': widget.amount,
          'paymentMethod': 'bank',
          'paymentDetails': paymentDetails,
        },
      );

      if (response is Failure) {
        final message = response.errorResponse?.toString().isNotEmpty == true
            ? response.errorResponse.toString()
            : 'payout_request_failed'.tr;
        ToastHelper.showErrorToast(message: message);
        return;
      }

      if (mounted &&
          response is Success &&
          ModalRoute.of(context)?.isCurrent == true) {
        final receipt = PayoutReceipt.fromSubmission(
          response.data,
          'bank',
          details: rows,
        );
        if (receipt == null) {
          ToastHelper.showErrorToast(message: 'payout_request_failed'.tr);
          return;
        }
        await receipt.cacheRecipient(
          _storeHelper,
          userId,
          paymentDetails,
          countryCode: _selectedCountry!.code,
        );
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        Navigator.pop(context, (receipt: receipt));
      }
    } catch (_) {
      ToastHelper.showErrorToast(message: 'payout_request_failed'.tr);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => PayoutFormPage(
    title: 'payout_bank_transfer'.tr,
    children: [
      PayoutField(
        label: 'payout_full_name'.tr,
        child: _input(_nameController, 'payout_enter_name'.tr),
      ),
      PayoutField(
        label: 'payout_country'.tr,
        child: FixedButtonLayout(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: context.shellTextPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _isSubmitting ? null : _openCountryPicker,
            child: Row(
              children: [
                Expanded(
                  child: ButtonLabel(
                    _selectedCountry?.name ?? 'select_country'.tr,
                    alignment: AlignmentDirectional.centerStart,
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                const Icon(Icons.keyboard_arrow_down),
              ],
            ),
          ),
        ),
      ),
      PayoutField(
        label: 'payout_iban'.tr,
        child: _input(_ibanController, 'payout_enter_iban'.tr),
      ),
      const SizedBox(height: 30),
      PayoutButton(
        label: 'apply'.tr,
        busy: _isSubmitting,
        onPressed: _isButtonActive ? _submit : null,
      ),
      const SizedBox(height: 18),
      Text(
        'payout_bank_footer'.tr,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, color: context.shellTextSecondary),
      ),
    ],
  );

  Widget _input(TextEditingController controller, String hint) => TextField(
    controller: controller,
    enabled: !_isSubmitting,
    textCapitalization: controller == _nameController
        ? TextCapitalization.words
        : TextCapitalization.characters,
    decoration: InputDecoration(
      hintText: hint,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
// Bottom sheet — Country Picker
// ─────────────────────────────────────────────────────────────
class _CountryPickerSheet extends StatefulWidget {
  final Country? selected;
  const _CountryPickerSheet({this.selected});

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  final TextEditingController _search = TextEditingController();
  List<Country> _filtered = _kCountries;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearch);
  }

  void _onSearch() {
    final q = _search.text.trim().toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? _kCountries
          : _kCountries
                .where(
                  (c) => c.name.toLowerCase().contains(q) || c.dial.contains(q),
                )
                .toList();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
      ),
      child: Column(
        children: [
          // Drag Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 16),
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),

          Text(
            'select_country'.tr,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 16),

          // Search Field
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              height: 50,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(14),
              ),
              child: AppSearchInput(
                controller: _search,
                style: const TextStyle(fontSize: 16),
                decoration: InputDecoration(
                  prefixIcon: Icon(Icons.search, color: Colors.grey.shade400),
                  hintText: 'search_country_or_code'.tr,
                  hintStyle: TextStyle(color: Colors.grey.shade400),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // List of Countries
          Expanded(
            child: ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _filtered.length,
              itemBuilder: (context, i) {
                final country = _filtered[i];
                final isSelected = widget.selected?.code == country.code;

                return ListTile(
                  onTap: () => Navigator.pop(context, country),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  tileColor: isSelected
                      ? const Color(0xFF7247EF).withOpacity(0.08)
                      : null,
                  leading: ClipOval(
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: CountryFlag.fromCountryCode(
                        country.code,
                        theme: ImageTheme(width: 32, height: 32),
                      ),
                    ),
                  ),
                  title: ButtonLabel(
                    country.name,
                    alignment: AlignmentDirectional.centerStart,
                    style: TextStyle(
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                      color: isSelected
                          ? const Color(0xFF7247EF)
                          : Colors.black87,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSelected) ...[
                        const SizedBox(width: 12),
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF7247EF),
                        ),
                      ] else ...[
                        const SizedBox(
                          width: 36,
                        ), // Keep alignment when no checkmark
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
