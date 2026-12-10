import 'dart:convert';

import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'payout_widgets.dart';

import '../../../core/themes/app_dark_colors.dart';
import '../../../core/helpers/store_helper.dart';
import '../../../core/helpers/wallet_helper.dart';
import '../../../core/widgets/settings_app_bar.dart';

typedef WithdrawalSubmission = ({PayoutReceipt? receipt});

class PayoutReceipt {
  const PayoutReceipt._(
    this.method,
    this.amount,
    this.date,
    this.details, {
    String? amountText,
    this.id,
    this.submitted = false,
  }) : _amountText = amountText;

  final String method;
  final String? id;
  final double? amount;
  final String? _amountText;
  final DateTime? date;
  final List<PayoutDetail> details;
  final bool submitted;

  static PayoutReceipt? fromTransaction(
    dynamic row, {
    List<PayoutDetail> details = const [],
  }) {
    if (row is! Map || row['status'] != 'completed') return null;
    final method = row['payment_method'];
    if (method != 'bank' && method != 'agent') return null;
    final amountText = row['amount']?.toString();
    final amount = double.tryParse(amountText ?? '');
    final date = DateTime.tryParse(
      (row['createdAt'] ?? row['created_at']).toString(),
    );
    if (amount == null || !amount.isFinite || amount <= 0 || date == null) {
      return null;
    }
    return PayoutReceipt._(
      method as String,
      amount,
      date.toLocal(),
      List.unmodifiable(details),
      amountText: amountText,
      id: row['id']?.toString(),
    );
  }

  static PayoutReceipt? fromSubmission(
    dynamic body,
    String expectedMethod, {
    List<PayoutDetail> details = const [],
  }) {
    if (body is String) {
      try {
        body = jsonDecode(body);
      } on FormatException {
        return null;
      }
    }
    if (body is! Map || body['success'] == false) return null;
    if (expectedMethod != 'bank' && expectedMethod != 'agent') return null;
    final row = body['data'];
    if (row is Map && row['status'] == 'completed') {
      final receipt = fromTransaction(row, details: details);
      return receipt?.method == expectedMethod ? receipt : null;
    }
    final status = row is Map ? row['status'] : null;
    if (status != null && status != 'pending' && status != 'approved') {
      return null;
    }
    if (status == null && body['success'] != true) return null;
    final method = row is Map ? row['payment_method'] : null;
    if (method != null && method != expectedMethod) return null;
    final amountText = row is Map ? row['amount']?.toString() : null;
    final amount = double.tryParse(amountText ?? '');
    final validAmount = amount != null && amount.isFinite && amount > 0;
    final date = row is Map
        ? DateTime.tryParse((row['createdAt'] ?? row['created_at']).toString())
        : null;
    return PayoutReceipt._(
      expectedMethod,
      validAmount ? amount : null,
      date?.toLocal(),
      List.unmodifiable(details),
      amountText: validAmount ? amountText : null,
      id: row is Map ? row['id']?.toString() : null,
      submitted: true,
    );
  }

  /// Keeps the submitted recipient with its exact server transaction ID.
  /// Amount, status and date continue to come from the API.
  Future<void> cacheRecipient(
    StoreHelper store,
    String? userId,
    Map<String, dynamic> paymentDetails, {
    String? countryCode,
  }) async {
    if (userId == null || userId.isEmpty || id == null || id!.isEmpty) return;
    try {
      final raw = store.readSomething(StoreHelper.payoutRecipientDetailsKey);
      final entries = raw is Map
          ? Map<String, dynamic>.from(raw)
          : <String, dynamic>{};
      entries['$userId:$id'] = {
        'method': method,
        'details': {
          for (final key
              in method == 'bank'
                  ? ['fullName', 'country', 'iban']
                  : ['agent', 'agencyId'])
            key: paymentDetails[key],
          if (countryCode != null) 'countryCode': countryCode,
        },
      };
      await store.box.write(StoreHelper.payoutRecipientDetailsKey, entries);
    } catch (_) {
      // A local cache failure must not turn an accepted withdrawal into a retry.
    }
  }

