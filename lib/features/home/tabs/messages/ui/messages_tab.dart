import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../../../../app/di/injection_container.dart';
import '../../../../../core/assets_manager.dart';
import '../../../../../core/themes/app_dark_colors.dart';
import '../../../../../core/helpers/avatar_helper.dart';
import '../../../../../core/helpers/toast_helper.dart';
import '../../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../../core/widgets/app_search_field.dart';
import '../../../../../core/widgets/app_state_view.dart';
import '../../../../chat/chat_screen.dart';
import '../../../../chat/widgets/chat_presence_avatar.dart';
import '../../../../discover/presentation/controllers/discover_controller.dart';
import '../../../../profile/data/profile_remote_data_source.dart';
import '../../../../profile/widgets/block_user_dialog.dart';
import '../../../../profile/widgets/report_user_dialog.dart';
import '../../../../settings/block/blocked_users_provider.dart';
import '../../../presentation/controllers/navigation_controller.dart';
import '../models/conversation_model.dart';
import '../viewmodel/messages_tab_viewmodel.dart';
import 'conversation_delete_dialog.dart';
import 'conversation_menu.dart';
import 'message_requests_screen.dart';

import '../../../../session/presentation/controllers/session_controller.dart';

enum _ConversationAction { mute, pin, report, block, unblock, delete }

class MessagesTab extends StatefulWidget {
  const MessagesTab({super.key});

  @override
  MessagesTabState createState() => MessagesTabState();
}

class MessagesTabState extends State<MessagesTab> {
  static const _storyAvatarSize = 70.0;
  static const _storySpacing = 14.0;
  static const _storyNameGap = 7.0;
  static const _liveAccent = Color(0xFF7B13E2);

