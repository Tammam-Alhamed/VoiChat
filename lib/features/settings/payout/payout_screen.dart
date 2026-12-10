import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import '../../../core/helpers/store_helper.dart';
import '../../../core/helpers/wallet_helper.dart';
import '../../../core/network/service_helper.dart';
import '../../../core/utils/api_status.dart';
import '../../../app/di/injection_container.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../../core/widgets/app_state_view.dart';
import 'payout_history.dart';
import 'payout_success_screen.dart';
import 'payout_widgets.dart';
import 'start_payout_agent_sheet.dart';
import 'start_payout_bank_sheet.dart';

import '../../session/presentation/controllers/session_controller.dart';

class PayoutScreen extends StatefulWidget {
  const PayoutScreen({super.key});

  @override
  State<PayoutScreen> createState() => _PayoutScreenState();
}

class _PayoutScreenState extends State<PayoutScreen> {
  static final RegExp _amountPattern = RegExp(r'^\d*(?:\.\d{0,2})?$');
  static final RegExp _groupBoundary = RegExp(r'\B(?=(\d{3})+(?!\d))');
  static final RegExp _commaDecimal = RegExp(
    r'^(?:\d*|\d{1,3}(?:[.,]\d{3})+),\d{0,2}$',
  );
  static final RegExp _dottedGroups = RegExp(r'^\d{1,3}(?:\.\d{3})+$');
  static final RegExp _localizedDigits = RegExp(
    r'[\u0660-\u0669\u06F0-\u06F9]',
  );
  static final RegExp _localizedGroups = RegExp(r'[\u066C\u00A0\u202F]');
  static final RegExp _displayAmountPattern = RegExp(
    r'^(-?)(\d+)(?:\.(\d+))?$',
  );
  static const Color _amountErrorColor = Color(0xFFE60000);

  final ServiceHelper _serviceHelper = sl<ServiceHelper>();
  final StoreHelper _storeHelper = sl<StoreHelper>();

  final TextEditingController _amountController = TextEditingController();
  final FocusNode _amountFocusNode = FocusNode();
  final FocusNode _pageFocusNode = FocusNode(skipTraversal: true);
  final _localeGroupSeparator = NumberFormat.decimalPattern(
    Get.locale?.languageCode ?? 'en',
  ).symbols.GROUP_SEP;
  late final _amountFormatter = TextInputFormatter.withFunction(_formatEdit);

  // 0 = Bank, 1 = Agent
  int _selectedPayoutMethod = 0;

  bool _isLoadingBalance = false;
  bool _balanceOffline = false;
  bool _hasFreshBalances = false;
  bool _amountEdited = false;
  bool _showInvalidAmountError = false;
  double _balance = 0;
  String _balanceText = '0';
  int _diamonds = 0;

  String _normalizeAmountCharacters(String text) => text
      .replaceAll(_localizedGroups, ',')
      .replaceAll('\u066B', '.')
      .replaceAllMapped(_localizedDigits, (match) {
        final digit = match[0]!.codeUnitAt(0);
        final zero = digit >= 0x06F0 ? 0x06F0 : 0x0660;
        return (digit - zero).toString();
      });

  String _amountWithoutGrouping(String text) =>
      _normalizeAmountCharacters(text).replaceAll(',', '');

  double? get _enteredAmount {
    final amount = _amountWithoutGrouping(_amountController.text);
    return _amountPattern.hasMatch(amount) ? double.tryParse(amount) : null;
  }

  String _groupAmount(String amount) {
    final parts = amount.split('.');
    final whole = parts.first.replaceAll(_groupBoundary, ',');
    return parts.length == 1 ? whole : '$whole.${parts.last}';
  }

