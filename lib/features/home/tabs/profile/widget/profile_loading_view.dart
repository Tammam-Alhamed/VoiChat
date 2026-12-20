import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../../../../core/assets_manager.dart';
import '../../../../../core/themes/app_dark_colors.dart';
import '../../../../../core/widgets/app_state_view.dart';

/// Shown while [ProfileTabViewModel.pageState] is [PageState.loading].
///
/// Mirrors the shape of the loaded profile screen (avatar, name line,
/// stats row, bio, button, tabs, grid) so the shimmer placeholder lines up
/// with the real content once it loads in.
class ProfileLoadingView extends StatelessWidget {
  const ProfileLoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return Skeletonizer(
      enabled: true,
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top bar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'profile_id_label'.trParams({'id': '000000'}),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: context.shellTextSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    const Icon(Icons.share, size: 20),
                    const SizedBox(width: 18),
                    SvgPicture.asset(
                      AssetsManager.setting,
                      width: 20,
                      height: 20,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Avatar + name + location
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 26),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 35,
                      backgroundColor: context.shellAvatarPlaceholder,
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'name'.tr,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'country'.tr,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Stats row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 26),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Flexible(child: _StatSkeleton(label: 'followers'.tr)),
                    Flexible(child: _StatSkeleton(label: 'following'.tr)),
                    Flexible(child: _StatSkeleton(label: 'profile_likes'.tr)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Bio
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 33),
                child: Text(
                  'profile_no_bio'.tr,
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ),
              const SizedBox(height: 24),
              // Add post button
              Center(
                child: Container(
                  width: 235,
                  height: 42,
                  decoration: BoxDecoration(
                    color: context.shellSkeleton,
                    borderRadius: BorderRadius.circular(50),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Tabs
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 26),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.grid_on, size: 24),
                    SizedBox(width: MediaQuery.of(context).size.width / 3),
                    const Icon(Icons.grid_on, size: 24),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Grid placeholder
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 2,
                  mainAxisSpacing: 2,
                  childAspectRatio: 0.9,
                ),
                itemCount: 6,
                itemBuilder: (context, index) =>
                    Container(color: context.shellSkeleton),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatSkeleton extends StatelessWidget {
  const _StatSkeleton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '000',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

/// Shown while [ProfileTabViewModel.pageState] is [PageState.error].
class ProfileErrorView extends StatelessWidget {
  final String message;
  final bool isOffline;
  final VoidCallback onRetry;

  const ProfileErrorView({
    super.key,
    required this.message,
    this.isOffline = false,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AppStateView.error(
        message: message,
        isOffline: isOffline,
        onRetry: onRetry,
      ),
    );
  }
}

/// Shown while [ProfileTabViewModel.pageState] is [PageState.empty]
/// (the profile endpoint returned successfully but with no data).
class ProfileEmptyView extends StatelessWidget {
  final VoidCallback onRetry;

  const ProfileEmptyView({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AppStateView.empty(
        icon: Icons.person_off_outlined,
        title: 'profile_no_data'.tr,
        message: 'profile_no_data_message'.tr,
        actionLabel: 'retry'.tr,
        onGoBack: onRetry,
      ),
    );
  }
}
