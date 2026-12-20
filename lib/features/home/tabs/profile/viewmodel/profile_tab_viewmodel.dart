import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:video_compress/video_compress.dart';

import '../../../../../core/enums/page_state.dart';
import '../../../../../core/network/service_helper.dart';
import '../../../../../core/helpers/store_helper.dart';
import '../../../../../core/utils/api_status.dart';
import '../../../../profile/data/post_model.dart';
import '../data/my_profile_model.dart';

enum PostUploadResult { added, offline, tooLarge, unsupported, failed }

class ProfileTabViewModel extends ChangeNotifier {
  final ServiceHelper _serviceHelper;
  final StoreHelper _storeHelper;

  ProfileTabViewModel({
    required ServiceHelper serviceHelper,
    required StoreHelper storeHelper,
  }) : _serviceHelper = serviceHelper,
       _storeHelper = storeHelper;

  // ── Page-level state (drives which top-level widget is shown) ──────────
  PageState pageState = PageState.loading;
  String? error;
  int _profileRequest = 0;
  int _postsRequest = 0;
  // Posts confirmed by the server that its list endpoint hasn't returned yet.
  final _unlistedPosts = <String, PostModel>{};

  // ── In-place busy flag for actions that shouldn't hide the loaded UI ───
  // (avatar update/remove, add/delete post). The screen stays on
  // PageState.loaded and just shows a small progress indicator via this flag.
  bool isBusy = false;

  MyProfileResponse? profile;

  List<PostModel> posts = [];

  bool get isLoading => pageState == PageState.loading;

  void reset() {
    _profileRequest++;
    pageState = PageState.loading;
    profile = null;
    posts = [];
    _unlistedPosts.clear();
    error = null;
  }

  void retry() {
    reset();
    notifyListeners();
    getMyProfile();
  }

  void _setErrorState(String? message, {bool isOffline = false}) {
    error = message;
    pageState = isOffline ? PageState.offline : PageState.error;
    notifyListeners();
  }

  void _setEmptyState() {
    pageState = PageState.empty;
    notifyListeners();
  }

  void getMyProfile() async {
    final request = ++_profileRequest;
    final token = _storeHelper.getAccessToken();
    pageState = PageState.loading;

    ApiStatus response = await _serviceHelper.getHelper(
      target: "/v1/users/me",
      token: "provide",
    );
    if (request != _profileRequest || token != _storeHelper.getAccessToken()) {
      return;
    }

    if (response is Success) {
      try {
        profile = MyProfileResponse.fromJson(jsonDecode(response.data));
      } catch (_) {
        _setErrorState(null);
        return;
      }
      final currentProfile = profile?.data;
      if (currentProfile == null) {
        _setEmptyState();
        return;
      }

      _unlistedPosts.removeWhere((_, post) => post.userId != currentProfile.id);
      posts = _withUnlistedPosts(currentProfile.posts);
      pageState = PageState.loaded;
      notifyListeners();
      await fetchMyPosts();
    } else if (response is Failure) {
      _setErrorState(
        response.errorResponse.toString(),
        isOffline: response.isNoInternet,
      );
    }
  }

  Future<void> fetchMyPosts() async {
    final userId = profile?.data?.id;
    if (userId == null || userId.isEmpty) return;

    final request = ++_postsRequest;
    final profileRequest = _profileRequest;
    final token = _storeHelper.getAccessToken();
    final response = await _serviceHelper.getHelper(
      target: '/v1/posts/user/$userId',
      token: token,
    );
    if (request != _postsRequest ||
        profileRequest != _profileRequest ||
        token != _storeHelper.getAccessToken()) {
      return;
    }

    if (response is Success) {
      try {
        final body = jsonDecode(response.data);

        if (body case {'success': true, 'data': List data}) {
          final listed = PostModel.listFromJson(data);
          for (final post in listed) {
            final uploaded = _unlistedPosts[post.id];
            if (uploaded != null &&
                uploaded.isVideo == post.isVideo &&
                post.mediaUrl.isNotEmpty) {
              _unlistedPosts.remove(post.id);
            }
          }
          posts = _withUnlistedPosts(listed);
          notifyListeners();
        }
      } on FormatException {
        // Keep posts already available from the profile or upload response.
      }
    }
  }

  List<PostModel> _withUnlistedPosts(List<PostModel> listed) {
    return [
      ..._unlistedPosts.values.toList().reversed,
      ...listed.where((post) => !_unlistedPosts.containsKey(post.id)),
    ];
  }

