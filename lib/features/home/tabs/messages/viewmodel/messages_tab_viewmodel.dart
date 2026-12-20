import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';

import '../../../../../core/error/result.dart';
import '../../../../../core/network/api_response.dart';
import '../../../../../core/network/service_helper.dart';
import '../../../../../core/helpers/store_helper.dart';
import '../../../../../core/utils/api_status.dart';
import '../../../../../core/network/socket_service.dart';
import '../models/conversation_model.dart';
import '../../../../../core/domain/entities/client_user.dart';
import '../../../../../core/data/models/client_user_model.dart';

enum MessagesStatus { idle, loading, loaded, error, offline }

class MessagesTabViewModel extends ChangeNotifier {
  final SocketService _socketService;
  final ServiceHelper _serviceHelper;
  final StoreHelper _storeHelper;

  MessagesTabViewModel({
    required SocketService socketService,
    required ServiceHelper serviceHelper,
    required StoreHelper storeHelper,
  }) : _socketService = socketService,
       _serviceHelper = serviceHelper,
       _storeHelper = storeHelper;

  // ─── State ────────────────────────────────────────────────────────────────────

  MessagesStatus _status = MessagesStatus.idle;
  MessagesStatus get status => _status;

  List<ConversationModel> _conversations = [];
  List<ConversationModel> get conversations =>
      _visibleConversations(_conversations);

  Future<Result<ConversationUserModel>>? _supportContactRequest;
  String? _supportContactId;

  bool isSupportContact(String? userId) =>
      userId != null && userId == _supportContactId;

  List<ConversationModel> _visibleConversations(
    List<ConversationModel> items,
  ) => items.where((item) => !isSupportContact(item.otherUser.id)).toList();

  MessageModel? visiblePreview(
    ConversationModel conversation,
    String? viewerId,
  ) {
    final message = conversation.lastMessage;
    if (viewerId == null || message == null) return message;
    final deletions = _storeHelper.readMessageDeletions(
      viewerId,
      conversation.id,
    );
    if (!deletions.containsKey(message.id)) return message;
    return deletions[message.id] == null ? null : message.asDeleted();
  }

  void messageVisibilityChanged() => notifyListeners();

  int _totalUnread = 0;
  int get totalUnread => _totalUnread;

  bool get isLoading => _status == MessagesStatus.loading;

  // A refresh asked for while one was already running (e.g. a request got
  // accepted mid-fetch). Re-run once the current fetch finishes instead of
  // silently dropping it.
  bool _refreshQueued = false;
  String? _viewerId;
  int _sessionRevision = 0;
  int _conversationRevision = 0;
  int _requestsRevision = 0;

  // ─── Message requests ─────────────────────────────────────────────────────────
  // New conversations start as "requests" and only move into [conversations]
  // once the receiver replies or taps Accept (see backend chat.service).

  List<ConversationModel> _receivedRequests = [];
  List<ConversationModel> get receivedRequests =>
      _visibleConversations(_receivedRequests);

  List<ConversationModel> _sentRequests = [];
  List<ConversationModel> get sentRequests => _sentRequests;

  /// Number of requests waiting for my answer (badge on the requests button).
  int _requestsCount = 0;
  int get requestsCount =>
      _receivedRequests.any((item) => isSupportContact(item.otherUser.id))
      ? (_requestsCount - 1).clamp(0, 9999)
      : _requestsCount;

  bool _requestsLoading = false;
  bool get requestsLoading => _requestsLoading;
  bool _requestsOffline = false;
  bool get requestsOffline => _requestsOffline;
  bool _requestsError = false;
  bool get requestsError => _requestsError;

  // Set of conversation IDs where the other user is currently typing
  final Set<String> _typingConversationIds = {};
  bool isTyping(String conversationId) =>
      _typingConversationIds.contains(conversationId);

  // The conversation currently open in ChatScreen (if any). While a
  // conversation is "active" we must not bump its unread badge when a
  // new_message socket event arrives for it, since the user is already
  // looking at it live. ChatViewModel calls setActiveConversation() when
  // it opens/loads a conversation and clears it (null) on dispose.
  String? _activeConversationId;
  void setActiveConversation(String? conversationId) {
    _activeConversationId = conversationId;
    if (conversationId != null) {
      // In case a badge was already showing for it, clear it immediately.
      clearUnread(conversationId);
    }
  }

