import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/app/di/injection_container.dart';
import 'package:shoeebapk/core/assets_manager.dart';
import 'package:shoeebapk/core/helpers/avatar_helper.dart';
import 'package:shoeebapk/core/helpers/wallet_helper.dart';
import 'package:shoeebapk/features/profile/data/profile_remote_data_source.dart';
import 'package:shoeebapk/features/profile/profile_count_format.dart';
import 'package:shoeebapk/features/profile/profile_screen.dart';
import 'package:skeletonizer/skeletonizer.dart';

const _profileInfoPadding = EdgeInsets.all(10);
const _avatarGapFactor = 0.55;
const _diamondTextScale = 0.86;

({double nameFontSize, double avatarRadius}) _profileCardMetrics(
  BuildContext context,
  double cardWidth,
) {
  final nameFontSize = (cardWidth * 0.07).clamp(11.0, 14.0).toDouble();
  final scaledNameFontSize = MediaQuery.textScalerOf(
    context,
  ).scale(nameFontSize);
  final avatarDiameter = (scaledNameFontSize * 2).clamp(24.0, 36.0).toDouble();
  return (nameFontSize: nameFontSize, avatarRadius: avatarDiameter / 2);
}

class PremiumGridCard extends StatefulWidget {
  static const gridPadding = EdgeInsets.all(2);
  static const gridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 2,
    childAspectRatio: 0.6,
    crossAxisSpacing: 2,
    mainAxisSpacing: 2,
  );

  final String userId;
  final int index;
  final String bgUrl;
  final String avatarUrl;
  final String name;
  final String liveViews;
  final String? diamonds;
  final bool isLive;
  final bool isOnline;
  final String viewsIconUrl;
  final VoidCallback onTap;

  const PremiumGridCard({
    super.key,
    required this.bgUrl,
    required this.userId,
    required this.index,
    required this.avatarUrl,
    required this.name,
    required this.liveViews,
    required this.isLive,
    this.isOnline = false,
    required this.viewsIconUrl,
    required this.onTap,
    required this.diamonds,
  });

  @override
  State<PremiumGridCard> createState() => _PremiumGridCardState();
}

class _PremiumGridCardState extends State<PremiumGridCard> {
  bool _isPressed = false;
  Future<String?>? _earningsRequest;
  String? _cachedEarnings;

  @override
  void initState() {
    super.initState();
    _loadMissingEarnings();
  }

