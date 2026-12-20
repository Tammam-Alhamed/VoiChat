import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../app/di/injection_container.dart';
import '../../../core/helpers/avatar_helper.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../../core/themes/gradient_helper.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../core/widgets/button_label.dart';
import '../../follow/follow_user_model.dart';
import '../../follow/followings_followers_provider.dart';
import '../../home/tabs/messages/models/conversation_model.dart';

class ChatForwardSheet extends StatefulWidget {
  const ChatForwardSheet({
    super.key,
    required this.conversations,
    required this.viewerId,
  });

  final List<ConversationModel> conversations;
  final String? viewerId;

  @override
  State<ChatForwardSheet> createState() => _ChatForwardSheetState();
}

class _ChatForwardSheetState extends State<ChatForwardSheet> {
  final _following = sl<FollowingProvider>();
  final Set<String> _selectedRecipientIds = {};
  Future<List<FollowUserModel>>? _friends;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _friends = _loadFriends();
  }

  @override
  void dispose() {
    _following.dispose();
    super.dispose();
  }

  Future<List<FollowUserModel>>? _loadFriends() {
    final viewerId = widget.viewerId;
    return viewerId == null ? null : _following.fetchMutualFollowing(viewerId);
  }

  void _toggleRecipient(String id) {
    setState(() {
      if (!_selectedRecipientIds.add(id)) _selectedRecipientIds.remove(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SafeArea(
        top: false,
        child: TextFieldTapRegion(
          child: LayoutBuilder(
            builder: (context, constraints) => ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight:
                    constraints.maxHeight * (keyboardInset > 0 ? 1 : .75),
              ),
              child: FutureBuilder<List<FollowUserModel>>(
                future: _friends,
                builder: _buildPicker,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPicker(
    BuildContext context,
    AsyncSnapshot<List<FollowUserModel>> snapshot,
  ) {
    final recipientsById = <String, ConversationUserModel>{
      for (final conversation in widget.conversations)
        if (conversation.otherUser.id.isNotEmpty &&
            conversation.otherUser.id != widget.viewerId)
          conversation.otherUser.id: conversation.otherUser,
    };
    for (final friend in snapshot.data ?? const <FollowUserModel>[]) {
      recipientsById.putIfAbsent(
        friend.id,
        () => ConversationUserModel(
          id: friend.id,
          name: friend.name,
          profileImage: friend.profileImage,
        ),
      );
    }

    final recipients = recipientsById.values
        .where((user) => user.name.toLowerCase().contains(_query))
        .toList(growable: false);
    final selected = [
      for (final recipient in recipientsById.values)
        if (_selectedRecipientIds.contains(recipient.id)) recipient,
    ];
    var actionLabel = 'chat_forward_send'.tr;
    if (selected.length > 1) {
      final count = MaterialLocalizations.of(
        context,
      ).formatDecimal(selected.length);
      actionLabel = '${'chat_forward_send_separately'.tr} ($count)';
    }
    final theme = Theme.of(context);
    const accent = AppDarkColors.accent;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 16),
            decoration: BoxDecoration(
              color: context.themedColor(
                Colors.grey.shade300,
                AppDarkColors.border,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        Flexible(
          child: CustomScrollView(
            shrinkWrap: true,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'chat_forward_to'.tr,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: context.shellTextPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      AppSearchField(
                        hintText: 'search'.tr,
                        textInputAction: TextInputAction.search,
                        onChanged: (value) =>
                            setState(() => _query = value.trim().toLowerCase()),
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverList.builder(
                  itemCount: recipients.length,
                  itemBuilder: (context, index) {
                    final recipient = recipients[index];
                    final isSelected = _selectedRecipientIds.contains(
                      recipient.id,
                    );
                    return ListTile(
                      key: ValueKey(recipient.id),
                      minTileHeight: 70,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      selected: isSelected,
                      leading: CircleAvatar(
                        radius: 25,
                        backgroundColor: context.shellAvatarPlaceholder,
                        backgroundImage: AvatarHelper.resolve(
                          recipient.profileImage,
                        ),
                      ),
                      title: Text(
                        recipient.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: context.shellTextPrimary,
                        ),
                      ),
                      trailing: ExcludeSemantics(
                        child: Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 22,
                          color: isSelected
                              ? accent
                              : context.shellTextSecondary,
                        ),
                      ),
                      onTap: () => _toggleRecipient(recipient.id),
                    );
                  },
                ),
              ),
              if (snapshot.connectionState == ConnectionState.waiting ||
                  snapshot.hasError ||
                  recipients.isEmpty)
                SliverToBoxAdapter(
                  child: _buildStatus(
                    context,
                    snapshot,
                    recipientsById.isEmpty,
                  ),
                ),
            ],
          ),
        ),
        Divider(height: 1, color: context.shellDivider),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: selected.isEmpty ? context.shellSkeleton : null,
              gradient: selected.isEmpty ? null : GradientHelper.primaryButton,
            ),
            child: FixedButtonLayout(
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  disabledForegroundColor: context.shellTextSecondary,
                  minimumSize: const Size.fromHeight(48),
                  shape: const StadiumBorder(),
                  textStyle: theme.textTheme.labelLarge,
                ),
                onPressed: selected.isEmpty
                    ? null
                    : () {
                        if (ModalRoute.of(context)?.isCurrent != true) return;
                        FocusScope.of(context).unfocus();
                        Navigator.pop(context, selected);
                      },
                child: ButtonLabel(actionLabel),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatus(
    BuildContext context,
    AsyncSnapshot<List<FollowUserModel>> snapshot,
    bool noRecipients,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppDarkColors.accent,
            ),
          ),
        ),
      );
    }

    final label = snapshot.hasError
        ? 'chat_forward_friends_error'
        : noRecipients
        ? 'chat_forward_empty'
        : 'no_results_found';
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            label.tr,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: context.shellTextSecondary),
          ),
          if (snapshot.hasError)
            TextButton(
              onPressed: () => setState(() => _friends = _loadFriends()),
              child: Text('retry'.tr),
            ),
        ],
      ),
    );
  }
}