  // Suggested clients shown in the story row
  List<ClientUser> _suggestedClients = [];
  List<ClientUser> get suggestedClients => _supportContactId == null
      ? const []
      : _suggestedClients.where((user) => !isSupportContact(user.id)).toList();
  bool _suggestedLoading = false;
  bool get suggestedLoading => _suggestedLoading;
  final Map<String, bool> _liveByUserId = {};
  int _liveStatusRevision = 0;
  int get liveStatusRevision => _liveStatusRevision;
  final Map<String, bool> _onlineByUserId = {};

  void updateLiveStatus(String userId, {required bool isLive}) {
    _liveStatusRevision++;
    if (_liveByUserId[userId] == isLive) return;
    _liveByUserId[userId] = isLive;
    notifyListeners();
  }

  bool isUserLive(String userId, {bool activeInDiscovery = false}) =>
      _liveByUserId[userId] ??
      (activeInDiscovery ||
          _suggestedClients.any((user) => user.id == userId && user.isLive));

  Set<String> liveBadgeUserIds(Set<String> discoveredLiveIds) => {
    for (final id in {
      for (final user in suggestedClients) user.id,
      for (final conversation in conversations) conversation.otherUser.id,
    })
      if (isUserLive(id, activeInDiscovery: discoveredLiveIds.contains(id))) id,
  };

