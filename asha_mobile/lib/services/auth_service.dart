import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/constants.dart';
import '../database/local_database.dart';
import '../models/user_model.dart';
import 'api_service.dart';

/// Handles FastAPI authentication, a clearly limited offline demo login, and
/// secure restoration of a previously authenticated session.
class AuthService {
  static const String _demoMobileNumber = '9876543210';
  static const String _demoAshaId = 'ASHA-001';
  static const String _demoPassword = 'ASHA@123';
  static const String _demoSessionToken = 'DEMO_OFFLINE_SESSION';

  AuthService({
    ApiService? api,
    FlutterSecureStorage? secureStorage,
    LocalDatabase? database,
  })  : _api = api ?? ApiService(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _database = database ?? LocalDatabase.instance;

  final ApiService _api;
  final FlutterSecureStorage _secureStorage;
  final LocalDatabase _database;

  Future<UserModel> login({
    required String identifier,
    required String password,
  }) async {
    final normalizedIdentifier = identifier.trim();
    if (password == _demoPassword &&
        (normalizedIdentifier == _demoMobileNumber ||
            normalizedIdentifier == _demoAshaId)) {
      return _loginDemo();
    }

    try {
      final response = await _api.post(AppConstants.loginEndpoint, {
        'identifier': normalizedIdentifier,
        'password': password,
      });

      if (response is! Map<String, dynamic> ||
          response['access_token'] is! String ||
          response['user'] is! Map<String, dynamic>) {
        throw const AuthException(
          'The sign-in response from the server was not in the expected format.',
        );
      }

      final token = response['access_token'] as String;
      if (token.isEmpty) {
        throw const AuthException('The server returned an empty sign-in token.');
      }

      final user = UserModel.fromJson(response['user'] as Map<String, dynamic>);

      // Store token and session user in encrypted platform storage.
      await _secureStorage.write(key: AppConstants.accessTokenKey, value: token);
      await _secureStorage.write(
        key: AppConstants.sessionUserKey,
        value: jsonEncode(user.toJson()),
      );

      // Also cache user profile inside SQLite for offline reference.
      try {
        await _database.insertRecord(AppConstants.tableUsers, user.toMap());
      } catch (_) {
        // Session restoration still works via secure storage even if local DB
        // write encounters an unexpected issue.
      }

      return user;
    } on ApiException catch (error) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        throw const AuthException(
          'Those sign-in details were not accepted. Check your ASHA ID or mobile number and password.',
        );
      }
      throw AuthException(error.message);
    } on TimeoutException {
      throw const AuthException(
        'The server took too long to respond. Check your connection and try again.',
      );
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Could not reach the ASHA Connect server. Check your connection and try again.',
      );
    }
  }

  /// Creates a local-only demo session. This account is not production
  /// authentication and does not contact FastAPI or MongoDB.
  Future<UserModel> _loginDemo() async {
    final user = UserModel(
      id: 'demo-asha-worker',
      fullName: 'Demo ASHA Worker',
      phoneNumber: _demoMobileNumber,
      role: 'demo_asha_worker',
      ashaId: _demoAshaId,
    );

    await _secureStorage.write(
      key: AppConstants.accessTokenKey,
      value: _demoSessionToken,
    );
    await _secureStorage.write(
      key: AppConstants.sessionUserKey,
      value: jsonEncode(user.toJson()),
    );
    try {
      await _database.insertRecord(AppConstants.tableUsers, user.toMap());
    } catch (_) {
      // Keep the secure demo session available if local profile caching fails.
    }
    return user;
  }

  /// Restores an already authenticated session so the worker can keep working
  /// offline. Returns `null` if no valid session exists on this device.
  Future<UserModel?> restoreOfflineSession() async {
    try {
      final token = await _secureStorage.read(key: AppConstants.accessTokenKey);
      final userJson =
          await _secureStorage.read(key: AppConstants.sessionUserKey);

      if (token == null || token.isEmpty || userJson == null || userJson.isEmpty) {
        return null;
      }

      final decoded = jsonDecode(userJson);
      if (decoded is! Map<String, dynamic>) return null;
      return UserModel.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  Future<String?> getAccessToken() {
    return _secureStorage.read(key: AppConstants.accessTokenKey);
  }

  Future<void> logout() async {
    await _secureStorage.delete(key: AppConstants.accessTokenKey);
    await _secureStorage.delete(key: AppConstants.sessionUserKey);
  }
}

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}
