import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../../show_next_dialog.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../session/presentation/controllers/session_controller.dart';
import '../widget/contact_verify_sheet.dart';

class VerifiedAccountScreen extends StatefulWidget {
  const VerifiedAccountScreen({super.key});

  @override
  State<VerifiedAccountScreen> createState() => _VerifiedAccountScreenState();
}

class _VerifiedAccountScreenState extends State<VerifiedAccountScreen> {
  static const _verificationPurple = Color(0xFF7414CC);

  @override
  void initState() {
    // TODO: implement initState
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.shellBackground,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // App Bar - Back Button
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 8.h),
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

            Padding(
              padding: EdgeInsets.symmetric(horizontal: 20.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(height: 10.h),

                  Stack(
                    alignment: Alignment.center,
                    children: [
                      // The badge asset has a transparent check mark.
                      SizedBox(
                        width: 46.w,
                        height: 40.w,
                        child: const ColoredBox(color: Colors.white),
                      ),
                      Image.asset(
                        'assets/icons/verified_main.png',
                        width: 100.w,
                        height: 100.w,
                        fit: BoxFit.contain,
                        color: _verificationPurple,
                        colorBlendMode: BlendMode.srcIn,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ),

                  SizedBox(height: 24.h),

                  // Titles
                  Text(
                    "Purple Verified+",
                    style: TextStyle(
                      color: context.shellTextPrimary,
                      fontSize: 26.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    "999 Coins /Month",
                    style: TextStyle(
                      color: const Color(0xFF7B13E2),
                      fontSize: 18.sp,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: 32.h),
                  // Upgrade Status Button

                  // Section Title
                  Text(
                    "Verified Account Details",
                    style: TextStyle(
                      color: context.shellTextPrimary,
                      fontSize: 20.sp,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 5.h),
                ],
              ),
            ),

            // Only the account details scroll below the fixed offer.
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: 20.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(height: 40.h),

                    // Features List
                   _buildFeatureItem(
                          context: context,
                          icon: Icon(
                            Icons.phone,
                            size: 24.sp,
                            color: const Color(0xFF7247EF),
                          ),
                          title: 'verified_plus_phone_verification'.tr,
                          subtitle: 'verified_plus_verify_phone'.tr,
                        ),

                    SizedBox(height: 30.h),
                    _buildFeatureItem(
                      context: context,
                      icon: _featureAsset(
                        'assets/icons/priority_assistance.png',
                      ),
                      title: "Protection Layer",
                      subtitle: "Extra safety against impersonation",
                    ),
                    SizedBox(height: 30.h),
                    _buildFeatureItem(
                      context: context,
                      icon: _featureAsset('assets/icons/service.png'),
                      title: "Priority Assistance",
                      subtitle: "Direct access to VIP support",
                    ),
                    SizedBox(height: 30.h),
                    _buildFeatureItem(
                      context: context,
                      icon: _featureAsset(
                        'assets/icons/trusted_visibility.png',
                      ),
                      title: "Trusted Visibility",
                      subtitle: "Higher credibility in the community",
                    ),
                    // Bottom padding so the last feature row never sits
                    // behind the sticky "Upgrade Status" bar below.
                    SizedBox(height: 24.h),
                  ],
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
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30.r),
                gradient: GradientHelper.primaryButton,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF7247EF).withOpacity(0.3),
                    blurRadius: 15,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: ButtonLabel(
                "Upgrade Status",
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _featureAsset(String path) => Image.asset(
    path,
    fit: BoxFit.contain,
    errorBuilder: (context, error, stackTrace) =>
        Icon(Icons.verified_user, color: _verificationPurple, size: 20.sp),
  );

  Widget _buildFeatureItem({
    required BuildContext context,
    required Widget icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
  }) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Icon Container
        Container(
          width: 45.w,
          height: 45.w,
          decoration: BoxDecoration(
            color: context.themedColor(
              const Color(0xFFF8F4FF),
              AppDarkColors.card,
            ),
            borderRadius: BorderRadius.circular(12.r),
          ),
          padding: EdgeInsets.all(10.w),
          child: icon,
        ),
        SizedBox(width: 18.w),
        // Text Content
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: context.shellTextPrimary,
                  fontSize: 17.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                subtitle,
                style: TextStyle(
                  color: context.themedColor(
                    const Color(0xFF7A7A7A),
                    AppDarkColors.textSecondary,
                  ),
                  fontSize: 13.sp,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}
