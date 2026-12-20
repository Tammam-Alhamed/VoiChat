import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shoeebapk/core/assets_manager.dart';
import 'package:shoeebapk/core/themes/app_dark_colors.dart';
import 'package:shoeebapk/core/enums/page_state.dart';
import 'package:shoeebapk/core/widgets/app_refresh_indicator.dart';
import 'package:shoeebapk/core/widgets/deletion_undo_bar.dart';
import '../../../home/tabs/messages/ui/conversation_menu.dart';
import '../widgets/recent_calls_skeleton.dart';
import '../widgets/recent_calls_empty.dart';
import '../widgets/recent_calls_error.dart';
import '../widgets/recent_calls_header.dart';
import '../widgets/recent_calls_list_item.dart';

import 'package:get/get.dart';
import '../../../session/domain/entities/session_data.dart';
import '../../../session/presentation/controllers/session_controller.dart';
import '../../domain/entities/call_history.dart';
import '../controllers/recent_calls_controller.dart';

class RecentCallsTab extends StatefulWidget {
  const RecentCallsTab({super.key});

  @override
  RecentCallsTabState createState() => RecentCallsTabState();
}

enum _CallMenuAction { delete, deleteAll }

class RecentCallsTabState extends State<RecentCallsTab>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _headerFadeAnimation;
  late Animation<Offset> _headerSlideAnimation;
  late SessionData splashModel;

  String? _menuCallId;

  Future<void> _showCallMenu(
    BuildContext rowContext,
    CallHistory call,
    int index,
  ) async {
    final controller = Get.find<RecentCallsController>();
    if (_menuCallId != null || controller.isDeleting) return;
    final row = rowContext.findRenderObject();
    final overlay = Navigator.of(
      rowContext,
    ).overlay?.context.findRenderObject();
    if (row is! RenderBox || !row.hasSize || overlay is! RenderBox) return;

    final anchor = row.localToGlobal(Offset.zero, ancestor: overlay) & row.size;
    final errorColor = Theme.of(rowContext).colorScheme.error;
    void restoreRow() {
      if (mounted && _menuCallId == call.id) {
        setState(() => _menuCallId = null);
      }
    }

    setState(() => _menuCallId = call.id);
    final _CallMenuAction? action;
    try {
      action = await showConversationMenu<_CallMenuAction>(
        context: rowContext,
        anchor: anchor,
        onClosing: restoreRow,
        previewBuilder: (_) => HeroMode(
          enabled: false,
          child: RecentCallsListItem(
            call: call,
            index: index,
            splashResponse: splashModel,
          ),
        ),
        items: [
          _callMenuItem(
            _CallMenuAction.delete,
            'recent_calls_delete_call'.tr,
            rowContext.shellTextPrimary,
          ),
          _callMenuItem(
            _CallMenuAction.deleteAll,
            'recent_calls_delete_all'.tr,
            errorColor,
          ),
        ],
      );
    } finally {
      restoreRow();
    }
    if (!mounted) return;
    switch (action) {
      case _CallMenuAction.delete:
        if (controller.visibleCalls.any((entry) => entry.id == call.id)) {
          controller.scheduleDeletion({call.id});
        }
      case _CallMenuAction.deleteAll:
        controller.scheduleDeletion(
          controller.visibleCalls.map((entry) => entry.id).toSet(),
        );
      case null:
        break;
    }
  }

  PopupMenuItem<_CallMenuAction> _callMenuItem(
    _CallMenuAction action,
    String label,
    Color color,
  ) => PopupMenuItem(
    value: action,
    child: Row(
      children: [
        SvgPicture.asset(
          AssetsManager.chatDelete,
          width: 22,
          height: 22,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          excludeFromSemantics: true,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: color),
          ),
        ),
      ],
    ),
  );

  Future<void> _refreshCalls(RecentCallsController controller) async {
    if (controller.isDeleting) return;
    await controller.getRecentCall();
  }

  @override
  void initState() {
    super.initState();
    splashModel = Get.find<SessionController>().session!;
    // Fetch live data on init
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Get.find<SessionController>().setUnSeenZero();
      final controller = Get.find<RecentCallsController>();
      if (!controller.hasPendingDeletion) controller.reset();
      controller.getRecentCall();
    });

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _headerFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.0, 0.4, curve: Curves.easeOut),
      ),
    );

    _headerSlideAnimation =
        Tween<Offset>(begin: const Offset(0, -0.3), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: const Interval(0.0, 0.4, curve: Curves.easeOutCubic),
          ),
        );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GetBuilder<RecentCallsController>(
      builder: (controller) => _buildRecentCallsScope(context, controller),
    );
  }

  Widget _buildRecentCallsScope(
    BuildContext context,
    RecentCallsController controller,
  ) {
    return Scaffold(
      backgroundColor: context.shellBackground,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FadeTransition(
              opacity: _headerFadeAnimation,
              child: SlideTransition(
                position: _headerSlideAnimation,
                child: const RecentCallsHeader(),
              ),
            ),
            Expanded(
              child: GetBuilder<RecentCallsController>(
                builder: (provider) {
                  final calls = provider.visibleCalls;
                  final pageState =
                      provider.pageState == PageState.loaded && calls.isEmpty
                      ? PageState.empty
                      : provider.pageState;
                  switch (pageState) {
                    case PageState.loading:
                      return const RecentCallsSkeleton();
                    case PageState.empty:
                      return AppRefreshIndicator(
                        onRefresh: () => _refreshCalls(provider),
                        child: LayoutBuilder(
                          builder: (context, constraints) => ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: const RecentCallsEmpty(),
                              ),
                            ],
                          ),
                        ),
                      );
                    case PageState.error:
                    case PageState.offline:
                      return RecentCallsError(
                        errorMessage: 'recent_calls_load_error'.tr,
                        isOffline: provider.pageState == PageState.offline,
                        onRetry: () => provider.retry(),
                      );
                    case PageState.loaded:
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FadeTransition(
                            opacity: _headerFadeAnimation,
                            child: SlideTransition(
                              position: _headerSlideAnimation,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: 28,
                                  bottom: 18,
                                  left: 21,
                                ),
                                child: Text(
                                  'period_today'.tr,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(
                                        color: context.shellTextPrimary,
                                      ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: AppRefreshIndicator(
                              onRefresh: () => _refreshCalls(provider),
                              child: ListView.builder(
                                itemCount: calls.length,
                                padding: EdgeInsets.zero,
                                physics: const AlwaysScrollableScrollPhysics(
                                  parent: ClampingScrollPhysics(),
                                ),
                                itemBuilder: (context, index) {
                                  final call = calls[index];
                                  final animation =
                                      Tween<double>(
                                        begin: 0.0,
                                        end: 1.0,
                                      ).animate(
                                        CurvedAnimation(
                                          parent: _animationController,
                                          curve: Interval(
                                            0.2 +
                                                (index * 0.05).clamp(0.0, 0.6),
                                            1.0,
                                            curve: Curves.easeOutCubic,
                                          ),
                                        ),
                                      );
                                  return _AnimatedCallListItem(
                                    key: ValueKey(call.id),
                                    animation: animation,
                                    call: call,
                                    index: index,
                                    splashResponse: splashModel,
                                    hideForMenu: _menuCallId == call.id,
                                    onLongPress: provider.isDeleting
                                        ? null
                                        : (rowContext) => _showCallMenu(
                                            rowContext,
                                            call,
                                            index,
                                          ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      );
                  }
                },
              ),
            ),
            DeletionUndoBar(
              label: switch (controller.undoCallCount) {
                0 => null,
                1 => 'recent_calls_call_deleted'.tr,
                _ => 'recent_calls_calls_deleted'.tr,
              },
              onUndo: controller.undoDeletion,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Animated call list item ──────────────────────────────────────────────────

class _AnimatedCallListItem extends StatelessWidget {
  final Animation<double> animation;
  final CallHistory call;
  final int index;
  final SessionData splashResponse;
  final bool hideForMenu;
  final ValueChanged<BuildContext>? onLongPress;

  const _AnimatedCallListItem({
    super.key,
    required this.animation,
    required this.call,
    required this.index,
    required this.splashResponse,
    required this.hideForMenu,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final slideAnimation = Tween<Offset>(
      begin: const Offset(0.2, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));

    final scaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutBack));

    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: slideAnimation,
        child: ScaleTransition(
          scale: scaleAnimation,
          child: Builder(
            builder: (rowContext) => Opacity(
              opacity: hideForMenu ? 0 : 1,
              child: RecentCallsListItem(
                call: call,
                index: index,
                splashResponse: splashResponse,
                onLongPress: onLongPress == null
                    ? null
                    : () => onLongPress!(rowContext),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
