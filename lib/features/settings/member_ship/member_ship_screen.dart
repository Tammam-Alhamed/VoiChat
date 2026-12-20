import 'package:flutter/material.dart';
import 'package:shoeebapk/core/helpers/wallet_helper.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../../show_next_dialog.dart';
import '../../../core/themes/app_dark_colors.dart';

class SVIPMembershipScreen extends StatelessWidget {
  const SVIPMembershipScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: context.shellBackground,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(height: 15.h),
                      // SVIP Crown Logo
                      SizedBox(
                        width: 120.w,
                        child: Image.asset(
                          "assets/icons/svip_logo.png", // التاج الذهبي
                          fit: BoxFit.contain,
                        ),
                      ),

                      // SVIP Membership Title
                      Text(
                        "SVIP",
                        style: textTheme.headlineSmall?.copyWith(
                          color: const Color(0xFFD6A22B),
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        'svip_membership_title'.tr,
                        textAlign: TextAlign.center,
                        style: textTheme.headlineSmall?.copyWith(
                          color: const Color(0xFFD6A22B),
                        ),
                      ),

                      SizedBox(height: 12.h),

                      // Price Pill Button
                      Container(
                        padding: EdgeInsets.symmetric(
                          vertical: 10.h,
                          horizontal: 45.w,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(50.r),
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFFFFF5A5), Color(0xFFEFBE3B)],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black12,
                              blurRadius: 10,
                              offset: Offset(0, 4.h),
                            ),
                          ],
                        ),
                        child: Text(
                          'svip_monthly_price'.trParams({
                            'price': WalletHelper.formatUsd(29.99),
                          }),
                          textAlign: TextAlign.center,
                          style: textTheme.titleLarge?.copyWith(
                            color: Colors.black,
                          ),
                        ),
                      ),

                      SizedBox(height: 35.h),
                    ],
                  ),
                ),

                // Only the benefits list scrolls between the fixed offer
                // and the subscribe button.
                Expanded(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: EdgeInsets.symmetric(horizontal: 20.w),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Features list
                        _buildFeatureRow(
                          context,
                          iconPath: "assets/icons/svip_crown_badge.png",
                          title: 'svip_crown_badge'.tr,
                          description: 'svip_crown_badge_desc'.tr,
                        ),
                        SizedBox(height: 28.h),
                        _buildFeatureRow(
                          context,
                          iconPath: "assets/icons/unlimited_messages.png",
                          title: 'svip_unlimited_messages'.tr,
                          description: 'svip_unlimited_messages_desc'.tr,
                        ),
                        SizedBox(height: 28.h),
                        _buildFeatureRow(
                          context,
                          iconPath: 'assets/icons/monthly_coins.png',
                          title: 'svip_monthly_coins'.tr,
                          description: 'svip_monthly_coins_desc'.trParams({
                            'coins': WalletHelper.formatCoins(1500),
                          }),
                        ),
                        SizedBox(height: 28.h),
                        _buildFeatureRow(
                          context,
                          iconPath: "assets/icons/exclusive_gifts.png",
                          title: 'svip_exclusive_gifts'.tr,
                          description: 'svip_exclusive_gifts_desc'.tr,
                        ),
                        SizedBox(height: 28.h),
                        _buildFeatureRow(
                          context,
                          iconPath: "assets/icons/privacy_mode.png",
                          title: 'svip_privacy_mode'.tr,
                          description: 'svip_privacy_mode_desc'.tr,
                        ),
                        SizedBox(height: 28.h),
                        _buildFeatureRow(
                          context,
                          iconPath: "assets/icons/priority_support.png",
                          title: 'vip_priority_support'.tr,
                          description: 'svip_priority_support_desc'.tr,
                        ),

                        // Bottom padding so the last feature row never sits
                        // behind the sticky "Upgrade to SVIP" bar below.
                        SizedBox(height: 24.h),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            PositionedDirectional(
              top: 10.w,
              start: 0,
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SizedBox(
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
              ),
            ),
          ],
        ),
      ),
      // Sticky/fixed subscribe bar — stays pinned to the bottom regardless
      // of scroll position; only the content above scrolls.
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 16.h),
          child: GestureDetector(
            onTap: () => showPaymentGateAlert(),
            child: Container(
              width: double.infinity,
              height: 58.h,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(50.r),
                gradient: GradientHelper.primaryButton,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF7247EF).withOpacity(0.3),
                    blurRadius: 15,
                    offset: Offset(0, 8.h),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: ButtonLabel(
                'svip_upgrade'.tr,
                scaleWithSystem: true,
                style: textTheme.labelLarge?.copyWith(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureRow(
    BuildContext context, {
    required String iconPath,
    required String title,
    required String description,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Image.asset(iconPath, width: 42.w, height: 42.w, fit: BoxFit.contain),
        SizedBox(width: 18.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  color: context.shellTextPrimary,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                description,
                style: textTheme.bodyMedium?.copyWith(
                  color: context.shellTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
