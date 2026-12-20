import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/helpers/avatar_helper.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../../core/widgets/app_state_view.dart';

/// Shows profile information already available to the current viewer.
class ProfileConnectionPreview extends StatelessWidget {
  const ProfileConnectionPreview({
    super.key,
    required this.name,
    required this.avatar,
    required this.onRetry,
    this.profileId,
    this.bio,
    this.location,
    this.headerAction,
  });

  final String name;
  final String? avatar;
  final String? profileId;
  final String? bio;
  final Widget? location;
  final Widget? headerAction;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (headerAction != null ||
                        (profileId?.isNotEmpty ?? false))
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              profileId?.isNotEmpty == true
                                  ? 'profile_id_label'.trParams({
                                      'id': profileId!,
                                    })
                                  : 'profile'.tr,
                              style: textTheme.bodyMedium?.copyWith(
                                color: context.shellTextSecondary,
                              ),
                            ),
                          ),
                          if (headerAction != null) headerAction!,
                        ],
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        ClipOval(
                          child: AvatarHelper.widget(
                            avatar,
                            width: 70,
                            height: 70,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: textTheme.titleLarge),
                              if (location != null) ...[
                                const SizedBox(height: 4),
                                location!,
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (bio?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 16),
                      Text(bio!, style: textTheme.bodyLarge),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(child: AppStateView.offline(onRetry: onRetry)),
          ],
        ),
      ),
    );
  }
}
