import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:shoeebapk/core/helpers/avatar_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import '../../app/di/injection_container.dart';
import '../../core/themes/app_dark_colors.dart';
import '../../core/widgets/app_refresh_indicator.dart';
import '../../core/widgets/app_search_field.dart';
import '../../core/widgets/app_state_view.dart';
import '../../core/widgets/settings_app_bar.dart';
import '../profile/profile_screen.dart';
import 'follow_user_model.dart';
import 'follow_visibility_sheet.dart';
import 'followings_followers_provider.dart';

import '../session/presentation/controllers/session_controller.dart';

enum FollowList { followers, following }

class FollowingScreen extends StatefulWidget {
  const FollowingScreen({
    super.key,
    required this.userId,
    required this.initialList,
    this.followersCount,
    this.followingCount,
  });

  final String userId;
  final FollowList initialList;
  final int? followersCount;
  final int? followingCount;

  @override
  State<FollowingScreen> createState() => _FollowingFragmentState();
}

class _FollowingFragmentState extends State<FollowingScreen>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late TabController _tabController;
  late int _activeListIndex;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final FollowingProvider _provider = sl<FollowingProvider>();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _activeListIndex = widget.initialList.index;
    _tabController = TabController(
      length: FollowList.values.length,
      initialIndex: _activeListIndex,
      vsync: this,
    )..addListener(_dismissSearchOnListChange);
    _provider.loadFollowers(widget.userId);
    _provider.loadFollowing(widget.userId);
  }

  void _dismissSearchOnListChange() {
    final index = _tabController.index;
    if (index == _activeListIndex) return;
    _activeListIndex = index;
    _searchFocus.unfocus();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchFocus.dispose();
    _searchController.dispose();
    _provider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return ChangeNotifierProvider.value(
      value: _provider,
      child: _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final isOwner =
        Get.find<SessionController>().session?.user?.id == widget.userId;
    final textTheme = Theme.of(context).textTheme;
    final foreground = context.shellTextPrimary;

    return ListenableBuilder(
      listenable: _tabController,
      builder: (context, body) => Scaffold(
        backgroundColor: context.shellBackground,
        appBar: SettingsAppBar(
          title: FollowList.values[_tabController.index].name.tr,
          actions: [
            if (isOwner)
              IconButton(
                padding: EdgeInsetsGeometry.fromLTRB(3, 0, 4, 0),
                tooltip: 'follow_visibility_title'.tr,
                onPressed: () => showFollowVisibilitySheet(context),
                iconSize: 15,
                icon: SvgPicture.asset(
                  'assets/icons/follow_visibility.svg',
                  width: 25,
                  height: 24,
                  colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
                ),
              ),
          ],
          bottom: TabBar(
            controller: _tabController,
            labelColor: foreground,
            unselectedLabelColor: context.shellTextSecondary,
            labelStyle: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelStyle: textTheme.titleMedium,
            dividerColor: context.shellDivider,
            indicatorSize: TabBarIndicatorSize.tab,
            indicator: UnderlineTabIndicator(
              borderSide: BorderSide(color: foreground, width: 3),
              borderRadius: const BorderRadius.all(Radius.circular(3)),
              insets: const EdgeInsets.symmetric(horizontal: 24),
            ),
            tabs: [
              Tab(child: _tabLabel(FollowList.followers, widget.followersCount)),
              Tab(child: _tabLabel(FollowList.following, widget.followingCount)),
            ],
          ),
        ),
        body: body,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Consumer<FollowingProvider>(
              builder: (context, provider, child) {
                if (provider.filteredFollowers.isEmpty &&
                    provider.filteredFollowing.isEmpty &&
                    provider.searchQuery.isEmpty) {
                  return const SizedBox.shrink();
                }

                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: AppSearchField(
                    controller: _searchController,
                    focusNode: _searchFocus,
                    hintText: 'search'.tr,
                    onChanged: _provider.updateLocalSearch,
                  ),
                );
              },
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [_buildFollowersList(), _buildFollowingList()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabLabel(FollowList list, int? count) {
    final label = list.name.tr;
    return ButtonLabel(
      count == null
          ? label
          : '$label (${NumberFormat.decimalPattern().format(count)})',
      scaleWithSystem: true,
    );
  }

  Widget _buildEmptyList({
    required String title,
    required Future<void> Function() onRefresh,
  }) {
    return AppRefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: AppStateView.centeredEmpty(
                title: title,
                message: 'pull_down_to_refresh'.tr,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Followers List ---
  Widget _buildFollowersList() {
    return Consumer<FollowingProvider>(
      builder: (context, provider, child) {
        if (provider.followersState == FollowPageState.offline) {
          return AppStateView.offline(
            onRetry: () => provider.loadFollowers(widget.userId),
          );
        }
        if (provider.followersState == FollowPageState.error) {
          return Center(child: Text('failed_load_followers'.tr));
        }
        if (provider.followersState == FollowPageState.empty ||
            (provider.followersState == FollowPageState.loaded &&
                provider.filteredFollowers.isEmpty)) {
          return _buildEmptyList(
            title: provider.searchQuery.isEmpty
                ? 'no_followers_found'.tr
                : 'no_results_found'.tr,
            onRefresh: () => provider.loadFollowers(widget.userId),
          );
        }

        final bool isLoading =
            provider.followersState == FollowPageState.loading;
        final list = isLoading
            ? List.generate(8, (i) => FollowUserModel.mock(i, "Follower Item"))
            : provider.filteredFollowers;

        return Skeletonizer(
          enabled: isLoading,
          child: ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final f = list[i];

              return Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: isLoading
                          ? null
                          : () {
                              Get.to(
                                TargetProfileScreen(
                                  userId: f.id,
                                  userImage: f.profileImage,
                                  userName: f.name,
                                  index: 0,
                                ),
                              );
                            },
                      child: Hero(
                        tag: isLoading
                            ? 'loading_follower_$i'
                            : '${f.profileImage}_follower_${f.id}',
                        child: CircleAvatar(
                          radius: 27,
                          backgroundColor: context.shellAvatarPlaceholder,
                          backgroundImage: AvatarHelper.resolve(f.profileImage),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        f.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FollowHeart(user: f, isLoading: isLoading),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  // --- Following List ---
  Widget _buildFollowingList() {
    return Consumer<FollowingProvider>(
      builder: (context, provider, child) {
        if (provider.followingState == FollowPageState.offline) {
          return AppStateView.offline(
            onRetry: () => provider.loadFollowing(widget.userId),
          );
        }
        if (provider.followingState == FollowPageState.error) {
          return Center(child: Text('failed_load_following'.tr));
        }
        if (provider.followingState == FollowPageState.empty ||
            (provider.followingState == FollowPageState.loaded &&
                provider.filteredFollowing.isEmpty)) {
          return _buildEmptyList(
            title: provider.searchQuery.isEmpty
                ? 'no_following_found'.tr
                : 'no_results_found'.tr,
            onRefresh: () => provider.loadFollowing(widget.userId),
          );
        }

        final bool isLoading =
            provider.followingState == FollowPageState.loading;
        final list = isLoading
            ? List.generate(6, (i) => FollowUserModel.mock(i, "Following Item"))
            : provider.filteredFollowing;

        return Skeletonizer(
          enabled: isLoading,
          child: ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final u = list[i];

              return Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: FollowingUserRow(
                  name: u.name,
                  avatarUrl: u.profileImage,
                  isOnline: u.isLive,
                  index: i,
                  userId: u.id,
                  isLoading: isLoading,
                  trailing: FollowHeart(user: u, isLoading: isLoading),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

// --- Following User Row ---
class FollowingUserRow extends StatelessWidget {
  final String name;
  final String avatarUrl;
  final bool isOnline;
  final int index;
  final String userId;
  final bool isLoading;

  /// Shown at the end of the row (the follow heart).
  final Widget? trailing;

  const FollowingUserRow({
    super.key,
    required this.avatarUrl,
    required this.name,
    this.isOnline = false,
    required this.index,
    required this.userId,
    this.isLoading = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Stack(
          children: [
            GestureDetector(
              onTap: isLoading
                  ? null
                  : () {
                      Get.to(
                        TargetProfileScreen(
                          userId: userId,
                          userImage: avatarUrl,
                          userName: name,
                          index: 0,
                        ),
                      );
                    },
              child: Hero(
                tag: isLoading
                    ? 'loading_following_$index'
                    : '${avatarUrl}_following_${userId}_$index',
                child: CircleAvatar(
                  radius: 27,
                  backgroundColor: context.shellAvatarPlaceholder,
                  backgroundImage: AvatarHelper.resolve(avatarUrl),
                ),
              ),
            ),
            if (isOnline)
              Positioned(
                bottom: 2,
                right: 2,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10C32B),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            name,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(width: 8),
        if (trailing != null) trailing!,
        //  SvgPicture.asset(AssetsManager.chatFollwing, width: 24),
        //  const SizedBox(width: 16),
        // SvgPicture.asset(AssetsManager.videoFollwing, width: 28),
      ],
    );
  }
}

// --- Follow heart ---
// Filled heart + "Friends" = mutual follow. Outline heart = one-way.
// Tap: follow (if I don't follow them yet) or unfollow after confirming.
class FollowHeart extends StatelessWidget {
  final FollowUserModel user;
  final bool isLoading;

  const FollowHeart({super.key, required this.user, this.isLoading = false});

  static const _purple = Color(0xFF8B2CF5);

  Future<void> _onTap(BuildContext context) async {
    final provider = context.read<FollowingProvider>();
    final viewerId = Get.find<SessionController>().session?.user?.id;

    if (user.isFollowing) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'unfollow'.tr,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text('unfollow_confirmation'.trParams({'name': user.name})),
          actions: [
            FixedButtonLayout(
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: ButtonLabel('cancel'.tr, style: const TextStyle(color: Colors.grey)),
              ),
            ),
            FixedButtonLayout(
              child: TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: ButtonLabel(
                  'unfollow'.tr,
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }

    await provider.toggleFollow(user, viewerId: viewerId);
  }

  @override
  Widget build(BuildContext context) {
    final friend = user.isFriend;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (friend && !isLoading) ...[
          Text(
            'friends'.tr,
            style: const TextStyle(
              color: Color(0xFF9E9E9E),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
        ],
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: isLoading ? null : () => _onTap(context),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                friend ? Icons.favorite : Icons.favorite_border,
                key: ValueKey(friend),
                color: _purple,
                size: 30,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
