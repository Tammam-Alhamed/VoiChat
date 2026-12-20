import '../../../core/network/api_response.dart';
import '../../../core/network/service_helper.dart';
import '../../../core/utils/api_status.dart';

class ProfileRemoteDataSource {
  ProfileRemoteDataSource(this._serviceHelper);

  static const _earningsCacheLifetime = Duration(minutes: 1);
  static const _earningsCacheLimit = 128;

  final ServiceHelper _serviceHelper;
  final _requests = <(String, String), Future<ApiStatus>>{};
  final _earningsCache = <String, ({String amount, DateTime expiresAt})>{};
  String? _earningsCacheToken;

  void clearEarningsCache() {
    _earningsCache.clear();
    _earningsCacheToken = null;
  }

  String _syncEarningsSession() {
    final token = _serviceHelper.storeHelper.getAccessToken();
    if (_earningsCacheToken != token) {
      _earningsCache.clear();
      _earningsCacheToken = token;
    }
    return token;
  }

  String? cachedTotalEarnings(String userId) {
    _syncEarningsSession();
    final entry = _earningsCache[userId];
    if (entry == null) return null;
    if (!entry.expiresAt.isAfter(DateTime.now())) {
      _earningsCache.remove(userId);
      return null;
    }
    return entry.amount;
  }

  Future<ApiStatus> getProfile(String userId) async {
    final key = (_serviceHelper.storeHelper.getAccessToken(), userId);
    final pending = _requests[key];
    if (pending != null) return pending;

    final request = _serviceHelper.getHelper(
      target: '/v1/users/${Uri.encodeComponent(userId)}/profile',
      token: 'provide',
    );
    _requests[key] = request;
    try {
      return await request;
    } finally {
      _requests.remove(key);
    }
  }

  Future<DateTime?> getLastSeen(String userId) async {
    final token = _serviceHelper.storeHelper.getAccessToken();
    final response = await getProfile(userId);
    if (response is! Success ||
        token != _serviceHelper.storeHelper.getAccessToken()) {
      return null;
    }

    try {
      final body = response.bodyOrThrow;
      if (body is! Map || body['success'] != true) return null;

      final profile = body['data'];
      if (profile is! Map ||
          profile['is_banned'] == true ||
          profile['is_blocked'] == true) {
        return null;
      }
      final hidden = profile['hide_last_seen'];
      final lastSeen = profile['last_seen'];
      if (hidden == true || hidden == 1 || lastSeen is! String) return null;
      return DateTime.tryParse(lastSeen.trim());
    } on FormatException {
      return null;
    }
  }

  Future<bool?> getLiveStatus(String userId) async {
    final token = _serviceHelper.storeHelper.getAccessToken();
    final response = await getProfile(userId);
    if (response is! Success ||
        token != _serviceHelper.storeHelper.getAccessToken()) {
      return null;
    }

    try {
      final body = response.bodyOrThrow;
      if (body is! Map || body['success'] != true) return null;
      final profile = body['data'];
      final status = profile is Map ? profile['is_live'] : null;
      return switch (status) {
        true || 1 => true,
        false || 0 => false,
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  Future<String?> getTotalEarnings(String userId) async {
    final token = _syncEarningsSession();
    final response = await getProfile(userId);
    if (response is! Success || token != _syncEarningsSession()) {
      return null;
    }

    try {
      final body = response.bodyOrThrow;
      if (body is! Map || body['success'] != true) return null;

      final profile = body['data'];
      if (profile is! Map ||
          profile['is_banned'] == true ||
          profile['is_blocked'] == true) {
        return null;
      }

      final earnings = profile['total_earnings'];
      if (earnings is! num && earnings is! String) return null;
      final amount = earnings.toString().trim();
      if (amount.isEmpty) return null;

      _earningsCache.remove(userId);
      if (_earningsCache.length >= _earningsCacheLimit) {
        _earningsCache.remove(_earningsCache.keys.first);
      }
      _earningsCache[userId] = (
        amount: amount,
        expiresAt: DateTime.now().add(_earningsCacheLifetime),
      );
      return amount;
    } on FormatException {
      return null;
    }
  }
}
