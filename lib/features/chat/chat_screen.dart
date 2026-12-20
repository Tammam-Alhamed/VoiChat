import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:provider/provider.dart';
import 'package:shoeebapk/core/helpers/media_picker_helper.dart';
import 'package:photo_view/photo_view.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import '../../app/di/injection_container.dart';
import '../../core/assets_manager.dart';
import '../../core/themes/app_dark_colors.dart';
import '../../core/widgets/app_state_view.dart';
import '../../core/widgets/deletion_undo_bar.dart';
import '../../core/helpers/toast_helper.dart';
import '../../core/helpers/avatar_helper.dart';
import '../../core/network/service_helper.dart';
import '../../core/helpers/store_helper.dart';
import '../../core/utils/api_status.dart';
import '../calls/state/calls_provider.dart';
import 'chat_screen_capture.dart';
import 'viewmodel/chat_viewmodel.dart';
import '../home/tabs/messages/viewmodel/messages_tab_viewmodel.dart';
import '../home/tabs/messages/models/conversation_model.dart';
import '../home/tabs/messages/ui/conversation_delete_dialog.dart';
import '../home/tabs/messages/ui/conversation_menu.dart';
import '../profile/data/profile_remote_data_source.dart';
import '../profile/profile_screen.dart';
import '../profile/widgets/block_user_dialog.dart';
import '../profile/widgets/report_user_dialog.dart';
import '../settings/member_ship/member_ship_screen.dart';
import '../session/presentation/controllers/session_controller.dart';
import 'widgets/audio_player_widget.dart';
import 'widgets/chat_camera_screen.dart';
import 'widgets/chat_forward_sheet.dart';
import 'widgets/chat_last_seen_label.dart';
import 'widgets/chat_media_thumbnail.dart';
import 'widgets/chat_presence_avatar.dart';
import 'widgets/chat_reply_swipe.dart';
import 'widgets/chat_typing_indicator.dart';
import 'widgets/chat_video_bubble.dart';
import 'widgets/chat_voice_composer_timeline.dart';
import 'widgets/chat_voice_recorder.dart';
import 'widgets/chat_voice_waveform.dart';
import 'widgets/outgoing_request_banner.dart';
import '../../testlivekit/gifts_bottom_sheet.dart';

class ChatScreen extends StatefulWidget {
  /// The ID of the other user (used to send messages via REST).
  final String receiverId;
  final String userName;
  final String? userAvatar;

  /// True when this is the app-wide Support conversation (see
  /// SupportChatScreen, which reuses this same chat pipeline). Support
  /// should stay text + photos only — no gifts (there's no one on the
  /// other end to receive them meaningfully), no voice notes, no video.
  final bool isSupportChat;

  const ChatScreen({
    super.key,
    required this.receiverId,
    required this.userName,
    this.userAvatar,
    this.isSupportChat = false,
  });

  static void open({
    required String receiverId,
    required String userName,
    String? userAvatar,
  }) {
    Get.to<void>(
      () => ChatScreen(
        receiverId: receiverId,
        userName: userName,
        userAvatar: userAvatar,
        isSupportChat: sl<MessagesTabViewModel>().isSupportContact(receiverId),
      ),
      // GetX's Cupertino transition always installs a back-swipe detector.
      transition: Transition.rightToLeft,
      popGesture: false,
    );
  }

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

enum _MessageAction { reply, forward, copy, deleteForMe, deleteForEveryone }

enum _ChatAction { report, block, unblock }

typedef _ChatHistory = ({
  List<MessageModel> messages,
  bool isEmpty,
  bool isLoading,
  bool isOffline,
  bool isNewChat,
  bool isBlocked,
});

typedef _ChatHeader = ({
  String name,
  String? image,
  String blockStatus,
  bool isOnline,
  bool isOffline,
});

typedef _ChatComposer = ({
  String blockStatus,
  String? name,
  bool incomingRequest,
  bool outgoingRequest,
  bool textOnly,
  MessageModel? reply,
});

typedef _ComposerInput = ({
  bool isEmpty,
  bool hasText,
  TextDirection direction,
});

typedef _MessageLayoutKey = ({
  String text,
  TextStyle style,
  TextScaler scaler,
  Locale? locale,
  double width,
});

typedef _MessageLayout = ({bool isSingleLine, String? collapsedText});

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  static const _typingIndicatorKey = ObjectKey(ChatTypingIndicator);
  static const _forwardBatchSize = 4;
  static const _mediaAspectRatio = 9 / 16;
  static const _mediaCornerRadius = 16.0;
  static const _messagePreviewLines = 12;
  static const _messageLayoutCacheLimit = 128;
  static final _extraBlankLines = RegExp(r'(?:\r?\n[^\S\r\n]*){3,}');
  final TextEditingController _messageController = TextEditingController();
  final ValueNotifier<_ComposerInput> _composerInput = ValueNotifier((
    isEmpty: true,
    hasText: false,
    direction: TextDirection.ltr,
  ));
  final ScrollController _messageScrollController = ScrollController();
  final ValueNotifier<bool> _showLatestButton = ValueNotifier(false);
  final _expandedTextMessages = ValueNotifier<Set<String>>(const {});
  final _messageLayouts = <_MessageLayoutKey, _MessageLayout>{};
  late final ChatViewModel _chatViewModel;
  late final ChatVoiceRecorder _voiceRecorder;
  bool _openingMessageImage = false;
  bool _openingRequestMembership = false;

  Timer? _typingTimer;
  String _lastComposerText = '';
  bool _isTyping = false;
  bool _openingCamera = false;
  bool _isUnblocking = false;

  String? _messageMenuId;
  final ValueNotifier<String?> _hiddenMenuMessage = ValueNotifier(null);

  // The message being replied to, shown as a quoted preview above the
  // input box until sent or dismissed.
  MessageModel? _replyingTo;
  MessageModel? get _availableReply =>
      _isMessageHidden(_replyingTo?.id) ? null : _replyingTo;
  final FocusNode _inputFocusNode = FocusNode();

  bool _isMessageHidden(String? id) =>
      _chatViewModel.isMessageRemoved(id) ||
      _chatViewModel.isMessageDeletionPending(id);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _messageScrollController.addListener(_updateLatestButtonVisibility);
    _chatViewModel = sl<ChatViewModel>();
    _voiceRecorder = ChatVoiceRecorder(
      onError: (key) {
        if (mounted) ToastHelper.showErrorToast(message: key.tr);
      },
    );

    // Look up an existing conversation (or message request) with this user
    // in MessagesTabViewModel. If none is loaded locally, ChatViewModel asks
    // the server.
    final messagesViewModel = sl<MessagesTabViewModel>();
    if (!widget.isSupportChat) messagesViewModel.listenForPresence();
    final existing = messagesViewModel.conversationWith(widget.receiverId);

    _chatViewModel.onError = (message) {
      if (mounted) ToastHelper.showErrorToast(message: message);
    };
    _chatViewModel.attachMessagesTab(messagesViewModel);
    _chatViewModel.initChat(
      widget.receiverId,
      existing?.id,
      status: existing?.status,
      requestedBy: existing?.requestedBy,
      viewerId: Get.find<SessionController>().session?.user?.id,
    );

