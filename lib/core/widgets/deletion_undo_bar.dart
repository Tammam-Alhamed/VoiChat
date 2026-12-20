import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../assets_manager.dart';

class DeletionUndoBar extends StatelessWidget {
  const DeletionUndoBar({
    super.key,
    required this.label,
    required this.onUndo,
  });

  final String? label;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.sizeOf(context).width < 360 ? 12.0 : 16.0;
    final textTheme = Theme.of(context).textTheme;
    return AnimatedSize(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      alignment: Alignment.bottomCenter,
      child: label == null
          ? const SizedBox.shrink()
          : Padding(
              padding: EdgeInsets.fromLTRB(inset, 0, inset, 8),
              child: Material(
                color: const Color(0xFF343A40),
                elevation: 4,
                borderRadius: BorderRadius.circular(16),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 2,
                  ),
                  child: Row(
                    children: [
                      SvgPicture.asset(
                        AssetsManager.chatDelete,
                        width: 24,
                        height: 24,
                        colorFilter: const ColorFilter.mode(
                          Colors.white,
                          BlendMode.srcIn,
                        ),
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            label!,
                            style: textTheme.bodyMedium?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        onPressed: onUndo,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF84C5FF),
                        ),
                        child: Text('chat_undo_delete'.tr),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
