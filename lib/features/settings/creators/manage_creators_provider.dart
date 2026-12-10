import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/enums/page_state.dart';
import 'package:shoeebapk/core/network/api_response.dart';
import 'package:shoeebapk/core/network/service_helper.dart';
import 'package:shoeebapk/core/utils/api_status.dart';

import 'creator_model.dart';

class ManageCreatorsProvider extends ChangeNotifier {
  final ServiceHelper _serviceHelper;

  List<CreatorModel> _allCreators = [];
  List<CreatorModel> filteredCreators = [];

  PageState pageState = PageState.loading;
  String? error;
  String _searchQuery = '';
  bool _isFetching = false;

  ManageCreatorsProvider({required ServiceHelper serviceHelper})
    : _serviceHelper = serviceHelper;

  String get searchQuery => _searchQuery;

  /// Modifies local list state matching query instantly
  void searchCreatorsLocally(String query) {
    _searchQuery = query;
    _applySearch();
    if (pageState == PageState.loaded || pageState == PageState.empty) {
      pageState = filteredCreators.isEmpty ? PageState.empty : PageState.loaded;
    }
    notifyListeners();
  }

  void _applySearch() {
    final lowercaseQuery = _searchQuery.trim().toLowerCase();
    if (lowercaseQuery.isEmpty) {
      filteredCreators = List.from(_allCreators);
    } else {
      filteredCreators = _allCreators.where((creator) {
        return creator.name.toLowerCase().contains(lowercaseQuery) ||
            creator.profileId.toLowerCase().contains(lowercaseQuery) ||
            creator.id.toLowerCase().contains(lowercaseQuery);
      }).toList();
    }
  }

  Future<void> fetchCreators() async {
    if (_isFetching) return;
    _isFetching = true;
    pageState = PageState.loading;
    error = null;
    notifyListeners();

    try {
      final response = await _serviceHelper.getHelper(
        target: '/v1/users/creators?page=1&limit=50',
        token: 'provide',
      );
      if (response is Failure) {
        _setErrorState(
          response.errorResponse?.toString(),
          isOffline: response.isNoInternet,
        );
        return;
      }

      final body = response.bodyOrThrow;
      if (body is! Map<String, dynamic>) {
        throw const FormatException('Invalid creators response');
      }
      if (body['success'] == false) {
        final message = body['message'];
        _setErrorState(message is String ? message : null);
        return;
      }

      final data = body['data'];
      final rows = data is Map ? data['data'] : data;
      if (rows is! List) {
        throw const FormatException('Invalid creators list');
      }

      _allCreators = rows.map((row) {
        if (row is! Map<String, dynamic>) {
          throw const FormatException('Invalid creator entry');
        }
        return CreatorModel.fromJson(row);
      }).toList();
      _applySearch();
      pageState = filteredCreators.isEmpty ? PageState.empty : PageState.loaded;
    } on FormatException {
      _setErrorState('manage_creators_invalid_response'.tr);
    } finally {
      _isFetching = false;
      notifyListeners();
    }
  }

  void _setErrorState(String? message, {bool isOffline = false}) {
    error = message == null || message.trim().isEmpty ? null : message;
    pageState = isOffline ? PageState.offline : PageState.error;
  }
}
