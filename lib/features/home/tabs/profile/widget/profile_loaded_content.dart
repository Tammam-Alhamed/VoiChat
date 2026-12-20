import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/assets_manager.dart';
import 'package:shoeebapk/core/helpers/avatar_helper.dart';
import 'package:shoeebapk/core/helpers/media_picker_helper.dart';
import 'package:shoeebapk/core/helpers/toast_helper.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import 'package:shoeebapk/features/settings/account_center_screen.dart';
import 'package:shoeebapk/core/themes/gradient_helper.dart';

import '../../../../../testlivekit/test_livekit_screen.dart';
import '../viewmodel/profile_tab_viewmodel.dart';

import '../../../../follow/following_followers.dart';
import '../../../../profile/profile_count_format.dart';
import '../../../../profile/profile_location_label.dart';
import '../../../../profile/widgets/profile_likes_dialog.dart';
import '../../../../profile/widgets/profile_media_scroll.dart';
import '../../../../../core/themes/app_dark_colors.dart';
import 'state_item.dart';

class ProfileLoadedContent extends StatelessWidget {
  final ProfileTabViewModel provider;
  final PageController pageController;
  final int selectedTabIndex;
  final Animation<double> fadeAnimation;
  final Animation<Offset> slideAnimation;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onTabTapped;
  final void Function(BuildContext context, String? image) onAvatarTap;
  final VoidCallback onEditPhotoTap;
  final ValueChanged<String> onPostLongPress;

