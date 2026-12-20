import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import '../data/report_user_enum.dart';
import '../state/target_profile_provider.dart'; // Make sure the provider path is correct
import '../../../core/themes/app_dark_colors.dart';

class ReportUserDialog extends StatefulWidget {
  final String userId;
  final String userName;

  const ReportUserDialog({
    super.key,
    required this.userId,
    required this.userName,
  });

  @override
  State<ReportUserDialog> createState() => _ReportUserDialogState();
}

class _ReportUserDialogState extends State<ReportUserDialog> {
  // Using Enum as default value instead of text strings
  final ValueNotifier<ReportReason> selectedReason =
      ValueNotifier<ReportReason>(ReportReason.spam);
  final TextEditingController descController = TextEditingController();

  @override
  void dispose() {
    selectedReason.dispose();
    descController.dispose();
    super.dispose();
  }

  Future<void> _pickReason(BuildContext context, ReportReason current) async {
    FocusScope.of(context).unfocus();
    final reason = await showModalBottomSheet<ReportReason>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: context.shellSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) {
        final accent = _reasonAccent(sheetContext);
        return FractionallySizedBox(
          heightFactor: .72,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                SizedBox(height: 11),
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
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(0, 8, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'report_main_reason'.tr,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: sheetContext.shellTextPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 30, color: sheetContext.shellDivider),
                Expanded(
                  child: Scrollbar(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      itemCount: ReportReason.values.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 2),
                      itemBuilder: (context, index) {
                        final option = ReportReason.values[index];
                        final isSelected = option == current;
                        // Keep the row's highlight and ink inside the scroll viewport.
                        return Material(
                          color: isSelected
                              ? accent.withValues(alpha: .12)
                              : Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            selected: isSelected,
                            iconColor: context.shellTextSecondary,
                            selectedColor: accent,
                            textColor: context.shellTextPrimary,
                            titleTextStyle: TextStyle(
                              fontSize: 15,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                            leading: Icon(option.icon, size: 20),
                            title: Text(option.titleKey.tr),
                            trailing: isSelected
                                ? const Icon(Icons.check_rounded, size: 20)
                                : null,
                            onTap: () => Navigator.pop(sheetContext, option),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!context.mounted || reason == null) return;
    selectedReason.value = reason;
  }

  Color _reasonAccent(BuildContext context) =>
      context.themedColor(const Color(0xFF7247EF), const Color(0xFFC3A5FF));

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: context.shellSurface,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Consumer<TargetProfileProvider>(
            builder: (context, provider, child) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.report_problem_rounded,
                        color: Color(0xFF7247EF),
                        size: 24,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'report_user'.tr,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: context.shellTextPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'report_main_reason'.tr,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),

                  ValueListenableBuilder<ReportReason>(
                    valueListenable: selectedReason,
                    builder: (context, currentReason, child) {
                      return Material(
                        color: context.themedColor(
                          const Color(0xFFF9F9F9),
                          AppDarkColors.card,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: context.shellDivider),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: Icon(
                            currentReason.icon,
                            size: 20,
                            color: _reasonAccent(context),
                          ),
                          title: ButtonLabel(
                            currentReason.titleKey.tr,
                            alignment: AlignmentDirectional.centerStart,
                            style: TextStyle(
                              fontSize: 14,
                              color: context.shellTextPrimary,
                            ),
                          ),
                          trailing: const Icon(Icons.expand_more_rounded),
                          onTap: provider.reportLoader
                              ? null
                              : () => _pickReason(context, currentReason),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 16),
                  Text(
                    'report_additional_details'.tr,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),

                  TextField(
                    controller: descController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'report_details_hint'.tr,
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: Colors.grey,
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF9F9F9),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: FixedButtonLayout(
                          child: TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              backgroundColor: context.themedColor(
                                const Color(0xFFEDEDED),
                                AppDarkColors.card,
                              ),
                            ),
                            onPressed: provider.reportLoader
                                ? null
                                : () => Navigator.pop(context),
                            child: ButtonLabel(
                              'cancel'.tr,
                              style: TextStyle(
                                color: context.shellTextPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FixedButtonLayout(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              backgroundColor: const Color(0xFF7247EF),
                              elevation: 0,
                            ),
                            onPressed: provider.reportLoader
                                ? null
                                : () async {
                                    // Passing the string value required by the API directly from the Extension
                                    final reason = selectedReason.value;
                                    final details = descController.text.trim();
                                    final description =
                                        reason.value == 'other' &&
                                            reason != ReportReason.other
                                        ? '${reason.titleKey.tr}${details.isEmpty ? '' : ': $details'}'
                                        : details;
                                    final reported = await provider.reportUser(
                                      userId: widget.userId,
                                      userName: widget.userName,
                                      reason: reason.value,
                                      description: description,
                                    );
                                    if (reported &&
                                        context.mounted &&
                                        ModalRoute.of(context)?.isCurrent ==
                                            true) {
                                      Navigator.pop(context);
                                    }
                                  },
                            child: provider.reportLoader
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : ButtonLabel(
                                    'report_submit'.tr,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
