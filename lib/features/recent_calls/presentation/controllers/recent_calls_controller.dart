import 'dart:async';

import 'package:get/get.dart';

import '../../../../app/di/injection_container.dart';
import '../../../../core/enums/page_state.dart';
import '../../../../core/error/result.dart';
import '../../../../core/helpers/store_helper.dart';
import '../../../../core/helpers/toast_helper.dart';
import '../../../../core/usecase/usecase.dart';
import '../../domain/entities/call_history.dart';
import '../../domain/usecases/delete_call_history.dart';
import '../../domain/usecases/get_call_history.dart';

/// State of the Recent Calls tab.
class RecentCallsController extends GetxController {
  static const _undoDuration = Duration(seconds: 5);
  final GetCallHistory _getCallHistory;
  final DeleteCallHistory _deleteCallHistory;

  StoreHelper get _storeHelper => sl<StoreHelper>();

  RecentCallsController({
    required GetCallHistory getCallHistory,
    required DeleteCallHistory deleteCallHistory,
  }) : _getCallHistory = getCallHistory,
       _deleteCallHistory = deleteCallHistory;

  List<CallHistory> calls = [];
  PageState pageState = PageState.loading;
  String? error;
  int _loadRevision = 0;
  int _resetRevision = 0;
  final Set<String> _pendingDeleteIds = {};
  Timer? _undoTimer;
  String? _pendingDeletionToken;

  int get undoCallCount => _undoTimer == null ? 0 : _pendingDeleteIds.length;
  bool get hasPendingDeletion => _pendingDeleteIds.isNotEmpty;
  bool get isDeleting => hasPendingDeletion && _undoTimer == null;

  List<CallHistory> get visibleCalls => !hasPendingDeletion
      ? calls
      : calls.where((call) => !_pendingDeleteIds.contains(call.id)).toList();

  /// Back to the initial loading state, silently.
  void reset() {
    _loadRevision++;
    _resetRevision++;
    _clearPendingDeletion();
    pageState = PageState.loading;
    calls = [];
    error = null;
  }

  void retry() {
    pageState = PageState.loading;
    calls = [];
    error = null;
    update();
    getRecentCall();
  }

  void setErrorState(String error, {bool isOffline = false}) {
    this.error = error;
    pageState = isOffline ? PageState.offline : PageState.error;
    update();
  }

  void setEmptyState() {
    pageState = PageState.empty;
    update();
  }

  Future<void> getRecentCall() async {
    final revision = ++_loadRevision;
    final result = await _getCallHistory(const NoParams());
    if (isClosed || revision != _loadRevision) return;

    switch (result) {
      case Ok(:final data):
        calls = data;
        if (data.isEmpty) {
          setEmptyState();
          return;
        }
        pageState = PageState.loaded;
        update();
      case Err(:final failure):
        setErrorState(failure.message, isOffline: failure.isNoInternet);
    }
  }

  void scheduleDeletion(Set<String> ids) {
    if (isDeleting || ids.isEmpty) return;
    final token = _storeHelper.getAccessToken();
    if (token == 'token') {
      ToastHelper.showErrorToast(message: 'recent_calls_delete_failed'.tr);
      return;
    }

    if (_pendingDeletionToken != token) _clearPendingDeletion();
    _pendingDeletionToken = token;
    _pendingDeleteIds.addAll(ids);
    _undoTimer?.cancel();
    _undoTimer = Timer(_undoDuration, () => unawaited(_commitDeletion(token)));
    update();
  }

  void undoDeletion() {
    if (_undoTimer == null) return;
    _clearPendingDeletion();
    update();
  }

  void _clearPendingDeletion() {
    _undoTimer?.cancel();
    _undoTimer = null;
    _pendingDeletionToken = null;
    _pendingDeleteIds.clear();
  }

  Future<void> _commitDeletion(String token) async {
    if (token != _storeHelper.getAccessToken()) {
      _clearPendingDeletion();
      update();
      return;
    }

    _undoTimer?.cancel();
    _undoTimer = null;
    final revision = _resetRevision;
    final ids = _pendingDeleteIds.toList(growable: false);
    update();
    final result = await _deleteCallHistory(ids);
    if (isClosed || revision != _resetRevision) return;
    final sameSession = token == _storeHelper.getAccessToken();
    if (result.isOk && sameSession) {
      // A refresh started before deletion completed may contain these calls.
      _loadRevision++;
      calls.removeWhere((call) => _pendingDeleteIds.contains(call.id));
      error = null;
      pageState = calls.isEmpty ? PageState.empty : PageState.loaded;
    }

    _clearPendingDeletion();
    update();
    if (result.isErr && sameSession) {
      ToastHelper.showErrorToast(message: 'recent_calls_delete_failed'.tr);
    }
  }

  @override
  void onClose() {
    _undoTimer?.cancel();
    super.onClose();
  }
}