  const ProfileLoadedContent({
    super.key,
    required this.provider,
    required this.pageController,
    required this.selectedTabIndex,
    required this.fadeAnimation,
    required this.slideAnimation,
    required this.onPageChanged,
    required this.onTabTapped,
    required this.onAvatarTap,
    required this.onEditPhotoTap,
    required this.onPostLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final profile = provider.profile!.data!;
    final userId = profile.id;
    return SafeArea(
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTopBar(context),
                  const SizedBox(height: 12),
                  _buildProfileHeader(context),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Flexible(
                        child: InkWell(
                          onTap: () => Get.to(
                            () => FollowingScreen(
                              userId: userId,
                              initialList: FollowList.followers,
                              followersCount: profile.followersCount,
                              followingCount: profile.followingCount,
                            ),
                          ),
                          child: StatItem(
                            number: formatProfileCount(
                              provider.profile!.data!.followersCount,
                            ),
                            label: 'followers'.tr,
                          ),
                        ),
                      ),
                      Flexible(
                        child: InkWell(
                          onTap: () => Get.to(
                            () => FollowingScreen(
                              userId: userId,
                              initialList: FollowList.following,
                              followersCount: profile.followersCount,
                              followingCount: profile.followingCount,
                            ),
                          ),
                          child: StatItem(
                            number: formatProfileCount(
                              provider.profile!.data!.followingCount,
                            ),
                            label: 'following'.tr,
                          ),
                        ),
                      ),
                      Flexible(
                        child: InkWell(
                          onTap: () => showProfileLikesDialog(context),
                          child: StatItem(
                            number: '—',
                            label: 'profile_likes'.tr,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildBio(context),
                  const SizedBox(height: 24),
                  _buildAddPostButton(context),
                  const SizedBox(height: 24),
                ],
              ),
            ),
            ProfileMediaHeader(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildTabs(context),
              ),
            ),
          ];
        },
        body: PageView(
          controller: pageController,
          onPageChanged: onPageChanged,
          children: [
            ProfileMediaScroll(
              key: PageStorageKey('${userId}_own_profile_posts'),
              sliver: ProfilePostsGrid(
                posts: provider.posts,
                videos: false,
                emptyMessageKey: 'photos_will_appear_here',
                onPostLongPress: onPostLongPress,
              ),
            ),
            ProfileMediaScroll(
              key: PageStorageKey('${userId}_own_profile_videos'),
              sliver: ProfilePostsGrid(
                posts: provider.posts,
                videos: true,
                emptyMessageKey: 'videos_will_appear_here',
                onPostLongPress: onPostLongPress,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'profile_id_label'.trParams({
                'id': provider.profile!.data!.profileId,
              }),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: context.shellTextSecondary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (provider.isBusy) ...[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 18),
          ],
          GestureDetector(
            onTap: () => Get.to(() => const TestLiveKitScreen()),
            child: const Icon(
              Icons.sensors,
              color: Color(0xff872EDF),
              size: 22,
            ),
          ),
          const SizedBox(width: 18),
          SvgPicture.asset(
            AssetsManager.share,
            semanticsLabel: 'share'.tr,
            width: 20,
            height: 20,
            colorFilter: context.isAppDarkMode
                ? const ColorFilter.mode(Colors.white, BlendMode.srcIn)
                : null,
          ),
          const SizedBox(width: 18),
          GestureDetector(
            onTap: () => Get.to(() => const AccountCenterScreen()),
            child: SvgPicture.asset(
              AssetsManager.setting,
              semanticsLabel: 'settings'.tr,
              width: 20,
              height: 20,
              colorFilter: context.isAppDarkMode
                  ? const ColorFilter.mode(Colors.white, BlendMode.srcIn)
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileHeader(BuildContext context) {
    // Falls back to the bundled default avatar when the user has no photo
    // set, or when the only photo on file is the one Google auto-fetched
    // (never something the user actually picked in-app) — see AvatarHelper.
    final profileImage = provider.profile!.data!.profileImage;
    final imageProvider = AvatarHelper.resolve(profileImage);
    return FadeTransition(
      opacity: fadeAnimation,
      child: SlideTransition(
        position: slideAnimation,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Stack(
                children: [
                  GestureDetector(
                    onTap: AvatarHelper.hasRealPhoto(profileImage)
                        ? () => onAvatarTap(context, profileImage)
                        : null,
                    child: CircleAvatar(
                      backgroundColor: context.shellAvatarPlaceholder,
                      radius: 35,
                      backgroundImage: imageProvider,
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: onEditPhotoTap,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xD32B2B2B),
                          ),
                          child: const Icon(
                            Icons.add,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            provider.profile!.data!.name,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(color: context.shellTextPrimary),
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (provider.profile!.data!.isVerified)
                          SizedBox(
                            width: 17,
                            height: 17,
                            child: Image.asset(
                              "assets/moke/verified.png",
                              color: const Color(0xFF7247EF),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ProfileLocationCaption(
                      country: provider.profile!.data!.country,
                      birthdate: provider.profile!.data!.birthdate,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBio(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 33),
      child: Text(
        provider.profile!.data!.bio ?? 'profile_no_bio'.tr,
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
          color: context.shellTextPrimary,
        ),
      ),
    );
  }

  Widget _buildAddPostButton(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: () async {
          if (provider.isBusy) return;
          final media = await MediaPickerHelper.pick(
            context,
            preferAndroidPhotoPicker: true,
          );
          if (!context.mounted || media == null || provider.isBusy) return;
          final result = await provider.addPost(
            File(media.path),
            mimeType: media.mimeType,
          );
          if (!context.mounted || result == null) return;
          if (result == PostUploadResult.added) {
            onTabTapped(media.isVideo ? 1 : 0);
            return;
          }
          final messageKey = switch (result) {
            PostUploadResult.offline => 'no_internet_connection_desc',
            PostUploadResult.tooLarge => 'profile_post_too_large',
            PostUploadResult.unsupported => 'profile_post_unsupported_format',
            _ => 'profile_post_upload_failed',
          };
          ToastHelper.showErrorToast(message: messageKey.tr);
        },
        child: Container(
          width: 235,
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            gradient: GradientHelper.primaryButton,
            borderRadius: BorderRadius.circular(50),
          ),
          alignment: Alignment.center,
          child: ButtonLabel(
            'profile_add_post'.tr,
            scaleWithSystem: true,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabs(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildTabItem(iconPath: "assets/icons/gallery1.png", index: 0),
          SizedBox(width: context.width / 3),
          _buildTabItem(iconPath: "assets/icons/gallery2.png", index: 1),
        ],
      ),
    );
  }

  Widget _buildTabItem({required String iconPath, required int index}) {
    final isSelected = selectedTabIndex == index;
    const activeColor = Color(0xFF222222);
    const inactiveColor = Colors.grey;

    return GestureDetector(
      onTap: () => onTabTapped(index),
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
}