  String searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  String? _deletingConversationId;
  String? _menuConversationId;
  bool _checkingBlockStatus = false;
  bool _refreshingLiveBadges = false;
  Timer? _liveBadgeTimer;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final session = Get.find<SessionController>();
      session.setUnSeenMessagesZero();
      context.read<MessagesTabViewModel>().init(viewerId: session.session?.user?.id);
      Get.find<DiscoverController>().fetchTabIfIdle('Live');
    });
    _liveBadgeTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
          Get.find<NavigationController>().currentIndex != 1 ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      unawaited(_refreshLiveBadges());
    });
  }

  @override
  void dispose() {
    _liveBadgeTimer?.cancel();
    _searchFocus.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshMessages() async {
    await Future.wait([
      context.read<MessagesTabViewModel>().refresh(),
      _refreshLiveBadges(force: true),
    ]);
  }

  Future<void> _refreshLiveBadges({bool force = false}) async {
    if (_refreshingLiveBadges) return;
    final messages = context.read<MessagesTabViewModel>();
    final discover = Get.find<DiscoverController>();
    final previouslyLive = messages.liveBadgeUserIds({
      for (final user in discover.liveState.items)
        if (user.isLive) user.id,
    });
    if (!force && previouslyLive.isEmpty) return;

    _refreshingLiveBadges = true;
    final revision = messages.liveStatusRevision;
    const pageSize = 20;
    try {
      await discover.fetchActiveLives(limit: pageSize);
      final snapshot = discover.liveState;
      if (!mounted ||
          messages.liveStatusRevision != revision ||
          snapshot.status != TabStatus.loaded) {
        return;
      }

      final listedUsers = {for (final user in snapshot.items) user.id: user};
      final endedUserIds = <String>{};
      for (final id in previouslyLive) {
        // A full first page may omit hosts who are still live.
        final isLive = switch (listedUsers[id]) {
          final user? => user.isLive && (user.streams?.isNotEmpty ?? false),
          _ when snapshot.items.length < pageSize => false,
          _ => await sl<ProfileRemoteDataSource>().getLiveStatus(id),
        };
        if (!mounted || messages.liveStatusRevision != revision) return;
        if (isLive == false) endedUserIds.add(id);
      }
      messages.reconcileEndedLiveBadges(endedUserIds, revision);
    } finally {
      _refreshingLiveBadges = false;
    }
  }

  Future<void> _deleteChat(String conversationId) async {
    final provider = context.read<MessagesTabViewModel>();
    if (!await confirmConversationDeletion(context) || !mounted) return;
    if (!provider.conversations.any((chat) => chat.id == conversationId)) {
      return;
    }
    setState(() => _deletingConversationId = conversationId);
    final failed = await provider.deleteConversations({conversationId});
    if (!mounted) return;
    setState(() => _deletingConversationId = null);
    if (failed.isNotEmpty) {
      ToastHelper.showErrorToast(message: 'messages_delete_failed'.tr);
    }
  }

  Future<void> _showConversationMenu(
    BuildContext rowContext,
    ConversationModel conversation,
  ) async {
    if (_checkingBlockStatus ||
        _menuConversationId != null ||
        _deletingConversationId != null) {
      return;
    }
    final blockedUsers = context.read<BlockedUsersProvider>();
    _checkingBlockStatus = true;
    final isBlocked = await blockedUsers.isUserBlocked(conversation.otherUser.id);
    _checkingBlockStatus = false;
    if (!mounted || !rowContext.mounted ||
        ModalRoute.of(rowContext)?.isCurrent != true) {
      return;
    }
    final row = rowContext.findRenderObject();
    final overlay = Navigator.of(
      rowContext,
    ).overlay?.context.findRenderObject();
    if (row is! RenderBox || overlay is! RenderBox) return;

    final anchor = row.localToGlobal(Offset.zero, ancestor: overlay) & row.size;
    final colors = Theme.of(rowContext).colorScheme;
    final iconColor = rowContext.shellIconInactive;
    final provider = context.read<MessagesTabViewModel>();
    final userId = Get.find<SessionController>().session?.user?.id;
    final muted =
        userId != null && provider.isConversationMuted(userId, conversation.id);
    final isTyping = provider.isTyping(conversation.id);
    final pin = !conversation.isPinned;
    setState(() => _menuConversationId = conversation.id);
    final action = await showConversationMenu<_ConversationAction>(
      context: rowContext,
      anchor: anchor,
      previewBuilder: (context) => _buildChatItemContent(
        context,
        conversation,
        isTyping: isTyping,
        muted: muted,
      ),
      items: [
        if (userId != null)
          _conversationMenuItem(
            _ConversationAction.mute,
            _conversationIcon(
              muted ? AssetsManager.chatUnmute : AssetsManager.chatMute,
              color: iconColor,
            ),
            (muted ? 'messages_unmute' : 'messages_mute').tr,
          ),
        _conversationMenuItem(
          _ConversationAction.pin,
          _conversationIcon(
            pin ? AssetsManager.chatPin : AssetsManager.chatUnpin,
            color: iconColor,
          ),
          (pin ? 'messages_pin' : 'messages_unpin').tr,
        ),
        _conversationMenuItem(
          _ConversationAction.report,
          Icon(Icons.flag_outlined, size: 22, color: iconColor),
          'report_user'.tr,
        ),
        if (isBlocked != null)
          _conversationMenuItem(
            isBlocked ? _ConversationAction.unblock : _ConversationAction.block,
            Icon(
              isBlocked ? Icons.lock_open_rounded : Icons.block,
              size: 22,
              color: rowContext.shellTextPrimary,
            ),
            (isBlocked ? 'unblock' : 'profile_block_user').tr,
          ),
        _conversationMenuItem(
          _ConversationAction.delete,
          _conversationIcon(AssetsManager.chatDelete, color: colors.error),
          'messages_delete_chat'.tr,
          color: colors.error,
        ),
      ],
    );
    if (!mounted) return;
    setState(() => _menuConversationId = null);
    if (action == null) return;

    if (!provider.conversations.any((chat) => chat.id == conversation.id)) {
      return;
    }
    switch (action) {
      case _ConversationAction.mute:
        if (userId == null ||
            userId != Get.find<SessionController>().session?.user?.id) {
          return;
        }
        try {
          await provider.setConversationMuted(
            userId,
            conversation.id,
            muted: !muted,
          );
        } catch (_) {
          if (mounted) {
            ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
          }
        }
      case _ConversationAction.pin:
        provider.setPinned({conversation.id}, pin);
      case _ConversationAction.report:
        await showDialog<void>(
          context: context,
          builder: (_) => ReportUserDialog(
            userId: conversation.otherUser.id,
            userName: conversation.otherUser.name,
          ),
        );
      case _ConversationAction.block:
        final blocked = await showDialog<bool>(
          context: context,
          builder: (_) => BlockUserDialog(
            userId: conversation.otherUser.id,
            userName: conversation.otherUser.name,
          ),
        );
        if (mounted && blocked == true) await provider.refresh();
      case _ConversationAction.unblock:
        final unblocked = await blockedUsers.unblockUser(
          userId: conversation.otherUser.id,
          userName: conversation.otherUser.name,
        );
        if (mounted && unblocked) await provider.refresh();
      case _ConversationAction.delete:
        await _deleteChat(conversation.id);
    }
  }

  PopupMenuItem<_ConversationAction> _conversationMenuItem(
    _ConversationAction action,
    Widget icon,
    String label, {
    Color? color,
  }) {
    return PopupMenuItem(
      value: action,
      child: Row(
        children: [
          icon,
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

  Widget _conversationIcon(
    String asset, {
    required Color color,
    double size = 22,
  }) {
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    return timeago.format(
      dt,
      locale: '${Get.locale?.languageCode ?? 'en'}_short',
    );
  }

  String _lastMessagePreview(BuildContext context, ConversationModel conv) {
    final viewerId = Get.find<SessionController>().session?.user?.id;
    final msg = context.read<MessagesTabViewModel>().visiblePreview(conv, viewerId);
    if (msg == null) return conv.lastMessage == null ? 'messages_say_hello'.tr : '';
    if (msg.isDeleted) return 'chat_message_deleted'.tr;
    switch (msg.messageType) {
      case 'image':
        return 'message_preview_photo'.tr;
      case 'video':
        return 'message_preview_video'.tr;
      case 'audio':
        return 'message_preview_voice'.tr;
      default:
        return msg.content ?? '';
    }
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return GetBuilder<NavigationController>(
      builder: (navProvider) {
        bool isActive = navProvider.currentIndex == 1;

        return TweenAnimationBuilder<double>(
          key: ValueKey(isActive),
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeOutQuart,
          tween: Tween<double>(begin: 0.0, end: isActive ? 1.0 : 0.0),
          builder: (context, value, child) {
            return Opacity(
              opacity: value.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, 20 * (1 - value)),
                child: child,
              ),
            );
          },
          child: _buildPageContent(),
        );
      },
    );
  }

  Widget _buildPageContent() {
    return Scaffold(
      backgroundColor: context.shellBackground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),

            Divider(color: context.shellDivider, thickness: 1, height: 1),
            _buildSuggestedUsers(),

            // Search bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: TextFieldTapRegion(
                child: AppSearchField(
                  controller: _searchController,
                  focusNode: _searchFocus,
                  hintText: 'messages_search'.tr,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _searchFocus.unfocus(),
                  onTapOutside: (_) => _searchFocus.unfocus(),
                  onChanged: (value) => setState(() => searchQuery = value),
                ),
              ),
            ),

            // Dynamic chat list
            Expanded(
              child: Consumer<MessagesTabViewModel>(
                builder: (context, provider, child) {
                  if (provider.status == MessagesStatus.offline) {
                    return AppStateView.offline(onRetry: _refreshMessages);
                  }
                  if (provider.status == MessagesStatus.error) {
                    return AppStateView.error(onRetry: _refreshMessages);
                  }
                  final conversations = provider.conversations;
                  if (provider.isLoading && conversations.isEmpty) {
                    return ListView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: 8,
                      itemBuilder: (_, index) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 55,
                                height: 55,
                                decoration: BoxDecoration(
                                  color: context.shellSkeleton,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 120,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: context.shellSkeleton,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Container(
                                      width: double.infinity,
                                      height: 12,
                                      decoration: BoxDecoration(
                                        color: context.shellSkeleton,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Container(
                                width: 35,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: context.shellSkeleton,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  }

                  final filtered = searchQuery.isEmpty
                      ? conversations
                      : conversations
                            .where(
                              (c) => c.otherUser.name.toLowerCase().contains(
                                searchQuery.toLowerCase(),
                              ),
                            )
                            .toList();

                  if (filtered.isEmpty && searchQuery.isEmpty) {
                    return AppRefreshIndicator(
                      onRefresh: _refreshMessages,
                      child: LayoutBuilder(
                        builder: (context, constraints) => ListView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: constraints.maxHeight,
                              ),
                              child: AppStateView.centeredEmpty(
                                title: 'no_messages_yet'.tr,
                                message: 'start_a_conversation'.tr,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  if (filtered.isEmpty) {
                    return _buildEmptySearch(_refreshMessages);
                  }

                  return AppRefreshIndicator(
                    onRefresh: _refreshMessages,
                    child: ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      physics: const ClampingScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final conv = filtered[index];
                        final isTyping = provider.isTyping(conv.id);
                        return _buildAnimatedChatItem(
                          index: index,
                          conv: conv,
                          isTyping: isTyping,
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestedUsers() {
    return Consumer<MessagesTabViewModel>(
      builder: (context, provider, _) {
        final clients = provider.suggestedClients;
        final loading = provider.suggestedLoading && clients.isEmpty;
        if (!loading && clients.isEmpty) {
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _buildQuietSuggestions(),
          );
        }
        final stories = [
          for (final user in clients)
            (user: user, isLive: provider.isUserLive(user.id)),
        ];
        final visibleStories = [
          ...stories.where((story) => story.isLive),
          ...stories.where((story) => !story.isLive),
        ];
        final clientIndices = <String, int>{
          for (var index = 0; index < visibleStories.length; index++)
            visibleStories[index].user.id: index,
        };

        final captionStyle = Theme.of(context).textTheme.bodySmall;
        final scaledCaption = MediaQuery.textScalerOf(
          context,
        ).scale(captionStyle?.fontSize ?? 12);
        final captionHeight = scaledCaption * (captionStyle?.height ?? 16 / 12);
        const topInset = 8.0;

        return SizedBox(
          height:
              topInset + _storyAvatarSize + _storyNameGap +
              math.max(16, captionHeight),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsetsDirectional.fromSTEB(15, topInset, 15, 0),
            itemExtent: _storyAvatarSize + _storySpacing,
            itemCount: loading ? 6 : visibleStories.length,
            findChildIndexCallback: (key) =>
                key is ValueKey<String> ? clientIndices[key.value] : null,
            itemBuilder: (context, index) {
              if (loading) {
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: _storySpacing),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: _storyAvatarSize / 2,
                        backgroundColor: context.shellSkeleton,
                      ),
                      const SizedBox(height: _storyNameGap),
                      Container(
                        width: 50,
                        height: 10,
                        decoration: BoxDecoration(
                          color: context.shellSkeleton,
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ],
                  ),
                );
              }

              final story = visibleStories[index];
              final user = story.user;
              return _buildAnimatedStory(
                index,
                key: ValueKey(user.id),
                name: user.name,
                imageUrl: user.profileImage,
                isLive: story.isLive,
                isOnline: provider.isUserOnline(
                  user.id,
                  snapshot: user.isOnline,
                ),
                onTap: () => ChatScreen.open(
                  receiverId: user.id,
                  userName: user.name,
                  userAvatar: user.profileImage,
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildQuietSuggestions() {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 80),
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: context.themedColor(const Color(0xFFF8F9FA), AppDarkColors.card),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.shellDivider),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.shellSurface,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              Icons.history_toggle_off,
              size: 22,
              color: context.shellTextSecondary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'messages_quiet'.tr,
                  style: textTheme.titleMedium?.copyWith(
                    color: context.shellTextPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'messages_no_active_friends'.tr,
                  style: textTheme.bodyMedium?.copyWith(
                    color: context.shellTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySearch(RefreshCallback onRefresh) {
    final accent = context.themedColor(
      _liveAccent,
      const Color(0xFFD8B6FF),
    );
    return AppRefreshIndicator(
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: TweenAnimationBuilder<double>(
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutBack,
                  tween: Tween<double>(begin: 0, end: 1),
                  builder: (context, value, child) {
                    return Transform.scale(
                      scale: 0.9 + (0.1 * value),
                      child: Opacity(
                        opacity: value.clamp(0.0, 1.0),
                        child: child,
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: .08),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: .15),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.forum_rounded,
                              size: 32,
                              color: accent,
                            ),
                          ),
                        ),
                        AppStateView.centeredEmpty(
                          title: 'messages_no_results'.tr,
                          message: 'messages_no_results_desc'.trParams({
                            'query': searchQuery,
                          }),
                        ),
                        FixedButtonLayout(
                          child: TextButton.icon(
                            onPressed: () {
                              _searchFocus.unfocus();
                              _searchController.clear();
                              setState(() => searchQuery = '');
                            },
                            icon: const Icon(Icons.clear_all),
                            label: ButtonLabel('messages_clear_search'.tr),
                            style: TextButton.styleFrom(
                              foregroundColor: accent,
                              backgroundColor: accent.withValues(alpha: .08),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Header ───────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              'messages_title'.tr,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: context.shellTextPrimary,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildRequestsButton(),
              // const SizedBox(width: 8),
              // Icon(Icons.more_vert, color: context.shellTextPrimary),
            ],
          ),
        ],
      ),
    );
  }

  // Opens the "Message requests" inbox; the badge counts requests waiting
  // for my answer.
  Widget _buildRequestsButton() {
    return Consumer<MessagesTabViewModel>(
      builder: (context, provider, _) {
        final count = provider.requestsCount;
        return InkWell(
          customBorder: const CircleBorder(),
          onTap: () => Get.to(() => const MessageRequestsScreen()),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  Icons.mark_chat_unread_outlined,
                  color: context.shellTextPrimary,
                ),
                if (count > 0)
                  Positioned(
                    top: -6,
                    right: -8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      constraints: const BoxConstraints(minWidth: 18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFBCBCBC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: context.shellBackground,
                          width: 1.5,
                        ),
                      ),
                      child: ButtonLabel(
                        count > 99 ? '99+' : '$count',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─── Animated Story ───────────────────────────────────────────────────────

  Widget _buildAnimatedStory(
    int index, {
    required Key key,
    required String name,
    String? imageUrl,
    required bool isLive,
    required bool isOnline,
    VoidCallback? onTap,
  }) {
    return TweenAnimationBuilder(
      key: key,
      duration: Duration(milliseconds: 300 + (index * 50)),
      curve: Curves.easeOutCubic,
      tween: Tween<double>(begin: 0, end: 1),
      builder: (context, double value, child) {
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.scale(scale: 0.8 + (0.2 * value), child: child),
        );
      },
      child: _buildStoryItem(
        name: name,
        imageUrl: imageUrl,
        isLive: isLive,
        isOnline: isOnline,
        onTap: onTap,
      ),
    );
  }

  Widget _buildStoryItem({
    required String name,
    String? imageUrl,
    required bool isLive,
    required bool isOnline,
    VoidCallback? onTap,
  }) {
    final captionStyle = Theme.of(context).textTheme.bodySmall;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: _storySpacing),
        child: Column(
          children: [
            _buildPresenceAvatar(
              context,
              diameter: _storyAvatarSize,
              imageUrl: imageUrl,
              isOnline: isOnline,
              isLive: isLive,
            ),
            const SizedBox(height: _storyNameGap),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: captionStyle?.copyWith(
                color: context.shellTextPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPresenceAvatar(
    BuildContext context, {
    required double diameter,
    required String? imageUrl,
    required bool isOnline,
    required bool isLive,
  }) {
    final portrait = CircleAvatar(
      radius: diameter / 2,
      backgroundColor: context.shellAvatarPlaceholder,
      backgroundImage: AvatarHelper.resolve(imageUrl),
    );
    if (!isLive) {
      return ChatPresenceAvatar(
        diameter: diameter,
        isOnline: isOnline,
        child: portrait,
      );
    }

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.bottomCenter,
      children: [
        DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: _liveAccent, width: 2),
          ),
          child: portrait,
        ),
        Positioned(
          bottom: -3,
          child: Container(
            constraints: BoxConstraints(maxWidth: diameter - 4),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: _liveAccent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: ButtonLabel(
              'live'.tr.toUpperCase(),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Animated Chat Item ───────────────────────────────────────────────────

  Widget _buildAnimatedChatItem({
    required int index,
    required ConversationModel conv,
    required bool isTyping,
  }) {
    return TweenAnimationBuilder(
      key: ValueKey(conv.id),
      duration: Duration(milliseconds: 350 + (index * 40)),
      curve: Curves.easeOutQuart,
      tween: Tween<double>(begin: 0, end: 1),
      builder: (context, double value, child) {
        return Opacity(
          opacity: value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 15 * (1 - value)),
            child: child,
          ),
        );
      },
      child: Builder(
        builder: (context) => _buildChatItemUI(context, conv, isTyping),
      ),
    );
  }

  Widget _buildChatItemUI(
    BuildContext context,
    ConversationModel conv,
    bool isTyping,
  ) {
    final user = conv.otherUser;
    final userId = Get.find<SessionController>().session?.user?.id;
    final muted =
        userId != null &&
        context.read<MessagesTabViewModel>().isConversationMuted(
          userId,
          conv.id,
        );
    final isDeleting = _deletingConversationId == conv.id;

    return InkWell(
      onLongPress: _deletingConversationId != null
          ? null
          : () => _showConversationMenu(context, conv),
      onTap: isDeleting
          ? null
          : () {
              context.read<MessagesTabViewModel>().clearUnread(conv.id);
              ChatScreen.open(
                receiverId: user.id,
                userName: user.name,
                userAvatar: user.profileImage,
              );
            },
      child: _buildChatItemContent(
        context,
        conv,
        isTyping: isTyping,
        muted: muted,
        isDeleting: isDeleting,
      ),
    );
  }

  Widget _buildChatItemContent(
    BuildContext context,
    ConversationModel conv, {
    required bool isTyping,
    required bool muted,
    bool isDeleting = false,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final user = conv.otherUser;
    final provider = context.read<MessagesTabViewModel>();
    final hasUnread = conv.unreadCount > 0;
    final previewText = isTyping
        ? 'messages_typing'.tr
        : _lastMessagePreview(context, conv);
    final previewTime = isTyping ? '' : _formatTime(conv.updatedAt);
    final previewStyle = textTheme.bodyMedium?.copyWith(
      color: isTyping || hasUnread
          ? context.shellTextPrimary
          : context.shellTextSecondary,
      fontStyle: isTyping ? FontStyle.italic : FontStyle.normal,
      fontWeight: hasUnread ? FontWeight.w600 : FontWeight.w400,
      fontFamilyFallback: const [],
    );
    final timeStyle = previewStyle?.copyWith(fontWeight: FontWeight.w400);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          GetBuilder<DiscoverController>(
            builder: (discover) => _buildPresenceAvatar(
              context,
              diameter: 55,
              imageUrl: user.profileImage,
              isOnline: provider.isUserOnline(user.id, snapshot: user.isOnline),
              isLive: provider.isUserLive(
                user.id,
                activeInDiscovery: discover.liveState.items.any(
                  (client) => client.id == user.id && client.isLive,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        user.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(
                          color: context.shellTextPrimary,
                        ),
                      ),
                    ),
                    if (conv.isPinned) ...[
                      const SizedBox(width: 6),
                      _conversationIcon(
                        AssetsManager.chatPin,
                        size: 14,
                        color: context.themedColor(
                          const Color(0xFF7A7A7A),
                          AppDarkColors.textSecondary,
                        ),
                      ),
                    ],
                    if (muted) ...[
                      const SizedBox(width: 6),
                      Semantics(
                        label: 'messages_muted'.tr,
                        child: _conversationIcon(
                          AssetsManager.chatMute,
                          size: 16,
                          color: context.shellIconInactive,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    if (previewText.isNotEmpty)
                      Flexible(
                        child: Text(
                          previewText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: previewStyle,
                        ),
                      ),
                    if (previewTime.isNotEmpty) ...[
                      if (previewText.isNotEmpty)
                        ExcludeSemantics(child: Text(' · ', style: timeStyle)),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * .24,
                        ),
                        child: Text(
                          previewTime,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: timeStyle,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (isDeleting || hasUnread) ...[
            const SizedBox(width: 8),
            if (isDeleting)
              SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Theme.of(context).colorScheme.primary,
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: _liveAccent,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  conv.unreadCount > 99 ? '99+' : conv.unreadCount.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
