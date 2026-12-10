import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/helpers/store_helper.dart';
import '../../../core/helpers/toast_helper.dart';
import '../../../core/helpers/wallet_helper.dart';
import '../../../core/network/service_helper.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../../core/utils/api_status.dart';
import '../../../app/di/injection_container.dart';
import 'payout_success_screen.dart';
import 'payout_widgets.dart';
import '../../session/presentation/controllers/session_controller.dart';

class AgentPayoutBottomSheet extends StatefulWidget {
  const AgentPayoutBottomSheet({
    super.key,
    required this.amount,
    this.amountText,
    required this.validateAmount,
  });
  final double amount;
  final String? amountText;
  final Future<String?> Function(double amount) validateAmount;

  @override
  State<AgentPayoutBottomSheet> createState() => _AgentPayoutBottomSheetState();
}

class _AgentPayoutBottomSheetState extends State<AgentPayoutBottomSheet> {
  final ServiceHelper _serviceHelper = sl<ServiceHelper>();
  final StoreHelper _storeHelper = sl<StoreHelper>();
  final _agentController = TextEditingController(text: 'Sally');
  final _agencyController = TextEditingController(text: '30154212');
  final _noteController = TextEditingController();
  bool _isSubmitting = false;

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (_agentController.text.trim().isEmpty ||
        _agencyController.text.trim().isEmpty) {
      ToastHelper.showErrorToast(message: 'payout_required_details'.tr);
      return;
    }
    setState(() => _isSubmitting = true);
    final userId = Get.find<SessionController>().session?.user?.id;
    final paymentDetails = {
      'agent': _agentController.text.trim(),
      'agencyId': _agencyController.text.trim(),
      'note': _noteController.text.trim(),
    };
    final recipient = <PayoutDetail>[
      (
        icon: const PayoutOutlineIcon(PayoutIconType.user),
        label: 'payout_agent_name'.tr,
        value: paymentDetails['agent']!,
      ),
      (
        icon: const PayoutOutlineIcon(PayoutIconType.identity),
        label: 'payout_agency_id'.tr,
        value: paymentDetails['agencyId']!,
      ),
    ];
    try {
      final confirmed = await confirmPayout(
        context,
        bank: false,
        rows: [
          ...recipient,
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
      final response = await _serviceHelper.postHelper(
        target: '/v1/wallet/withdraw',
        token: _storeHelper.getAccessToken(),
        data: {
          'amount': widget.amount,
          'paymentMethod': 'agent',
          'paymentDetails': paymentDetails,
        },
      );
      if (!mounted) return;
      if (response is Failure) {
        ToastHelper.showErrorToast(
          message:
              response.errorResponse?.toString() ?? 'payout_request_failed'.tr,
        );
        return;
      }
      if (response is Success && ModalRoute.of(context)?.isCurrent == true) {
        final receipt = PayoutReceipt.fromSubmission(
          response.data,
          'agent',
          details: recipient,
        );
        if (receipt == null) {
          ToastHelper.showErrorToast(message: 'payout_request_failed'.tr);
          return;
        }
        await receipt.cacheRecipient(_storeHelper, userId, paymentDetails);
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        Navigator.pop(context, (receipt: receipt));
      }
    } catch (_) {
      if (mounted) {
        ToastHelper.showErrorToast(message: 'payout_request_failed'.tr);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _agentController.dispose();
    _agencyController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PayoutFormPage(
    title: 'receipt_agency'.tr,
    children: [
      PayoutField(
        label: 'payout_agent_name'.tr,
        child: _input(_agentController, Icons.person_outline),
      ),
      PayoutField(
        label: 'payout_agency_id'.tr,
        child: _input(_agencyController, Icons.badge_outlined),
      ),
      PayoutField(
        label: 'payout_transfer_amount'.tr,
        child: TextFormField(
          initialValue: WalletHelper.formatUsd(widget.amountText ?? widget.amount),
          readOnly: true,
          decoration: _decoration(Icons.payments_outlined),
        ),
      ),
      const SizedBox(height: 24),
      PayoutButton(label: 'apply'.tr, busy: _isSubmitting, onPressed: _submit),
      const SizedBox(height: 14),
      Text(
        'payout_agent_footer'.tr,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, color: context.shellTextSecondary),
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _noteController,
        enabled: !_isSubmitting,
        maxLines: null,
        decoration: InputDecoration(hintText: 'payout_optional_note'.tr),
      ),
    ],
  );

  InputDecoration _decoration(IconData icon) => InputDecoration(
    prefixIcon: Icon(icon),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
  );

  Widget _input(TextEditingController controller, IconData icon) => TextField(
    controller: controller,
    readOnly: true,
    enabled: !_isSubmitting,
    decoration: _decoration(icon),
  );
}