  static List<PayoutDetail> cachedRecipient(
    StoreHelper store,
    String? userId,
    String? transactionId,
    String method,
  ) {
    if (userId == null || transactionId == null || transactionId.isEmpty) {
      return const [];
    }
    final entries = store.readSomething(StoreHelper.payoutRecipientDetailsKey);
    final entry = entries is Map ? entries['$userId:$transactionId'] : null;
    if (entry is! Map || entry['method'] != method) return const [];
    final details = entry['details'];
    if (details is! Map) return const [];
    final rows = <PayoutDetail>[];
    void add(String key, String label, Widget icon) {
      final value = details[key]?.toString().trim();
      if (value == null || value.isEmpty) return;
      rows.add((icon: icon, label: label.tr, value: value));
    }

    if (method == 'bank') {
      add(
        'fullName',
        'payout_full_name',
        const PayoutOutlineIcon(PayoutIconType.user),
      );
      final countryCode = details['countryCode']?.toString();
      add(
        'country',
        'payout_country',
        countryCode != null && countryCode.isNotEmpty
            ? ClipOval(
                child: CountryFlag.fromCountryCode(
                  countryCode,
                  theme: const ImageTheme(width: 24, height: 24),
                ),
              )
            : const Icon(Icons.flag_outlined),
      );
      add('iban', 'payout_iban', const PayoutOutlineIcon(PayoutIconType.bank));
    } else if (method == 'agent') {
      add(
        'agent',
        'payout_agent_name',
        const PayoutOutlineIcon(PayoutIconType.user),
      );
      add(
        'agencyId',
        'payout_agency_id',
        const PayoutOutlineIcon(PayoutIconType.identity),
      );
    }
    return rows;
  }
}

class PayoutSuccessScreen extends StatelessWidget {
  const PayoutSuccessScreen({super.key, required this.receipt});

  final PayoutReceipt receipt;
  static final Future<void> _dateFormats = initializeDateFormatting();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _dateFormats,
      builder: (context, snapshot) {
        final bank = receipt.method == 'bank';
        final method = (bank ? 'payout_bank_transfer' : 'receipt_agency').tr;
        final title = receipt.submitted
            ? (bank ? 'receipt_bank_submitted' : 'receipt_submitted')
            : (bank ? 'receipt_bank_completed' : 'receipt_completed');
        final amount = receipt._amountText ?? receipt.amount;
        final receiptDate = receipt.date;
        final localizations = MaterialLocalizations.of(context);
        String? transactionDate;
        if (receiptDate != null) {
          if (snapshot.connectionState == ConnectionState.done) {
            transactionDate = DateFormat(
              'd MMM y, HH:mm',
              Get.locale?.languageCode ?? 'en',
            ).format(receiptDate);
          } else {
            final date = localizations.formatShortDate(receiptDate);
            final time = localizations.formatTimeOfDay(
              TimeOfDay.fromDateTime(receiptDate),
              alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                context,
              ),
            );
            transactionDate = '$date, $time';
          }
        }
        final rows = <PayoutDetail>[
          ...receipt.details,
          if (amount != null)
            (
              icon: const PayoutOutlineIcon(PayoutIconType.coins),
              label: 'payout_transfer_amount'.tr,
              value: WalletHelper.formatUsd(amount),
            ),
          if (transactionDate != null)
            (
              icon: const Icon(Icons.calendar_month_outlined),
              label:
                  (receipt.submitted ? 'receipt_request_date' : 'receipt_date')
                      .tr,
              value: transactionDate,
            ),
          (
            icon: const Icon(Icons.swap_horiz),
            label: 'receipt_method'.tr,
            value: method,
          ),
        ];
        final card = DefaultTextStyle.merge(
          style: Theme.of(context).textTheme.bodyMedium ?? const TextStyle(),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
            decoration: BoxDecoration(
              color: context.shellSurface,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 70,
                  height: 70,
                  padding: const EdgeInsets.all(7),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFDCFBE1),
                  ),
                  child: Container(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF00D327), Color(0xFF00C00F)],
                      ),
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 44,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  title.tr,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(
                    (receipt.submitted
                            ? 'receipt_submitted_message'
                            : 'receipt_message')
                        .trParams({'method': method}),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.themedColor(
                        const Color(0xFF50515E),
                        AppDarkColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                PayoutDetails(rows: rows),
                const SizedBox(height: 20),
                PayoutButton(
                  label: 'payout_ok'.tr,
                  solid: true,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        );
        if (receipt.submitted) {
          return Dialog(
            alignment: Alignment.bottomCenter,
            insetPadding: const EdgeInsets.fromLTRB(12, 24, 12, 20),
            backgroundColor: context.shellSurface,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(child: card),
          );
        }
        return Scaffold(
          backgroundColor: context.themedColor(
            const Color(0xFFEEEEF8),
            AppDarkColors.background,
          ),
          appBar: SettingsAppBar(
            title: method,
            backgroundColor: context.themedColor(
              const Color(0xFFEEEEF8),
              AppDarkColors.background,
            ),
          ),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(15, 8, 15, 16),
              children: [card],
            ),
          ),
        );
      },
    );
  }
}
