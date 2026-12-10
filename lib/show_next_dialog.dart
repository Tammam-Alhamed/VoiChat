import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

void showPaymentGateAlert() {
  final textTheme = Get.theme.textTheme;
  Get.dialog(
    Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      elevation: 0,
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.rectangle,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min, // Wrap content tightly
          children: [
            // Modern Animated/Styled Icon Container
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFF6B6B).withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.account_balance_wallet_outlined,
                color: Color(0xFFFF6B6B),
                size: 36,
              ),
            ),
            const SizedBox(height: 24),

            // Dialog Title
            Text(
              'payment_gate_title'.tr,
              textAlign: TextAlign.center,
              style: textTheme.titleLarge?.copyWith(color: Colors.black87),
            ),
            const SizedBox(height: 12),

            // Your Message
            Text(
              'payment_gate_description'.tr,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(color: Colors.black54),
            ),
            const SizedBox(height: 32),

            // Modern Gradient Action Button
            InkWell(
              onTap: () => Get.back(),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: double.infinity,
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: GradientHelper.primaryButton,
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF7247EF).withOpacity(0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ButtonLabel(
                  'payment_gate_acknowledge'.tr,
                  scaleWithSystem: true,
                  style: textTheme.labelLarge?.copyWith(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    barrierDismissible: true, // Allows user to tap outside to dismiss
    transitionCurve: Curves.easeInOutBack, // Smooth upscale animation
  );
}
