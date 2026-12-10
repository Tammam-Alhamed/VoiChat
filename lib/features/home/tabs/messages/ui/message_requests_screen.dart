import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:shoeebapk/core/widgets/button_label.dart';

import '../../../../../core/helpers/avatar_helper.dart';
import '../../../../../core/helpers/toast_helper.dart';
import '../../../../../core/themes/app_dark_colors.dart';
import '../../../../../core/widgets/app_state_view.dart';
import '../../../../../core/widgets/settings_app_bar.dart';
import '../../../../chat/chat_screen.dart';
import '../models/conversation_model.dart';
import '../viewmodel/messages_tab_viewmodel.dart';

/// "Message requests" inbox. Conversations someone started with me land here
/// (Received) until I reply or tap Accept; requests I started wait under
/// Sent until the other person accepts. Accepted ones move to the normal
/// Messages list.
class MessageRequestsScreen extends StatefulWidget {
  const MessageRequestsScreen({super.key});

  @override
  State<MessageRequestsScreen> createState() => _MessageRequestsScreenState();
}

class _MessageRequestsScreenState extends State<MessageRequestsScreen> {
  static const _accent = Color(0xFF7B13E2);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MessagesTabViewModel>().fetchRequests();
    });
  }

  String _preview(ConversationModel conv) {
    final msg = conv.lastMessage;
    if (msg == null) return '';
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

  void _openChat(ConversationModel conv) {
    Get.to(
      () => ChatScreen(
        receiverId: conv.otherUser.id,
        userName: conv.otherUser.name,
        userAvatar: conv.otherUser.profileImage,
      ),
    );
  }

  Future<void> _accept(ConversationModel conv) async {
    final ok = await context.read<MessagesTabViewModel>().acceptRequest(
      conv.id,
    );
    if (!mounted) return;
    if (ok) {
      ToastHelper.showSuccessToast(
        message: 'message_request_accepted'.trParams({
          'name': conv.otherUser.name,
        }),
      );
    } else {
      ToastHelper.showErrorToast(message: 'message_request_accept_failed'.tr);
    }
  }

  Future<void> _remove(ConversationModel conv, {required bool sent}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          (sent ? 'message_request_cancel' : 'message_request_delete').tr,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        content: Text(
          (sent ? 'message_request_cancel_desc' : 'message_request_delete_desc')
              .trParams({'name': conv.otherUser.name}),
        ),
        actions: [
          FixedButtonLayout(
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: ButtonLabel(
                'go_back'.tr,
                style: const TextStyle(color: Colors.grey),
              ),
            ),
          ),
          FixedButtonLayout(
            child: TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: ButtonLabel(
                (sent ? 'message_request_cancel' : 'delete').tr,
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await context.read<MessagesTabViewModel>().removeRequest(
      conv.id,
    );
    if (!mounted) return;
    if (!ok) ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: context.shellBackground,
        appBar: SettingsAppBar(
          title: 'message_requests_title'.tr,
          bottom: TabBar(
            indicatorColor: _accent,
            labelColor: _accent,
            unselectedLabelColor: context.shellTextSecondary,
            labelStyle: Theme.of(context).textTheme.labelLarge,
            tabs: [
              Consumer<MessagesTabViewModel>(
                builder: (context, vm, _) => Tab(
                  child: ButtonLabel(
                    vm.requestsCount > 0
                        ? 'message_requests_received_count'.trParams({
                            'count': '${vm.requestsCount}',
                          })
                        : 'message_requests_received'.tr,
                    scaleWithSystem: true,
                  ),
                ),
              ),
              Tab(
                child: ButtonLabel(
                  'message_requests_sent'.tr,
                  scaleWithSystem: true,
                ),
              ),
            ],
          ),
        ),
        body: Consumer<MessagesTabViewModel>(
          builder: (context, vm, _) {
            return TabBarView(
              children: [
                _buildList(
                  vm,
                  vm.receivedRequests,
                  sent: false,
                  emptyTitle: 'message_requests_received_empty'.tr,
                  emptyText: 'message_requests_received_empty_desc'.tr,
                ),
                _buildList(
                  vm,
                  vm.sentRequests,
                  sent: true,
                  emptyTitle: 'message_requests_sent_empty'.tr,
                  emptyText: 'message_requests_sent_empty_desc'.tr,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildList(
    MessagesTabViewModel vm,
    List<ConversationModel> items, {
    required bool sent,
    required String emptyTitle,
    required String emptyText,
  }) {
    if (vm.requestsOffline) {
      return AppStateView.offline(onRetry: vm.fetchRequests);
    }
    if (vm.requestsLoading && items.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }

    return RefreshIndicator(
      color: _accent,
      onRefresh: vm.fetchRequests,
      child: items.isEmpty
          ? LayoutBuilder(
              builder: (context, constraints) => ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: AppStateView.centeredEmpty(
                      title: emptyTitle,
                      message: emptyText,
                    ),
                  ),
                ],
              ),
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: items.length + 1,
              separatorBuilder: (_, __) => const SizedBox.shrink(),
              itemBuilder: (context, index) {
                if (index == 0) return _buildHint(sent);
                return _buildRow(items[index - 1], sent: sent);
              },
            ),
    );
  }

  Widget _buildHint(bool sent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Text(
        (sent ? 'message_requests_sent_hint' : 'message_requests_received_hint')
            .tr,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: context.shellTextSecondary,
        ),
      ),
    );
  }

  Widget _buildRow(ConversationModel conv, {required bool sent}) {
    final textTheme = Theme.of(context).textTheme;
    final user = conv.otherUser;
    final hasUnread = !sent && conv.unreadCount > 0;

    return InkWell(
      onTap: () => _openChat(conv),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: context.shellAvatarPlaceholder,
                shape: BoxShape.circle,
                image: DecorationImage(
                  image: AvatarHelper.resolve(user.profileImage),
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleMedium?.copyWith(
                      color: context.shellTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _preview(conv),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: hasUnread
                          ? context.shellTextPrimary
                          : context.shellTextSecondary,
                      fontWeight: hasUnread
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                  if (conv.updatedAt != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      timeago.format(
                        conv.updatedAt!,
                        locale: '${Get.locale?.languageCode ?? 'en'}_short',
                      ),
                      style: textTheme.bodySmall?.copyWith(
                        color: context.shellTextSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (sent)
              FixedButtonLayout(
                child: TextButton(
                  onPressed: () => _remove(conv, sent: true),
                  style: TextButton.styleFrom(
                    foregroundColor: context.shellTextSecondary,
                  ),
                  child: ButtonLabel('cancel'.tr),
                ),
              )
            else ...[
              _roundAction(
                icon: Icons.close,
                color: Colors.redAccent,
                tooltip: 'delete'.tr,
                onTap: () => _remove(conv, sent: false),
              ),
              const SizedBox(width: 8),
              _roundAction(
                icon: Icons.check,
                color: _accent,
                tooltip: 'message_request_accept'.tr,
                filled: true,
                onTap: () => _accept(conv),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _roundAction({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
    bool filled = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: filled ? color : Colors.transparent,
            border: Border.all(color: color, width: 1.4),
          ),
          child: Icon(icon, size: 20, color: filled ? Colors.white : color),
        ),
      ),
    );
  }
}
