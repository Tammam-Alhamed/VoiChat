import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../../core/assets_manager.dart';
import '../../../../../core/helpers/avatar_helper.dart';
import '../../../../../core/helpers/toast_helper.dart';
import '../../../../../core/themes/app_dark_colors.dart';
import '../../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../../core/widgets/app_state_view.dart';
import '../../../../../core/widgets/button_label.dart';
import '../../../../../core/widgets/settings_app_bar.dart';
import '../../../../chat/chat_screen.dart';
import '../models/conversation_model.dart';
import '../viewmodel/messages_tab_viewmodel.dart';

class MessageRequestsScreen extends StatefulWidget {
  const MessageRequestsScreen({super.key});

  @override
  State<MessageRequestsScreen> createState() => _MessageRequestsScreenState();
}

class _MessageRequestsScreenState extends State<MessageRequestsScreen> {
  String? _deletingRequestId;
  bool _deletingAll = false;

  bool get _isDeleting => _deletingAll || _deletingRequestId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<MessagesTabViewModel>().fetchRequests();
    });
  }

  String _preview(ConversationModel request) {
    final message = request.lastMessage;
    return switch (message?.messageType) {
      'image' => 'message_preview_photo'.tr,
      'video' => 'message_preview_video'.tr,
      'audio' => 'message_preview_voice'.tr,
      _ => message?.content ?? '',
    };
  }

  void _openChat(ConversationModel request) {
    final user = request.otherUser;
    ChatScreen.open(
      receiverId: user.id,
      userName: user.name,
      userAvatar: user.profileImage,
    );
  }

  Future<void> _showRequestMenu(
    BuildContext rowContext,
    ConversationModel request,
  ) async {
    final row = rowContext.findRenderObject();
    final overlay = Navigator.of(
      rowContext,
    ).overlay?.context.findRenderObject();
    if (row is! RenderBox || overlay is! RenderBox) return;

    final anchor = row.localToGlobal(
      Offset(12, row.size.height - 2),
      ancestor: overlay,
    );
    final error = Theme.of(rowContext).colorScheme.error;
    final delete = await showMenu<bool>(
      context: rowContext,
      position: RelativeRect.fromSize(anchor & Size.zero, overlay.size),
      popUpAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
      ),
      constraints: const BoxConstraints(minWidth: 180, maxWidth: 224),
      color: rowContext.shellCard,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: rowContext.shellDivider),
      ),
      items: [
        PopupMenuItem(
          value: true,
          child: Row(
            children: [
              SvgPicture.asset(
                AssetsManager.chatDelete,
                width: 23,
                height: 23,
                colorFilter: ColorFilter.mode(error, BlendMode.srcIn),
                excludeFromSemantics: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('delete'.tr, style: TextStyle(color: error)),
              ),
            ],
          ),
        ),
      ],
    );
    if (mounted && delete == true) await _deleteRequests(request: request);
  }

  Future<void> _deleteRequests({ConversationModel? request}) async {
    if (_isDeleting) return;
    final vm = context.read<MessagesTabViewModel>();
    final all = request == null;
    final action = all ? 'message_requests_delete_all'.tr : 'delete'.tr;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.shellCard,
        title: Text(all ? action : 'message_request_delete'.tr),
        content: Text(
          all
              ? 'message_requests_delete_all_desc'.tr
              : 'message_request_delete_desc'.trParams({
                  'name': request.otherUser.name,
                }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _isDeleting) return;
    if (request != null &&
        !vm.receivedRequests.any((item) => item.id == request.id)) {
      return;
    }

    setState(() {
      _deletingAll = all;
      _deletingRequestId = request?.id;
    });
    final ok = all
        ? await vm.removeAllRequests()
        : await vm.removeRequest(request.id);
    if (!mounted) return;
    setState(() {
      _deletingAll = false;
      _deletingRequestId = null;
    });
    if (!ok) ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MessagesTabViewModel>();
    final showDeleteAll =
        vm.receivedRequests.isNotEmpty && !vm.requestsOffline && !vm.requestsError;
    return Scaffold(
      backgroundColor: context.themedColor(
        const Color(0xFFF5F5F7),
        AppDarkColors.background,
      ),
      appBar: SettingsAppBar(title: 'message_requests_title'.tr),
      body: SafeArea(
        top: false,
        bottom: !showDeleteAll,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Material(
            color: context.shellCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: _buildInbox(vm),
          ),
        ),
      ),
      bottomNavigationBar: showDeleteAll ? _buildDeleteAllButton() : null,
    );
  }

  Widget _buildInbox(MessagesTabViewModel vm) {
    final requests = vm.receivedRequests;
    if (vm.requestsOffline) {
      return AppStateView.offline(onRetry: vm.fetchRequests);
    }
    if (vm.requestsError) {
      return AppStateView.error(onRetry: vm.fetchRequests);
    }
    final accent = Theme.of(context).colorScheme.primary;
    if (requests.isEmpty && vm.requestsLoading) {
      return Center(child: CircularProgressIndicator(color: accent));
    }

    return AppRefreshIndicator(
      onRefresh: vm.fetchRequests,
      child: requests.isEmpty
          ? LayoutBuilder(
              builder: (context, constraints) => ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: AppStateView.centeredEmpty(
                      title: 'message_requests_received_empty'.tr,
                      message: 'message_requests_received_empty_desc'.tr,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: requests.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                    child: Text(
                      'message_requests_received_hint'.tr,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.shellTextSecondary,
                      ),
                    ),
                  );
                }
                final request = requests[index - 1];
                return Builder(
                  key: ValueKey(request.id),
                  builder: (rowContext) => _buildRow(rowContext, request),
                );
              },
            ),
    );
  }

  Widget _buildDeleteAllButton() {
    final error = Theme.of(context).colorScheme.error;
    return Material(
      color: context.shellCard,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Divider(height: 1, color: context.shellDivider),
            SizedBox(
              height: 56,
              child: TextButton(
                onPressed: _isDeleting ? null : () => _deleteRequests(),
                style: TextButton.styleFrom(foregroundColor: error),
                child: _deletingAll
                    ? SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: error,
                        ),
                      )
                    : ButtonLabel(
                        'message_requests_delete_all'.tr,
                        scaleWithSystem: true,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context, ConversationModel request) {
    final user = request.otherUser;
    final name = user.name.trim();
    final hasPhoto = AvatarHelper.hasRealPhoto(user.profileImage);
    final date = request.updatedAt ?? request.lastMessage?.createdAt;
    final textTheme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;

    return InkWell(
      onTap: _isDeleting ? null : () => _openChat(request),
      onLongPress: _isDeleting
          ? null
          : () => _showRequestMenu(context, request),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.onPrimaryContainer,
              backgroundImage: hasPhoto
                  ? AvatarHelper.resolve(user.profileImage)
                  : null,
              child: !hasPhoto && name.isNotEmpty
                  ? Text(
                      name.characters.first.toUpperCase(),
                      style: textTheme.titleLarge?.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            color: context.shellTextPrimary,
                          ),
                        ),
                      ),
                      if (_deletingRequestId == request.id) ...[
                        const SizedBox(width: 8),
                        SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.error,
                          ),
                        ),
                      ] else if (date != null) ...[
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.sizeOf(context).width * .28,
                          ),
                          child: Text(
                            DateFormat.MMMd(
                              Localizations.localeOf(context).toString(),
                            ).format(date.toLocal()),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: textTheme.bodySmall?.copyWith(
                              color: context.shellTextSecondary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _preview(request),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: context.shellTextSecondary,
                      fontWeight: request.unreadCount > 0
                          ? FontWeight.w600
                          : null,
                      fontFamilyFallback: const [],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
