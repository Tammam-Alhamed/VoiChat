import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../../core/helpers/store_helper.dart';
import '../../../core/helpers/toast_helper.dart';
import '../../../core/helpers/wallet_helper.dart';
import '../../../core/network/service_helper.dart';
import '../../../core/utils/api_status.dart';
import '../../../core/widgets/app_state_view.dart';
import '../../../core/widgets/settings_app_bar.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../../app/di/injection_container.dart';
import 'payout_success_screen.dart';
import 'payout_widgets.dart';
import '../../session/presentation/controllers/session_controller.dart';

enum _HistoryPeriod {
  week('payout_last_7_days', days: 7),
  month('payout_last_1_month', months: 1),
  threeMonths('payout_last_3_months', months: 3),
  sixMonths('payout_last_6_months', months: 6),
  year('payout_last_1_year', months: 12);

  const _HistoryPeriod(this.label, {this.days = 0, this.months = 0});
  final String label;
  final int days;
  final int months;

  DateTime start(DateTime now) {
    if (days > 0) {
      return DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: days - 1));
    }
    final month = DateTime(now.year, now.month - months);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, math.min(now.day, lastDay));
  }
}

class _WithdrawalEntry {
  final String id;
  final double amount;
  final String paymentMethod;
  final String status;
  final DateTime createdAt;
  final PayoutReceipt? receipt;

  _WithdrawalEntry({
    required this.id,
    required this.amount,
    required this.paymentMethod,
    required this.status,
    required this.createdAt,
    required this.receipt,
  });

  factory _WithdrawalEntry.fromJson(
    Map<String, dynamic> json, {
    List<PayoutDetail> details = const [],
  }) {
    final date = DateTime.tryParse(
      (json['createdAt'] ?? json['created_at'])?.toString() ?? '',
    );
    final amount = double.tryParse(json['amount']?.toString() ?? '');
    if (date == null || amount == null || !amount.isFinite) {
      throw const FormatException('Invalid withdrawal date or amount');
    }
    return _WithdrawalEntry(
      receipt: PayoutReceipt.fromTransaction(json, details: details),
      id: json['id']?.toString() ?? '',
      amount: amount,
      paymentMethod: json['payment_method']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      createdAt: date.toLocal(),
    );
  }

  String get methodLabel => switch (paymentMethod) {
    'bank' => 'payout_bank_transfer'.tr,
    'agent' => 'receipt_agency'.tr,
    _ => paymentMethod,
  };

  String get statusLabel => switch (status) {
    'completed' => 'payout_status_completed'.tr,
    'approved' => 'payout_status_approved'.tr,
    'rejected' => 'payout_status_rejected'.tr,
    'pending' => 'payout_status_pending'.tr,
    'failed' => 'payout_status_failed'.tr,
    _ => status,
  };
}

class PayoutHistoryScreen extends StatefulWidget {
  const PayoutHistoryScreen({super.key});
  @override
  State<PayoutHistoryScreen> createState() => _PayoutHistoryScreenState();
}

class _PayoutHistoryScreenState extends State<PayoutHistoryScreen> {
  final ServiceHelper _serviceHelper = sl<ServiceHelper>();
  final StoreHelper _storeHelper = sl<StoreHelper>();
  bool _isLoading = false;
  bool _hasError = false;
  bool _isExporting = false;
  _HistoryPeriod _period = _HistoryPeriod.month;
  List<_WithdrawalEntry> _entries = [];