  TextEditingValue _formatEdit(
    TextEditingValue oldValue,
    TextEditingValue editedValue,
  ) {
    if (!editedValue.composing.isCollapsed) return editedValue;

    final newValue = _deleteAcrossGrouping(oldValue, editedValue);
    final oldSelection = oldValue.selection;
    var raw = _normalizeAmountCharacters(newValue.text);
    final insertedEnd = raw.length - (oldValue.text.length - oldSelection.end);
    final insertion =
        oldSelection.isValid &&
            insertedEnd > oldSelection.start &&
            insertedEnd <= raw.length
        ? raw.substring(oldSelection.start, insertedEnd)
        : '';
    // Accept the keyboard's comma decimal key and localized pasted amounts.
    var normalizedInsertion = insertion;
    if (_commaDecimal.hasMatch(insertion)) {
      final decimalIndex = insertion.lastIndexOf(',');
      normalizedInsertion =
          '${insertion.substring(0, decimalIndex).replaceAll('.', ',')}.'
          '${insertion.substring(decimalIndex + 1)}';
    } else if (_localeGroupSeparator == '.' &&
        _dottedGroups.hasMatch(insertion)) {
      normalizedInsertion = insertion.replaceAll('.', ',');
    }
    if (normalizedInsertion != insertion) {
      raw = raw.replaceRange(
        oldSelection.start,
        insertedEnd,
        normalizedInsertion,
      );
    }
    final amount = _amountWithoutGrouping(raw);
    if (!_amountPattern.hasMatch(amount)) return oldValue;
    final formatted = _groupAmount(amount);
    if (formatted == newValue.text) return newValue;

    // An inserted group separator must represent a valid thousands group.
    if (raw != formatted && normalizedInsertion.contains(',')) {
      return oldValue;
    }

    int formattedOffset(int offset) {
      if (offset < 0) return offset;
      var remaining = _amountWithoutGrouping(raw.substring(0, offset)).length;
      var position = 0;
      while (remaining > 0) {
        if (formatted[position++] != ',') remaining--;
      }
      return position;
    }

    return TextEditingValue(
      text: formatted,
      selection: newValue.selection.copyWith(
        baseOffset: formattedOffset(newValue.selection.baseOffset),
        extentOffset: formattedOffset(newValue.selection.extentOffset),
      ),
    );
  }

  TextEditingValue _deleteAcrossGrouping(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final separatorIndex = newValue.selection.baseOffset;
    final oldOffset = oldValue.selection.baseOffset;
    final isBackspace = oldOffset == separatorIndex + 1;
    if (!oldValue.selection.isCollapsed ||
        !newValue.selection.isCollapsed ||
        separatorIndex <= 0 ||
        separatorIndex >= newValue.text.length ||
        (!isBackspace && oldOffset != separatorIndex) ||
        oldValue.text.length != newValue.text.length + 1 ||
        oldValue.text[separatorIndex] != ',' ||
        oldValue.text.replaceRange(separatorIndex, separatorIndex + 1, '') !=
            newValue.text) {
      return newValue;
    }

    final digitIndex = isBackspace ? separatorIndex - 1 : separatorIndex;
    return TextEditingValue(
      text: newValue.text.replaceRange(digitIndex, digitIndex + 1, ''),
      selection: TextSelection.collapsed(offset: digitIndex),
    );
  }

  void _markAmountEdited() {
    setState(() {
      _amountEdited = true;
      _showInvalidAmountError = false;
    });
  }

  bool _amountExceedsBalance(double? amount) =>
      _hasFreshBalances && amount != null && amount > _balance;

  String? _amountError(double? amount, {required bool requireAmount}) {
    if (amount == null || !amount.isFinite) {
      return requireAmount ? 'payout_invalid_amount'.tr : null;
    }
    if (amount < payoutMinimumAmountUsd) {
      return 'payout_amount_below_minimum'.trParams({
        'minimum': WalletHelper.formatUsd(payoutMinimumAmountUsd),
      });
    }
    if (_amountExceedsBalance(amount)) {
      return 'payout_amount_exceeds_balance'.trParams({
        'available': WalletHelper.formatUsd(_balanceText),
      });
    }
    return null;
  }

  bool get _withdrawButtonEnabled =>
      !_isLoadingBalance &&
      _hasFreshBalances &&
      _diamonds >= payoutMinimumDiamonds;

  String _formatAmountForInput(String value) {
    final amount = WalletHelper.formatAmount(value);
    if (amount.contains('.') || (_balance == 0 && amount == '0')) {
      return amount;
    }
    return '$amount.00';
  }

  void _prefillAmount() {
    final amount = _formatAmountForInput(_balanceText);
    if (_amountController.text != amount) _amountController.text = amount;
  }

  void _formatAmountOnBlur() {
    if (_amountFocusNode.hasFocus || _enteredAmount == null) return;
    final raw = _amountWithoutGrouping(_amountController.text);
    final amount = _formatAmountForInput(raw);
    if (_amountController.text != amount) {
      setState(() => _amountController.text = amount);
    }
  }

  @override
  void initState() {
    super.initState();
    _amountFocusNode.addListener(_formatAmountOnBlur);
    final user = Get.find<SessionController>().session?.user;
    final wallet = user?.walletBalance;
    final balance = _parseBalance(wallet);
    if (balance != null && wallet != null) {
      _balance = balance;
      _balanceText = wallet;
    }
    _diamonds = _parseBalance(user?.totalEarnings)?.truncate() ?? 0;
    _prefillAmount();
    _fetchWallet();
  }