    _messageController.addListener(() {
      final text = _messageController.text;
      if (text == _lastComposerText) return;
      _lastComposerText = text;
      _composerInput.value = (
        isEmpty: text.isEmpty,
        hasText: text.trim().isNotEmpty,
        direction: Bidi.startsWithRtl(text)
            ? TextDirection.rtl
            : TextDirection.ltr,
      );
      // Handle typing emission
      if (text.isNotEmpty && !_isTyping) {
        _isTyping = true;
        _chatViewModel.sendTyping(true);
      }

      _typingTimer?.cancel();
      _typingTimer = Timer(const Duration(seconds: 2), () {
        if (_isTyping) {
          _isTyping = false;
          _chatViewModel.sendTyping(false);
        }
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_voiceRecorder.finishWhenReady());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _typingTimer?.cancel();
    if (_isTyping) _chatViewModel.sendTyping(false);
    _messageController.dispose();
    _composerInput.dispose();
    _messageScrollController.dispose();
    _showLatestButton.dispose();
    _hiddenMenuMessage.dispose();
    _expandedTextMessages.dispose();
    _inputFocusNode.dispose();
    _chatViewModel.dispose();
    _voiceRecorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _chatViewModel,
      child: Scaffold(
        backgroundColor: context.shellBackground,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: LayoutBuilder(
                builder: (context, constraints) =>
                    _buildChatColumn(context, constraints.maxWidth),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChatColumn(BuildContext context, double width) {
    return Column(
      children: [
        _buildCustomAppBar(context),
        Container(height: 1, color: const Color(0xFFF5F5F5)),
        Expanded(
          child: Selector<ChatViewModel, _ChatHistory>(
            selector: (_, chat) => (
              messages: chat.visibleMessages,
              isEmpty: chat.messages.isEmpty,
              isLoading: chat.isLoading && chat.messages.isEmpty,
              isOffline: chat.isOffline,
              isNewChat: chat.isNewChat,
              isBlocked: chat.isBlocked,
            ),
            builder: (context, history, _) {
              if (history.isLoading) {
                return const Center(child: CircularProgressIndicator());
              }
              if (history.isOffline) {
                return AppStateView.offline(onRetry: _chatViewModel.retryLoad);
              }
              if (history.isEmpty && widget.isSupportChat) {
                return _buildSupportEmptyState(context);
              }

              return _buildMessageList(history, width);
            },
          ),
        ),
        _buildDeletionUndoBar(),
        Selector<ChatViewModel, bool>(
          selector: (_, provider) => provider.isOffline,
          builder: (_, offline, _) =>
              offline ? const SizedBox.shrink() : _buildMessageInputArea(width),
        ),
      ],
    );
  }

  Widget _buildMessageList(_ChatHistory history, double width) {
    final messages = history.messages;
    final messageOffset = widget.isSupportChat ? 0 : 1;
    final messageIndexes = <String, int>{
      for (var index = 0; index < messages.length; index++)
        messages[index].id: index + messageOffset,
    };
    final horizontalInset = width < 360 ? 12.0 : 16.0;
    final contentWidth = math.max(0.0, width - 2 * horizontalInset);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final mediaWidth = math.min(
      contentWidth * 0.45,
      math.min(192.0, screenHeight * 0.72 * _mediaAspectRatio),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (history.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                history.isNewChat
                    ? "Say hi! 👋\nYour first message will be sent as a message request."
                    : "Say hi! 👋",
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey, height: 1.5),
              ),
            ),
          ),
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            _updateLatestButtonVisibility();
            return false;
          },
          child: ListView.builder(
            controller: _messageScrollController,
            padding: const EdgeInsets.symmetric(vertical: 20),
            reverse: true,
            itemCount: messages.length + messageOffset,
            findChildIndexCallback: (key) {
              if (key == _typingIndicatorKey && messageOffset != 0) return 0;
              return key is ValueKey<String> ? messageIndexes[key.value] : null;
            },
            itemBuilder: (context, index) {
              if (index < messageOffset) {
                return _buildTypingIndicator(horizontalInset);
              }
              final msg = messages[index - messageOffset];
              final sentAt = msg.createdAt;
              return _buildMessageBubble(
                msg: msg,
                time: sentAt == null
                    ? ''
                    : TimeOfDay.fromDateTime(sentAt.toLocal()).format(context),
                isMe: msg.senderId != widget.receiverId,
                chatBlocked: history.isBlocked,
                maxWidth: contentWidth * 0.88,
                mediaWidth: mediaWidth,
                horizontalInset: horizontalInset,
              );
            },
          ),
        ),
        PositionedDirectional(
          end: horizontalInset,
          bottom: 12,
          child: ValueListenableBuilder<bool>(
            valueListenable: _showLatestButton,
            child: FloatingActionButton.small(
              heroTag: null,
              tooltip: 'chat_scroll_to_latest'.tr,
              shape: const CircleBorder(),
              backgroundColor: context.shellCard,
              foregroundColor: context.shellTextPrimary,
              elevation: 2,
              onPressed: _scrollToLatestMessage,
              child: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: Color(0xFF6044FF),
              ),
            ),
            builder: (context, showButton, button) {
              return AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                child: showButton ? button : const SizedBox.shrink(),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTypingIndicator(double horizontalInset) {
    return Selector2<ChatViewModel, MessagesTabViewModel, bool>(
      key: _typingIndicatorKey,
      selector: (_, chat, messages) {
        final id = chat.conversationId;
        return !chat.isBlocked && id != null && messages.isTyping(id);
      },
      builder: (_, isTyping, child) =>
          isTyping ? child! : const SizedBox.shrink(),
      child: Padding(
        padding: EdgeInsets.fromLTRB(horizontalInset, 0, horizontalInset, 4),
        child: const Align(
          alignment: Alignment.centerLeft,
          child: ChatTypingIndicator(),
        ),
      ),
    );
  }

  void _updateLatestButtonVisibility() {
    if (!_messageScrollController.hasClients) return;
    final position = _messageScrollController.position;
    _showLatestButton.value =
        position.hasContentDimensions &&
        position.pixels - position.minScrollExtent > 180;
  }

  void _scrollToLatestMessage() {
    if (!_messageScrollController.hasClients) return;
    final offset = _messageScrollController.position.minScrollExtent;
    if (MediaQuery.disableAnimationsOf(context)) {
      _messageScrollController.jumpTo(offset);
    } else {
      _messageScrollController.animateTo(
        offset,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  // ==========================================
  // الدوال المساعدة لبناء الواجهة بنظافة
  // ==========================================

  // بناء الشريط العلوي (صورة المستخدم، اسمه، وحالته)
  Widget _buildCustomAppBar(BuildContext context) {
    if (widget.isSupportChat) return _buildSupportAppBar(context);
    return Selector2<ChatViewModel, MessagesTabViewModel, _ChatHeader>(
      selector: (_, provider, messages) {
        // Once the first fetchMessages() resolves, the server-resolved
        // name/photo (live, frozen snapshot, or default avatar — depending
        // on blockStatus) takes over from the constructor params used for
        // the very first frame.
        final isBlocked = provider.isBlocked;
        return (
          name: provider.otherUserName ?? widget.userName,
          image: provider.otherUserImage ?? widget.userAvatar,
          blockStatus: provider.blockStatus,
          isOffline: provider.isOffline,
          isOnline:
              !isBlocked &&
              messages.isUserOnline(
                widget.receiverId,
                snapshot:
                    provider.otherUserOnline ??
                    messages.conversationWith(widget.receiverId)?.otherUser.isOnline,
              ),
        );
      },
      builder: (context, header, _) {
        final displayName = header.name;
        final displayImage = header.image;
        final isBlocked = header.blockStatus != 'none';
        final isOnline = header.isOnline;
        final presenceStyle = TextStyle(
          color: context.shellTextSecondary,
          fontSize: 10,
          fontWeight: FontWeight.w500,
        );

        final avatarProvider = AvatarHelper.resolve(displayImage);
        const profileIndex = 0;

        void openProfile() {
          _inputFocusNode.unfocus();
          Get.to<void>(
            () => TargetProfileScreen(
              userId: widget.receiverId,
              userName: displayName,
              userImage: displayImage ?? '',
              index: profileIndex,
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Row(
            children: [
              InkWell(
                onTap: () => Navigator.pop(context),
                child: Icon(
                  Icons.arrow_back_ios_new,
                  color: context.shellTextPrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: InkWell(
                  onTap: openProfile,
                  borderRadius: BorderRadius.circular(21),
                  child: Row(
                    children: [
                      ChatPresenceAvatar(
                        diameter: 42,
                        isOnline: isOnline,
                        child: Hero(
                          tag: 'profile_avatar_${displayName}_$profileIndex',
                          child: CircleAvatar(
                            radius: 21,
                            backgroundColor: context.shellAvatarPlaceholder,
                            backgroundImage: avatarProvider,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Hero(
                              tag: 'profile_name_${displayName}_$profileIndex',
                              child: Material(
                                color: Colors.transparent,
                                child: Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.shellTextPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            if (isOnline)
                              Text(
                                'chat_online'.tr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: presenceStyle,
                              )
                            else if (!isBlocked && !header.isOffline)
                              ChatLastSeenLabel(
                                key: ValueKey(widget.receiverId),
                                loadLastSeen: () => sl<ProfileRemoteDataSource>()
                                    .getLastSeen(widget.receiverId),
                                style: presenceStyle,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Voice/video call ("1:1") entry point disappears the moment
              // either side has blocked the other.
              if (!isBlocked) ...[
                const SizedBox(width: 10),
                InkWell(
                  onTap: () {
                    context.read<CallsProvider>().initiateCall(
                      receiverId: widget.receiverId
                          .toString(), // ID of the user you want to call
                      receiverName: displayName,
                      receiverImage: displayImage,
                      callType: 'video', // 'audio' or 'video'
                    );
                  },
                  child: SvgPicture.asset("assets/icons/start_video_call.svg"),
                ),
              ],
              _buildChatOptions(context, displayName, header.blockStatus),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChatOptions(
    BuildContext context,
    String name,
    String blockStatus,
  ) {
    final theme = Theme.of(context);
    final blockedByMe = blockStatus == 'blockedByMe';
    PopupMenuItem<_ChatAction> item(
      _ChatAction action,
      IconData icon,
      String label,
      Color color,
    ) => PopupMenuItem(
      value: action,
      child: Row(
        children: [
          Icon(icon, size: 22, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );

    return PopupMenuButton<_ChatAction>(
      icon: Icon(Icons.more_vert, color: context.shellTextPrimary),
      color: context.shellCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      position: PopupMenuPosition.under,
      onOpened: () => _inputFocusNode.unfocus(),
      onSelected: (action) => _handleChatAction(action, name),
      itemBuilder: (_) => [
        item(
          _ChatAction.report,
          Icons.flag_outlined,
          'report_user'.tr,
          context.shellTextPrimary,
        ),
        item(
          blockedByMe ? _ChatAction.unblock : _ChatAction.block,
          blockedByMe ? Icons.lock_open_rounded : Icons.block,
          (blockedByMe ? 'unblock' : 'profile_block_user').tr,
          context.shellTextPrimary,
        ),
      ],
    );
  }

  Future<void> _handleChatAction(_ChatAction action, String name) async {
    switch (action) {
      case _ChatAction.report:
        await showDialog<void>(
          context: context,
          builder: (_) => ReportUserDialog(
            userId: widget.receiverId,
            userName: name,
          ),
        );
      case _ChatAction.block:
        final blocked = await showDialog<bool>(
          context: context,
          builder: (_) => BlockUserDialog(
            userId: widget.receiverId,
            userName: name,
          ),
        );
        if (!mounted || blocked != true) return;
        _chatViewModel.markOtherUserBlocked();
        unawaited(_chatViewModel.fetchMessages());
      case _ChatAction.unblock:
        await _unblockChatUser(name);
      }
  }

  Future<void> _unblockChatUser(String name) async {
    if (_isUnblocking) return;
    _isUnblocking = true;
    final unblocked = await _chatViewModel.unblockUser();
    _isUnblocking = false;
    if (!mounted) return;
    if (unblocked) {
      ToastHelper.showSuccessToast(
        message: 'unblock_success_message'.trParams({'name': name}),
      );
      unawaited(_chatViewModel.fetchMessages());
    } else {
      ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
    }
  }

  Widget _buildSupportAppBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back_ios_new),
              color: context.shellTextPrimary,
            ),
          ),
          const SizedBox(width: 4),
          CircleAvatar(
            radius: 21,
            backgroundColor: const Color(0xFFD9D9D9),
            child: SvgPicture.asset(
              'assets/icons/support_headset.svg',
              width: 27,
              height: 27,
              colorFilter: const ColorFilter.mode(
                Colors.black,
                BlendMode.srcIn,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Text(
                'support'.tr,
                style: TextStyle(
                  color: context.shellTextPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSupportEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'contact_support'.tr,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: context.shellTextPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'contact_support_description'.tr,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: context.shellTextPrimary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeletionUndoBar() {
    return Selector<ChatViewModel, MessageDeletionScope?>(
      selector: (_, provider) => provider.pendingDeletionScope,
      builder: (context, scope, _) => DeletionUndoBar(
        label: switch (scope) {
          MessageDeletionScope.forMe => 'chat_message_deleted_for_me'.tr,
          MessageDeletionScope.forEveryone =>
            'chat_message_deleted_for_everyone'.tr,
          null => null,
        },
        onUndo: _chatViewModel.undoMessageDeletion,
      ),
    );
  }

  // A short, human label for a message — used both in the reply preview
  // above the input and in the quoted block rendered inside a bubble.
  String _previewLabel(String messageType, String? content) {
    switch (messageType) {
      case 'deleted':
        return 'chat_message_deleted'.tr;
      case 'image':
        return '📷 Photo';
      case 'video':
        return '🎥 Video';
      case 'audio':
        return '🎤 Voice message';
      default:
        return content ?? '';
    }
  }

  Future<void> _showMessageMenu(
    BuildContext bubbleContext,
    MessageModel message,
    Widget preview, {
    required bool isMe,
  }) async {
    if (_messageMenuId != null ||
        (widget.isSupportChat && message.isDeleted) ||
        _chatViewModel.isMessageDeletionPending(message.id)) {
      return;
    }
    final bubble = bubbleContext.findRenderObject();
    final overlay = Navigator.of(
      bubbleContext,
    ).overlay?.context.findRenderObject();
    if (bubble is! RenderBox || !bubble.hasSize || overlay is! RenderBox) {
      return;
    }
    final anchor =
        bubble.localToGlobal(Offset.zero, ancestor: overlay) & bubble.size;
    final canDeleteForEveryone =
        !widget.isSupportChat && _chatViewModel.canDeleteForEveryone(message);
    final deleteColor = Theme.of(bubbleContext).colorScheme.error;

    _inputFocusNode.unfocus();
    _MessageAction? action;
    _messageMenuId = message.id;
    _hiddenMenuMessage.value = message.id;
    try {
      action = await showConversationMenu<_MessageAction>(
        context: bubbleContext,
        anchor: anchor,
        bubbleAlignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        onClosing: () {
          if (mounted) _hiddenMenuMessage.value = null;
        },
        previewBuilder: (_) => ChangeNotifierProvider.value(
          value: _chatViewModel,
          child: preview,
        ),
        items: [
          if (!message.isDeleted) ...[
            _messageMenuItem(
              _MessageAction.reply,
              AssetsManager.chatReply,
              'chat_menu_reply',
            ),
            if (!widget.isSupportChat)
              _messageMenuItem(
                _MessageAction.forward,
                AssetsManager.chatForward,
                'chat_menu_forward',
              ),
            if (message.messageType == 'text')
              _messageMenuItem(
                _MessageAction.copy,
                AssetsManager.chatCopy,
                'chat_menu_copy',
              ),
          ],
          if (!widget.isSupportChat)
            _messageMenuItem(
              _MessageAction.deleteForMe,
              AssetsManager.chatDelete,
              'chat_menu_delete_for_me',
            ),
          if (canDeleteForEveryone)
            _messageMenuItem(
              _MessageAction.deleteForEveryone,
              'assets/icons/chat_unsend.svg',
              'chat_menu_unsend',
              color: deleteColor,
            ),
        ],
      );
    } finally {
      if (mounted) {
        _messageMenuId = null;
        _hiddenMenuMessage.value = null;
      }
    }
    if (!mounted ||
        _chatViewModel.isMessageDeletionPending(message.id) ||
        !_chatViewModel.messages.any((msg) => msg.id == message.id)) {
      return;
    }
    if (action != _MessageAction.deleteForMe &&
        _chatViewModel.isMessageRemoved(message.id)) {
      return;
    }

    switch (action) {
      case _MessageAction.reply:
        _replyToMessage(message);
      case _MessageAction.forward:
        _showForwardSheet(message);
      case _MessageAction.copy:
        await Clipboard.setData(ClipboardData(text: message.content ?? ''));
        if (mounted) {
          ToastHelper.showSuccessToast(message: 'chat_menu_copied'.tr);
        }
      case _MessageAction.deleteForMe:
        _chatViewModel.scheduleMessageDeletion(
          message,
          MessageDeletionScope.forMe,
        );
      case _MessageAction.deleteForEveryone:
        _chatViewModel.scheduleMessageDeletion(
          message,
          MessageDeletionScope.forEveryone,
        );
      case null:
        break;
    }
  }

  void _replyToMessage(MessageModel message) {
    setState(() => _replyingTo = message);
    _inputFocusNode.requestFocus();
  }

  PopupMenuItem<_MessageAction> _messageMenuItem(
    _MessageAction action,
    String icon,
    String labelKey, {
    Color? color,
  }) {
    return PopupMenuItem(
      value: action,
      child: Row(
        children: [
          _chatIcon(icon, size: 22, color: color ?? context.shellIconInactive),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              labelKey.tr,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: color ?? context.shellTextPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showForwardSheet(MessageModel message) async {
    final session = Get.find<SessionController>();
    final viewerId = session.session?.user?.id;
    final recipients = await showModalBottomSheet<List<ConversationUserModel>>(
      context: context,
      backgroundColor: context.shellSurface,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ChatForwardSheet(
        conversations: sl<MessagesTabViewModel>().conversations,
        viewerId: viewerId,
      ),
    );
    if (!mounted ||
        recipients == null ||
        recipients.isEmpty ||
        _isMessageHidden(message.id)) {
      return;
    }

    // The send API accepts one recipient per request. Limit simultaneous sends.
    var sent = 0;
    for (var index = 0; index < recipients.length; index += _forwardBatchSize) {
      if (session.session?.user?.id != viewerId) return;
      final batch = recipients.skip(index).take(_forwardBatchSize);
      final results = await Future.wait(
        batch.map(
          (recipient) => _chatViewModel.forwardMessage(message, recipient.id),
        ),
      );
      sent += results.where((forwarded) => forwarded).length;
    }

    if (!mounted || session.session?.user?.id != viewerId) return;
    if (sent == 0) {
      ToastHelper.showErrorToast(message: 'chat_forward_failed'.tr);
    } else if (recipients.length == 1) {
      ToastHelper.showSuccessToast(
        message: 'chat_forward_sent'.trParams({
          'name': recipients.single.name,
        }),
      );
    } else {
      final formatCount = MaterialLocalizations.of(context).formatDecimal;
      if (sent == recipients.length) {
        ToastHelper.showSuccessToast(
          message: 'chat_forward_sent_count'.trParams({
            'count': formatCount(sent),
          }),
        );
      } else {
        ToastHelper.showErrorToast(
          message: 'chat_forward_partial'.trParams({
            'sent': formatCount(sent),
            'failed': formatCount(recipients.length - sent),
          }),
        );
      }
    }
  }

  // The small quoted block rendered at the top of a bubble when the message
  // is a reply — tapping content here isn't wired to jump-to-message since
  // there's no message index lookup yet, just a static WhatsApp-style quote.
  Widget _buildQuotedReply(
    MessageModel msg,
    bool isMe, {
    bool standalone = false,
  }) {
    final quotedIsMe = msg.replyToSenderId != widget.receiverId;
    final quoteDeleted = _isMessageHidden(msg.replyToId);
    final accent = isMe && !standalone ? Colors.white : const Color(0xFF6044FF);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: standalone
            ? context.themedColor(const Color(0xFFF3F3F3), AppDarkColors.card)
            : isMe
            ? Colors.white.withValues(alpha: 0.15)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            quotedIsMe ? 'You' : widget.userName,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: standalone ? context.shellTextPrimary : accent,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            quoteDeleted
                ? 'chat_message_deleted'.tr
                : _previewLabel(msg.replyToType ?? 'text', msg.replyToContent),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontSize: 12,
              fontFamilyFallback: const [],
              color: standalone
                  ? context.shellTextSecondary
                  : (isMe ? Colors.white70 : Colors.black54),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble({
    required MessageModel msg,
    required String time,
    required bool isMe,
    required double maxWidth,
    required double mediaWidth,
    required double horizontalInset,
    required bool chatBlocked,
  }) {
    final isTemp = msg.id.startsWith('temp_');
    final isSending = msg.status == MessageStatus.sending;
    final content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: _buildMessageContent(
        msg: msg,
        time: time,
        isMe: isMe,
        isTemp: isTemp,
        mediaWidth: mediaWidth,
      ),
    );

    return ValueListenableBuilder<String?>(
      key: ValueKey(msg.id),
      valueListenable: _hiddenMenuMessage,
      builder: (_, hiddenMessageId, child) => Opacity(
        opacity: hiddenMessageId == msg.id ? 0 : (isSending ? 0.7 : 1),
        child: child,
      ),
      child: ChatReplySwipe(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        padding: EdgeInsets.fromLTRB(horizontalInset, 2, horizontalInset, 14),
        onReply: isTemp || msg.isDeleted || chatBlocked
            ? null
            : () => _replyToMessage(msg),
        icon: _chatIcon(
          AssetsManager.chatReply,
          size: 18,
          color: const Color(0xFF6044FF),
        ),
        child: Builder(
          builder: (bubbleContext) => GestureDetector(
            onLongPress:
                isTemp ||
                    (widget.isSupportChat && msg.isDeleted) ||
                    _chatViewModel.isMessageDeletionPending(msg.id)
                ? null
                : () => _showMessageMenu(
                    bubbleContext,
                    msg,
                    content,
                    isMe: isMe,
                  ),
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _buildMessageContent({
    required MessageModel msg,
    required String time,
    required bool isMe,
    required bool isTemp,
    required double mediaWidth,
  }) {
    final mediaUrl = msg.mediaUrl;
    final messageType = msg.messageType;
    final isTextMessage = !msg.isDeleted && messageType == 'text';
    final isVoiceMessage = messageType == 'audio' && mediaUrl != null;
    if (mediaUrl != null &&
        (messageType == 'image' || messageType == 'video')) {
      return _buildVisualMessage(
        msg: msg,
        mediaUrl: mediaUrl,
        time: time,
        isMe: isMe,
        isTemp: isTemp,
        width: mediaWidth,
      );
    }
    final metadata = _buildMessageMetadata(msg, time, isMe);
    final inlineMetadata = time.isNotEmpty || isMe
        ? FittedBox(fit: BoxFit.scaleDown, child: metadata)
        : null;
    final textStyle = TextStyle(
      color: isMe ? Colors.white : Colors.black,
      fontSize: 14,
      fontWeight: FontWeight.w400,
      fontStyle: msg.isDeleted ? FontStyle.italic : null,
      fontFamilyFallback: const [],
    );
    const bubbleRadius = Radius.circular(14);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: messageType == 'text' ? 12 : 6,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: isMe ? const Color(0xFF6044FF) : const Color(0xFFEDEDED),
        borderRadius: BorderRadius.only(
          topLeft: bubbleRadius,
          topRight: bubbleRadius,
          bottomLeft: isMe ? bubbleRadius : Radius.zero,
          bottomRight: isMe ? Radius.zero : bubbleRadius,
        ),
      ),
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (msg.replyToId != null) _buildQuotedReply(msg, isMe),
          if (isVoiceMessage) ...[
            AudioPlayerWidget(
              key: ValueKey(msg.id),
              url: mediaUrl,
              isMe: isMe,
              isTemp: msg.status == MessageStatus.sending,
            ),
            const SizedBox(height: 4),
            metadata,
          ] else if (isTextMessage)
            _buildTextMessage(
              msg,
              textStyle,
              isMe: isMe,
              metadata: inlineMetadata,
            )
          else
            _withMessageMetadata(
              Text(
                msg.isDeleted ? 'chat_message_deleted'.tr : (msg.content ?? ''),
                textDirection: msg.isDeleted ? null : TextDirection.rtl,
                textAlign: TextAlign.right,
                style: textStyle,
              ),
              inlineMetadata,
            ),
        ],
      ),
    );
  }

  Widget _withMessageMetadata(Widget body, Widget? metadata) {
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.end,
      textDirection: TextDirection.ltr,
      spacing: 8,
      runSpacing: 4,
      children: [body, if (metadata != null) metadata],
    );
  }

  _MessageLayout _measureMessage(_MessageLayoutKey key) {
    final cached = _messageLayouts.remove(key);
    if (cached != null) {
      _messageLayouts[key] = cached;
      return cached;
    }

    final painter = TextPainter(
      text: TextSpan(text: key.text, style: key.style),
      textDirection: TextDirection.rtl,
      textScaler: key.scaler,
      locale: key.locale,
      maxLines: _messagePreviewLines,
      ellipsis: '…',
    );
    try {
      painter.layout(maxWidth: key.width);
      final isLong = painter.didExceedMaxLines;
      final layout = (
        isSingleLine: !isLong && painter.computeLineMetrics().length == 1,
        collapsedText: isLong
            ? key.text.trim().replaceAll(_extraBlankLines, '\n\n')
            : null,
      );
      if (_messageLayouts.length >= _messageLayoutCacheLimit) {
        _messageLayouts.remove(_messageLayouts.keys.first);
      }
      _messageLayouts[key] = layout;
      return layout;
    } finally {
      painter.dispose();
    }
  }

  Widget _buildTextMessage(
    MessageModel msg,
    TextStyle style, {
    required bool isMe,
    required Widget? metadata,
  }) {
    final text = msg.content ?? '';

    Widget buildBody({String? collapsedText}) => Text(
      collapsedText ?? text,
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      style: style,
      maxLines: collapsedText == null ? null : _messagePreviewLines,
      overflow: collapsedText == null ? null : TextOverflow.ellipsis,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
        final layout = _measureMessage((
          text: text,
          style: MediaQuery.boldTextOf(context)
              ? effectiveStyle.copyWith(fontWeight: FontWeight.bold)
              : effectiveStyle,
          scaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          width: constraints.maxWidth,
        ));
        if (layout.collapsedText == null) {
          final content = _withMessageMetadata(buildBody(), metadata);
          if (!layout.isSingleLine) return content;
          return ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 64, minHeight: 24),
            child: Align(
              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
              widthFactor: 1,
              heightFactor: 1,
              child: content,
            ),
          );
        }

        return ValueListenableBuilder<Set<String>>(
          valueListenable: _expandedTextMessages,
          builder: (context, expandedMessages, _) {
            final isExpanded = expandedMessages.contains(msg.id);
            return _withMessageMetadata(
              Column(
                crossAxisAlignment: isMe
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  buildBody(
                    collapsedText: isExpanded ? null : layout.collapsedText,
                  ),
                  TextButton(
                    onPressed: () => _toggleFullMessage(context, msg.id),
                    style: TextButton.styleFrom(
                      foregroundColor: isMe
                          ? Colors.white
                          : const Color(0xFF6044FF),
                      textStyle: style.copyWith(fontWeight: FontWeight.w600),
                      minimumSize: const Size(56, 32),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 3,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      (isExpanded
                              ? 'chat_message_read_less'
                              : 'chat_message_read_more')
                          .tr,
                    ),
                  ),
                ],
              ),
              metadata,
            );
          },
        );
      },
    );
  }

  void _toggleFullMessage(BuildContext bubbleContext, String messageId) {
    final expandedMessages = {..._expandedTextMessages.value};
    final wasExpanded = expandedMessages.remove(messageId);
    if (!wasExpanded) expandedMessages.add(messageId);
    _expandedTextMessages.value = expandedMessages;
    if (wasExpanded) return;

    // In the reversed list, an expanded bubble grows above the tapped button.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!bubbleContext.mounted ||
          !_expandedTextMessages.value.contains(messageId)) {
        return;
      }
      unawaited(
        Scrollable.ensureVisible(
          bubbleContext,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          duration: MediaQuery.disableAnimationsOf(bubbleContext)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  Widget _buildVisualMessage({
    required MessageModel msg,
    required String mediaUrl,
    required String time,
    required bool isMe,
    required bool isTemp,
    required double width,
  }) {
    final isVideo = msg.messageType == 'video';
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (msg.replyToId != null)
            _buildQuotedReply(msg, isMe, standalone: true),
          ClipRRect(
            borderRadius: BorderRadius.circular(_mediaCornerRadius),
            child: AspectRatio(
              aspectRatio: _mediaAspectRatio,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: context.shellSkeleton,
                    child: isVideo
                        ? ChatVideoBubble(
                            messageId: msg.id,
                            videoUrl: mediaUrl,
                            thumbnailUrl: msg.thumbnailUrl,
                            isTemp: isTemp,
                            cornerRadius: _mediaCornerRadius,
                          )
                        : _buildMessageImage(mediaUrl, isTemp),
                  ),
                  if (!isVideo && msg.status == MessageStatus.sending)
                    const ColoredBox(
                      color: Colors.black38,
                      child: Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      ),
                    ),
                  if (time.isNotEmpty || isMe)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: _buildMediaMetadata(msg, time, isMe),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageImage(String url, bool isTemp) {
    return Semantics(
      button: !isTemp,
      label: 'photo_preview'.tr,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isTemp ? null : () => _openMessageImage(url),
        child: ChatMediaThumbnail(
          key: ValueKey(url),
          url: url,
          radius: _mediaCornerRadius,
          placeholder: const ChatPhotoPlaceholder(),
        ),
      ),
    );
  }

  Future<void> _openMessageImage(String url) async {
    if (_openingMessageImage) return;
    _openingMessageImage = true;
    _inputFocusNode.unfocus();
    try {
      final ImageProvider image = url.startsWith('http')
          ? CachedNetworkImageProvider(url)
          : FileImage(File(url));
      final opened = await ChatScreenCapture.openViewer(
        context,
        _buildMessageImageRoute(image),
      );
      if (!opened && mounted) {
        ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
      }
    } finally {
      _openingMessageImage = false;
    }
  }

  PageRoute<void> _buildMessageImageRoute(ImageProvider image) =>
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, _, _) => Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              PhotoView(
                imageProvider: image,
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.covered * 3,
                backgroundDecoration: const BoxDecoration(color: Colors.black),
              ),
              Positioned(
                top: MediaQuery.paddingOf(context).top + 16,
                left: 16,
                child: GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                    child: const Padding(
                      padding: EdgeInsets.only(right: 2),
                      child: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      );

  Widget _buildMediaMetadata(MessageModel msg, String time, bool isMe) {
    return Stack(
      children: [
        const Positioned.fill(
          child: FittedBox(
            fit: BoxFit.fill,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.bottomRight,
                  radius: 1,
                  colors: [
                    Color(0x7E555555),
                    Color(0x4C676767),
                    Colors.transparent,
                  ],
                  stops: [0, 0, 0.82],
                ),
              ),
              child: SizedBox.square(dimension: 32),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _buildMessageMetadata(msg, time, isMe, overMedia: true),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMessageMetadata(
    MessageModel msg,
    String time,
    bool isMe, {
    bool overMedia = false,
  }) {
    final color = overMedia
        ? Colors.white
        : (isMe ? Colors.white70 : Colors.black54);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          time,
          style: TextStyle(
            color: color,
            fontSize: overMedia ? 11 : 10,
            fontWeight: overMedia ? FontWeight.w500 : null,
          ),
        ),
        if (isMe &&
            !msg.isDeleted &&
            (!widget.isSupportChat || msg.status != MessageStatus.sent)) ...[
          const SizedBox(width: 3),
          switch (msg.status) {
            MessageStatus.sending => Icon(
              Icons.access_time,
              size: 12,
              color: color,
            ),
            MessageStatus.failed => const Icon(
              Icons.error_outline,
              size: 12,
              color: Colors.redAccent,
            ),
            MessageStatus.sent => Selector<ChatViewModel, bool>(
              selector: (_, _) => msg.isRead,
              builder: (_, isRead, _) => Icon(
                Icons.done_all,
                size: 14,
                color: isRead
                    ? const Color(0xFF34B7F1)
                    : Colors.white.withValues(alpha: 0.9),
              ),
            ),
          },
        ],
      ],
    );
  }

  // بناء حقل إدخال النص في الأسفل
  Widget _buildMessageInputArea(double width) {
    final compact = width < 360;
    return Selector<ChatViewModel, _ChatComposer>(
      selector: (_, chat) => (
        blockStatus: chat.blockStatus,
        name: chat.otherUserName,
        incomingRequest: chat.isIncomingRequest,
        outgoingRequest: chat.isOutgoingRequest,
        textOnly: _textOnlyComposer,
        reply: _availableReply,
      ),
      builder: (context, composer, _) {
        if (composer.blockStatus == 'blockedByMe') {
          return _buildBlockedByMeBar(_chatViewModel);
        }
        if (composer.blockStatus == 'blockedMe') {
          return _buildBlockedMeBar();
        }

        return Container(
          decoration: const BoxDecoration(color: Colors.white),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Message requests: the receiver sees Accept / Delete (replying
              // also accepts); the sender sees that it's still pending.
              if (!widget.isSupportChat && composer.incomingRequest)
                _buildIncomingRequestBar(_chatViewModel)
              else if (!widget.isSupportChat && composer.outgoingRequest)
                OutgoingRequestBanner(
                  onUpgrade: _openRequestMembership,
                ),
              if (composer.reply case final replying?)
                _buildReplyPreviewBar(replying),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 12 : 16,
                  vertical: 12,
                ),
                child: _buildMessageInputRow(compact: compact),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openRequestMembership() async {
    if (_openingRequestMembership) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _openingRequestMembership = true);
    final route = GetPageRoute<void>(
      settings: const RouteSettings(name: '/SVIPMembershipScreen'),
      page: () => const SVIPMembershipScreen(),
      transitionDuration: Get.defaultTransitionDuration,
    );
    try {
      await Navigator.of(context, rootNavigator: true).push(route);
      await route.completed;
    } finally {
      if (mounted) setState(() => _openingRequestMembership = false);
    }
  }

  // While my request is pending (or before the first message creates it)
  // only text can be sent — the server enforces the same rule.
  bool get _textOnlyComposer =>
      !widget.isSupportChat &&
      (_chatViewModel.isOutgoingRequest ||
          _chatViewModel.conversationId == null);

  // Shown above the (unchanged) message box when someone I don't chat with
  // yet sent me a request: Block / Delete — or just reply, which accepts it
  // and moves the chat to my normal list.
  Widget _buildIncomingRequestBar(ChatViewModel provider) {
    final name = provider.otherUserName ?? widget.userName;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF0F0F0))),
      ),
      child: Column(
        children: [
          Text.rich(
            TextSpan(
              style: const TextStyle(
                color: Color(0xFF7A7A7A),
                fontSize: 13.5,
                height: 1.45,
              ),
              children: [
                const TextSpan(text: 'When you reply, '),
                TextSpan(
                  text: name,
                  style: const TextStyle(
                    color: Color(0xFF555555),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const TextSpan(
                  text: ' will be able to contact you and see your status.',
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              _requestActionButton('Block', _confirmBlockRequester),
              _requestActionButton('Delete', _confirmDeclineRequest),
            ],
          ),
        ],
      ),
    );
  }

  Widget _requestActionButton(String label, VoidCallback onTap) {
    return SizedBox(
      width: 118,
      height: 38,
      child: FixedButtonLayout(
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF1A1A1A),
            backgroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFFE2E2E2)),
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(19),
            ),
          ),
          child: ButtonLabel(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmBlockRequester() async {
    final name = _chatViewModel.otherUserName ?? widget.userName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Block',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          '$name won\'t be able to message or call you, and this request will be deleted.',
        ),
        actions: [
          FixedButtonLayout(
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const ButtonLabel('Cancel', style: TextStyle(color: Colors.grey)),
            ),
          ),
          FixedButtonLayout(
            child: TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const ButtonLabel(
                'Block',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final ok = await _chatViewModel.blockAndRemoveRequest();
    if (!mounted) return;
    if (ok) {
      ToastHelper.showSuccessToast(message: '$name blocked');
      Navigator.pop(context);
    }
  }

  Future<void> _confirmDeclineRequest() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Delete request',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'This request and its messages will be deleted. They won\'t be notified.',
        ),
        actions: [
          FixedButtonLayout(
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const ButtonLabel('Cancel', style: TextStyle(color: Colors.grey)),
            ),
          ),
          FixedButtonLayout(
            child: TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const ButtonLabel(
                'Delete',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final ok = await _chatViewModel.removeRequest();
    if (!mounted) return;
    if (ok) Navigator.pop(context);
  }

  // Shown in place of the message box once I've blocked this person: the
  // only two things left to do with this conversation.
  Widget _buildBlockedByMeBar(ChatViewModel provider) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF5F5F5))),
      ),
      child: Row(
        children: [
          Expanded(
            child: FixedButtonLayout(
              child: OutlinedButton(
                onPressed: () => _unblockChatUser(
                  provider.otherUserName ?? widget.userName,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF6044FF),
                  side: const BorderSide(color: Color(0xFF6044FF)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                child: ButtonLabel(
                  'unblock'.tr,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FixedButtonLayout(
              child: OutlinedButton(
                onPressed: _confirmDeleteChat,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: const BorderSide(color: Colors.redAccent),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
                child: const ButtonLabel(
                  'Delete Chat',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Shown in place of the message box when the other person has blocked
  // me — there's nothing I can do here except leave, so no actions at all.
  Widget _buildBlockedMeBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF5F5F5))),
      ),
      child: const Center(
        child: Text(
          'You cannot reply to this conversation',
          style: TextStyle(color: Color(0xFF7A7A7A), fontSize: 13),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteChat() async {
    if (!await confirmConversationDeletion(context) || !mounted) return;

    final ok = await _chatViewModel.deleteConversation();
    if (!mounted) return;

    if (ok) {
      final convId = _chatViewModel.conversationId;
      if (convId != null) {
        sl<MessagesTabViewModel>().removeConversationsLocally({convId});
      }
      Navigator.pop(context);
    } else {
      ToastHelper.showErrorToast(message: 'messages_delete_failed'.tr);
    }
  }

  // The WhatsApp-style "replying to ..." strip shown above the text field,
  // with a snippet of the quoted message and a close button to cancel.
  Widget _buildReplyPreviewBar(MessageModel replying) {
    final isMe = replying.senderId != widget.receiverId;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: const Color(0xFF6044FF), width: 3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMe ? 'You' : widget.userName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF6044FF),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _previewLabel(replying.messageType, replying.content),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Colors.black54,
                    fontFamilyFallback: [],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _replyingTo = null),
            icon: const Icon(Icons.close, size: 18, color: Colors.grey),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageInputRow({required bool compact}) {
    return ListenableBuilder(
      listenable: _voiceRecorder,
      builder: (context, _) {
        final draft = _voiceRecorder.draft;
        if (draft != null) return _buildVoicePreviewRow(draft);
        if (_voiceRecorder.phase == ChatVoicePhase.recording) {
          return _buildRecordingRow();
        }
        return ValueListenableBuilder<_ComposerInput>(
          valueListenable: _composerInput,
          builder: (context, input, _) =>
              _buildTextComposerRow(input, compact: compact),
        );
      },
    );
  }

  Widget _buildTextComposerRow(_ComposerInput input, {required bool compact}) {
    final hasText = input.hasText;
    final showMedia = !_textOnlyComposer && input.isEmpty;
    final showGift = showMedia && !widget.isSupportChat;
    final mediaActionSize = compact ? 38.0 : 43.0;
    final direction = input.direction;
    // Let the device choose its standard Arabic glyphs for chat input.
    final inputStyle = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(fontFamilyFallback: const []);

    return Material(
      color: context.themedColor(const Color(0xFFF5F5F5), AppDarkColors.card),
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            if (showMedia)
              _composerAction(
                icon: _chatIcon(AssetsManager.chatCamera, color: Colors.white),
                tooltip:
                    (widget.isSupportChat ? 'take_photo' : 'chat_camera_hint').tr,
                onPressed: _captureAndSend,
                width: compact ? 38 : 39,
                height: 39,
                decoration: BoxDecoration(
                  color: const Color(0xFF6044FF),
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
            Expanded(
              // Keep the editable field mounted when the leading camera hides.
              key: const ValueKey('chat_message_input'),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 10, end: 6),
                child: TextField(
                  controller: _messageController,
                  focusNode: _inputFocusNode,
                  canRequestFocus: !_openingRequestMembership,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  minLines: 1,
                  maxLines: 4,
                  textDirection: direction,
                  textAlign: direction == TextDirection.rtl
                      ? TextAlign.right
                      : TextAlign.left,
                  cursorColor: const Color(0xFF6044FF),
                  style: inputStyle?.copyWith(color: context.shellTextPrimary),
                  decoration: InputDecoration(
                    hintText:
                        (widget.isSupportChat
                                ? 'message_support_hint'
                                : 'message_composer_hint')
                            .tr,
                    hintTextDirection: direction,
                    hintMaxLines: 1,
                    hintStyle: inputStyle?.copyWith(
                      color: context.shellTextSecondary,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
            if (showGift)
              _composerAction(
                icon: _chatIcon(AssetsManager.chatMic, size: 25),
                width: 40,
                height: mediaActionSize,
                tooltip: 'message_composer_record'.tr,
                onPressed: _beginRecording,
              ),
            if (showMedia)
              _composerAction(
                icon: _chatIcon(AssetsManager.chatGallery, size: 23),
                width: mediaActionSize,
                height: mediaActionSize,
                tooltip: 'choose_from_gallery'.tr,
                onPressed: () => _pickAndSend(MediaSource.gallery),
              ),
            _composerAction(
              icon: showGift
                  ? SvgPicture.asset(
                      AssetsManager.chatGift,
                      width: 28,
                      height: 28,
                      excludeFromSemantics: true,
                    )
                  : _chatIcon(AssetsManager.chatSend, color: Colors.white),
              tooltip:
                  (showGift
                          ? 'message_composer_gifts'
                          : 'message_composer_send')
                      .tr,
              width: hasText ? 53 : mediaActionSize,
              height: showGift ? mediaActionSize : (showMedia ? 43 : 41),
              decoration: BoxDecoration(
                color: hasText
                    ? const Color(0xFF6044FF)
                    : showGift
                    ? context.themedColor(
                        const Color(0xFFEDEDEF),
                        AppDarkColors.surface,
                      )
                    : context.themedColor(
                        const Color(0xFFBDBDBD),
                        AppDarkColors.divider,
                      ),
                borderRadius: BorderRadius.circular(22),
              ),
              onPressed: hasText
                  ? () {
                      final message = _messageController.text.trim();
                      if (message.isEmpty) return;
                      _chatViewModel.sendMessage(
                        message,
                        replyTo: _availableReply,
                      );
                      _messageController.clear();
                      if (_replyingTo != null) {
                        setState(() => _replyingTo = null);
                      }
                    }
                  : showGift
                  ? _openGiftSheet
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _chatIcon(String asset, {Color? color, double size = 24}) {
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? context.shellTextPrimary,
        BlendMode.srcIn,
      ),
      excludeFromSemantics: true,
    );
  }

  Widget _composerAction({
    required Widget icon,
    required String tooltip,
    required VoidCallback? onPressed,
    double width = 44,
    double height = 44,
    BoxDecoration? decoration,
  }) {
    final button = IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: icon,
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
      ),
    );
    return SizedBox(
      width: width,
      height: height,
      child: decoration == null
          ? button
          : Ink(decoration: decoration, child: button),
    );
  }

  Widget _buildRecordingRow() {
    final theme = Theme.of(context);
    final recordingColor = theme.colorScheme.error;

    return _buildVoiceComposer(
      onDiscard: () => _voiceRecorder.finish(discard: true),
      onSend: _finishAndSendVoice,
      content: Row(
        textDirection: TextDirection.ltr,
        children: [
          IconButton.filledTonal(
            tooltip: 'chat_voice_stop'.tr,
            onPressed: _voiceRecorder.finish,
            style: IconButton.styleFrom(
              fixedSize: const Size.square(48),
              foregroundColor: recordingColor,
              backgroundColor: recordingColor.withValues(alpha: 0.1),
            ),
            icon: const Icon(Icons.stop_rounded, size: 24),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ChatVoiceComposerTimeline(
              duration: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.ltr,
                children: [
                  Icon(
                    Icons.fiber_manual_record,
                    color: recordingColor,
                    size: 8,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    formatChatVoiceTime(_voiceRecorder.elapsed),
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: context.shellTextPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              waveform: CustomPaint(
                painter: ChatVoiceWaveformPainter.live(
                  waveformChanges: _voiceRecorder.waveformChanges,
                  readSamples: _voiceRecorder.readWaveformSamples,
                  color: context.themedColor(
                    const Color(0xFF6044FF),
                    const Color(0xFFB9A8FF),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoicePreviewRow(ChatVoiceDraft draft) {
    return _buildVoiceComposer(
      onDiscard: _voiceRecorder.discardDraft,
      onSend: _sendVoiceMessage,
      content: AudioPlayerWidget(
        key: ValueKey(draft.path),
        url: draft.path,
        isMe: false,
        isTemp: false,
        width: null,
        duration: draft.duration,
        waveform: draft.waveform,
        isComposerPreview: true,
      ),
    );
  }

  Widget _buildVoiceComposer({
    required Widget content,
    required VoidCallback onDiscard,
    required VoidCallback onSend,
  }) {
    return Material(
      color: context.themedColor(const Color(0xFFF5F5F5), AppDarkColors.card),
      shape: StadiumBorder(side: BorderSide(color: context.shellDivider)),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            Expanded(child: content),
            _composerAction(
              tooltip: 'chat_voice_discard'.tr,
              onPressed: onDiscard,
              icon: _chatIcon(
                AssetsManager.chatDelete,
                color: context.shellTextSecondary,
                size: 24,
              ),
              width: 48,
              height: 48,
            ),
            _voiceAction(
              tooltip: 'message_composer_send'.tr,
              onPressed: onSend,
              icon: _chatIcon(AssetsManager.chatSend, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _voiceAction({
    required String tooltip,
    required VoidCallback? onPressed,
    required Widget icon,
  }) {
    return IconButton.filled(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        foregroundColor: Colors.white,
        backgroundColor: const Color(0xFF6044FF),
      ),
      icon: icon,
    );
  }

  Future<void> _beginRecording() => _voiceRecorder.start(
    canCapture: _canCaptureVoice,
    prepare: () {
      _inputFocusNode.unfocus();
      return AudioPlayerWidget.pauseActive().timeout(
        const Duration(seconds: 2),
        onTimeout: () {},
      );
    },
  );

  bool _canCaptureVoice() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return mounted &&
        lifecycle != AppLifecycleState.hidden &&
        lifecycle != AppLifecycleState.paused &&
        lifecycle != AppLifecycleState.detached &&
        !_textOnlyComposer &&
        !_chatViewModel.isBlocked;
  }

  Future<void> _finishAndSendVoice() async {
    if (_voiceRecorder.phase != ChatVoicePhase.recording) return;
    await _voiceRecorder.finish();
    if (mounted) _sendVoiceMessage();
  }

  void _sendVoiceMessage() {
    if (_textOnlyComposer || _chatViewModel.isBlocked) return;
    final draft = _voiceRecorder.takeDraft();
    if (draft != null) {
      unawaited(_chatViewModel.sendMediaMessage(draft.path, 'audio'));
    }
  }


  /// Opens the real gift catalog (same one used in live rooms) and, once a
  /// gift is picked, actually spends the coins via the wallet endpoint —
  /// context 'profile' since this is a direct 1:1 chat gift, not a live one.
  Future<void> _openGiftSheet() async {
    final gift = await showGiftBottomSheet(context);
    if (gift == null || !mounted) return;

    final serviceHelper = sl<ServiceHelper>();
    final token = sl<StoreHelper>().getAccessToken();
    final response = await serviceHelper.postHelper(
      target: '/v1/wallet/gifts/send',
      token: token,
      data: {
        'receiverId': widget.receiverId,
        'giftId': gift.id,
        'context': 'profile',
      },
    );

    if (!mounted) return;

    if (response is Failure) {
      final message = response.errorResponse?.toString().isNotEmpty == true
          ? response.errorResponse.toString()
          : 'Failed to send gift';
      ToastHelper.showErrorToast(message: message);
      return;
    }

    ToastHelper.showSuccessToast(
      message: '🎁 Gift sent to ${widget.userName}!',
    );
  }

  Future<void> _pickAndSend(MediaSource source) async {
    final media = await MediaPickerHelper.pick(
      context,
      source: source,
      imagesOnly: widget.isSupportChat,
      preferAndroidPhotoPicker: source == MediaSource.gallery,
    );
    await _sendPickedMedia(media);
  }

  Future<void> _captureAndSend() async {
    if (widget.isSupportChat) {
      await _pickAndSend(MediaSource.cameraPhoto);
      return;
    }
    if (_openingCamera) return;
    _openingCamera = true;
    _inputFocusNode.unfocus();
    try {
      final media = await ChatCameraScreen.open(
        context,
        ChatViewModel.maxVideoDuration,
      );
      await _sendPickedMedia(media);
    } finally {
      _openingCamera = false;
    }
  }

  Future<void> _sendPickedMedia(PickedMedia? media) async {
    if (!mounted || media == null) return;
    if (media.isVideo) {
      await _chatViewModel.sendVideoMessage(media.path);
    } else {
      await _chatViewModel.sendMediaMessage(media.path, 'image');
    }
  }
}
