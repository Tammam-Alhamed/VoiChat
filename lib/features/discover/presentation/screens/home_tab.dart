import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/assets_manager.dart';
import 'package:shoeebapk/core/helpers/wallet_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import 'package:shoeebapk/features/leader_board/leader_board_screen.dart';
import 'package:shoeebapk/features/settings/recharge/recharge_screen.dart';

import '../../../notification/notification_screen.dart';
import 'country_selection_screen.dart';
import '../../../search_by_id/search_by_id_screen.dart';
import '../../../home/presentation/controllers/navigation_controller.dart';
import '../widgets/home_tab_content.dart';
import '../../../../core/widgets/sliver_app_bar_delegate.dart';
import '../../../../core/themes/app_dark_colors.dart';
import '../../../../core/themes/gradient_helper.dart';

import '../../../session/presentation/controllers/session_controller.dart';
import '../controllers/discover_controller.dart';
import '../../../live/presentation/controllers/live_entry_controller.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({super.key, this.onTabChanged});

  final VoidCallback? onTabChanged;

  @override
  HomeTabState createState() => HomeTabState();
}

class HomeTabState extends State<HomeTab> with TickerProviderStateMixin {
  int index = 0;

  static const _tabs = {
    'Home': 'home',
    'Live': 'live',
    'Online': 'online',
    'Country': 'country',
  };

  late final TabController _tabController;
  final _scrollViewKey = GlobalKey<NestedScrollViewState>();
  final _refreshKeys = {
    for (final tab in _tabs.keys) tab: GlobalKey<RefreshIndicatorState>(),
  };

  void showHome() {
    if (_tabController.index != 0) _tabController.index = 0;
  }

  bool refreshCurrentTabIfScrolled() {
    final scrollView = _scrollViewKey.currentState;
    if (scrollView == null || !scrollView.outerController.hasClients) {
      return false;
    }

    final tab = _tabs.keys.elementAt(index);
    final indicator = _refreshKeys[tab]!.currentState;
    final outer = scrollView.outerController.position;
    // The nested controller can have positions from multiple pages attached.
    final gridIsScrolled =
        indicator != null &&
        scrollView.innerController.positions.any(
          (position) =>
              _isScrolled(position) &&
              position.context.storageContext
                      .findAncestorStateOfType<RefreshIndicatorState>() ==
                  indicator,
        );
    if (!_isScrolled(outer) && !gridIsScrolled) return false;

    // Moving the outer position to its start also resets the nested grid.
    outer.jumpTo(outer.minScrollExtent);
    _refreshWithIndicator(tab);
    return true;
  }

  bool _isScrolled(ScrollPosition position) =>
      position.hasPixels &&
      position.hasContentDimensions &&
      position.pixels > position.minScrollExtent;

  Future<void> refreshHomeWithIndicator() => _refreshWithIndicator('Home');

  Future<void> _refreshWithIndicator(String tab) async {
    final refreshKey = _refreshKeys[tab]!;
    if (refreshKey.currentState == null) {
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    final indicator = refreshKey.currentState;
    if (indicator != null) {
      await indicator.show();
    } else {
      await Get.find<DiscoverController>().refreshTab(tab);
    }
  }

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: _tabs.length, vsync: this);

