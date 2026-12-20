import 'package:country_flags/country_flags.dart';
import 'package:flutter/material.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import 'package:get/get.dart';

import '../country_helper.dart';
import '../themes/app_dark_colors.dart';
import 'app_search_field.dart';

class PhoneCountryPickerSheet extends StatefulWidget {
  const PhoneCountryPickerSheet._({
    required this.selected,
    required this.useAuthStyle,
  });

  final Country? selected;
  final bool useAuthStyle;

  static Future<Country?> show(
    BuildContext context, {
    Country? selected,
    bool useAuthStyle = false,
  }) => showModalBottomSheet<Country>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PhoneCountryPickerSheet._(
      selected: selected,
      useAuthStyle: useAuthStyle,
    ),
  );

  @override
  State<PhoneCountryPickerSheet> createState() =>
      _PhoneCountryPickerSheetState();
}

class _PhoneCountryPickerSheetState extends State<PhoneCountryPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final countries = CountryHelper.countries.where((country) {
      return country.name.toLowerCase().contains(_query) ||
          country.dial.contains(_query) ||
          country.code.toLowerCase() == _query;
    }).toList();
    final foreground = widget.useAuthStyle
        ? Colors.white
        : context.shellTextPrimary;
    final secondary = widget.useAuthStyle
        ? Colors.white70
        : context.shellTextSecondary;
    final outline = widget.useAuthStyle
        ? const Color(0xFF31266A)
        : context.shellDivider;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: .8,
        child: Material(
          color: context.shellSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: widget.useAuthStyle
                  ? const LinearGradient(
                      colors: [Color(0xFF060912), Color(0xFF111032)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    )
                  : null,
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: widget.useAuthStyle
                          ? Colors.white24
                          : context.shellDivider,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Text(
                    'select_country'.tr,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: AppSearchInput(
                      onChanged: (value) =>
                          setState(() => _query = value.trim().toLowerCase()),
                      style: TextStyle(color: foreground, fontSize: 14),
                      decoration: InputDecoration(
                        prefixIcon: Icon(Icons.search, color: secondary),
                        hintText: 'search_country_or_code'.tr,
                        hintStyle: TextStyle(color: secondary, fontSize: 14),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: outline),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: const BorderSide(
                            color: AppDarkColors.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: countries.length,
                      itemBuilder: (context, index) {
                        final country = countries[index];
                        final selected = country.code == widget.selected?.code;
                        return ListTile(
                          onTap: () => Navigator.pop(context, country),
                          selected: selected,
                          selectedTileColor: AppDarkColors.accent.withValues(
                            alpha: .12,
                          ),
                          leading: ClipOval(
                            child: CountryFlag.fromCountryCode(
                              country.code,
                              theme: const ImageTheme(width: 32, height: 32),
                            ),
                          ),
                          title: ButtonLabel(
                            country.name,
                            alignment: AlignmentDirectional.centerStart,
                            style: TextStyle(color: foreground),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ButtonLabel(
                                country.dial,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(color: secondary),
                              ),
                              if (selected) ...[
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.check,
                                  color: AppDarkColors.accent,
                                  size: 18,
                                ),
                              ],
                            ],
                          ),
                        );
                      },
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
