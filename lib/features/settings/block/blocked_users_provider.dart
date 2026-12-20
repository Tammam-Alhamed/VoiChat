import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/network/service_helper.dart';
import 'package:shoeebapk/core/utils/api_status.dart';

import '../../../core/enums/page_state.dart';
import '../../../core/helpers/toast_helper.dart';
import 'blocked_model.dart';

class BlockedUsersProvider extends ChangeNotifier {
  final ServiceHelper _serviceHelper;

  List<BlockedUser> blockedUsers = [];
  PageState pageState = PageState.loading;
  String? error;

  // متغيرات الـ Pagination
  int _currentPage = 1;
  final int _limit = 15;
  bool _hasMore = true;
  int _listGeneration = 0;
  bool isLoadMoreLoading = false;

  bool get hasMore => pageState == PageState.loaded && _hasMore;

  // لودر خاص بعملية إلغاء الحظر لكل مستخدم على حدة (Map مشان ما يلفوا كلهم)
  final Map<String, bool> unblockLoaders = {};

  BlockedUsersProvider({required ServiceHelper serviceHelper})
    : _serviceHelper = serviceHelper;

  Future<ApiStatus> _fetchBlockedPage(int page) => _serviceHelper.getHelper(
    target: '/v1/users/blocked?page=$page&limit=$_limit',
    token: 'provider',
  );

  /// Checks the server list without changing the settings page's pagination.
  Future<bool?> isUserBlocked(String userId) async {
    final token = _serviceHelper.storeHelper.getAccessToken();
    var loaded = 0;
    try {
      for (var page = 1; ; page++) {
        final response = await _fetchBlockedPage(page);
        if (response is! Success ||
            token != _serviceHelper.storeHelper.getAccessToken()) {
          return null;
        }
        final body = jsonDecode(response.data) as Map<String, dynamic>;
        final users = body['data'] as List;
        if (users.whereType<Map<String, dynamic>>().any(
          (user) => user['id']?.toString() == userId,
        )) {
          return true;
        }
        loaded += users.length;
        final total = (body['total'] as num?)?.toInt() ?? loaded;
        if (users.isEmpty || loaded >= total) return false;
      }
    } catch (_) {
      return null;
    }
  }

  void reset() {
    _listGeneration++;
    blockedUsers.clear();
    pageState = PageState.loading;
    error = null;
    _currentPage = 1;
    _hasMore = true;
    isLoadMoreLoading = false;
    unblockLoaders.clear();
  }

  /// جلب قائمة المحظورين (الصفحة الأولى)
  Future<void> fetchBlockedUsers() async {
    reset();
    final generation = _listGeneration;
    notifyListeners();

    final response = await _fetchBlockedPage(_currentPage);
    if (generation != _listGeneration) return;

    if (response is Success) {
      final decodedData = jsonDecode(response.data);
      final List<dynamic> dataList = decodedData['data'] ?? [];

      blockedUsers = dataList
          .map((json) => BlockedUser.fromJson(json))
          .toList();

      if (blockedUsers.isEmpty) {
        pageState = PageState.empty;
      } else {
        pageState = PageState.loaded;
        // فحص إذا لسا في صفحات تانية بناءً على الـ total
        int total = decodedData['total'] ?? 0;
        _hasMore = blockedUsers.length < total;
      }
    } else if (response is Failure) {
      error = response.errorResponse.toString();
      pageState = response.isNoInternet ? PageState.offline : PageState.error;
    }
    notifyListeners();
  }

  /// جلب المزيد من البيانات عند السحب لأسفل (Load More)
  Future<bool> loadMoreBlockedUsers() async {
    if (isLoadMoreLoading || !hasMore) return false;

    final generation = _listGeneration;
    final nextPage = _currentPage + 1;
    isLoadMoreLoading = true;
    notifyListeners();

    try {
      final response = await _fetchBlockedPage(nextPage);
      if (generation != _listGeneration || response is! Success) return false;
      final decodedData = jsonDecode(response.data);
      final List<dynamic> dataList = decodedData['data'] ?? [];

      final newUsers = dataList
          .map((json) => BlockedUser.fromJson(json))
          .toList();

      final int total = decodedData['total'] ?? 0;
      _currentPage = nextPage;
      blockedUsers.addAll(newUsers);
      _hasMore = newUsers.isNotEmpty && blockedUsers.length < total;
      return true;
    } catch (_) {
      return false;
    } finally {
      if (generation == _listGeneration) {
        isLoadMoreLoading = false;
        notifyListeners();
      }
    }
  }

  /// إلغاء حظر مستخدم
  Future<bool> unblockUser({
    required String userId,
    required String userName,
  }) async {
    if (unblockLoaders[userId] == true) return false;

    unblockLoaders[userId] = true;
    notifyListeners();

    ApiStatus response = await _serviceHelper.deleteHelper(
      target: "/v1/users/$userId/unblock",
      token: "provider",
      data: {},
    );

    if (response is Success) {
      // حذف المستخدم من القائمة محلياً فوراً لتجربة مستخدم سريعة
      blockedUsers.removeWhere((user) => user.id == userId);
      unblockLoaders.remove(userId);

      if (blockedUsers.isEmpty) {
        pageState = PageState.empty;
      }

      ToastHelper.showSuccessToast(
        message: "unblock_success_message".trParams({"name": userName}),
      );
    } else if (response is Failure) {
      unblockLoaders[userId] = false;
      ToastHelper.showErrorToast(message: response.errorResponse.toString());
    }
    notifyListeners();
    return response is Success;
  }
}