    _tabController.addListener(() {
      final selectedIndex = _tabController.index;
      if (index == selectedIndex) return;
      index = selectedIndex;
      widget.onTabChanged?.call();

      // Start the first request as soon as the tab is selected.
      Get.find<DiscoverController>().fetchTabIfIdle(_tabs.keys.elementAt(index));
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Only load the tab that's actually visible on entry;
      // the rest load lazily as the user switches to them.
      Get.find<DiscoverController>().fetchTabIfIdle(_tabs.keys.elementAt(index));
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<SessionController>(
      builder: (_) => _buildSessionScope(context),
    );
  }

  Widget _buildSessionScope(BuildContext context) {
    return GetBuilder<NavigationController>(
      builder: (navProvider) {
        final bool isActive = navProvider.currentIndex == 0;

        return Scaffold(
          floatingActionButtonLocation:
              FloatingActionButtonLocation.miniCenterDocked,

          floatingActionButton: InkWell(
            // Resumes a still-running live session if there is one;
            // otherwise opens the pre-live setup screen (goal, filters,
            // share) — the broadcast only starts from its Go Live button.
            onTap: () => Get.find<LiveEntryController>().openGoLive(),
            child: SvgPicture.asset(
              AssetsManager.liveVideoButton,
              colorMapper: const _LiveButtonColorMapper(),
            ),
          ),

          backgroundColor: context.shellBackground,

          body: SafeArea(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              opacity: isActive ? 1.0 : 0.0,

              child: AnimatedSlide(
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeOutQuart,
                offset: isActive ? Offset.zero : const Offset(0, 0.04),

                child: NestedScrollView(
                  key: _scrollViewKey,
                  floatHeaderSlivers: true,
                  physics: const ClampingScrollPhysics(),

                  headerSliverBuilder: (context, innerBoxIsScrolled) {
                    return [
                      SliverAppBar(
                        floating: true,
                        snap: true,
                        pinned: false,
                        surfaceTintColor: context.shellBackground,
                        elevation: 0,
                        backgroundColor: context.shellBackground,
                        automaticallyImplyLeading: false,
                        titleSpacing: 0,

                        title: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              InkWell(
                                onTap: () => Get.to(RechargeCenterScreen()),
                                borderRadius: BorderRadius.circular(23),

                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(23),
                                    color: context.themedColor(
                                      const Color(0xFFF2F2F2),
                                      AppDarkColors.card,
                                    ),
                                  ),

                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),

                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: Image.asset(
                                          AssetsManager.coin,
                                          fit: BoxFit.cover,
                                        ),
                                      ),

                                      const SizedBox(width: 2),

                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 116,
                                        ),
                                        child: ButtonLabel(
                                          WalletHelper.formatAmount(
                                            Get.find<SessionController>()
                                                .session!
                                                .user!
                                                .walletBalance,
                                          ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: context.shellTextPrimary,
                                              ),
                                          scaleWithSystem: true,
                                        ),
                                      ),

                                      const SizedBox(width: 8),

                                      Container(
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.black,
                                        ),
                                        width: 21,
                                        height: 21,
                                        child: const Center(
                                          child: Icon(
                                            Icons.add,
                                            color: Colors.white,
                                            size: 15,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              const Spacer(),


                              // IconButton(
                              //   icon: SvgPicture.asset(
                              //     "assets/icons/cub.svg",
                              //     width: 21,
                              //     colorFilter: context.isAppDarkMode
                              //         ? const ColorFilter.mode(
                              //             Colors.white,
                              //             BlendMode.srcIn,
                              //           )
                              //         : null,
                              //   ),
                              //   onPressed: () =>
                              //       Get.to(const LeaderboardScreen()),
                              // ),
                              IconButton(
                                icon: SvgPicture.asset(
                                  "assets/icons/search.svg",
                                  width: 23,
                                  colorFilter: context.isAppDarkMode
                                      ? const ColorFilter.mode(
                                          Colors.white,
                                          BlendMode.srcIn,
                                        )
                                      : null,
                                ),
                                onPressed: () => Get.to(SearchByIdScreen()),
                              ),

                              IconButton(
                                icon: SvgPicture.asset(
                                  "assets/icons/notification.svg",
                                  width: 21,
                                  colorFilter: context.isAppDarkMode
                                      ? const ColorFilter.mode(
                                          Colors.white,
                                          BlendMode.srcIn,
                                        )
                                      : null,
                                ),
                                onPressed: () => Get.to(NotificationsScreen()),
                              ),
                            ],
                          ),
                        ),
                      ),

                      SliverPersistentHeader(
                        pinned: true,
                        delegate: SliverAppBarDelegate(
                          TabBar(
                            controller: _tabController,

                            padding: const EdgeInsets.symmetric(horizontal: 10),

                            labelPadding: const EdgeInsets.only(right: 10),

                            indicatorSize: TabBarIndicatorSize.label,

                            indicator: UnderlineTabIndicator(
                              borderSide: BorderSide(
                                width: 3,
                                color: context.shellTextPrimary,
                              ),
                              insets: EdgeInsets.zero,
                            ),

                            dividerColor: context.themedColor(
                              const Color(0xFFF5F5F5),
                              AppDarkColors.divider,
                            ),

                            dividerHeight: 1,

                            labelStyle: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(color: context.shellTextPrimary),

                            unselectedLabelStyle: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w400,
                                  color: context.themedColor(
                                    const Color(0xFF202020),
                                    AppDarkColors.textSecondary,
                                  ),
                                ),

                            splashFactory: NoSplash.splashFactory,

                            overlayColor: WidgetStateProperty.all(
                              Colors.transparent,
                            ),

                            tabs: [
                              for (final label in _tabs.values)
                                Tab(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(label.tr, maxLines: 1),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ];
                  },

                  body: TabBarView(
                    controller: _tabController,
                    physics: const ClampingScrollPhysics(),

                    children: [
                      HomeTabContent(
                        tabName: 'Home',
                        refreshKey: _refreshKeys['Home'],
                      ),

                      HomeTabContent(
                        tabName: 'Live',
                        refreshKey: _refreshKeys['Live'],
                      ),

                      HomeTabContent(
                        tabName: 'Online',
                        refreshKey: _refreshKeys['Online'],
                      ),

                      HomeTabContent(
                        tabName: 'Country',
                        refreshKey: _refreshKeys['Country'],
                        showFilter: true,
                        onFilterTap: () => _onCountryFilterTap(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _onCountryFilterTap(BuildContext context) {
    final viewModel = Get.find<DiscoverController>();

    Get.to<String?>(
      () => CountrySelectionScreen(initialValue: viewModel.selectedCountry),
    )?.then((countryCode) {
      // If countryCode is null, it means user cleared
      // filter or just went back.
      viewModel.setCountryFilter(countryCode);
    });
  }
}

class _LiveButtonColorMapper extends ColorMapper {
  const _LiveButtonColorMapper();

  @override
  Color substitute(
    String? id,
    String elementName,
    String attributeName,
    Color color,
  ) {
    final colors = GradientHelper.primaryButton.colors;
    if (attributeName == 'stop-color') {
      if (id == 'button-gradient-start') return colors.first;
      if (id == 'button-gradient-end') return colors.last;
    }
    if (id == 'camera-detail' && attributeName == 'fill') {
      return Color.lerp(colors.first, colors.last, 0.4)!;
    }
    return color;
  }
}
