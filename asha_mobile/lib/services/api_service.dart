import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';

/// Shared HTTP client used by feature services to communicate with FastAPI.
class ApiService {
  ApiService({http.Client? client, this.authToken, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = (baseUrl ?? AppConstants.baseUrl).replaceFirst(
        RegExp(r'/$'),
        '',
      );

  final http.Client _client;
  final String? authToken;
  final String _baseUrl;

  Future<dynamic> get(String endpoint) async {
    final response = await _client
        .get(_uri(endpoint), headers: _headers)
        .timeout(AppConstants.requestTimeout);
    return _decodeResponse(response);
  }

  Future<dynamic> post(String endpoint, Map<String, dynamic> data) async {
    final response = await _client
        .post(_uri(endpoint), headers: _headers, body: jsonEncode(data))
        .timeout(AppConstants.requestTimeout);
    return _decodeResponse(response);
  }

  Future<dynamic> put(String endpoint, Map<String, dynamic> data) async {
    final response = await _client
        .put(_uri(endpoint), headers: _headers, body: jsonEncode(data))
        .timeout(AppConstants.requestTimeout);
    return _decodeResponse(response);
  }

  Future<dynamic> delete(String endpoint) async {
    final response = await _client
        .delete(_uri(endpoint), headers: _headers)
        .timeout(AppConstants.requestTimeout);
    return _decodeResponse(response);
  }

  /// Confirms the FastAPI backend is actually reachable (not just Wi-Fi icon on).
  Future<bool> isBackendReachable() async {
    try {
      final response = await _client
          .get(_uri(AppConstants.healthEndpoint), headers: _headers)
          .timeout(const Duration(seconds: 5));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  Uri _uri(String endpoint) {
    final normalizedEndpoint = endpoint.startsWith('/')
        ? endpoint
        : '/$endpoint';
    return Uri.parse('$_baseUrl$normalizedEndpoint');
  }

  void close() => _client.close();

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (authToken != null && authToken!.isNotEmpty)
      'Authorization': 'Bearer $authToken',
  };

  dynamic _decodeResponse(http.Response response) {
    dynamic payload;
    if (response.body.isNotEmpty) {
      try {
        payload = jsonDecode(response.body);
      } on FormatException {
        payload = null;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return payload;
    }

    final message = payload is Map<String, dynamic>
        ? payload['detail']?.toString() ?? payload['message']?.toString()
        : null;
    throw ApiException(
      message ?? 'The server could not complete this request.',
      statusCode: response.statusCode,
    );
  }
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
