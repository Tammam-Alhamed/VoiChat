import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:timeago/timeago.dart' as timeago;

class ChatLastSeenLabel extends StatefulWidget {
  const ChatLastSeenLabel({
    super.key,
    required this.loadLastSeen,
    required this.style,
  });

  final Future<DateTime?> Function() loadLastSeen;
  final TextStyle style;

  @override
  State<ChatLastSeenLabel> createState() => _ChatLastSeenLabelState();
}

class _ChatLastSeenLabelState extends State<ChatLastSeenLabel> {
  DateTime? _lastSeen;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final lastSeen = await widget.loadLastSeen();
    if (!mounted || lastSeen == null) return;
    setState(() => _lastSeen = lastSeen);
    _refreshTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lastSeen = _lastSeen;
    if (lastSeen == null) return const SizedBox.shrink();

    final now = DateTime.now();
    final label = now.difference(lastSeen) < const Duration(minutes: 1)
        ? 'chat_active_just_now'.tr
        : 'chat_last_active'.trParams({
            'time': timeago.format(
              lastSeen,
              clock: now,
              locale: '${Get.locale?.languageCode ?? 'en'}_short',
            ),
          });

    return Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: widget.style,
    );
  }
}