  void reconcileEndedLiveBadges(Set<String> endedUserIds, int revision) {
    if (_liveStatusRevision != revision) return;
    var changed = false;
    for (final id in endedUserIds) {
      if (_liveByUserId[id] == false) continue;
      _liveByUserId[id] = false;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  bool isUserOnline(String userId, {bool? snapshot}) =>
      _onlineByUserId[userId] ??
      snapshot ??
      _suggestedClients.any((user) => user.id == userId && user.isOnline);

  void listenForPresence() {
    _socketService.onUserStatus((userId, status) {
      if (userId.isEmpty || (status != 'online' && status != 'offline')) return;
      final online = status == 'online';
      if (_onlineByUserId[userId] == online) return;
      _onlineByUserId[userId] = online;
      notifyListeners();
    });
  }

  // Socket stream subscriptions. Kept so init() can be called again without
  // stacking duplicate listeners (which would double-count unread badges).
  StreamSubscription? _newMessageSub;
  StreamSubscription? _messageDeletedSub;
  StreamSubscription? _requestAcceptedSub;
  StreamSubscription? _requestRemovedSub;

  // ─── Init / dispose ───────────────────────────────────────────────────────────

  void init({String? viewerId}) {
    _viewerId = viewerId;
    _socketService.connect();
    listenForPresence();
    _registerSocketListeners();
    fetchConversations();
    fetchRequests();
    fetchSuggestedClients();
  }

  // ─── REST ──────────────────────────────────────────────────────────────────────

  Future<Result<ConversationUserModel>> loadSupportContact() =>
      _supportContactRequest ??= _fetchSupportContact();

  Future<Result<ConversationUserModel>> _fetchSupportContact() async {
    final session = _sessionRevision;
    final result = await guardResult(() async {
      final response = await _serviceHelper.getHelper(
        target: '/v1/users/support-contact',
        token: _storeHelper.getAccessToken(),
      );
      final data = response.bodyOrThrow['data'];
      if (data is! Map<String, dynamic> ||
          (data['id']?.toString().trim() ?? '').isEmpty) {
        throw const FormatException('Missing support contact');
      }
      return ConversationUserModel.fromJson(data);
    });
    if (session == _sessionRevision) {
      if (result case Ok(:final data)) {
        _supportContactId = data.id;
        notifyListeners();
      } else {
        _supportContactRequest = null;
      }
    }
    return result;
  }

  Map<String, dynamic>? _decodeBody(dynamic response) {
    if (response is! Success) return null;
    try {
      return response.data is String
          ? jsonDecode(response.data as String) as Map<String, dynamic>
          : response.data as Map<String, dynamic>;
    } catch (e) {
      if (kDebugMode) print('MessagesTabViewModel decode error: $e');
      return null;
    }
  }

  /// Parses a paginated conversation list response. Returns null on failure
  /// so callers can keep the previous list instead of wiping it.
  ({List<ConversationModel> items, int total})? _parseConversationPage(
    dynamic response,
  ) {
    final body = _decodeBody(response);
    if (body == null || body['success'] != true) return null;
    final raw = body['data'];
    final list = (raw is List ? raw : const [])
        .whereType<Map<String, dynamic>>()
        .map(ConversationModel.fromJson)
        .toList();
    final total = (body['meta']?['total'] as num?)?.toInt() ?? list.length;
    return (items: list, total: total);
  }

  Future<void> fetchConversations({int page = 1, int limit = 30}) async {
    if (_status == MessagesStatus.loading) {
      _refreshQueued = true;
      return;
    }
    _status = MessagesStatus.loading;
    notifyListeners();

    final token = _storeHelper.getAccessToken();
    final sessionRevision = _sessionRevision;
    final conversationRevision = _conversationRevision;
    final supportFuture = loadSupportContact();

    // Fetch conversations
    final convFuture = _serviceHelper.getHelper(
      target: '/v1/chat/conversations?page=$page&limit=$limit',
      token: token,
    );

    // Fetch unread count (also carries the pending-requests count)
    final unreadFuture = _serviceHelper.getHelper(
      target: '/v1/chat/unread-count',
      token: token,
    );

    final results = await Future.wait([convFuture, unreadFuture]);
    final support = await supportFuture;
    if (sessionRevision != _sessionRevision) return;
    // A fetch started before a deletion can still contain the removed chat.
    if (conversationRevision != _conversationRevision) {
      _status = MessagesStatus.loaded;
      _refreshQueued = false;
      return fetchConversations(page: page, limit: limit);
    }

    final parsed = _parseConversationPage(results[0]);
    final needsSupportId = parsed != null && parsed.items.isNotEmpty && support.isErr;
    if (parsed != null && !needsSupportId) {
      // Keep local-only pin state across refreshes.
      final pinned = _conversations
          .where((c) => c.isPinned)
          .map((c) => c.id)
          .toSet();
      _conversations = parsed.items;
      for (final c in _conversations) {
        c.isPinned = pinned.contains(c.id);
      }
      _sortPinnedFirst();
    }

    final unreadBody = _decodeBody(results[1]);
    if (unreadBody != null) {
      _totalUnread = (unreadBody['data']?['count'] as num?)?.toInt() ?? 0;
      final reqCount = unreadBody['data']?['requestsCount'] as num?;
      if (reqCount != null) _requestsCount = reqCount.toInt();
    }

    _status = results.first.isNoInternet ||
            (needsSupportId && support.failureOrNull?.isNoInternet == true)
        ? MessagesStatus.offline
        : needsSupportId
        ? MessagesStatus.error
        : MessagesStatus.loaded;
    notifyListeners();

    if (_refreshQueued) {
      _refreshQueued = false;
      fetchConversations(page: page, limit: limit);
    }
  }

  Future<void> refresh() => fetchConversations();

  /// Loads the message requests this user received. (Requests the user
  /// SENT stay in their normal chat list — see backend getConversations.)
  Future<void> fetchRequests() async {
    if (_requestsLoading) return;
    _requestsLoading = true;
    _requestsOffline = false;
    _requestsError = false;
    notifyListeners();

    final session = _sessionRevision;
    final revision = _requestsRevision;
    final supportFuture = loadSupportContact();
    final response = await _serviceHelper.getHelper(
      target: '/v1/chat/requests?type=received&limit=50',
      token: _storeHelper.getAccessToken(),
    );
    final support = await supportFuture;
    if (session != _sessionRevision) return;
    if (revision != _requestsRevision) {
      _requestsLoading = false;
      return fetchRequests();
    }

    final received = _parseConversationPage(response);
    final needsSupportId =
        received != null && received.items.isNotEmpty && support.isErr;
    if (received != null && !needsSupportId) {
      _receivedRequests = received.items;
      _requestsCount = received.total;
    }

    _requestsOffline = response.isNoInternet ||
        (needsSupportId && support.failureOrNull?.isNoInternet == true);
    _requestsError = needsSupportId && !_requestsOffline;
    _requestsLoading = false;
    notifyListeners();
  }

  /// "Delete All" on the requests screen.
  Future<bool> removeAllRequests() async {
    final session = _sessionRevision;
    if (_receivedRequests.any((item) => isSupportContact(item.otherUser.id))) {
      final visible = receivedRequests;
      var removedAll = true;
      for (final request in visible) {
        if (session != _sessionRevision) return false;
        if (!await removeRequest(request.id)) removedAll = false;
      }
      if (session == _sessionRevision) unawaited(fetchRequests());
      return removedAll && session == _sessionRevision;
    }
    final response = await _serviceHelper.deleteHelper(
      target: '/v1/chat/requests',
      token: _storeHelper.getAccessToken(),
    );
    if (response is! Success || session != _sessionRevision) return false;
    _requestsRevision++;
    _receivedRequests = [];
    _requestsCount = 0;
    notifyListeners();
    unawaited(fetchRequests());
    return true;
  }

  /// Accept a received request: it moves into the normal conversations list.
  Future<bool> acceptRequest(String conversationId) async {
    final response = await _serviceHelper.postHelper(
      target: '/v1/chat/requests/$conversationId/accept',
      token: _storeHelper.getAccessToken(),
      data: const {},
    );
    if (response is! Success) return false;
    markRequestAccepted(conversationId);
    return true;
  }

  /// Decline a received request, or cancel one I sent. Deletes it for both.
  Future<bool> removeRequest(String conversationId) async {
    final session = _sessionRevision;
    final response = await _serviceHelper.deleteHelper(
      target: '/v1/chat/requests/$conversationId',
      token: _storeHelper.getAccessToken(),
    );
    if (response is! Success || session != _sessionRevision) return false;
    removeRequestLocally(conversationId);
    return true;
  }

  /// Local bookkeeping once a request became a normal conversation (via the
  /// API, a reply, or a socket event from the other side).
  void markRequestAccepted(String conversationId) {
    _requestsRevision++;
    final wasReceived = _receivedRequests.any((c) => c.id == conversationId);
    _receivedRequests.removeWhere((c) => c.id == conversationId);
    _sentRequests.removeWhere((c) => c.id == conversationId);
    if (wasReceived) {
      _requestsCount = (_requestsCount - 1).clamp(0, 9999);
    }
    notifyListeners();
    fetchConversations();
  }

  void removeRequestLocally(String conversationId) {
    _requestsRevision++;
    final wasReceived = _receivedRequests.any((c) => c.id == conversationId);
    _receivedRequests.removeWhere((c) => c.id == conversationId);
    _sentRequests.removeWhere((c) => c.id == conversationId);
    if (wasReceived) {
      _requestsCount = (_requestsCount - 1).clamp(0, 9999);
    }
    notifyListeners();
  }

  /// The conversation (normal or request) with [userId], if it's loaded.
  ConversationModel? conversationWith(String userId) {
    for (final list in [_conversations, _receivedRequests, _sentRequests]) {
      for (final c in list) {
        if (c.otherUser.id == userId) return c;
      }
    }
    return null;
  }

  Future<void> fetchSuggestedClients() async {
    if (_suggestedLoading) return;
    final session = _sessionRevision;
    _suggestedLoading = true;
    notifyListeners();

    final token = _storeHelper.getAccessToken();
    final response = await _serviceHelper.getHelper(
      target: '/v1/users/clients?is_online=true&limit=15',
      token: token,
    );
    if (session != _sessionRevision) return;

    if (response is Success) {
      try {
        final body = response.data is String
            ? jsonDecode(response.data as String) as Map<String, dynamic>
            : response.data as Map<String, dynamic>;

        if (body['success'] == true) {
          final raw = body['data'];
          final list = raw is List ? raw : [];
          _suggestedClients = list
              .whereType<Map<String, dynamic>>()
              .map(ClientUserModel.fromJson)
              .toList();
        }
      } catch (e) {
        if (kDebugMode) {
          print('MessagesTabViewModel.fetchSuggestedClients error: $e');
        }
      }
    }

    _suggestedLoading = false;
    notifyListeners();
  }

  void _sortPinnedFirst() {
    _conversations.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      final first = a.updatedAt ?? a.lastMessage?.createdAt;
      final second = b.updatedAt ?? b.lastMessage?.createdAt;
      final byTime = (second?.millisecondsSinceEpoch ?? 0).compareTo(
        first?.millisecondsSinceEpoch ?? 0,
      );
      return byTime == 0 ? a.id.compareTo(b.id) : byTime;
    });
  }

