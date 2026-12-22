import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../database/local_database.dart';
import '../models/sync_queue_item.dart';
import 'api_service.dart';
import 'auth_service.dart';

/// Sends existing SQLite queue snapshots to FastAPI and keeps retryable items
/// local until the server confirms each item.
class SyncService extends ChangeNotifier {
  SyncService({
    required this.authService,
    LocalDatabase? database,
    ApiService Function(String token)? apiFactory,
    Stream<List<ConnectivityResult>>? connectivityChanges,
    bool watchConnectivity = true,
  }) : _database = database ?? LocalDatabase.instance,
       _apiFactory = apiFactory ?? ((token) => ApiService(authToken: token)) {
    if (watchConnectivity) {
      _connectivitySubscription =
          (connectivityChanges ?? Connectivity().onConnectivityChanged).listen((
            results,
          ) {
            if (results.any((result) => result != ConnectivityResult.none)) {
              _requestSync();
            }
          }, onError: (_) {});
    }
  }

  static const _supportedTypes = {
    'households',
    'beneficiaries',
    'health_records',
    'visit_logs',
    'medicine_records',
  };
  static const _batchSize = 50;

  final AuthService authService;
  final LocalDatabase _database;
  final ApiService Function(String token) _apiFactory;
  final Set<Listenable> _changeSources = {};
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Timer? _scheduledSync;
  bool _isSyncing = false;
  bool _syncRequestedWhileRunning = false;
  bool _disposed = false;
  int _pendingCount = 0;
  String? _lastError;

  bool get isSyncing => _isSyncing;
  int get pendingCount => _pendingCount;
  String? get lastError => _lastError;

  /// Connects the app's existing data services to automatic queue processing.
  void setChangeSources(Iterable<Listenable> sources) {
    final nextSources = sources.toSet();
    if (setEquals(_changeSources, nextSources)) return;

    for (final source in _changeSources) {
      source.removeListener(_requestSync);
    }
    _changeSources
      ..clear()
      ..addAll(nextSources);
    for (final source in _changeSources) {
      source.addListener(_requestSync);
    }
  }

  /// Requests a debounced sync after local data changes or connectivity returns.
  void _requestSync() {
    if (_disposed) return;
    if (_isSyncing) {
      _syncRequestedWhileRunning = true;
      return;
    }

    _scheduledSync?.cancel();
    _scheduledSync = Timer(const Duration(milliseconds: 250), () {
      _scheduledSync = null;
      unawaited(syncPending());
    });
  }

  /// Sends pending and failed queue entries. Network errors leave local records
  /// and queue entries intact for a later connection or app retry.
  Future<void> syncPending() async {
    if (_disposed) return;
    if (_isSyncing) {
      _syncRequestedWhileRunning = true;
      return;
    }

    _isSyncing = true;
    _lastError = null;
    notifyListeners();
    ApiService? api;

    try {
      final items = await _database.getPendingSyncItems();
      _pendingCount = items.length;
      if (items.isEmpty) return;

      final token = await authService.getAccessToken();
      if (token == null || token.isEmpty || token == 'DEMO_OFFLINE_SESSION') {
        _lastError = 'Sign in with a server account to synchronize records.';
        return;
      }

      api = _apiFactory(token);
      if (!await api.isBackendReachable()) {
        _lastError = 'FastAPI is unavailable. Records remain queued locally.';
        return;
      }

      for (var start = 0; start < items.length; start += _batchSize) {
        final end = (start + _batchSize < items.length)
            ? start + _batchSize
            : items.length;
        await _sendBatch(api, items.sublist(start, end));
      }
    } catch (_) {
      _lastError = 'Synchronization failed. Records remain queued locally.';
      // A transport or response failure does not remove or replace queue data.
      // Increment retries only for snapshots that are still unchanged.
      final queued = await _database.getPendingSyncItems();
      for (final item in queued) {
        await _database.markSyncItemFailedIfUnchanged(
          item,
          'Synchronization request failed.',
        );
      }
    } finally {
      api?.close();
      try {
        _pendingCount = await _database.getPendingSyncCount();
      } catch (_) {
        // Keep the last known count if a transient local read fails.
      }
      _isSyncing = false;
      if (!_disposed) notifyListeners();

      if (_syncRequestedWhileRunning && !_disposed) {
        _syncRequestedWhileRunning = false;
        _requestSync();
      }
    }
  }

  Future<void> _sendBatch(ApiService api, List<SyncQueueItem> items) async {
    final eligible = items
        .where((item) => _supportedTypes.contains(item.entityType))
        .toList();
    for (final item in items.where(
      (item) => !_supportedTypes.contains(item.entityType),
    )) {
      await _database.markSyncItemFailedIfUnchanged(
        item,
        'This record type is not supported by the sync API.',
      );
    }
    if (eligible.isEmpty) return;

    try {
      final response = await api.post('/sync/push', {
        'items': eligible.map((item) {
          final payload = jsonDecode(item.payloadJson);
          if (payload is! Map<String, dynamic>) {
            throw const FormatException('Queued payload is not a JSON object.');
          }
          return {
            'queue_id': item.id,
            'entity_type': item.entityType,
            'entity_id': item.entityId,
            'operation': item.operation,
            'payload': payload,
          };
        }).toList(),
      });

      if (response is! Map<String, dynamic> || response['results'] is! List) {
        throw const FormatException(
          'Sync response did not contain item results.',
        );
      }
      final results = response['results'] as List;

      for (final item in eligible) {
        final result = results.whereType<Map<String, dynamic>>().firstWhere(
          (entry) => entry['queue_id'] == item.id,
          orElse: () => <String, dynamic>{},
        );
        final matchesSentItem =
            result['entity_type'] == item.entityType &&
            result['entity_id'] == item.entityId;

        if (matchesSentItem && result['status'] == 'synced') {
          final completed = await _database.markSyncItemCompletedIfUnchanged(
            item,
          );
          if (!completed) _syncRequestedWhileRunning = true;
        } else {
          final markedFailed = await _database.markSyncItemFailedIfUnchanged(
            item,
            'FastAPI did not confirm saving this record.',
          );
          if (!markedFailed) _syncRequestedWhileRunning = true;
          _lastError = 'Some records remain queued for retry.';
        }
      }
    } catch (_) {
      for (final item in eligible) {
        await _database.markSyncItemFailedIfUnchanged(
          item,
          'FastAPI request failed or returned an invalid response.',
        );
      }
      _lastError = 'Some records remain queued for retry.';
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _scheduledSync?.cancel();
    for (final source in _changeSources) {
      source.removeListener(_requestSync);
    }
    _changeSources.clear();
    unawaited(_connectivitySubscription?.cancel());
    super.dispose();
  }
}
