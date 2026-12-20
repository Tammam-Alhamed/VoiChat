import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:skeletonizer/skeletonizer.dart'; // تأكد من استيراد مكتبة السكيلتونايزر هنا
import 'package:shoeebapk/features/chat/chat_screen.dart';
import 'package:shoeebapk/features/profile/state/target_profile_provider.dart';
import 'package:shoeebapk/core/themes/app_dark_colors.dart';
import 'package:shoeebapk/core/helpers/avatar_helper.dart';
import 'package:shoeebapk/core/widgets/app_state_view.dart';
import 'package:shoeebapk/core/widgets/settings_app_bar.dart';
import '../calls/state/calls_provider.dart';
import '../follow/following_followers.dart';
import '../home/tabs/profile/widget/full_screen_image_viewer.dart';
import '../home/tabs/profile/widget/state_item.dart';
import 'profile_count_format.dart';
import 'profile_location_label.dart';
import 'state/profile_page_state.dart';
import 'widgets/block_user_dialog.dart';
import 'widgets/profile_connection_preview.dart';
import 'widgets/profile_likes_dialog.dart';
import 'widgets/profile_media_scroll.dart';
import 'widgets/report_user_dialog.dart';
import 'widgets/states_widgets.dart';

class TargetProfileScreen extends StatefulWidget {
  final String userId;
  final String userName;
  final String userImage;
  final int index;

