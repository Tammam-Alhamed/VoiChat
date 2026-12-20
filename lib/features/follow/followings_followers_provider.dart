import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shoeebapk/core/constants.dart';
import 'package:shoeebapk/core/helpers/toast_helper.dart';
import 'package:shoeebapk/core/network/api_response.dart';
import 'package:shoeebapk/core/network/service_helper.dart';
import 'package:shoeebapk/core/utils/api_status.dart';

import 'follow_user_model.dart';

enum FollowPageState { loading, loaded, error, empty, offline }

class FollowingProvider extends ChangeNotifier {
  static const _pageSize = 50;
  final ServiceHelper _serviceHelper;

  List<FollowUserModel> _allFollowers = [];
  List<FollowUserModel> _allFollowing = [];

  List<FollowUserModel> filteredFollowers = [];
  List<FollowUserModel> filteredFollowing = [];

  FollowPageState followersState = FollowPageState.loading;
  FollowPageState followingState = FollowPageState.loading;

  String _searchQuery = '';
  String get searchQuery => _searchQuery;
  bool _disposed = false;

  FollowingProvider({required ServiceHelper serviceHelper})
    : _serviceHelper = serviceHelper;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Performs instant filter updates locally without remote DB interaction
  void updateLocalSearch(String query) {
    _searchQuery = query;
    final lowercaseQuery = query.toLowerCase();

    if (query.isEmpty) {
      filteredFollowers = List.from(_allFollowers);
      filteredFollowing = List.from(_allFollowing);
    } else {
      filteredFollowers = _allFollowers
          .where((u) => u.name.toLowerCase().contains(lowercaseQuery))
          .toList();
      filteredFollowing = _allFollowing
          .where((u) => u.name.toLowerCase().contains(lowercaseQuery))
          .toList();
    }
    notifyListeners();
  }

  Future<void> loadFollowers(
    String userId, {
    String token = "provide",
    bool silent = false,
  }) async {
    _ownerId = userId;
    if (!silent) {
      followersState = FollowPageState.loading;
      notifyListeners();
    }

    ApiStatus response = await _serviceHelper.getHelper(
      target: "/v1/users/$userId/followers?page=1&limit=50",
      token: token,
    );
    if (_disposed) return;

    if (response is Success) {
      final List dynamicList = jsonDecode(response.data)['data'] ?? [];
      _allFollowers = dynamicList
          .map((j) => FollowUserModel.fromJson(j))
          .toList();

      _applyFollowersFilter();
    } else if (!silent) {
      followersState = response.isNoInternet
          ? FollowPageState.offline
          : FollowPageState.error;
    }

    notifyListeners();
  }

  Future<void> loadFollowing(
    String userId, {
    String token = "provide",
    bool silent = false,
  }) async {
    _ownerId = userId;
    if (!silent) {
      followingState = FollowPageState.loading;
      notifyListeners();
    }

    final response = await _fetchFollowingPage(userId, page: 1, token: token);
    if (_disposed) return;

    if (response is Success) {
      final List dynamicList = jsonDecode(response.data)['data'] ?? [];
      _allFollowing = dynamicList
          .map((j) => FollowUserModel.fromJson(j))
          .toList();

      _applyFollowingFilter();
    } else if (!silent) {
      followingState = response.isNoInternet
          ? FollowPageState.offline
          : FollowPageState.error;
    }
    notifyListeners();
  }

  Future<List<FollowUserModel>> fetchMutualFollowing(String userId) async {
    final friends = <FollowUserModel>[];
    final seenIds = <String>{};
    for (var page = 1; !_disposed; page++) {
      final response = await _fetchFollowingPage(userId, page: page);
      if (_disposed) break;
      final body = response.bodyOrThrow;
      if (body is! Map<String, dynamic> ||
          body['success'] == false ||
          body['data'] is! List) {
        throw const FormatException('Invalid following page');
      }
      final rows = body['data'] as List;
      final previousCount = seenIds.length;
      for (final row in rows.whereType<Map<String, dynamic>>()) {
        final user = FollowUserModel.fromJson(row);
        if (user.id.isEmpty || user.id == userId || !seenIds.add(user.id)) {
          continue;
        }
        if (user.isFriend) friends.add(user);
      }
      if (rows.length < _pageSize || seenIds.length == previousCount) break;
    }
    return friends;
  }

  Future<ApiStatus> _fetchFollowingPage(
    String userId, {
    required int page,
    String token = 'provide',
  }) => _serviceHelper.getHelper(
    target: '/v1/users/$userId/following?page=$page&limit=$_pageSize',
    token: token,
  );

  String? _ownerId; // The profile whose lists are loaded.
  final Set<String> _busyIds = {};
  bool isBusy(String userId) => _busyIds.contains(userId);

  /// Heart tap: follow if I don't follow them yet, otherwise unfollow.
  /// Updates both lists immediately, then confirms with the server (and
  /// rolls back if the server refuses).
  Future<void> toggleFollow(
    FollowUserModel user, {
    required String? viewerId,
  }) async {
    if (_busyIds.contains(user.id)) return;
    final follow = !user.isFollowing;

    _busyIds.add(user.id);
    _setFollowingLocally(user.id, follow);

    final ApiStatus response = follow
        ? await _serviceHelper.postHelper(
            target: '/v1/users/${user.id}/follow',
            token: 'provide',
            data: const {},
          )
        : await _serviceHelper.deleteHelper(
            target: '/v1/users/${user.id}/unfollow',
            token: 'provide',
          );
    if (_disposed) return;

    _busyIds.remove(user.id);

    if (response is Success) {
      if (viewerId != null && _ownerId == viewerId) {
        if (!follow) {
          _allFollowing.removeWhere((u) => u.id == user.id);
          _applyFollowingFilter();
        } else if (!_allFollowing.any((u) => u.id == user.id)) {
          loadFollowing(viewerId, silent: true);
        }
      }
      notifyListeners();
      return;
    }

    // Server said no (or no internet): undo, then resync with the server.
    _setFollowingLocally(user.id, !follow);
    if (response is Failure && response.code == Constants.noInternet) {
      ToastHelper.showErrorToast(message: 'No Internet Connection');
    }
    if (_ownerId != null) {
      loadFollowers(_ownerId!, silent: true);
      loadFollowing(_ownerId!, silent: true);
    }
  }

  void _setFollowingLocally(String userId, bool value) {
    for (final u in [..._allFollowers, ..._allFollowing]) {
      if (u.id == userId) u.isFollowing = value;
    }
    notifyListeners();
  }

  void _applyFollowersFilter() {
    if (_searchQuery.isEmpty) {
      filteredFollowers = List.from(_allFollowers);
    } else {
      filteredFollowers = _allFollowers
          .where(
            (u) => u.name.toLowerCase().contains(_searchQuery.toLowerCase()),
          )
          .toList();
    }
    followersState = filteredFollowers.isEmpty
        ? FollowPageState.empty
        : FollowPageState.loaded;
  }

  void _applyFollowingFilter() {
    if (_searchQuery.isEmpty) {
      filteredFollowing = List.from(_allFollowing);
    } else {
      filteredFollowing = _allFollowing
          .where(
            (u) => u.name.toLowerCase().contains(_searchQuery.toLowerCase()),
          )
          .toList();
    }
    followingState = filteredFollowing.isEmpty
        ? FollowPageState.empty
        : FollowPageState.loaded;
  }
}
