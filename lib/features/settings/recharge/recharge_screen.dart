import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/assets_manager.dart';
import '../../../core/helpers/wallet_helper.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../../core/themes/gradient_helper.dart';
import '../../../core/widgets/button_label.dart';
import '../../../show_next_dialog.dart';
import '../../session/presentation/controllers/session_controller.dart';

class RechargeCenterScreen extends StatefulWidget {
  const RechargeCenterScreen({super.key});

  @override
  State<RechargeCenterScreen> createState() => _RechargeCenterScreenState();
}

class _RechargeCenterScreenState extends State<RechargeCenterScreen> {
  // Display catalog until the recharge catalog is provided by the service.
  static const _coinPackages = [
    (coins: 150, price: 1.04),
    (coins: 500, price: 2.99),
    (coins: 1300, price: 8.99),
    (coins: 2800, price: 19.99),
    (coins: 5500, price: 34.99),
    (coins: 12000, price: 59.99),
    (coins: 25000, price: 129.99),
    (coins: 50000, price: 249.99),
    (coins: 100000, price: 499.99),
  ];

  int _selectedPackageIndex = 0;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: context.shellBackground,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(context),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 46, 14, 0),
                        sliver: SliverGrid.builder(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 6,
                                mainAxisSpacing: 16,
                                childAspectRatio: .885,
                              ),
                          itemCount: _coinPackages.length,
                          itemBuilder: (context, index) {
                            final package = _coinPackages[index];
                            return _CoinPackageCard(
                              amount: WalletHelper.formatCoins(package.coins),
                              price: WalletHelper.formatUsd(package.price),
                              selected: _selectedPackageIndex == index,
                              onTap: () {
                                setState(() => _selectedPackageIndex = index);
                              },
                            );
                          },
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 20, 14, 0),
                        sliver: SliverToBoxAdapter(
                          // child: _buildPaymentMethods(context),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(12, 24, 12, 24),
                        sliver: SliverToBoxAdapter(
                          child: DecoratedBox(
                            decoration: const ShapeDecoration(
                              shape: StadiumBorder(),
                              gradient: GradientHelper.primaryButton,
                            ),
                            child: SizedBox(
                              height: 46,
                              child: TextButton(
                                onPressed: showPaymentGateAlert,
                                style: TextButton.styleFrom(
                                  shape: const StadiumBorder(),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  foregroundColor: Colors.white,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: ButtonLabel(
                                  'recharge_action'.tr,
                                  scaleWithSystem: true,
                                  style: textTheme.labelLarge?.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Widget _buildPaymentMethods(BuildContext context) {
  //   final price = WalletHelper.formatUsd(
  //     _coinPackages[_selectedPackageIndex].price,
  //   );
  //   return Column(
  //     crossAxisAlignment: CrossAxisAlignment.start,
  //     children: [
  //       Text(
  //         'recharge_choose_payment'.tr,
  //         style: Theme.of(context).textTheme.titleLarge,
  //       ),
  //       const SizedBox(height: 16),
  //       _buildPaymentMethodOption(
  //         context,
  //         title: 'Google Play',
  //         iconAsset: 'assets/icons/google-play.png',
  //         price: price,
  //       ),
  //       const SizedBox(height: 12),
  //       _buildPaymentMethodOption(
  //         context,
  //         title: 'recharge_card_payment'.tr,
  //         iconAsset: 'assets/icons/atm-card.png',
  //         price: price,
  //       ),
  //     ],
  //   );
  // }

  // Widget _buildPaymentMethodOption(
  //   BuildContext context, {
  //   required String title,
  //   required String iconAsset,
  //   required String price,
  // }) {
  //   final textTheme = Theme.of(context).textTheme;
  //   return Material(
  //     color: context.shellCard,
  //     clipBehavior: Clip.antiAlias,
  //     shape: RoundedRectangleBorder(
  //       borderRadius: BorderRadius.circular(12),
  //       side: BorderSide(
  //         color: context.themedColor(
  //           const Color(0xFFDEDEDE),
  //           AppDarkColors.border,
  //         ),
  //       ),
  //     ),
  //     child: InkWell(
  //       onTap: showPaymentGateAlert,
  //       child: Padding(
  //         padding: const EdgeInsets.all(16),
  //         child: Row(
  //           children: [
  //             Image.asset(iconAsset, width: 32, height: 32),
  //             const SizedBox(width: 16),
  //             Expanded(
  //               child: ButtonLabel(
  //                 title,
  //                 alignment: AlignmentDirectional.centerStart,
  //                 style: textTheme.titleMedium,
  //               ),
  //             ),
  //             const SizedBox(width: 8),
  //             ButtonLabel(price, style: textTheme.titleLarge),
  //           ],
  //         ),
  //       ),
  //     ),
  //   );
  // }

  Widget _buildHeader(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final foregroundColor = context.shellTextPrimary;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 14, end: 13),
      child: SizedBox(
        height: 54,
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: () => Navigator.maybePop(context),
                icon: Icon(
                  Icons.arrow_back_ios_new,
                  color: foregroundColor,
                  size: 20,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: ButtonLabel(
                'recharge_center'.tr,
                alignment: AlignmentDirectional.centerStart,
                scaleWithSystem: true,
                style: textTheme.titleLarge?.copyWith(
                  color: foregroundColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GetBuilder<SessionController>(
              builder: (controller) {
                final balance = WalletHelper.formatCoins(
                  controller.session?.user?.walletBalance,
                );
                return Container(
                  height: 30,
                  constraints: const BoxConstraints(maxWidth: 125),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  decoration: ShapeDecoration(
                    color: context.themedColor(
                      const Color(0xFFEEEEEE),
                      AppDarkColors.card,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(AssetsManager.coin, width: 18, height: 18),
                      const SizedBox(width: 2),
                      Flexible(
                        child: ButtonLabel(
                          balance,
                          style: textTheme.titleMedium?.copyWith(
                            color: foregroundColor,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CoinPackageCard extends StatelessWidget {
  const _CoinPackageCard({
    required this.amount,
    required this.price,
    required this.selected,
    required this.onTap,
  });

  final String amount;
  final String price;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final foregroundColor = context.shellTextPrimary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: context.shellCard,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            width: selected ? 1.5 : 1,
            color: selected
                ? context.themedColor(
                    const Color(0xFF8400DA),
                    AppDarkColors.accent,
                  )
                : context.themedColor(
                    const Color(0xFFDEDEDE),
                    AppDarkColors.border,
                  ),
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              children: [
                const Spacer(flex: 12),
                Expanded(
                  flex: 50,
                  child: Center(
                    child: Image.asset(
                      AssetsManager.coin,
                      width: 50,
                      height: 50,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                Expanded(
                  flex: 24,
                  child: ButtonLabel(
                    amount,
                    scaleWithSystem: true,
                    style: textTheme.headlineSmall?.copyWith(
                      color: foregroundColor,
                      fontSize: 22,
                      height: 1,
                    ),
                  ),
                ),
                const Spacer(flex: 10),
                Expanded(
                  flex: 24,
                  child: ButtonLabel(
                    price,
                    scaleWithSystem: true,
                    style: textTheme.titleLarge?.copyWith(
                      color: foregroundColor,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
                const Spacer(flex: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