  @override
  void didUpdateWidget(covariant PremiumGridCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId ||
        oldWidget.diamonds != widget.diamonds) {
      _loadMissingEarnings();
    }
  }

  void _loadMissingEarnings() {
    final hasEarnings = widget.diamonds?.trim().isNotEmpty ?? false;
    _earningsRequest = null;
    _cachedEarnings = null;
    if (hasEarnings || widget.userId.isEmpty) return;

    final source = sl<ProfileRemoteDataSource>();
    _cachedEarnings = source.cachedTotalEarnings(widget.userId);
    if (_cachedEarnings == null) {
      _earningsRequest = source.getTotalEarnings(widget.userId);
    }
  }

  Widget _buildDiamondLabel(TextStyle? style) {
    return FutureBuilder<String?>(
      future: _earningsRequest,
      builder: (context, snapshot) {
        final profileAmount = snapshot.connectionState == ConnectionState.done
            ? snapshot.data
            : null;
        final amount =
            (profileAmount ?? _cachedEarnings ?? widget.diamonds)?.trim();
        return Text(
          _formatDiamondCount(amount),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }

  String _formatDiamondCount(String? amount) {
    if (amount == null || amount.isEmpty) return '—';

    final wholeDiamonds = WalletHelper.formatAmount(amount).split('.').first;
    final count = int.tryParse(wholeDiamonds.replaceAll(',', ''));
    return count == null
        ? wholeDiamonds
        : formatProfileCount(count).toLowerCase();
  }

  ImageProvider _getImageProvider(String url) {
    if (url.startsWith('http')) {
      return CachedNetworkImageProvider(url);
    }
    // Users with no profile photo yet come back from the API with
    // profile_image: "" — AssetImage('') has nothing to load and throws
    // "Unable to load asset: ''" on every frame. Fall back to the bundled
    // placeholder instead of trying to load an empty path.
    if (url.isEmpty) {
      return const AssetImage(AssetsManager.defaultProfileImage);
    }
    return AssetImage(url);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textTheme = Theme.of(context).textTheme;
        final (:nameFontSize, :avatarRadius) = _profileCardMetrics(
          context,
          constraints.maxWidth,
        );
        final diamondStyle = textTheme.bodySmall?.copyWith(
          color: const Color(0xFFBBBBBB),
          fontSize: nameFontSize * _diamondTextScale,
          fontFeatures: const [FontFeature.tabularFigures()],
        );

        return GestureDetector(
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) {
            setState(() => _isPressed = false);
            widget.onTap();
          },
          onTapCancel: () => setState(() => _isPressed = false),
          child: AnimatedScale(
            scale: _isPressed ? 0.95 : 1.0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutQuart,
            child: AnimatedOpacity(
              opacity: _isPressed ? 0.8 : 1.0,
              duration: const Duration(milliseconds: 150),
              child: Container(
                decoration: BoxDecoration(
                  image: DecorationImage(
                    image: _getImageProvider(widget.bgUrl),
                    fit: BoxFit.cover,
                  ),
                ),
                child: Stack(
                  children: [
                    if (widget.isLive)
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Row(
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: Image.asset(
                                widget.viewsIconUrl,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              widget.liveViews,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Container(
                        padding: _profileInfoPadding,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Colors.black87],
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (widget.isLive) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color.fromARGB(
                                    255,
                                    255,
                                    27,
                                    27,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'live'.tr.toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            InkWell(
                              onTap: () {
                                Get.to(
                                  TargetProfileScreen(
                                    userId: widget.userId,
                                    userName: widget.name,
                                    userImage: widget.avatarUrl,
                                    index: widget.index,
                                  ),
                                );
                              },
                              child: Row(
                                children: [
                                  widget.isOnline && !widget.isLive
                                      ? CircleAvatar(
                                          backgroundColor:
                                              const Color.fromARGB(
                                                255,
                                                2,
                                                248,
                                                22,
                                              ),
                                          radius: avatarRadius,
                                          child: CircleAvatar(
                                            backgroundColor: Colors.grey[100],
                                            radius: avatarRadius - 1,
                                            backgroundImage:
                                                AvatarHelper.resolve(
                                                  widget.avatarUrl,
                                                ),
                                          ),
                                        )
                                      : CircleAvatar(
                                          radius: avatarRadius,
                                          backgroundColor: Colors.grey[100],
                                          backgroundImage: AvatarHelper.resolve(
                                            widget.avatarUrl,
                                          ),
                                        ),
                                  SizedBox(
                                    width: avatarRadius * _avatarGapFactor,
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          widget.name,
                                          style: textTheme.titleMedium
                                              ?.copyWith(
                                                color: Colors.white,
                                                fontSize: nameFontSize,
                                              ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.diamond,
                                              size: avatarRadius + 1,
                                              color: Colors.grey.shade400,
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: _buildDiamondLabel(
                                                diamondStyle,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The loading grid shared by screens that display [PremiumGridCard].
class PremiumGridSkeleton extends StatelessWidget {
  const PremiumGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Skeletonizer.zone(
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: PremiumGridCard.gridPadding,
        gridDelegate: PremiumGridCard.gridDelegate,
        itemCount: 8,
        itemBuilder: (context, index) => const _PremiumGridCardSkeleton(),
      ),
    );
  }
}

class _PremiumGridCardSkeleton extends StatelessWidget {
  const _PremiumGridCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final (:nameFontSize, :avatarRadius) = _profileCardMetrics(
          context,
          constraints.maxWidth,
        );
        final textScaler = MediaQuery.textScalerOf(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(child: Bone(uniRadius: 4)),
            Padding(
              padding: _profileInfoPadding,
              child: Row(
                children: [
                  Bone.circle(size: avatarRadius * 2),
                  SizedBox(width: avatarRadius * _avatarGapFactor),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FractionallySizedBox(
                          widthFactor: .72,
                          child: Bone(
                            height: textScaler.scale(nameFontSize),
                            uniRadius: 4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Skeleton.shade(
                              child: Icon(
                                Icons.diamond,
                                size: avatarRadius + 1,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Bone(
                                width: nameFontSize * 2.4,
                                height: textScaler.scale(
                                  nameFontSize * _diamondTextScale,
                                ),
                                uniRadius: 3,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
