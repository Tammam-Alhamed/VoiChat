import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shoeebapk/core/themes/app_dark_colors.dart';

import 'package:get/get.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import '../../core/localization/localization_service.dart';
import '../session/presentation/controllers/session_controller.dart';

class InviteLinkScreen extends StatefulWidget {
  const InviteLinkScreen({super.key});

  @override
  State<InviteLinkScreen> createState() => _InviteLinkScreenState();
}

class _InviteLinkScreenState extends State<InviteLinkScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  bool _isCopied = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _shareReferralCode() async {
    HapticFeedback.lightImpact();

    final code = Get.find<SessionController>().session!.user!.profileId!;

    // Real OS share sheet (Messages, WhatsApp, email, etc.) instead of a
    // fake toast that claimed to open one but never did anything.
    await SharePlus.instance.share(
      ShareParams(text: 'invite_share_message'.trParams({'code': code})),
    );
  }

  void _copyReferralCode() {
    HapticFeedback.lightImpact();
    final code = Get.find<SessionController>().session!.user!.profileId!;
    Clipboard.setData(ClipboardData(text: code));

    setState(() => _isCopied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _isCopied = false);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'invite_code_copied'.trParams({'code': code}),
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: const Color(0xFF2E7D32), // Success Green
        margin: const EdgeInsets.all(20),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = context.themedColor(
      const Color(0xFFF8F9FA),
      AppDarkColors.background,
    );
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        centerTitle: LocalizationService.isArabic ? false : null,
        leadingWidth: 44,
        titleSpacing: 4,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: backgroundColor,

        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new,
            color: context.shellTextPrimary,
            size: 20,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            'invite_friends_title'.tr,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: context.shellTextPrimary,
              letterSpacing: LocalizationService.isArabic ? 0 : -0.5,
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 20),

                          // Hero Graphic
                          Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              color: const Color(0xFF7247EF).withOpacity(0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.share,
                                size: 48,
                                color: Color(0xFF7247EF),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),

                          // Titles
                          Text(
                            'invite_refer_and_earn'.tr,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              color: context.shellTextPrimary,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'invite_description'.tr,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: Colors.grey.shade600,
                              height: 1.4,
                            ),
                          ),

                          const SizedBox(height: 40),

                          // Unified Referral Code Card
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.04),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'invite_your_referral_code'.tr,
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: Colors.grey.shade500,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        Get.find<SessionController>()
                                            .session!
                                            .user!
                                            .profileId!,
                                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                          color: Colors.black87,
                                          letterSpacing: 1.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // Copy Button
                                InkWell(
                                  onTap: _copyReferralCode,
                                  borderRadius: BorderRadius.circular(16),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 16,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _isCopied
                                          ? const Color(0xFF2E7D32)
                                          : const Color(0xFFF0EFFF),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Icon(
                                      _isCopied
                                          ? Icons.check_rounded
                                          : Icons.copy_rounded,
                                      color: _isCopied
                                          ? Colors.white
                                          : const Color(0xFF7247EF),
                                      size: 24,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 48),

                          // How it works
                          Text(
                            'invite_how_it_works'.tr,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: Colors.grey.shade400,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildStepItem(
                                Icons.send_rounded,
                                'share'.tr,
                                'invite_send_code'.tr,
                              ),
                              _buildStepItem(
                                Icons.group_add_rounded,
                                'invite_step_invite'.tr,
                                'invite_friends_join'.tr,
                              ),
                              _buildStepItem(
                                Icons.diamond_rounded,
                                'invite_step_earn'.tr,
                                'invite_get_rewards'.tr,
                              ),
                            ],
                          ),
                          const SizedBox(height: 40),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Fixed Share Button
                  InkWell(
                    onTap: _shareReferralCode,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: double.infinity,
                      height: 60,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: GradientHelper.primaryButton,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF7247EF).withOpacity(0.3),
                            blurRadius: 15,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.share_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                            child: ButtonLabel(
                              'invite_share_link'.tr,
                              scaleWithSystem: true,
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepItem(IconData icon, String title, String subtitle) {
    return Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: const Color(0xFF7247EF), size: 24),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: context.shellTextPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }
}
