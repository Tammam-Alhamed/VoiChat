import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';
import 'package:shoeebapk/core/utils/display_name_policy.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import 'birthday_select_screen.dart';

import '../controllers/auth_controller.dart';

class YourNameScreen extends StatefulWidget {
  const YourNameScreen({super.key});

  @override
  State<YourNameScreen> createState() => _YourNameScreenState();
}

class _YourNameScreenState extends State<YourNameScreen> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _nameController.text.trim();
    final nameBlocked = name.isNotEmpty && DisplayNamePolicy.isBlocked(name);
    final canContinue = name.isNotEmpty && !nameBlocked;
    const warningColor = Colors.redAccent;

    return Scaffold(
      resizeToAvoidBottomInset: true,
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
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: 20.h),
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
                    'welcome_exclaim'.tr,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 32.sp,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 10.h),
                  Text(
                    'enter_name_to_continue'.tr,
                    style: TextStyle(color: Colors.white70, fontSize: 16.sp),
                  ),
                  SizedBox(height: 40.h),
                  Container(
                    height: 60.h,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(30.r),
                      border: Border.all(
                        color: nameBlocked
                            ? warningColor
                            : const Color(0xFF31266A),
                      ),
                      color: Colors.white.withOpacity(0.05),
                    ),
                    child: TextField(
                      controller: _nameController,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'name'.tr,
                        hintStyle: TextStyle(
                          color: Colors.white38,
                          fontSize: 16.sp,
                        ),
                        border: InputBorder.none,
                        suffixIcon: nameBlocked
                            ? const Icon(
                                Icons.warning_amber_rounded,
                                color: warningColor,
                              )
                            : null,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 20.w,
                          vertical: 15.h,
                        ),
                      ),
                    ),
                  ),
                  if (nameBlocked)
                    Padding(
                      padding: EdgeInsets.only(
                        top: 8.h,
                        left: 16.w,
                        right: 16.w,
                      ),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          'profile_name_not_allowed'.tr,
                          style: TextStyle(
                            color: warningColor,
                            fontSize: 14.sp,
                          ),
                        ),
                      ),
                    ),
                  SizedBox(height: 123.h),
                  Padding(
                    padding: EdgeInsets.only(bottom: 40.h),
                    child: GestureDetector(
                      onTap: canContinue
                          ? () {
                              Get.find<AuthController>().setPendingName(name);
                              Get.to(() => const BirthdayScreen());
                            }
                          : null,
                      child: Container(
                        width: double.infinity,
                        height: 55.h,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30.r),
                          gradient: canContinue
                              ? GradientHelper.primaryButton
                              : GradientHelper.primaryButton.scale(0.4),
                        ),
                        alignment: Alignment.center,
                        child: ButtonLabel(
                          'continue'.tr,
                          style: TextStyle(
                            color: Colors.white,

                            fontSize: 18.sp,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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
}
