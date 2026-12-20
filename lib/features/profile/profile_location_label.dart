import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/country_helper.dart';
import '../../core/themes/app_dark_colors.dart';
import '../../core/utils/age_policy.dart';

class ProfileLocationCaption extends StatelessWidget {
  const ProfileLocationCaption({
    super.key,
    required this.country,
    required this.birthdate,
    this.showUnknownCountry = false,
    this.showUnknownAge = true,
    this.showLocationIcon = true,
    this.style,
  });

  final String? country;
  final String? birthdate;
  final bool showUnknownCountry;
  final bool showUnknownAge;
  final bool showLocationIcon;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final countryName =
        CountryHelper.localizedName(country, Get.locale?.languageCode ?? 'en') ??
        (showUnknownCountry ? 'profile_country_unknown'.tr : null);
    final date = DateTime.tryParse(birthdate ?? '');
    final age = date != null
        ? 'profile_age'.trParams({'years': AgePolicy.ageOf(date).toString()})
        : showUnknownAge
        ? 'profile_age_unknown'.tr
        : null;
    final captionStyle =
        (Theme.of(context).textTheme.bodyMedium ??
                const TextStyle(fontSize: 14, height: 20 / 14))
            .copyWith(color: context.shellTextSecondary)
            .merge(style);
    if (countryName == null) {
      return age == null
          ? const SizedBox.shrink()
          : Text(age, style: captionStyle);
    }

    final textScaler = MediaQuery.textScalerOf(context);
    final caption = age == null
        ? Text(countryName, style: captionStyle)
        : LayoutBuilder(
            builder: (context, constraints) {
              final inline = 'profile_location_and_age'.trParams({
                'country': countryName,
                'age': age,
              });
              final measuredStyle = MediaQuery.boldTextOf(context)
                  ? captionStyle.copyWith(fontWeight: FontWeight.bold)
                  : captionStyle;
              final measure = TextPainter(
                text: TextSpan(text: inline, style: measuredStyle),
                textScaler: textScaler,
                textDirection: Directionality.of(context),
                locale: Localizations.maybeLocaleOf(context),
                maxLines: 1,
              )..layout();
              final fitsOnOneLine = measure.width <= constraints.maxWidth;
              measure.dispose();

              // Move the age as a unit when the country name needs more room.
              return Text(
                fitsOnOneLine ? inline : '$countryName\n$age',
                style: captionStyle,
              );
            },
          );
    if (!showLocationIcon) return caption;

    const iconSize = 16.0;
    final lineHeight =
        textScaler.scale(captionStyle.fontSize ?? 14) *
        (captionStyle.height ?? 20 / 14);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(
            top: ((lineHeight - iconSize) / 2).clamp(0.0, double.infinity),
          ),
          child: Icon(
            Icons.location_on_outlined,
            size: iconSize,
            color: captionStyle.color,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(child: caption),
      ],
    );
  }
}
