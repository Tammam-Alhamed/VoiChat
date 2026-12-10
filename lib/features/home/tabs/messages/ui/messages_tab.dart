import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../../../../core/themes/app_dark_colors.dart';
import '../../../../../core/helpers/avatar_helper.dart';
import '../../../../../core/widgets/app_search_field.dart';
import '../../../../../core/widgets/app_state_view.dart';
import '../../../../chat/chat_screen.dart';
import '../../../../profile/profile_screen.dart';
import '../../../presentation/controllers/navigation_controller.dart';
import '../models/conversation_model.dart';
import '../viewmodel/messages_tab_viewmodel.dart';
import 'message_requests_screen.dart';

import '../../../../session/presentation/controllers/session_controller.dart';

class MessagesTab extends StatefulWidget {
  const MessagesTab({super.key});

  @override
  MessagesTabState createState() => MessagesTabState();
}

class MessagesTabState extends State<MessagesTab>
    with TickerProviderStateMixin {
  String searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // ─── Selection state ──────────────────────────────────────────────────────
  final Set<String> _selectedIds = {};
  bool get isSelectionMode => _selectedIds.isNotEmpty;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Get.find<SessionController>().setUnSeenMessagesZero();
      context.read<MessagesTabViewModel>().init();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ─── Toolbar actions ──────────────────────────────────────────────────────

  void _deleteSelected() {
    context.read<MessagesTabViewModel>().deleteConversations(_selectedIds);
    setState(() => _selectedIds.clear());
  }

  void _pinSelected(bool pin) {
    final provider = context.read<MessagesTabViewModel>();
    for (final id in _selectedIds) {
      final conv = provider.conversations.firstWhere(
        (c) => c.id == id,
        orElse: () => throw StateError('not found'),
      );
      if (conv.isPinned != pin) provider.togglePin(id);
    }
    setState(() => _selectedIds.clear());
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    return timeago.format(
      dt,
      locale: '${Get.locale?.languageCode ?? 'en'}_short',
    );
  }

  String _lastMessagePreview(ConversationModel conv) {
    final msg = conv.lastMessage;
    if (msg == null) return 'messages_say_hello'.tr;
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
            // Animated header / toolbar
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (child, animation) {
                return SlideTransition(
                  position:
                      Tween<Offset>(
                        begin: const Offset(0, -0.5),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutQuart,
                        ),
                      ),
                  child: FadeTransition(opacity: animation, child: child),
                );
              },
              child: isSelectionMode
                  ? _buildSelectionToolbar()
                  : _buildNormalHeader(),
            ),

            Divider(color: context.shellDivider, thickness: 1, height: 1),
            const SizedBox(height: 16),

            _buildSuggestedUsers(),

            // Search bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: AppSearchField(
                controller: _searchController,
                hintText: 'messages_search'.tr,
                onChanged: (value) => setState(() => searchQuery = value),
              ),
            ),

            // Dynamic chat list
            Expanded(
              child: Consumer<MessagesTabViewModel>(
                builder: (context, provider, child) {
                  if (provider.status == MessagesStatus.offline) {
                    return AppStateView.offline(onRetry: provider.refresh);
                  }
                  if (provider.isLoading && provider.conversations.isEmpty) {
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
                      ? provider.conversations
                      : provider.conversations
                            .where(
                              (c) => c.otherUser.name.toLowerCase().contains(
                                searchQuery.toLowerCase(),
                              ),
                            )
                            .toList();

                  if (filtered.isEmpty && searchQuery.isEmpty) {
                    return RefreshIndicator(
                      color: const Color(0xFF7B13E2),
                      onRefresh: provider.refresh,
                      child: LayoutBuilder(
                        builder: (context, constraints) => ListView(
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
                    return _buildEmptySearch(provider.refresh);
                  }

                  return RefreshIndicator(
                    color: const Color(0xFF7B13E2),
                    onRefresh: provider.refresh,
                    child: ListView.builder(
                      physics: const ClampingScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final conv = filtered[index];
                        final isSelected = _selectedIds.contains(conv.id);
                        final isTyping = provider.isTyping(conv.id);
                        return _buildAnimatedChatItem(
                          index: index,
                          conv: conv,
                          isSelected: isSelected,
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
        final loading = provider.suggestedLoading;
        final clients = provider.suggestedClients;
        if (!loading && clients.isEmpty) return _buildQuietSuggestions();

        final captionStyle = Theme.of(context).textTheme.bodySmall;
        final scaledCaption = MediaQuery.textScalerOf(context).scale(
          captionStyle?.fontSize ?? 12,
        );
        final captionHeight = scaledCaption * (captionStyle?.height ?? 16 / 12);

        return SizedBox(
          height: math.max(100.0, 76 + captionHeight),
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: loading ? 6 : clients.length,
            itemBuilder: (context, index) {
              if (loading) {
                return Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: SizedBox(
                    width: 76,
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: context.shellSkeleton,
                        ),
                        const SizedBox(height: 12),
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
                  ),
                );
              }

              final user = clients[index];
              return _buildAnimatedStory(
                index,
                name: user.name,
                imageUrl: user.profileImage,
                isLive: user.isLive,
                onTap: () => Get.to(
                  () => ChatScreen(
                    receiverId: user.id,
                    userName: user.name,
                    userAvatar: user.profileImage,
                  ),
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
      const Color(0xFF7B13E2),
      const Color(0xFFD8B6FF),
    );
    return RefreshIndicator(
      color: const Color(0xFF7B13E2),
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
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

  // ─── Normal Header ────────────────────────────────────────────────────────

  Widget _buildNormalHeader() {
    return Padding(
      key: const ValueKey('normal_header'),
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
              const SizedBox(width: 8),
              Icon(Icons.more_vert, color: context.shellTextPrimary),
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
                        color: const Color(0xFF7B13E2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: context.shellBackground,
                          width: 1.5,
                        ),
                      ),
                      child: ButtonLabel(
                        count > 99 ? '99+' : '$count',
                        style: const TextStyle(
                          color: Colors.white,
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

  // ─── Selection Toolbar ────────────────────────────────────────────────────

  Widget _buildSelectionToolbar() {
    return Container(
      key: const ValueKey('selection_header'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      color: context.shellBackground,
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.close, color: context.shellTextPrimary),
            onPressed: () => setState(() => _selectedIds.clear()),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'selection_count'.trParams({'count': '${_selectedIds.length}'}),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: context.shellTextPrimary,
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.push_pin_outlined,
              color: context.shellTextSecondary,
            ),
            tooltip: 'messages_pin'.tr,
            onPressed: () => _pinSelected(true),
          ),
          IconButton(
            icon: Icon(
              Icons.do_not_disturb_off_outlined,
              color: context.shellTextSecondary,
            ),
            tooltip: 'messages_unpin'.tr,
            onPressed: () => _pinSelected(false),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            tooltip: 'delete'.tr,
            onPressed: _deleteSelected,
          ),
        ],
      ),
    );
  }

  // ─── Animated Story ───────────────────────────────────────────────────────

  Widget _buildAnimatedStory(
    int index, {
    required String name,
    String? imageUrl,
    bool isLive = false,
    VoidCallback? onTap,
  }) {
    return TweenAnimationBuilder(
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
        onTap: onTap,
      ),
    );
  }

  Widget _buildStoryItem({
    required String name,
    String? imageUrl,
    bool isLive = false,
    VoidCallback? onTap,
  }) {
    final ImageProvider avatarImage = AvatarHelper.resolve(imageUrl);
    final captionStyle = Theme.of(context).textTheme.bodySmall;

    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.shellAvatarPlaceholder,
                    border: Border.all(
                      color: isLive
                          ? const Color(0xFFFF3A54)
                          : Colors.transparent,
                      width: 2,
                    ),
                    image: DecorationImage(
                      image: avatarImage,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                if (isLive)
                  Positioned(
                    bottom: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFB91C36),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 60),
                        child: ButtonLabel(
                          'live'.tr.toUpperCase(),
                          style: captionStyle?.copyWith(color: Colors.white),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: 76,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: captionStyle?.copyWith(color: context.shellTextPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Animated Chat Item ───────────────────────────────────────────────────

  Widget _buildAnimatedChatItem({
    required int index,
    required ConversationModel conv,
    required bool isSelected,
    required bool isTyping,
  }) {
    return TweenAnimationBuilder(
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
      child: _buildChatItemUI(conv, isSelected, isTyping),
    );
  }

  Widget _buildChatItemUI(
    ConversationModel conv,
    bool isSelected,
    bool isTyping,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final user = conv.otherUser;
    final hasUnread = conv.unreadCount > 0;
    final previewText = isTyping
        ? 'messages_typing'.tr
        : _lastMessagePreview(conv);
    final avatarProvider = AvatarHelper.resolve(user.profileImage);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      color: isSelected
          ? const Color(0xFF4CAF50).withOpacity(0.1)
          : Colors.transparent,
      child: InkWell(
        onLongPress: () {
          setState(() {
            if (isSelected) {
              _selectedIds.remove(conv.id);
            } else {
              _selectedIds.add(conv.id);
            }
          });
        },
        onTap: () {
          if (isSelectionMode) {
            setState(() {
              if (isSelected) {
                _selectedIds.remove(conv.id);
              } else {
                _selectedIds.add(conv.id);
              }
            });
          } else {
            context.read<MessagesTabViewModel>().clearUnread(conv.id);
            Get.to(
              () => ChatScreen(
                receiverId: user.id,
                userName: user.name,
                userAvatar: user.profileImage,
              ),
            );
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              GestureDetector(
                onTap: () {
                  if (!isSelectionMode) {
                    Get.to(
                      () => TargetProfileScreen(
                        userId: user.id,
                        userName: user.name,
                        userImage: user.profileImage,
                        index: 0,
                      ),
                    );
                  }
                },
                child: SizedBox(
                  width: 55,
                  height: 55,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Stack(
                      children: [
                        Container(
                          key: const ValueKey('unselected'),
                          decoration: BoxDecoration(
                            color: context.shellAvatarPlaceholder,
                            shape: BoxShape.circle,
                            image: DecorationImage(
                              image: avatarProvider,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        if (isSelected)
                          Positioned(
                            bottom: 0,
                            right: 2,
                            child: Container(
                              key: const ValueKey('selected'),
                              decoration: const BoxDecoration(
                                color: Color(0xFF4CAF50),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                      ],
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
                          Icon(
                            Icons.push_pin,
                            size: 14,
                            color: context.themedColor(
                              const Color(0xFF7A7A7A),
                              AppDarkColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      previewText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: isTyping || hasUnread
                            ? context.shellTextPrimary
                            : context.shellTextSecondary,
                        fontStyle: isTyping
                            ? FontStyle.italic
                            : FontStyle.normal,
                        fontWeight: hasUnread
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .24,
                    ),
                    child: Text(
                      _formatTime(conv.updatedAt),
                      textAlign: TextAlign.end,
                      style: textTheme.bodySmall?.copyWith(
                        color: context.shellTextSecondary,
                      ),
                    ),
                  ),
                  if (hasUnread && !isSelected) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Color(0xFF7B13E2),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        conv.unreadCount > 99
                            ? '99+'
                            : conv.unreadCount.toString(),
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
            ],
          ),
        ),
      ),
    );
  }
}
