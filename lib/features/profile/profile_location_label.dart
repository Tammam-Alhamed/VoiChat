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
