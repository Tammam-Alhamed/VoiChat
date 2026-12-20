import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/network/service_helper.dart';
import 'package:shoeebapk/core/utils/api_status.dart';
import 'package:shoeebapk/features/profile/data/profile_response.dart';
import 'package:shoeebapk/core/helpers/toast_helper.dart';
import '../data/profile_remote_data_source.dart';
import '../data/user_profile_model.dart';
import 'profile_page_state.dart';

class TargetProfileProvider extends ChangeNotifier {
  final ServiceHelper _serviceHelper;
  final ProfileRemoteDataSource _profileSource;

  bool followLoader = false;
  UserProfile? profile;
  String targetId = "0";

  ProfilePageState pageState = ProfilePageState.loading;
  String? error;
  int _profileRequest = 0;
  String? banReason; // لتخزين سبب الحظر وعرضه في الـ UI

  TargetProfileProvider({
    required ServiceHelper serviceHelper,
    required ProfileRemoteDataSource profileSource,
  }) : _serviceHelper = serviceHelper,
       _profileSource = profileSource;

  void reset({required String userId}) {
    _profileRequest++;
    targetId = userId;
    pageState = ProfilePageState.loading;
    profile = null;
    followLoader = false;
    error = null;
    banReason = null;
  }

  void retry() {
    pageState = ProfilePageState.loading;
    profile = null;
    error = null;
    banReason = null;
    followLoader = false;
    notifyListeners();
    getProfile(userId: targetId);
  }

  void setErrorState(String error, {bool isOffline = false}) {
    this.error = error;
    followLoader = false;
    pageState = isOffline ? ProfilePageState.offline : ProfilePageState.error;
    notifyListeners();
  }

  void setEmptyState() {
    pageState = ProfilePageState.empty;
    notifyListeners();
  }

  /// جلب بيانات البروفايل وتهندل الحالات المتقدمة (Banned / Blocked)
  void getProfile({required String userId}) async {
    final request = ++_profileRequest;
    targetId = userId;

    pageState = ProfilePageState.loading;
    notifyListeners();

    final response = await _profileSource.getProfile(userId);
    if (request != _profileRequest) return;

    if (response is Success) {
      try {
        profile = UserProfileResponse.fromJson(jsonDecode(response.data)).data;
      } catch (_) {
        setErrorState('profile_load_failed'.tr);
        return;
      }

      if (profile == null) {
        setEmptyState();
        return;
      }

      // ─── فحص حالات الحظر والبلوك وترتيب الأولوية ───
      if (profile!.isBanned == true) {
        banReason = profile!.banReason;
        pageState = ProfilePageState.banned;
        notifyListeners();
        return;
      }

      if (profile!.isBlocked == true) {
        pageState = ProfilePageState.blocked;
        notifyListeners();
        return;
      }

      // إذا نجح الفحص ولم يكن محظوراً أو مبلكاً
      pageState = ProfilePageState.loaded;
      notifyListeners();
    } else if (response is Failure) {
      setErrorState(
        response.errorResponse.toString(),
        isOffline: response.isNoInternet,
      );
    }
  }

  /// متابعة مستخدم
  void followUser({required String userId}) async {
    if (followLoader) return;

    followLoader = true;
    notifyListeners();

    ApiStatus response = await _serviceHelper.postHelper(
      target: "/v1/users/$userId/follow",
      token: "provider",
      data: {'hi': 'hi'},
    );

    if (response is Success) {
      increaseFollowersCount();
    } else if (response is Failure) {
      ToastHelper.showErrorToast(message: response.errorResponse.toString());
    }

    followLoader = false;
    notifyListeners();
  }

  /// إلغاء متابعة مستخدم
  void unFollowUser({required String userId}) async {
    if (followLoader) return;

    followLoader = true;
    notifyListeners();

    ApiStatus response = await _serviceHelper.deleteHelper(
      target: "/v1/users/$userId/unfollow",
      token: "provider",
      data: {'hi': 'hi'},
    );

    if (response is Success) {
      decreaseFollowersCount();
    } else if (response is Failure) {
      ToastHelper.showErrorToast(message: response.errorResponse.toString());
    }

    followLoader = false;
    notifyListeners();
  }

  void increaseFollowersCount({int amount = 1}) {
    if (profile == null) return;
    profile!.followersCount += amount;
    profile!.isFollowing = true;
    notifyListeners();
  }

  void decreaseFollowersCount({int amount = 1}) {
    if (profile == null) return;
    profile!.isFollowing = false;
    if (profile!.followersCount >= amount) {
      profile!.followersCount -= amount;
    } else {
      profile!.followersCount = 0;
    }
    notifyListeners();
  }

  // لودرات خاصة بالحظر والإبلاغ مشان جودة الـ UI
  bool blockLoader = false;
  bool reportLoader = false;

  /// حظر مستخدم
  Future<bool> blockUser({
    required String userId,
    required String userName,
  }) async {
    if (blockLoader) return false;

    blockLoader = true;
    notifyListeners();

    ApiStatus response = await _serviceHelper.postHelper(
      target: "/v1/users/$userId/block",
      token: "provider",
      data: {},
    );

    if (response is Success) {
      if (targetId == userId) pageState = ProfilePageState.blocked;

      ToastHelper.showSuccessToast(
        message: 'profile_block_success'.trParams({'name': userName}),
      );
    } else if (response is Failure) {
      ToastHelper.showErrorToast(message: response.errorResponse.toString());
    }

    blockLoader = false;
    notifyListeners();
    return response is Success;
  }

  /// الإبلاغ عن مستخدم
  Future<bool> reportUser({
    required String userId,
    required String userName,
    required String reason,
    required String description,
  }) async {
    if (reportLoader) return false;

    reportLoader = true;
    notifyListeners();

    ApiStatus response = await _serviceHelper.postHelper(
      target: "/v1/users/$userId/report",
      token: "provider",
      data: {"reason": reason, "description": description},
    );

    if (response is Success) {
      ToastHelper.showSuccessToast(
        message: 'profile_report_success'.trParams({'name': userName}),
      );
    } else if (response is Failure) {
      ToastHelper.showErrorToast(message: response.errorResponse.toString());
    }

    reportLoader = false;
    notifyListeners();
    return response is Success;
  }
}
