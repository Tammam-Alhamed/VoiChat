import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get/utils.dart';
import 'package:provider/provider.dart';
import 'package:shoeebapk/core/themes/app_dark_colors.dart';
import 'package:shoeebapk/features/settings/state/account_setting_provider.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../core/helpers/toast_helper.dart';
import '../../core/localization/localization_service.dart';
import '../../core/widgets/settings_app_bar.dart';
import '../../core/widgets/settings_widgets.dart';
import 'linked_device_screen.dart';
import 'widget/contact_verify_sheet.dart';

import '../session/presentation/controllers/session_controller.dart';

class AccountSettingScreen extends StatelessWidget {
  const AccountSettingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return GetBuilder<SessionController>(
      builder: (_) => _buildSessionScope(context),
    );
  }

  Widget _buildSessionScope(BuildContext context) {
    return Scaffold(
      backgroundColor: context.shellBackground,
      appBar: SettingsAppBar(title: "account".tr),
      body: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: SettingsMetrics.pagePadding,
        ),
        children: [
          const SizedBox(height: 10),

          /// Personal Info
          SettingsSectionHeader(title: "personal_info".tr),
          const SizedBox(height: 6),

          // --- Phone Number Section ---
          Get.find<SessionController>().session!.user!.phone != null
              ? SettingsRow(
                  leadingIcon: Icons.phone,
                  title: "phone_number".tr,
                  subtitle:
                      Get.find<SessionController>().session!.user!.phone!,
                  onTap: () => showUpdateFieldSheet(context, isPhone: true),
                )
              : SettingsRow(
                  leadingIcon: Icons.phone,
                  title: "phone_number".tr,
                  trailing: const Icon(Icons.add, size: 24),
                  onTap: () => showUpdateFieldSheet(context, isPhone: true),
                ),

          // --- Email/Google Section ---
          Get.find<SessionController>().session!.user!.email != null
              ? SettingsRow(
                  leadingIcon: Icons.mail_outline,
                  title: "Google", // brand name — not translated
                  subtitle:
                      Get.find<SessionController>().session!.user!.email!,
                  // The account's email can't be changed.
                  trailing: const Icon(
                    Icons.lock_outline,
                    size: 18,
                    color: Color(0xFF7A7A7A),
                  ),
                  onTap: () => ToastHelper.showInfoToast(
                    message: "Your account's email can't be changed",
                  ),
                )
              : SettingsRow(
                  leadingIcon: Icons.mail_outline,
                  title: "Google", // brand name — not translated
                  trailing: const Icon(Icons.add, size: 24),
                  onTap: () => showUpdateFieldSheet(context, isPhone: false),
                ),
          const SizedBox(height: 20),

          /// Other
          SettingsSectionHeader(title: "other".tr),
          const SizedBox(height: 6),

          SettingsRow(
            title: "join_an_agency".tr,
            trailing: const SettingsChevron(),
            titleStyle: const TextStyle(
              fontSize: 16.0,
            ),
            onTap: () {
              if (Get.find<SessionController>()
                      .session!
                      .user!
                      .referredByProfileId !=
                  null) {
                ToastHelper.showInfoToast(message: "already_in_agency".tr);
                return;
              }
              showJoinAgencySheet(context);
            },
          ),
          SettingsRow(
            title:
                "${"linked_device".tr} "
                "(${Get.find<SessionController>().session?.linkedDevices.length ?? 0})",
            subtitle: "see_all_devices_desc".tr,
            trailing: const SettingsChevron(),
            titleStyle: const TextStyle(
              fontSize: 16.0,
            ),
            onTap: () {
              Get.to(const LinkedDeviceScreen());
            },
          ),
          SettingsRow(
            title: "language_settings".tr,
            trailing: const SettingsChevron(),
            titleStyle: const TextStyle(
              fontSize: 16.0,
            ),
            onTap: () => _showLanguageSheet(context),
          ),
          SettingsRow(
            title: "delete_account".tr,
            trailing: const SettingsChevron(),
            titleStyle: const TextStyle(
              fontSize: 16.0,
            ),
            onTap: () {
              showDeleteAccountSheet(context);
            },
          ),
        ],
      ),
    );
  }

  // --- Change phone / add email (confirmed with a one-time code) ---
  void showUpdateFieldSheet(BuildContext context, {required bool isPhone}) {
    final accountProvider = context.read<AccountSettingProvider>();
    if (accountProvider.isUpdating) {
      ToastHelper.showInfoToast(message: "update_in_progress".tr);
      return;
    }
    final currentUser = Get.find<SessionController>().session!.user!;
    if (!isPhone && currentUser.email != null) {
      ToastHelper.showInfoToast(
        message: "Your account's email can't be changed",
      );
      return;
    }
    ContactVerifySheet.show(
      context,
      isPhone: isPhone,
      initialValue: isPhone ? currentUser.phone : null,
    );
  }

  void showJoinAgencySheet(BuildContext context) {
    final accountProvider = context.read<AccountSettingProvider>();

    if (accountProvider.isUpdating) {
      ToastHelper.showInfoToast(message: "Operation in progress...");
      return;
    }

    var referralCode = '';
    FocusScope.of(context).unfocus();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 450),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 20,
                ),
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
                      "enter_referral_code".tr,
                      style: const TextStyle(
                        fontSize: 20,
                        fontFamily: 'Open Sans',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      "referral_code_desc".tr,
                      style: const TextStyle(
                        fontSize: 16,
                        fontFamily: 'Open Sans',
                      ),
                    ),
                    const SizedBox(height: 25),
                    TextField(
                      onChanged: (value) => referralCode = value,
                      decoration: InputDecoration(
                        hintText: "enter_code".tr,
                        hintStyle: const TextStyle(
                          color: Color(0xFF7A7A7A),
                          fontSize: 18,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 16,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: const BorderSide(
                            color: Color(0xFFBBBBBB),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15),
                          borderSide: const BorderSide(
                            color: Color(0xFF7247EF),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Consumer<AccountSettingProvider>(
                      builder: (context, provider, _) {
                        final bool loading = provider.isUpdating;
                        return SizedBox(
                          width: double.infinity,
                          child: FixedButtonLayout(
                            child: ElevatedButton(
                              onPressed: loading
                                  ? null
                                  : () async {
                                      final code = referralCode.trim();
                                      if (code.isEmpty) {
                                        ToastHelper.showErrorToast(
                                          message: "enter_valid_referral_code".tr,
                                        );
                                        return;
                                      }

                                      final bool success = await accountProvider
                                          .joinAgency(agentId: code);

                                      if (success &&
                                          sheetContext.mounted &&
                                          ModalRoute.of(
                                                sheetContext,
                                              )?.isCurrent ==
                                              true) {
                                        Navigator.pop(sheetContext);
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                padding: EdgeInsets.zero,
                                backgroundColor: Colors.transparent,
                                disabledBackgroundColor: Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(50),
                                ),
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 60),
                                child: Ink(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: loading
                                        ? GradientHelper.disabledButton
                                        : GradientHelper.primaryButton,
                                    borderRadius: const BorderRadius.all(
                                      Radius.circular(50),
                                    ),
                                  ),
                                  child: Center(
                                    heightFactor: 1,
                                    child: loading
                                        ? const SizedBox(
                                            width: 24,
                                            height: 24,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                              color: Colors.white,
                                            ),
                                          )
                                        : ButtonLabel(
                                            "join_agency".tr,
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
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void showDeleteAccountSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final buttonTextStyle = Theme.of(context).textTheme.labelLarge?.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
        );
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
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
              child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Text(
                "delete_this_account".tr,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontFamily: 'Open Sans',
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                "delete_account_desc".tr,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, fontFamily: 'Open Sans'),
              ),
              const SizedBox(height: 16),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: "${"all_word".tr} ",
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'Open Sans',
                        color: Colors.black,
                      ),
                    ),
                    TextSpan(
                      text: "personal_data".tr,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'Open Sans',
                        color: Color(0xFF7B13E2),
                      ),
                    ),
                    TextSpan(
                      text: " ${"will_be_removed".tr}",
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'Open Sans',
                        color: Colors.black,
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: GradientHelper.primaryButton,
                    borderRadius: BorderRadius.all(Radius.circular(50)),
                  ),
                  child: FixedButtonLayout(
                    child: TextButton(
                      onPressed: () {
                        // TODO: Implement delete account functionality
                        Navigator.pop(context);
                        ToastHelper.showInfoToast(
                          message: "delete_account_coming_soon".tr,
                        );
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 60),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        shape: const StadiumBorder(),
                        textStyle: buttonTextStyle,
                      ),
                      child: ButtonLabel(
                        "confirm_account_deletion".tr,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FixedButtonLayout(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.black,
                      minimumSize: const Size(0, 60),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      side: const BorderSide(color: Color(0xFFBBBBBB)),
                      shape: const StadiumBorder(),
                      textStyle: buttonTextStyle,
                    ),
                    child: ButtonLabel(
                      "cancel".tr,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showLanguageSheet(BuildContext context) async {
    final localization = LocalizationService();
    final language = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _LanguagePickerSheet(initialLanguage: localization.getLanguage()),
    );

    if (language == null || !context.mounted) return;
    localization.changeLanguage(language);
    // ToastHelper.showInfoToast(
    //   message: 'language_set_to'.trParams({'language': language}),
    // );
  }
}

class _LanguagePickerSheet extends StatefulWidget {
  const _LanguagePickerSheet({required this.initialLanguage});

  final String initialLanguage;

  @override
  State<_LanguagePickerSheet> createState() => _LanguagePickerSheetState();
}

class _LanguagePickerSheetState extends State<_LanguagePickerSheet> {
  static const _languages = LocalizationService.languages;
  late final FixedExtentScrollController _wheel;
  late int _selected;

  @override
  void initState() {
    super.initState();
    final savedIndex = _languages.indexOf(widget.initialLanguage);
    _selected = savedIndex >= 0 ? savedIndex : _languages.indexOf('English');
    _wheel = FixedExtentScrollController(initialItem: _selected);
  }

  @override
  void dispose() {
    _wheel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rowHeight = math.max(
      44.0,
      MediaQuery.textScalerOf(context).scale(20) + 24,
    );
    final handleColor = context.themedColor(
      const Color(0xFFC7C6CB),
      AppDarkColors.textSecondary,
    );

    return Material(
      color: context.shellSurface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wheelHeight = math.min(
              rowHeight * 5,
              math.max(rowHeight * 3, constraints.maxHeight - 196),
            );
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: handleColor,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'select_language'.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.shellTextPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'choose_preferred_language'.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.shellTextSecondary,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 18),
                  _buildWheel(context, rowHeight, wheelHeight),
                  const SizedBox(height: 26),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: GradientHelper.primaryButton,
                        borderRadius: BorderRadius.all(Radius.circular(30)),
                      ),
                      child: FixedButtonLayout(
                        child: TextButton(
                          onPressed: () =>
                              Navigator.pop(context, _languages[_selected]),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 48),
                            shape: const StadiumBorder(),
                            textStyle: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: ButtonLabel('apply'.tr),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildWheel(
    BuildContext context,
    double rowHeight,
    double wheelHeight,
  ) {
    return SizedBox(
      height: wheelHeight,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Container(
                height: rowHeight,
                decoration: BoxDecoration(
                  color: context.themedColor(
                    const Color(0xFFEBE4FA),
                    AppDarkColors.accent.withValues(alpha: .24),
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),
          ),
          ListWheelScrollView.useDelegate(
            controller: _wheel,
            itemExtent: rowHeight,
            diameterRatio: 12,
            perspective: .001,
            physics: const FixedExtentScrollPhysics(),
            onSelectedItemChanged: (index) => setState(() => _selected = index),
            childDelegate: ListWheelChildBuilderDelegate(
              childCount: _languages.length,
              builder: (context, index) {
                final selected = index == _selected;
                return Semantics(
                  button: true,
                  selected: selected,
                  child: GestureDetector(
                    onTap: () => _wheel.jumpToItem(index),
                    behavior: HitTestBehavior.opaque,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (!selected &&
                            index + 1 != _selected &&
                            index < _languages.length - 1)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              widthFactor: .78,
                              child: Divider(
                                height: 1,
                                color: context.shellDivider.withValues(
                                  alpha: .07,
                                ),
                              ),
                            ),
                          ),
                        Center(
                          child: ButtonLabel(
                            _languages[index],
                            style: TextStyle(
                              color: selected
                                  ? context.shellTextPrimary
                                  : context.shellTextSecondary,
                              fontSize: 20,
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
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