  void setPinned(Set<String> ids, bool pinned) {
    for (final conversation in _conversations) {
      if (ids.contains(conversation.id)) conversation.isPinned = pinned;
    }
    _sortPinnedFirst();
    notifyListeners();
  }

  bool isConversationMuted(String userId, String conversationId) =>
      _storeHelper.isConversationMuted(userId, conversationId);

  Future<void> setConversationMuted(
    String userId,
    String conversationId, {
    required bool muted,
  }) async {
    final session = _sessionRevision;
    await _storeHelper.setConversationMuted(
      userId,
      conversationId,
      muted: muted,
    );
    if (session == _sessionRevision) notifyListeners();
  }

  /// Removes only server-confirmed deletions and returns any failed IDs.
  Future<Set<String>> deleteConversations(Set<String> ids) async {
    final session = _sessionRevision;
    final token = _storeHelper.getAccessToken();
    final results = await Future.wait(
      ids.map((id) async {
        final response = await _serviceHelper.deleteHelper(
          target: '/v1/chat/conversations/$id',
          token: token,
        );
        return (id: id, deleted: response is Success);
      }),
    );
    if (session != _sessionRevision) return const {};

    removeConversationsLocally({
      for (final result in results)
        if (result.deleted) result.id,
    });
    return {
      for (final result in results)
        if (!result.deleted) result.id,
    };
  }