  List<_WithdrawalEntry> get _filteredEntries {
    final now = DateTime.now();
    final start = _period.start(now);
    return _entries
        .where(
          (entry) =>
              !entry.createdAt.isBefore(start) && !entry.createdAt.isAfter(now),
        )
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_isLoading || _isExporting) return;
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    try {
      final token = _storeHelper.getAccessToken();
      final userId = Get.find<SessionController>().session?.user?.id;
      final entries = <_WithdrawalEntry>[];
      final ids = <String>{};
      var page = 1;
      var hasNextPage = true;
      while (hasNextPage) {
        final response = await _serviceHelper.getHelper(
          target: '/v1/wallet/withdrawals?page=$page&limit=50',
          token: token,
        );
        if (!mounted) return;
        if (response is! Success) {
          throw const FormatException('Withdrawal request failed');
        }
        final Map<String, dynamic> body = response.data is String
            ? jsonDecode(response.data as String)
            : response.data as Map<String, dynamic>;
        if (body['success'] == false) {
          throw const FormatException('Withdrawal request failed');
        }
        final data = body['data'];
        final rows = data is Map ? data['data'] : data;
        if (rows is! List) {
          throw const FormatException('Invalid withdrawal list');
        }
        final pageEntries = rows.map((row) {
          final json = row as Map<String, dynamic>;
          return _WithdrawalEntry.fromJson(
            json,
            details: PayoutReceipt.cachedRecipient(
              _storeHelper,
              userId,
              json['id']?.toString(),
              json['payment_method']?.toString() ?? '',
            ),
          );
        }).toList();
        var added = 0;
        for (final entry in pageEntries) {
          if (entry.id.isEmpty || ids.add(entry.id)) {
            entries.add(entry);
            added++;
          }
        }
        hasNextPage = body['meta']?['hasNextPage'] == true;
        if (hasNextPage && added == 0) {
          throw const FormatException('Withdrawal pagination did not advance');
        }
        page++;
      }
      entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      setState(() {
        _entries = entries;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  Future<void> _downloadPdf() async {
    if (_isExporting || _isLoading || _hasError) return;
    final entries = _filteredEntries;
    if (entries.isEmpty) return;
    final title = 'payout_history'.tr;
    final period = _period.label.tr;
    final rtl = Get.locale?.languageCode == 'ar';
    final headers = [
      'receipt_date'.tr,
      'payout_amount'.tr,
      'receipt_method'.tr,
      'payout_history_status'.tr,
      'payout_history_reference'.tr,
    ];
    final rows = entries
        .map(
          (entry) => [
            DateFormat('yyyy-MM-dd HH:mm').format(entry.createdAt),
            payoutMoney(entry.amount),
            entry.methodLabel,
            entry.statusLabel,
            entry.id,
          ],
        )
        .toList();
    setState(() => _isExporting = true);
    try {
      final fonts = await Future.wait([
        rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
        rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
        rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf'),
      ]);
      final regularFont = pw.Font.ttf(fonts[0]);
      final boldFont = pw.Font.ttf(fonts[1]);
      final arabicFont = pw.Font.ttf(fonts[2]);
      final arabicText = RegExp(r'[\u0600-\u06FF]');
      final document = pw.Document(title: title, author: 'VoiChat');
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          maxPages: math.max(20, entries.length * 2),
          theme: pw.ThemeData.withFont(
            base: rtl ? arabicFont : regularFont,
            bold: rtl ? arabicFont : boldFont,
            fontFallback: [rtl ? regularFont : arabicFont],
          ),
          textDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          header: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text(
                'VoiChat',
                textDirection: pw.TextDirection.ltr,
                style: pw.TextStyle(
                  font: regularFont,
                  fontSize: 12,
                  color: PdfColors.grey700,
                ),
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                title,
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(period),
              pw.SizedBox(height: 16),
            ],
          ),
          build: (_) => [
            pw.TableHelper.fromTextArray(
              tableDirection: rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
              headerDirection: rtl
                  ? pw.TextDirection.rtl
                  : pw.TextDirection.ltr,
              headers: rtl ? headers.reversed.toList() : headers,
              data: rtl
                  ? rows.map((row) => row.reversed.toList()).toList()
                  : rows,
              cellStyle: const pw.TextStyle(fontSize: 9),
              cellBuilder: (_, value, row) => pw.Text(
                value.toString(),
                textDirection: arabicText.hasMatch(value.toString())
                    ? pw.TextDirection.rtl
                    : pw.TextDirection.ltr,
                style: pw.TextStyle(
                  fontSize: 9,
                  font: arabicText.hasMatch(value.toString())
                      ? arabicFont
                      : regularFont,
                ),
              ),
              headerStyle: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey200,
              ),
              cellPadding: const pw.EdgeInsets.all(6),
              columnWidths: {
                0: pw.FlexColumnWidth(rtl ? 2 : 1.5),
                4: pw.FlexColumnWidth(rtl ? 1.5 : 2),
              },
            ),
          ],
          footer: (context) => pw.Align(
            alignment: pw.Alignment.center,
            child: pw.Text(
              '${context.pageNumber} / ${context.pagesCount}',
              textDirection: pw.TextDirection.ltr,
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
        ),
      );
      final bytes = await document.save();
      if (!mounted) return;
      await Printing.layoutPdf(
        name:
            'VoiChat_Payout_History_${DateFormat('yyyy-MM-dd').format(DateTime.now())}.pdf',
        onLayout: (_) async => bytes,
        format: PdfPageFormat.a4,
        dynamicLayout: false,
      );
    } catch (_) {
      if (mounted) ToastHelper.showErrorToast(message: 'payout_pdf_failed'.tr);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.themedColor(
      const Color(0xFFF8F9FA),
      AppDarkColors.background,
    ),
    appBar: SettingsAppBar(title: 'payout_history'.tr),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 48,
              end: 16,
              bottom: 18,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'payout_history_description'.tr,
                style: TextStyle(
                  fontSize: 13,
                  color: context.shellTextSecondary,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final filter = _buildPeriodFilter();
                final download = FixedButtonLayout(
                  child: OutlinedButton.icon(
                    onPressed:
                        _isLoading ||
                            _hasError ||
                            _isExporting ||
                            _filteredEntries.isEmpty
                        ? null
                        : _downloadPdf,
                    icon: _isExporting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined, size: 24),
                    label: ButtonLabel(
                      'payout_download_pdf'.tr,
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.shellTextPrimary,
                      side: BorderSide(color: context.shellTextSecondary),
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                );
                if (constraints.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 20) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [filter, const SizedBox(height: 10), download],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 3, child: filter),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: download),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Expanded(child: _buildBody()),
        ],
      ),
    ),
  );

  Widget _buildPeriodFilter() => PopupMenuButton<_HistoryPeriod>(
    enabled: !_isExporting,
    position: PopupMenuPosition.under,
    color: context.shellSurface,
    elevation: 5,
    constraints: const BoxConstraints(minWidth: 210),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: context.shellDivider),
    ),
    onSelected: (period) => setState(() => _period = period),
    itemBuilder: (context) => _HistoryPeriod.values
        .map(
          (period) => PopupMenuItem(
            value: period,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: period == _period ? context.shellSkeleton : null,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ButtonLabel(
                      period.label.tr,
                      alignment: AlignmentDirectional.centerStart,
                    ),
                  ),
                  if (period == _period) const Icon(Icons.check, size: 20),
                ],
              ),
            ),
          ),
        )
        .toList(),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        border: Border.all(
          color: context.shellTextSecondary.withValues(alpha: .5),
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: ButtonLabel(
              _period.label.tr,
              alignment: AlignmentDirectional.centerStart,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const Icon(Icons.keyboard_arrow_down),
        ],
      ),
    ),
  );

  Widget _buildBody() {
    if (_isLoading) {
      // Reuse the transaction layout so the shimmer matches the loaded cards.
      final placeholder = _WithdrawalEntry(
        id: '00000000',
        amount: 1000,
        paymentMethod: 'bank',
        status: 'pending',
        createdAt: DateTime(2026, 1, 1),
        receipt: null,
      );
      return Skeletonizer(
        enabled: true,
        child: ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          itemCount: 6,
          itemBuilder: (context, index) => _buildTransactionCard(placeholder),
        ),
      );
    }
    if (_hasError) return AppStateView.error(onRetry: _load);
    final entries = _filteredEntries;
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (entries.isEmpty) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: constraints.maxHeight,
                  child: AppStateView.empty(
                    icon: null,
                    title: 'payout_history_empty'.tr,
                    message: 'pull_down_to_refresh'.tr,
                  ),
                ),
              ],
            );
          }
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              final card = _buildTransactionCard(entry);
              final receipt = entry.receipt;
              if (receipt == null) return card;
              return InkWell(
                onTap: () =>
                    Get.to(() => PayoutSuccessScreen(receipt: receipt)),
                child: card,
              );
            },
          );
        },
      ),
    );
  }

  // ==========================================
  // Modern Transaction Card Widget
  // ==========================================
  Widget _buildTransactionCard(_WithdrawalEntry entry) {
    // Determine colors dynamically from the real backend status.
    Color statusBgColor;
    Color statusTextColor;
    String statusLabel;

    switch (entry.status) {
      case 'completed':
        statusBgColor = const Color(0xFFE8F5E9); // Light Green
        statusTextColor = const Color(0xFF2E7D32); // Dark Green
        statusLabel = entry.statusLabel;
        break;
      case 'approved':
        statusBgColor = const Color(0xFFE3F2FD); // Light Blue
        statusTextColor = const Color(0xFF1565C0); // Dark Blue
        statusLabel = entry.statusLabel;
        break;
      case 'rejected':
      case 'failed':
        statusBgColor = const Color(0xFFFFEBEE); // Light Red
        statusTextColor = const Color(0xFFC62828); // Dark Red
        statusLabel = entry.statusLabel;
        break;
      case 'pending':
      default:
        statusBgColor = const Color(0xFFFFF3E0); // Light Orange
        statusTextColor = const Color(0xFFE65100); // Dark Orange
        statusLabel = entry.statusLabel;
    }

    final isBank = entry.paymentMethod == 'bank';
    final methodLabel = entry.methodLabel;
    final methodIcon = isBank
        ? Icons.account_balance_outlined
        : Icons.support_agent_outlined;
    final reference = entry.id.length >= 8
        ? '#${entry.id.substring(0, 8).toUpperCase()}'
        : '#${entry.id.toUpperCase()}';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20), // Modern rounded corners
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04), // Very soft shadow
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Icon, Method, and Amount
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Circular Icon Background
              Container(
                height: 48,
                width: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F4F8), // Soft blue-grey
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  methodIcon,
                  color: const Color(0xFF4A5568),
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              // Method & Date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      methodLabel,
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('MMM d, yyyy').format(entry.createdAt),
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              // Amount
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.attach_money,
                    size: 18,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    WalletHelper.format(entry.amount),
                    style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ],
          ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Color(0xFFF0F0F0)),
          ),

          // Bottom Row: Reference Number & Status Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'payout_history_reference'.tr,
                    style: TextStyle(
                      color: Colors.grey.shade500,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    reference,
                    style: const TextStyle(
                      color: Colors.black54,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              // Status Badge Pill
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: statusBgColor,
                  borderRadius: BorderRadius.circular(20), // Pill shape
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusTextColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