  @override
  void dispose() {
    _amountFocusNode.removeListener(_formatAmountOnBlur);
    _amountController.dispose();
    _amountFocusNode.dispose();
    _pageFocusNode.dispose();
    super.dispose();
  }

  void _focusPage() {
    _amountFocusNode.unfocus();
    _pageFocusNode.requestFocus();
  }

  double? _parseBalance(String? raw) {
    if (raw == null || !_displayAmountPattern.hasMatch(raw.trim())) return null;
    final balance = double.tryParse(raw);
    return balance != null && balance.isFinite && balance >= 0 ? balance : null;
  }

  Future<({String? value, bool offline})> _fetchBalanceField(
    String target,
    String field,
  ) async {
    final response = await _serviceHelper.getHelper(
      target: target,
      token: _storeHelper.getAccessToken(),
    );
    if (response is! Success) {
      return (value: null, offline: response.isNoInternet);
    }
    final body = response.data is String
        ? jsonDecode(response.data as String)
        : response.data;
    if (body is! Map || body['success'] == false) {
      return (value: null, offline: false);
    }
    final data = body['data'];
    return (
      value: data is Map ? data[field]?.toString() : null,
      offline: false,
    );
  }

  Future<void> _fetchWallet() async {
    if (_isLoadingBalance) return;
    setState(() {
      _isLoadingBalance = true;
      _hasFreshBalances = false;
    });
    try {
      final [walletResult, earningsResult] = await Future.wait([
        _fetchBalanceField('/v1/wallet', 'wallet_balance'),
        _fetchBalanceField('/v1/users/me', 'total_earnings'),
      ]);
      if (!mounted) return;

      _balanceOffline = walletResult.offline || earningsResult.offline;
      final wallet = walletResult.value;
      final earnings = earningsResult.value;
      final balance = _parseBalance(wallet);
      final diamonds = _parseBalance(earnings);
      if (balance != null && wallet != null) {
        _balance = balance;
        _balanceText = wallet;
        Get.find<SessionController>().session?.user?.walletBalance = wallet;
        if (!_amountEdited) _prefillAmount();
      }
      if (diamonds != null) _diamonds = diamonds.truncate();
      _hasFreshBalances = balance != null && diamonds != null;
    } catch (_) {
      _balanceOffline = false;
      // Keep cached values visible until the balances can be checked again.
    } finally {
      if (mounted) setState(() => _isLoadingBalance = false);
    }
  }

  Future<String?> _validateBeforeSubmission(double amount) async {
    if (!mounted) return 'payout_balance_unavailable'.tr;
    await _fetchWallet();
    if (!mounted || !_hasFreshBalances) return 'payout_balance_unavailable'.tr;
    if (_diamonds < payoutMinimumDiamonds) {
      return payoutInsufficientDiamondsMessage();
    }
    return _amountError(amount, requireAmount: true);
  }

