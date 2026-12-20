import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:shoeebapk/core/helpers/avatar_helper.dart';
import 'package:shoeebapk/core/enums/page_state.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

import 'blocked_users_provider.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../core/widgets/settings_app_bar.dart';
import '../../../core/widgets/app_state_view.dart';

class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _showSearch = false;
  String _query = '';
  bool _searchLoadFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshBlockedUsers();
    });

    // الاستماع للـ Scroll للبدء بالـ Load More تلقائياً قبل الوصول للنهاية
    _scrollController.addListener(() {
      if (_query.isEmpty &&
          _scrollController.position.pixels >=
              _scrollController.position.maxScrollExtent - 200) {
        _loadNextPage();
      }
    });
  }

  @override
  void dispose() {
    _searchFocus.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _refreshBlockedUsers() async {
    await context.read<BlockedUsersProvider>().fetchBlockedUsers();
    if (mounted) await _loadSearchPages();
  }

  Future<void> _loadNextPage() async {
    final provider = context.read<BlockedUsersProvider>();
    if (provider.isLoadMoreLoading || !provider.hasMore) return;
    await provider.loadMoreBlockedUsers();
    if (mounted) await _loadSearchPages();
  }

  Future<void> _loadSearchPages() async {
    final provider = context.read<BlockedUsersProvider>();
    if (_query.isEmpty || !provider.hasMore || provider.isLoadMoreLoading) {
      return;
    }
    if (_searchLoadFailed) setState(() => _searchLoadFailed = false);

    while (mounted && _query.isNotEmpty && provider.hasMore) {
      if (!await provider.loadMoreBlockedUsers()) {
        if (mounted && _query.isNotEmpty && provider.hasMore) {
          setState(() => _searchLoadFailed = true);
        }
        return;
      }
    }
  }

  void _closeSearch() {
    _searchFocus.unfocus();
    _searchController.clear();
    setState(() {
      _showSearch = false;
      _query = '';
      _searchLoadFailed = false;
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _updateSearch('');
  }

  void _updateSearch(String text) {
    final query = text.trim().toLowerCase();
    if (query != _query) {
      setState(() => _query = query);
      if (_scrollController.hasClients && _scrollController.offset > 0) {
        _scrollController.jumpTo(0);
      }
    }
    _loadSearchPages();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_showSearch,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showSearch) _closeSearch();
      },
      child: Scaffold(
        backgroundColor: context.shellBackground,
        appBar: SettingsAppBar(
          title: 'blocked_users'.tr,
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: IconButton.filledTonal(
                tooltip: _showSearch ? 'cancel'.tr : 'search_blocked_users'.tr,
                style: IconButton.styleFrom(
                  minimumSize: const Size.square(44),
                  backgroundColor: context.themedColor(
                    const Color(0xF0E9FC),
                    Colors.transparent,
                  ),
                  foregroundColor: context.themedColor(
                    const Color(0xFF6D3DC7),
                    const Color(0xFFD8B6FF),
                  ),
                ),
                onPressed: _showSearch
                    ? _closeSearch
                    : () => setState(() => _showSearch = true),
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: Icon(
                    color: AppDarkColors.background,
                    _showSearch ? Icons.close_rounded : Icons.search_rounded,
                    key: ValueKey(_showSearch),
                    size: 22,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              curve: Curves.easeInOutCubic,
              child: _showSearch
                  ? _buildSearchField()
                  : const SizedBox.shrink(),
            ),
            Expanded(child: _buildUsersList()),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _searchController,
        builder: (context, value, _) => AppSearchField(
          controller: _searchController,
          focusNode: _searchFocus,
          autofocus: true,
          hintText: 'search_blocked_users'.tr,
          textInputAction: TextInputAction.search,
          onChanged: _updateSearch,
          onSubmitted: _updateSearch,
          suffixIcon: value.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'clear'.tr,
                  onPressed: _clearSearch,
                  icon: const Icon(Icons.clear_rounded, size: 20),
                ),
        ),
      ),
    );
  }

  Widget _buildUsersList() =>
      Consumer<BlockedUsersProvider>(
        builder: (context, provider, child) {
          // 1. حالة التحميل الأساسية
          if (provider.pageState == PageState.loading) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF7247EF)),
            );
          }

          // 2. حالة الخطأ
          if (provider.pageState == PageState.offline) {
            return AppStateView.offline(onRetry: _refreshBlockedUsers);
          }
          if (provider.pageState == PageState.error) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    provider.error ?? "failed_load_blocked_users".tr,
                    style: const TextStyle(color: Colors.red),
                  ),
                  const SizedBox(height: 12),
                  FixedButtonLayout(
                    child: ElevatedButton(
                      onPressed: _refreshBlockedUsers,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF7247EF),
                      ),
                      child: ButtonLabel(
                        "retry".tr,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }

          final users = _query.isEmpty
              ? provider.blockedUsers
              : provider.blockedUsers
                    .where((user) => user.name.toLowerCase().contains(_query))
                    .toList();
          final retrySearch =
              _query.isNotEmpty && _searchLoadFailed && provider.hasMore;
          final showFooter = provider.isLoadMoreLoading || retrySearch;

          // 3. حالة القائمة فارغة
          if (users.isEmpty && !showFooter) {
            return AppRefreshIndicator(
              onRefresh: _refreshBlockedUsers,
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
                        title: _query.isEmpty
                            ? 'no_blocked_users'.tr
                            : 'no_results_found'.tr,
                        message: 'pull_down_to_refresh'.tr,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          // 4. حالة عرض البيانات (Loaded)
          return ListView.builder(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            controller: _scrollController,
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            itemCount: users.length + (showFooter ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == users.length) {
                if (retrySearch) {
                  return Center(
                    child: FixedButtonLayout(
                      child: TextButton(
                        onPressed: _loadSearchPages,
                        child: ButtonLabel('retry'.tr),
                      ),
                    ),
                  );
                }
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFF7247EF),
                      strokeWidth: 2,
                    ),
                  ),
                );
              }

              final user = users[index];
              final isUnblocking = provider.unblockLoaders[user.id] ?? false;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.02),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.grey[200],
                      image: DecorationImage(
                        image: AvatarHelper.resolve(user.profileImage),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  title: Text(
                    user.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Colors.black,
                    ),
                  ),
                  trailing: SizedBox(
                    height: 34,
                    child: FixedButtonLayout(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFEBE8),
                          elevation: 0,
                          shadowColor: Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        onPressed: isUnblocking
                            ? null
                            : () => provider.unblockUser(
                                userId: user.id,
                                userName: user.name,
                              ),
                        child: isUnblocking
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  color: Color(0xFFFF3C1F),
                                  strokeWidth: 2,
                                ),
                              )
                            : ButtonLabel(
                                "unblock".tr,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: const Color(0xFFFF3C1F)),
                              ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
}