  Future<void> updateProfileImage(File imageFile) async {
    isBusy = true;
    notifyListeners();

    try {
      final multipartFile = await _serviceHelper.createMultipartFile(
        'profile_image',
        imageFile,
      );

      final response = await _serviceHelper.putMultipartHelper(
        target: '/v1/users/profile',
        files: [multipartFile],
        fields: {},
        token: _storeHelper.getAccessToken(),
      );

      if (response is Success) {
        final body = jsonDecode(response.data);
        if (body['success'] == true && body['data'] != null) {
          profile!.data = UserProfile.fromJson(body['data']);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('ProfileTabViewModel.updateProfileImage error: $e');
      }
    }

    isBusy = false;
    notifyListeners();
  }

  Future<void> removeProfileImage() async {
    isBusy = true;
    notifyListeners();

    try {
      final response = await _serviceHelper.putHelper(
        target: '/v1/users/profile',
        body: {'profile_image': ''},
        token: _storeHelper.getAccessToken(),
      );

      if (response is Success) {
        final body = jsonDecode(response.data);
        if (body['success'] == true && body['data'] != null) {
          profile!.data = UserProfile.fromJson(body['data']);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('ProfileTabViewModel.removeProfileImage error: $e');
      }
    }

    isBusy = false;
    notifyListeners();
  }

  Future<PostUploadResult?> addPost(
    File mediaFile, {
    required String mimeType,
  }) async {
    if (isBusy) return null;
    final token = _storeHelper.getAccessToken();
    final userId = profile?.data?.id;
    final isVideo = mimeType.startsWith('video/');
    isBusy = true;
    notifyListeners();

    try {
      var response = await _uploadPost(mediaFile, mimeType, token);
      if (token != _storeHelper.getAccessToken()) return null;
      if (isVideo &&
          response is Failure &&
          (response.code == HttpStatus.requestEntityTooLarge ||
              response.code == HttpStatus.unsupportedMediaType)) {
        final compressed = await _compressPostVideo(mediaFile);
        if (token != _storeHelper.getAccessToken()) return null;
        if (compressed != null) {
          response = await _uploadPost(compressed, 'video/mp4', token);
          if (token != _storeHelper.getAccessToken()) return null;
        }
      }

      if (response is Success) {
        final payload = response.data as String;
        final body = payload.trim().isEmpty ? null : jsonDecode(payload);
        if (body is Map && body['success'] == false) {
          return PostUploadResult.failed;
        }
        if (userId != null && userId == profile?.data?.id) {
          _includeCreatedPost(body, userId: userId, mimeType: mimeType);
        }
        await fetchMyPosts();
        return token == _storeHelper.getAccessToken()
            ? PostUploadResult.added
            : null;
      }
      return switch (response) {
        _ when response.isNoInternet => PostUploadResult.offline,
        Failure(code: HttpStatus.requestEntityTooLarge) =>
          PostUploadResult.tooLarge,
        Failure(code: HttpStatus.unsupportedMediaType) =>
          PostUploadResult.unsupported,
        _ => PostUploadResult.failed,
      };
    } on Exception {
      return PostUploadResult.failed;
    } finally {
      isBusy = false;
      notifyListeners();
    }
  }

  void _includeCreatedPost(
    Object? body, {
    required String userId,
    required String mimeType,
  }) {
    if (body case {'data': Map<String, dynamic> data}) {
      final post = PostModel.fromJson(
        {
          ...data,
          'user_id': data['user_id'] ?? userId,
          if (mimeType.startsWith('video/')) 'media_type': mimeType,
        },
        fallbackMediaType: mimeType,
      );
      if (post.id.isEmpty || post.mediaUrl.isEmpty || post.userId != userId) {
        return;
      }
      _unlistedPosts[post.id] = post;
      posts = [post, ...posts.where((existing) => existing.id != post.id)];
      notifyListeners();
    }
  }

  Future<ApiStatus> _uploadPost(
    File file,
    String mimeType,
    String token,
  ) async {
    final multipartFile = await _serviceHelper.createMultipartFile(
      'media',
      file,
      mimeType: mimeType,
    );
    if (token != _storeHelper.getAccessToken()) {
      return Failure(code: HttpStatus.unauthorized, errorResponse: '');
    }
    return _serviceHelper.postMultipartHelper(
      target: '/v1/posts',
      files: [multipartFile],
      token: token,
    );
  }

  Future<File?> _compressPostVideo(File file) async {
    if (VideoCompress.isCompressing) return null;
    try {
      final compressed = await VideoCompress.compressVideo(
        file.path,
        quality: VideoQuality.MediumQuality,
        deleteOrigin: false,
        includeAudio: true,
      );
      return compressed?.file;
    } on Exception {
      return null;
    }
  }

  Future<void> deletePost(String postId) async {
    isBusy = true;
    notifyListeners();

    try {
      final response = await _serviceHelper.deleteHelper(
        target: '/v1/posts/$postId',
        token: _storeHelper.getAccessToken(),
      );

      if (response is Success) {
        _unlistedPosts.remove(postId);
        posts = posts.where((post) => post.id != postId).toList();
        await fetchMyPosts();
      }
    } catch (e) {
      if (kDebugMode) print('ProfileTabViewModel.deletePost error: $e');
    }

    isBusy = false;
    notifyListeners();
  }
}