  Future<void> _onWithdrawalTap() async {
    if (!_withdrawButtonEnabled || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final amount = _enteredAmount;
    if (amount == null || _amountError(amount, requireAmount: true) != null) {
      setState(() => _showInvalidAmountError = true);
      _amountFocusNode.requestFocus();
      return;
    }
    final amountText = _amountWithoutGrouping(_amountController.text);
    _focusPage();

    WithdrawalSubmission? submission;
    if (_selectedPayoutMethod == 0) {
      submission = await showPayoutForm<WithdrawalSubmission>(
        context,
        BankTransferBottomSheet(
          amount: amount,
          amountText: amountText,
          validateAmount: _validateBeforeSubmission,
        ),
      );
    } else {
      submission = await showPayoutForm<WithdrawalSubmission>(
        context,
        AgentPayoutBottomSheet(
          amount: amount,
          amountText: amountText,
          validateAmount: _validateBeforeSubmission,
        ),
      );
    }

    if (!mounted) return;
    _focusPage();
    if (submission != null) {
      _amountEdited = false;
      _showInvalidAmountError = false;
      _fetchWallet();
      final receipt = submission.receipt;
      if (receipt != null) {
        if (receipt.submitted) {
          await showDialog<void>(
            context: context,
            barrierColor: Colors.black45,
            builder: (context) => PayoutSuccessScreen(receipt: receipt),
          );
          if (mounted) _focusPage();
        } else {
          Get.to(() => PayoutSuccessScreen(receipt: receipt));
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final amountErrorColor = context.themedColor(
      _amountErrorColor,
      const Color(0xFFFF6B6B),
    );
    final enteredAmount = _enteredAmount;
    final amountError = _amountError(
      enteredAmount,
      requireAmount: _showInvalidAmountError,
    );
    final withdrawButtonEnabled = _withdrawButtonEnabled;
    return Scaffold(
      backgroundColor: context.shellBackground,
      body: Focus(
        focusNode: _pageFocusNode,
        child: SafeArea(
          child: Column(
            children: [
              // 1. الشريط العلوي (App Bar)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  end: 16,
                  top: 4,
                  bottom: 4,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SizedBox(
                      width: 44,
                      child: IconButton(
                        onPressed: () => Navigator.maybePop(context),
                        icon: Icon(
                          Icons.arrow_back_ios_new,
                          color: context.shellTextPrimary,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'payout'.tr,
                        style: textTheme.titleLarge?.copyWith(
                          color: context.shellTextPrimary,
                        ),
                      ),
                    ),
                    // أيقونة التاريخ أو السجلات (History)
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () async {
                        _focusPage();
                        await Get.to<void>(() => const PayoutHistoryScreen());
                        if (!mounted) return;
                        _focusPage();
                      },
                      child: Icon(
                        Icons.history,
                        color: context.shellTextPrimary,
                      ),
                    ),
                  ],
                ),
              ),

              // 2. المحتوى القابل للتمرير
              if (_balanceOffline)
                Expanded(child: AppStateView.offline(onRetry: _fetchWallet))
              else
                Expanded(
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(height: 48),

                          // عنوان الرصيد المتاح
                          Text(
                            'payout_available_balance'.tr,
                            textAlign: TextAlign.center,
                            style: textTheme.titleLarge?.copyWith(
                              color: context.shellTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 20),
                          // The dollar and diamond balances come from separate API fields.
                          _isLoadingBalance
                              ? const SizedBox(
                                  width: 32,
                                  height: 32,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 3,
                                  ),
                                )
                              : Column(
                                  children: [
                                    SizedBox(
                                      width: double.infinity,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          WalletHelper.formatUsd(_balanceText),
                                          style: textTheme.displaySmall
                                              ?.copyWith(
                                                color: context.shellTextPrimary,
                                              ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    SizedBox(
                                      width: double.infinity,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.diamond_outlined,
                                              size: 17,
                                              color: context.shellTextSecondary,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              formatPayoutDiamonds(_diamonds),
                                              style: textTheme.bodyLarge
                                                  ?.copyWith(
                                                    color: context
                                                        .shellTextSecondary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                          const SizedBox(height: 23),
                          _buildExchangeRate(context),
                          if (!_isLoadingBalance && !_hasFreshBalances) ...[
                            const SizedBox(height: 8),
                            Text(
                              'payout_balance_unavailable'.tr,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: context.shellTextSecondary,
                              ),
                            ),
                            FixedButtonLayout(
                              child: TextButton(
                                onPressed: _fetchWallet,
                                child: ButtonLabel('retry'.tr),
                              ),
                            ),
                          ],
                          const SizedBox(height: 56),

                          _buildAmountInput(
                            context,
                            borderColor: amountError == null
                                ? null
                                : amountErrorColor,
                          ),

                          if (amountError != null)
                            Semantics(
                              liveRegion: true,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.error_outline,
                                      size: 18,
                                      color: amountErrorColor,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        amountError,
                                        textAlign: TextAlign.start,
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: amountErrorColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(height: 30),

                          // خيارات السحب (Bank Transfer / Agent Payout)
                          _buildPayoutMethodOption(
                            title: 'payout_bank_transfer'.tr,
                            index: 0,
                          ),
                          const SizedBox(height: 14),
                          _buildPayoutMethodOption(
                            title: 'payout_agent_payout'.tr,
                            index: 1,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // 3. زر السحب (Withdrawal Button) في أسفل الشاشة
              if (!_balanceOffline)
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    16,
                    24,
                    MediaQuery.viewInsetsOf(context).bottom > 0 ? 16 : 58,
                  ),
                  child: InkWell(
                    onTap: withdrawButtonEnabled ? _onWithdrawalTap : null,
                    borderRadius: BorderRadius.circular(50),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 150),
                      opacity: withdrawButtonEnabled ? 1 : 0.45,
                      child: Container(
                        width: double.infinity,
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          gradient: GradientHelper.primaryButton,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        alignment: Alignment.center,
                        child: ButtonLabel(
                          'payout_withdraw'.tr,
                          scaleWithSystem: true,
                          style: textTheme.labelLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAmountInput(
    BuildContext context, {
    required Color? borderColor,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final label = 'payout_amount'.tr;
    final labelStyle = textTheme.bodyMedium?.copyWith(
      color: context.shellTextSecondary,
    );
    final amountStyle = textTheme.titleLarge?.copyWith(
      color: context.shellTextPrimary,
      fontWeight: FontWeight.w400,
    );
    final showZeroAmount = _balance == 0 && _amountController.text == '0';
    const gap = 20.0;
    const iconSize = 20.0;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: borderColor == null ? null : Border.all(color: borderColor),
        color: context.themedColor(const Color(0xFFF3F3F3), AppDarkColors.card),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final measure = TextPainter(
            text: TextSpan(text: label, style: labelStyle),
            maxLines: 1,
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout();
          final labelWidth = measure.width;
          // Reserve room for a grouped dollar value even while editing it.
          measure.text = TextSpan(
            text: _groupAmount('888888.88'),
            style: amountStyle,
          );
          measure.textDirection = TextDirection.ltr;
          measure.layout();
          final inlineWidth = labelWidth + gap + measure.width + iconSize;
          double? zeroWidth;
          if (showZeroAmount) {
            measure.text = TextSpan(text: '0', style: amountStyle);
            measure.layout();
            zeroWidth = measure.width + 2; // Room for the editing cursor.
          }
          measure.dispose();
          final stackLabel = constraints.maxWidth < inlineWidth;

          // Keep the input in the same widget slot when the layout changes.
          return Flex(
            direction: stackLabel ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: stackLabel
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.center,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.only(
                  top: stackLabel ? 8 : 0,
                  end: stackLabel ? 0 : gap,
                ),
                child: Text(label, style: labelStyle),
              ),
              Flexible(
                flex: stackLabel ? 0 : 1,
                fit: FlexFit.tight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: showZeroAmount ? _amountFocusNode.requestFocus : null,
                  child: Row(
                    textDirection: showZeroAmount ? TextDirection.ltr : null,
                    children: [
                      Flexible(
                        fit: showZeroAmount ? FlexFit.loose : FlexFit.tight,
                        child: SizedBox(
                          width: zeroWidth,
                          child: TextField(
                            controller: _amountController,
                            focusNode: _amountFocusNode,
                            onChanged: (_) => _markAmountEdited(),
                            inputFormatters: [_amountFormatter],
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textDirection: TextDirection.ltr,
                            style: amountStyle,
                            decoration: const InputDecoration(
                              hintText: '0',
                              border: InputBorder.none,
                              isDense: true,
                            ),
                          ),
                        ),
                      ),
                      if (showZeroAmount)
                        Text(r'$', style: amountStyle)
                      else
                        Icon(
                          Icons.attach_money,
                          size: iconSize,
                          color: context.shellTextPrimary,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildExchangeRate(BuildContext context) {
    final diamonds = formatPayoutDiamonds(payoutDiamondsPerDollar);
    final dollar = WalletHelper.formatUsd(1);
    final color = context.themedColor(
      const Color(0xFF6900B0),
      const Color(0xFFD8B6FF),
    );
    final style = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: color);
    final divider = Divider(height: 1, color: context.shellDivider);

    return Semantics(
      label: 'payout_exchange_rate'.trParams({
        'diamonds': diamonds,
        'usd': dollar,
      }),
      excludeSemantics: true,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(child: divider),
              const SizedBox(width: 16),
              Flexible(
                flex: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.themedColor(
                      const Color(0xFFF0E1FA),
                      AppDarkColors.accent.withValues(alpha: .22),
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 4,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(diamonds, style: style),
                          const SizedBox(width: 5),
                          Icon(Icons.diamond_outlined, size: 15, color: color),
                          const SizedBox(width: 5),
                          Text('= $dollar', style: style),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(child: divider),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPayoutMethodOption({required String title, required int index}) {
    final isSelected = _selectedPayoutMethod == index;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        _focusPage();
        setState(() {
          _selectedPayoutMethod = index;
        });
      },
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: context.themedColor(
              const Color(0xFFD9D9D9),
              AppDarkColors.border,
            ),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFF8B12DF)
                      : const Color(0xFFA0A0A0),
                  width: 2,
                ),
              ),
              padding: const EdgeInsets.all(4),
              child: isSelected
                  ? Container(
                      decoration: const BoxDecoration(
                        color: Color(0xFF8B12DF),
                        shape: BoxShape.circle,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ButtonLabel(
                title,
                // The whole row keeps its fixed height at larger font sizes.
                scaleWithSystem: true,
                alignment: AlignmentDirectional.centerStart,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: context.shellTextPrimary,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
