import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/constants.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../../core/widgets/app_state_view.dart';
import '../data/post_model.dart';
import 'post_preview_cache.dart';
import 'post_video_dialog.dart';

class ProfileMediaHeader extends StatelessWidget {
  const ProfileMediaHeader({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SliverOverlapAbsorber(
      handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
      sliver: PinnedHeaderSliver(
        child: ColoredBox(color: context.shellBackground, child: child),
      ),
    );
  }
}

class ProfileMediaScroll extends StatelessWidget {
  const ProfileMediaScroll({super.key, required this.sliver});

  final Widget sliver;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const ClampingScrollPhysics(),
      slivers: [
        SliverOverlapInjector(
          handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
        ),
        sliver,
      ],
    );
  }
}

class ProfilePostsGrid extends StatelessWidget {
  const ProfilePostsGrid({
    super.key,
    required this.posts,
    required this.videos,
    required this.emptyMessageKey,
    this.isLoading = false,
    this.onPostLongPress,
  });

  final List<PostModel> posts;
  final bool videos;
  final String emptyMessageKey;
  final bool isLoading;
  final ValueChanged<String>? onPostLongPress;

  static Uri? _mediaUri(String? value) {
    final path = value?.trim();
    if (path == null || path.isEmpty) return null;
    final url = Uri.tryParse(path);
    if (url == null) return null;
    final resolved = Uri.parse(Constants.imageUrl).resolveUri(url);
    return resolved.host.isNotEmpty &&
            (resolved.scheme == 'https' || resolved.scheme == 'http')
        ? resolved
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final visiblePosts = posts.where((post) => post.isVideo == videos).toList();
    if (!isLoading && visiblePosts.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: AppStateView.centeredEmpty(
          title: (videos ? 'no_videos_yet' : 'no_photos_yet').tr,
          message: emptyMessageKey.tr,
        ),
      );
    }

    final background = Theme.of(context).colorScheme.surfaceContainer;
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 2,
          mainAxisSpacing: 2,
          childAspectRatio: 0.9,
        ),
        itemCount: isLoading ? 4 : visiblePosts.length,
        itemBuilder: (context, index) {
          if (isLoading) return ColoredBox(color: background);
          final post = visiblePosts[index];
          final mediaUrl = _mediaUri(post.mediaUrl);
          final previewUrl = videos ? _mediaUri(post.thumbnail) : mediaUrl;
          final videoUrl = videos ? mediaUrl : null;
          final canPlay = videoUrl != null;
          return GestureDetector(
            onTap: canPlay
                ? () => showDialog<void>(
                    context: context,
                    builder: (_) => PostVideoDialog(url: videoUrl),
                  )
                : null,
            onLongPress: onPostLongPress == null
                ? null
                : () => onPostLongPress!(post.id),
            child: ColoredBox(
              color: background,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (previewUrl != null && previewUrl != videoUrl)
                    CachedNetworkImage(
                      imageUrl: previewUrl.toString(),
                      cacheManager: postPreviewCache,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  if (videos)
                    Center(
                      child: Icon(
                        canPlay
                            ? Icons.play_circle_fill
                            : Icons.videocam_outlined,
                        color: context.shellTextSecondary,
                        size: 40,
                        semanticLabel: canPlay ? 'play_video'.tr : null,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
