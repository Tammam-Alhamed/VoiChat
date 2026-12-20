import 'package:flutter/material.dart';

import '../../core/widgets/app_state_view.dart';
import '../../core/themes/app_dark_colors.dart';
import '../../app/di/injection_container.dart';
import '../chat/chat_screen.dart';
import '../home/tabs/messages/models/conversation_model.dart';
import '../home/tabs/messages/viewmodel/messages_tab_viewmodel.dart';

/// Opens the dedicated support contact in the shared chat screen.
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key});

  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  bool _isLoading = true;
  bool _isOffline = false;
  ConversationUserModel? _supportContact;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final result = await sl<MessagesTabViewModel>().loadSupportContact();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _supportContact = result.dataOrNull;
      _isOffline = result.failureOrNull?.isNoInternet == true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: context.shellBackground,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final contact = _supportContact;
    if (contact == null) {
      return Scaffold(
        backgroundColor: context.shellBackground,
        body: SafeArea(
          child: AppStateView.error(isOffline: _isOffline, onRetry: _load),
        ),
      );
    }

    return ChatScreen(
      receiverId: contact.id,
      userName: contact.name,
      userAvatar: contact.profileImage,
      isSupportChat: true,
    );
  }
}
