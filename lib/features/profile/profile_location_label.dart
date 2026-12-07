import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/country_helper.dart';
import '../../core/utils/age_policy.dart';

String profileLocationLabel(
  String? country,
  String? birthdate, {
  bool showUnknownAge = true,
}) {
  final name = CountryHelper.localizedName(
    country,
    Get.locale?.languageCode ?? 'en',
  ) ?? 'profile_country_unknown'.tr;
  final date = DateTime.tryParse(birthdate ?? '');
  if (date == null && !showUnknownAge) return name;
  return 'profile_location_and_age'.trParams({
    'country': name,
    'age': date == null
        ? 'profile_age_unknown'.tr
        : 'profile_age'.trParams({'years': AgePolicy.ageOf(date).toString()}),
  });
}

class ProfileLocationCaption extends StatelessWidget {
  const ProfileLocationCaption(
    this.label, {
    super.key,
    this.showLocationIcon = true,
    this.style = const TextStyle(color: Color(0xFF7A7A7A), fontSize: 14),
  });

  final String label;
  final bool showLocationIcon;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showLocationIcon) ...[
            Image.asset('assets/icons/location.png', width: 13, height: 13),
            const SizedBox(width: 4),
          ],
          Text(label, style: style, maxLines: 1, softWrap: false),
        ],
      ),
    );
  }
}