  void removeConversationsLocally(Set<String> ids) {
    if (ids.isEmpty) return;
    _conversationRevision++;
    var removedUnread = 0;
    for (final conversation in _conversations) {
      if (ids.contains(conversation.id)) {
        removedUnread += conversation.unreadCount;
      }
    }
    _conversations.removeWhere((conversation) => ids.contains(conversation.id));
    _totalUnread = (_totalUnread - removedUnread).clamp(0, 9999);
    notifyListeners();
  }

  // ─── Socket listeners ─────────────────────────────────────────────────────────

  void _registerSocketListeners() {
    _newMessageSub?.cancel();
    _newMessageSub = _socketService.newMessageStream.listen(_handleNewMessage);

    _messageDeletedSub?.cancel();
    _messageDeletedSub = _socketService.messageDeletedStream.listen((data) {
      final conversationId = data['conversation_id']?.toString();
      final messageId = data['message_id']?.toString();
      if (conversationId == null || messageId == null) return;
      final idx = _conversations.indexWhere((c) => c.id == conversationId);
      if (idx == -1) return;
      final conversation = _conversations[idx];
      final message = conversation.lastMessage;
      if (message == null || message.id != messageId) return;
      conversation.lastMessage = message.asDeleted();
      final viewerId = _viewerId;
      if (viewerId != null) {
        unawaited(_rememberDeletion(viewerId, conversationId, message));
      }
      notifyListeners();
    });

    _requestAcceptedSub?.cancel();
    _requestAcceptedSub = _socketService.conversationAcceptedStream.listen((
      data,
    ) {
      final id = data['conversationId']?.toString();
      if (id != null) markRequestAccepted(id);
    });

    _requestRemovedSub?.cancel();
    _requestRemovedSub = _socketService.requestRemovedStream.listen((data) {
      final id = data['conversationId']?.toString();
      if (id != null) removeRequestLocally(id);
    });

    _socketService.onTyping((userId, conversationId) {
      if (userId == _viewerId || conversationId.isEmpty) return;
      if (_typingConversationIds.add(conversationId)) notifyListeners();
    });

    _socketService.onStopTyping((userId, conversationId) {
      if (userId == _viewerId) return;
      if (_typingConversationIds.remove(conversationId)) notifyListeners();
    });
  }