  const TargetProfileScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.userImage,
    required this.index,
  });

  @override
  State<TargetProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<TargetProfileScreen>
    with SingleTickerProviderStateMixin {
  int _selectedTabIndex = 0;
  late PageController _pageController; // متحكم السحب (Swipe)

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);

    // استدعاء الباكيند عند الدخول للشاشة
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<TargetProfileProvider>().reset(userId: widget.userId);
      context.read<TargetProfileProvider>().getProfile(userId: widget.userId);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _openFollowList(FollowList initialList) async {
    final provider = context.read<TargetProfileProvider>();
    final currentProfile =
        provider.targetId == widget.userId ? provider.profile : null;
    await Get.to<void>(
      () => FollowingScreen(
        userId: widget.userId,
        initialList: initialList,
        followersCount: currentProfile?.followersCount,
        followingCount: currentProfile?.followingCount,
      ),
    );
    if (!mounted || provider.targetId == widget.userId) return;

    // A profile opened from the list may have replaced the shared profile.
    provider.reset(userId: widget.userId);
    provider.getProfile(userId: widget.userId);
  }

  void _onTabTapped(int index) {
    if (_selectedTabIndex != index) {
      setState(() {
        _selectedTabIndex = index;
      });
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Widget _buildTabs() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildTabItem(iconPath: "assets/icons/gallery1.png", index: 0),
          SizedBox(width: Get.width / 3),
          _buildTabItem(iconPath: "assets/icons/gallery2.png", index: 1),
        ],
      ),
    );
  }

  Widget _buildTabItem({required String iconPath, required int index}) {
    final isSelected = _selectedTabIndex == index;
    const activeColor = Color(0xFF222222);
    const inactiveColor = Colors.grey;

    return GestureDetector(
      onTap: () => _onTabTapped(index),
      child: Column(
        children: [
          Image.asset(
            iconPath,
            width: 24,
            height: 24,
            color: isSelected ? activeColor : inactiveColor,
          ),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 50,
            height: 2,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(1),
              color: isSelected ? activeColor : Colors.transparent,
            ),
          ),
        ],
      ),
    );
  }

  /* Widget _buildPhotosGrid(TargetProfileProvider provider) {
    final posts = provider.profile?.posts ?? [];
    return GridView.builder(
      key: const ValueKey('photos_grid'),
      shrinkWrap: true,
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
        childAspectRatio: 0.9,
      ),
      itemCount: provider.pageState == ProfilePageState.loading
          ? 4
          : posts.length,
      itemBuilder: (context, index) {
        return Container(
          decoration: BoxDecoration(
            color: Colors.grey[200],
            image: provider.pageState == ProfilePageState.loading
                ? null
                : DecorationImage(
                    image: CachedNetworkImageProvider(posts[index].mediaUrl),
                    fit: BoxFit.cover,
                  ),
          ),
        );
      },
    );
  }
*/
  /* Widget _buildNoVideosPlaceholder() {
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: SizedBox(
        key: const ValueKey('no_videos'),
        height: 300,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.videocam_off,
                  size: 40,
                  color: Colors.grey.shade400,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                "No Videos Yet",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                "When you post videos, they will appear here",
                style: TextStyle(fontSize: 14, color: Colors.grey.shade500),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
*/
  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Consumer<TargetProfileProvider>(
      builder: (context, provider, child) {
        // فحص الستيتس الكبرى وتحويلها للويدجتس المنفصلة والنظيفة
        if (provider.pageState == ProfilePageState.banned) {
          return ProfileBannedWidget(
            reason: provider.banReason ?? 'profile_suspended_message'.tr,
            onBack: () => Get.back(),
          );
        }
        if (provider.pageState == ProfilePageState.blocked) {
          return ProfileBlockedWidget(onBack: () => Get.back());
        }
        if (provider.pageState == ProfilePageState.empty) {
          return ProfileEmptyWidget(onBack: () => Get.back());
        }
        if (provider.targetId == widget.userId &&
            provider.pageState == ProfilePageState.offline) {
          return Scaffold(
            backgroundColor: context.shellBackground,
            appBar: SettingsAppBar(title: 'profile'.tr),
            body: widget.userName.trim().isEmpty
                ? AppStateView.offline(onRetry: provider.retry)
                : ProfileConnectionPreview(
                    name: widget.userName,
                    avatar: widget.userImage,
                    onRetry: provider.retry,
                  ),
          );
        }
        if (provider.pageState.hasError) {
          return ProfileErrorWidget(
            error: provider.error ?? 'profile_load_failed'.tr,
            isOffline: provider.pageState == ProfilePageState.offline,
            onRetry: provider.retry,
          );
        }

        // إذا كانت الستيت تحميل (Loading) أو جاهزة (Loaded)
        final isLoading = provider.pageState == ProfilePageState.loading;
        final profileImage = isLoading
            ? widget.userImage
            : provider.profile?.profileImage;

        return Scaffold(
          backgroundColor: context.shellBackground,
          body: SafeArea(
            child: NestedScrollView(
              // تضمن ثبات هيكلية الصفحة مع الـ PageView والسكرول
              headerSliverBuilder: (context, innerBoxIsScrolled) => [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top bar
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 2,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            GestureDetector(
                              onTap: () => Get.back(),
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: Icon(Icons.arrow_back_ios_new_rounded),
                              ),
                            ),
                            PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              clipBehavior: Clip.antiAlias,
                              elevation: 8,
                              color: Colors.white,
                              onSelected: (value) {
                                switch (value) {
                                  case 'share':
                                    /*  Get.dialog(
                                      ReportUserDialog(
                                        userId: widget.userId,
                                        userName: widget.userName,
                                      ),
                                    );*/
                                    break;
                                  case 'report':
                                    Get.dialog(
                                      ReportUserDialog(
                                        userId: widget.userId,
                                        userName: widget.userName,
                                      ),
                                    );
                                    break;
                                  case 'block':
                                    Get.dialog(
                                      BlockUserDialog(
                                        userId: widget.userId,
                                        userName: widget.userName,
                                      ),
                                    );

                                    break;
                                }
                              },
                              itemBuilder: (_) => [
                                _profileMenuItem(
                                  value: 'share',
                                  icon: Icons.share,
                                  label: 'profile_share_user'.tr,
                                ),
                                _profileMenuItem(
                                  value: 'report',
                                  icon: Icons.flag_outlined,
                                  label: 'report_user'.tr,
                                ),
                                _profileMenuItem(
                                  value: 'block',
                                  icon: Icons.block,
                                  label: 'profile_block_user'.tr,
                                  color: Colors.red,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 6),

                      // Profile Info — avatar/name/location alignment and
                      // sizing mirror ProfileLoadedContent's own header
                      // (_buildProfileHeader) exactly, so "my profile" and
                      // any other user's profile look like the same design.
                      // Basic fields come straight from the constructor
                      // params so they render instantly, without waiting.
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 26),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Tap the photo to view it full screen with
                            // pinch-to-zoom (uses the freshest photo once
                            // the profile has loaded).
                            GestureDetector(
                              onTap: AvatarHelper.hasRealPhoto(profileImage)
                                  ? () => FullScreenImageViewer.open(
                                      context,
                                      profileImage,
                                    )
                                  : null,
                              child: Hero(
                                tag:
                                    'profile_avatar_${widget.userName}_${widget.index}',
                                child: CircleAvatar(
                                  backgroundColor: Colors.grey[100],
                                  radius: 35,
                                  backgroundImage: AvatarHelper.resolve(
                                    profileImage,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Flexible(
                                        child: Hero(
                                          tag:
                                              'profile_name_${widget.userName}_${widget.index}',
                                          child: Material(
                                            color: Colors.transparent,
                                            child: Text(
                                              widget.userName,
                                              style: textTheme.titleLarge
                                                  ?.copyWith(
                                                    color: context.shellTextPrimary,
                                                  ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      // هذا الجزء يدخل في تأثير الـ Skeletonizer فقط إن كان قيد التحميل
                                      Skeleton.keep(
                                        child:
                                            !isLoading &&
                                                (provider.profile?.isVerified ??
                                                    false)
                                            ? SizedBox(
                                                width: 17,
                                                height: 17,
                                                child: Image.asset(
                                                  "assets/moke/verified.png",
                                                  color: const Color(
                                                    0xFF7247EF,
                                                  ),
                                                ),
                                              )
                                            : const SizedBox(),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),

                                  // استخدام الـ Skeletonizer لتغطية الأجزاء التي تطلب تحميل من السيرفر فقط
                                  Skeletonizer(
                                    enabled: isLoading,
                                    child: ProfileLocationCaption(
                                      country: provider.profile?.country,
                                      birthdate: provider.profile?.birthdate,
                                      showUnknownCountry: isLoading,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Stats row — moved out to its own full-width row
                      // (same spaceAround layout, no extra horizontal
                      // padding) to match ProfileLoadedContent exactly,
                      // instead of being squeezed into the name column.
                      Skeletonizer(
                        enabled: isLoading,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Flexible(
                              child: InkWell(
                                onTap: isLoading
                                    ? null
                                    : () => _openFollowList(FollowList.followers),
                                child: StatItem(
                                  number: isLoading
                                      ? '000'
                                      : formatProfileCount(
                                          provider.profile!.followersCount,
                                        ),
                                  label: 'followers'.tr,
                                ),
                              ),
                            ),
                            Flexible(
                              child: InkWell(
                                onTap: isLoading
                                    ? null
                                    : () => _openFollowList(FollowList.following),
                                child: StatItem(
                                  number: isLoading
                                      ? '000'
                                      : formatProfileCount(
                                          provider.profile!.followingCount,
                                        ),
                                  label: 'following'.tr,
                                ),
                              ),
                            ),
                            Flexible(
                              child: InkWell(
                                onTap: isLoading
                                    ? null
                                    : () => showProfileLikesDialog(context),
                                child: StatItem(
                                  number: isLoading ? '000' : '—',
                                  label: 'profile_likes'.tr,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Bio Section — optional. If the user hasn't written
                      // one, this simply renders nothing instead of a
                      // placeholder sentence, so the layout stays clean.
                      if (isLoading)
                        Skeletonizer(
                          enabled: true,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 33),
                            child: Text(
                              'profile_no_bio'.tr,
                              style: textTheme.bodyLarge?.copyWith(
                                color: context.shellTextPrimary,
                              ),
                            ),
                          ),
                        )
                      else if ((provider.profile!.bio ?? '').trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 33),
                          child: Text(
                            provider.profile!.bio!,
                            style: textTheme.bodyLarge?.copyWith(
                              color: context.shellTextPrimary,
                            ),
                          ),
                        ),

                      const SizedBox(height: 24),

                      // Action Buttons
                      Skeletonizer(
                        enabled: isLoading,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 26),
                          child: _buildProfileActions(provider, isLoading),
                        ),
                      ),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
                ProfileMediaHeader(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildTabs(),
                      const SizedBox(height: 8),
                      Container(
                        height: 1,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        color: const Color(0xFFE0E0E0),
                      ),
                      const SizedBox(height: 2),
                    ],
                  ),
                ),
              ],
              // الـ Body تم تحويله لـ PageView لدعم الـ Swipe الكامل والناعم كما طلبت
              body: PageView(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() {
                    _selectedTabIndex = index;
                  });
                },
                children: [
                  Skeletonizer(
                    enabled: isLoading,
                    child: ProfileMediaScroll(
                      key: PageStorageKey('${widget.userId}_profile_posts'),
                      sliver: ProfilePostsGrid(
                        posts: provider.profile?.posts ?? [],
                        videos: false,
                        isLoading: isLoading,
                        emptyMessageKey: 'user_photos_will_appear_here',
                      ),
                    ),
                  ),
                  Skeletonizer(
                    enabled: isLoading,
                    child: ProfileMediaScroll(
                      key: PageStorageKey('${widget.userId}_profile_videos'),
                      sliver: ProfilePostsGrid(
                        posts: provider.profile?.posts ?? [],
                        videos: true,
                        isLoading: isLoading,
                        emptyMessageKey: 'user_videos_will_appear_here',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileActions(TargetProfileProvider provider, bool isLoading) {
    final isFollowing = !isLoading && provider.profile!.isFollowing;
    final follow = (isFollowing ? 'unfollow' : 'follow').tr;
    final message = 'message'.tr;
    final video = 'video_call'.tr;
    const gap = 12.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final labelStyle = _AnimatedActionButton.balancedLabelStyle(
          context,
          buttonWidth: (constraints.maxWidth - 2 * gap) / 3,
          labels: [(follow, false), (message, false), (video, true)],
        );
        return Row(
          children: [
            Expanded(
              child: Skeleton.ignore(
                child: _AnimatedActionButton(
                  text: follow,
                  labelStyle: labelStyle,
                  textColor: isFollowing ? Colors.black : Colors.white,
                  bgColor: isFollowing
                      ? const Color(0xFFEDEDED)
                      : const Color(0xFFFF3C1F),
                  onTap: isFollowing
                      ? () => provider.unFollowUser(userId: widget.userId)
                      : () => provider.followUser(userId: widget.userId),
                ),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: Skeleton.ignore(
                child: _AnimatedActionButton(
                  text: message,
                  labelStyle: labelStyle,
                  textColor: Colors.black,
                  bgColor: const Color(0xFFEDEDED),
                  onTap: () => ChatScreen.open(
                    receiverId: widget.userId,
                    userName: widget.userName,
                    userAvatar: widget.userImage,
                  ),
                ),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: Skeleton.ignore(
                child: _AnimatedActionButton(
                  text: video,
                  labelStyle: labelStyle,
                  textColor: Colors.white,
                  bgColor: AppDarkColors.accent,
                  iconAsset: 'assets/icons/video_call.png',
                  onTap: () => context.read<CallsProvider>().initiateCall(
                    receiverId: widget.userId,
                    receiverName: widget.userName,
                    receiverImage: widget.userImage,
                    callType: 'video',
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  PopupMenuItem<String> _profileMenuItem({
    required String value,
    required IconData icon,
    required String label,
    Color? color,
  }) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, color: color ?? Colors.grey, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: color ?? context.shellTextPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Stat numbers now use the shared StatItem widget (imported from
// ProfileLoadedContent's own folder) instead of a locally duplicated
// look-alike, so the two profile pages can never visually drift apart.
class _AnimatedActionButton extends StatelessWidget {
  final String text;
  final TextStyle labelStyle;
  final Color textColor;
  final Color bgColor;
  final VoidCallback onTap;
  final String? iconAsset;
  const _AnimatedActionButton({
    required this.text,
    required this.labelStyle,
    required this.textColor,
    required this.bgColor,
    required this.onTap,
    this.iconAsset,
  });

  static const double _height = 42;
  static const double _radius = 21;
  static const double _fontSize = 13;
  static const double _maxLabelSize = 16;
  static const double _maxLabelSizeDifference = 2;
  static const double _iconSize = 14;
  static const double _iconGap = 3;
  static const _padding = EdgeInsets.symmetric(horizontal: 6, vertical: 5);

  static TextStyle balancedLabelStyle(
    BuildContext context, {
    required double buttonWidth,
    required List<(String text, bool hasIcon)> labels,
  }) {
    final labelSize = math.min(
      MediaQuery.textScalerOf(context).scale(_fontSize),
      _maxLabelSize,
    );
    final baseStyle = Theme.of(context).textTheme.labelLarge ?? const TextStyle();
    final labelStyle = baseStyle.copyWith(
      fontSize: labelSize,
      height: 16 / 13,
    );
    final width = math.max(0.0, buttonWidth - _padding.horizontal);
    final height = _height - _padding.vertical;
    final iconScale = labelSize / _fontSize;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    );

    var smallestSize = labelSize;
    for (final (text, hasIcon) in labels) {
      painter.text = TextSpan(text: text, style: labelStyle);
      painter.layout();
      final contentWidth =
          painter.width + (hasIcon ? (_iconSize + _iconGap) * iconScale : 0.0);
      final contentHeight = hasIcon
          ? math.max(painter.height, _iconSize * iconScale)
          : painter.height;
      final fit = math.min(width / contentWidth, height / contentHeight);
      smallestSize = math.min(smallestSize, labelSize * fit);
    }
    painter.dispose();

    return labelStyle.copyWith(
      fontSize: math.min(labelSize, smallestSize + _maxLabelSizeDifference),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asset = iconAsset;
    final iconScale = (labelStyle.fontSize ?? _fontSize) / _fontSize;
    return _HoverableButton(
      onTap: onTap,
      child: Container(
        height: _height,
        padding: _padding,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          color: bgColor,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (asset != null) ...[
                Image.asset(
                  asset,
                  width: _iconSize * iconScale,
                  height: _iconSize * iconScale,
                  color: textColor,
                  excludeFromSemantics: true,
                ),
                SizedBox(width: _iconGap * iconScale),
              ],
              Text(
                text,
                textScaler: TextScaler.noScaling,
                maxLines: 1,
                softWrap: false,
                style: labelStyle.copyWith(color: textColor),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoverableButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _HoverableButton({required this.child, required this.onTap});
  @override
  State<_HoverableButton> createState() => _HoverableButtonState();
}

class _HoverableButtonState extends State<_HoverableButton> {
  bool _isHovered = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          transform: Matrix4.identity()..scale(_isHovered ? 1.05 : 1.0),
          child: widget.child,
        ),
      ),
    );
  }
}
