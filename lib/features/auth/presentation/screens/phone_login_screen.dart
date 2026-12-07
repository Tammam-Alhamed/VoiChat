import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import '../../../../core/country_helper.dart';
import '../../../../core/helpers/toast_helper.dart';
import '../../../../core/widgets/phone_country_picker_sheet.dart';
import '../widgets/footer_widget.dart';
import 'otp_screen.dart';

import '../controllers/auth_controller.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});

  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final TextEditingController _phoneController = TextEditingController();

  // Default: Syria +963
  Country _selectedCountry = const Country('Syria', 'SY', '+963');

  Future<void> _openCountryPicker() async {
    final result = await PhoneCountryPickerSheet.show(
      context,
      selected: _selectedCountry,
      useAuthStyle: true,
    );
    if (mounted && result != null) {
      setState(() => _selectedCountry = result);
    }
  }

  Future<void> _handleSendOtp() async {
    final phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      ToastHelper.showErrorToast(message: 'enter_valid_phone_number'.tr);
      return;
    }

    // Some phone formats might include the + in the text field or starting 0
    final fullPhone =
        '${_selectedCountry.dial}${phone.startsWith('0') ? phone.substring(1) : phone}';

    final authProvider = Get.find<AuthController>();
    final success = await authProvider.sendOtp(fullPhone);

    if (success) {
      Get.to(() => OTPScreen(contactInfo: fullPhone));
    } else {
      ToastHelper.showErrorToast(
        message: authProvider.errorMessage ?? 'failed_to_send_otp'.tr,
      );
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    return Scaffold(
      body: Container(
        width: 1.sw,
        height: 1.sh,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff060912), Color(0xff111032)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 30.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: 20.h),
                // زر الرجوع
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 28.sp,
                  ),
                ),
                SizedBox(height: 40.h),
                Text(
                  'continue_with_phone'.tr,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 30.sp,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 10.h),
                Text(
                  'phone_otp_subtitle'.tr,
                  style: TextStyle(color: Colors.white70, fontSize: 16.sp),
                ),
                SizedBox(height: 40.h),
                // حقل الإدخال
                Container(
                  height: 60.h,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30.r),
                    border: Border.all(
                      color: const Color(0xFF31266A),
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(width: 15.w),

                      // علم افتراضي (استخدم مكتبتك)
                      GestureDetector(
                        onTap: () => _openCountryPicker(),
                        child: Row(
                          children: [
                            // تم استبدال الحاوية الحمراء بكود المكتبة الفعلي
                            ClipOval(
                              child: SizedBox(
                                width: 25.w,
                                height: 25.w,
                                child: CountryFlag.fromCountryCode(
                                  _selectedCountry
                                      .code, // هنا نمرر كود الدولة المختار (مثل SY أو PL)
                                ),
                              ),
                            ),
                            SizedBox(width: 8.w),
                            ButtonLabel(
                              _selectedCountry.dial,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16.sp,
                              ),
                            ),
                            Icon(
                              Icons.keyboard_arrow_down,
                              color: Colors.white,
                              size: 20.sp,
                            ),
                          ],
                        ),
                      ),

                      VerticalDivider(
                        color: Colors.white24,
                        indent: 15.h,
                        endIndent: 15.h,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          style: const TextStyle(color: Colors.white),
                          decoration: InputDecoration(
                            hintText: 'mobile_number'.tr,
                            hintStyle: TextStyle(
                              color: Colors.white38,
                              fontSize: 15.sp,
                            ),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10.w,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 80.h),
                // زر Continue المتدرج
                GetBuilder<AuthController>(
                  builder: (auth) {
                    final isLoading = auth.isLoading;
                    return GestureDetector(
                      onTap: isLoading ? null : _handleSendOtp,
                      child: Container(
                        width: double.infinity,
                        height: 55.h,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30.r),
                          gradient: GradientHelper.primaryButton,
                        ),
                        alignment: Alignment.center,
                        child: isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.5,
                                ),
                              )
                            : ButtonLabel(
                                'continue'.tr,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18.sp,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    );
                  },
                ),
                const Spacer(),

                // نصوص الشروط بالأسفل
                if (!isKeyboardOpen) FooterWidget(),
                SizedBox(height: 30.h),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