  Future<void> _rememberDeletion(
    String viewerId,
    String conversationId,
    MessageModel message,
  ) async {
    try {
      await _storeHelper.rememberMessageDeletion(
        viewerId,
        conversationId,
        message.id,
        deletedMessage: message.toDeletionRecord(),
      );
    } on Exception {
      // The in-memory preview already shows the deletion notice.
    }
  }

  void _handleNewMessage(Map<String, dynamic> messageData) {
    final conversationId =
        messageData['conversation_id']?.toString() ??
        messageData['conversationId']?.toString();
    if (conversationId == null ||
        isSupportContact(messageData['sender_id']?.toString()) ||
        isSupportContact(messageData['receiver_id']?.toString())) {
      return;
    }

    // A message on a pending conversation is a message request: it belongs
    // in the requests inbox, not the normal chat list.
    if (messageData['conversation_status']?.toString() ==
        ConversationStatus.pending) {
      _handleRequestMessage(conversationId, messageData);
      return;
    }

    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx == -1) {
      fetchConversations();
      return;
    }

    final conv = _conversations[idx];
    if (isSupportContact(conv.otherUser.id)) return;

    final newMsg = MessageModel.fromJson(messageData);
    conv.lastMessage = newMsg;
    conv.updatedAt = newMsg.createdAt ?? conv.updatedAt;

    // Don't inflate the badge for a conversation the user is currently
    // looking at in ChatScreen — they're already seeing the message live,
    // so it should stay "read" instead of building up unread count that
    // never clears when they navigate back.
    final isActive = conversationId == _activeConversationId;
    if (!isActive) {
      conv.unreadCount++;
      _totalUnread++;
    }

    _sortPinnedFirst();

    notifyListeners();
  }

  void _handleRequestMessage(
    String conversationId,
    Map<String, dynamic> messageData,
  ) {
    final idx = _receivedRequests.indexWhere((c) => c.id == conversationId);
    if (idx == -1) {
      // First message of a brand-new request: bump the badge right away,
      // then load the full row (with the sender's profile) from the server.
      _requestsCount++;
      notifyListeners();
      fetchRequests();
      return;
    }

    final request = _receivedRequests[idx];
    if (isSupportContact(request.otherUser.id)) return;
    final newMsg = MessageModel.fromJson(messageData);
    request.lastMessage = newMsg;
    request.updatedAt = newMsg.createdAt ?? request.updatedAt;
    if (conversationId != _activeConversationId) request.unreadCount++;

    _receivedRequests.removeAt(idx);
    _receivedRequests.insert(0, request);
    notifyListeners();
  }

  /// Forget the signed-in user's chats (logout). Socket listeners are
  /// re-registered by init() for the next account.
  void reset() {
    _sessionRevision++;
    _supportContactRequest = null;
    _supportContactId = null;
    _viewerId = null;
    _socketService.offUserStatus();
    _newMessageSub?.cancel();
    _messageDeletedSub?.cancel();
    _requestAcceptedSub?.cancel();
    _requestRemovedSub?.cancel();
    _newMessageSub = null;
    _messageDeletedSub = null;
    _requestAcceptedSub = null;
    _requestRemovedSub = null;
    _status = MessagesStatus.idle;
    _conversations = [];
    _receivedRequests = [];
    _sentRequests = [];
    _requestsCount = 0;
    _requestsLoading = false;
    _requestsOffline = false;
    _requestsError = false;
    _totalUnread = 0;
    _refreshQueued = false;
    _typingConversationIds.clear();
    _onlineByUserId.clear();
    _activeConversationId = null;
    _suggestedClients = [];
    _liveByUserId.clear();
    _liveStatusRevision++;
    _suggestedLoading = false;
  }

  void clearUnread(String conversationId) {
    final idx = _conversations.indexWhere((c) => c.id == conversationId);
    if (idx == -1) return;

    final prev = _conversations[idx].unreadCount;
    if (prev > 0) {
      _conversations[idx].unreadCount = 0;
      _totalUnread = (_totalUnread - prev).clamp(0, 9999);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _socketService.offUserStatus();
    _newMessageSub?.cancel();
    _messageDeletedSub?.cancel();
    _requestAcceptedSub?.cancel();
    _requestRemovedSub?.cancel();
    super.dispose();
  }
}
