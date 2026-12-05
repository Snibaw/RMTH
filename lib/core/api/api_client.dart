import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'api_exception.dart';

class ApiResponse {
  const ApiResponse(this.json);

  final Map<String, dynamic> json;

  String? get userMessage {
    final message = json['user_message'];
    return message is String && message.trim().isNotEmpty ? message.trim() : null;
  }
}

/// Client HTTP de l'API RMTH.
/// Toutes les réponses suivent l'enveloppe `{success, message, user_message, ...}`.
class ApiClient {
  ApiClient({Dio? dio, this.onNetworkError})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 10),
                sendTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
                responseType: ResponseType.plain,
                validateStatus: (_) => true,
                headers: const {'Accept': 'application/json'},
              ),
            );

  static const baseUrl = 'https://rmth.alexpedia.fr/api/';

  final Dio _dio;
  final VoidCallback? onNetworkError;

  Future<ApiResponse> get(String path, {Map<String, dynamic>? body, bool silent = false}) =>
      send('GET', path, body: body, silent: silent);

  Future<ApiResponse> post(String path, {Map<String, dynamic>? body, bool silent = false}) =>
      send('POST', path, body: body, silent: silent);

  Future<ApiResponse> delete(String path, {Map<String, dynamic>? body}) => send('DELETE', path, body: body);

  /// [silent] : ne pas signaler l'échec réseau (l'appelant a une copie locale à proposer).
  Future<ApiResponse> send(String method, String path, {Map<String, dynamic>? body, bool silent = false}) async {
    final Response<String> response;
    try {
      response = await _dio.request<String>(
        path,
        data: body == null ? null : jsonEncode(body),
        options: Options(
          method: method,
          contentType: body == null ? null : Headers.jsonContentType,
        ),
      );
    } on DioException catch (e) {
      debugPrint('API $method $path -> ${e.type}: ${e.message}');
      if (_isNetworkFailure(e)) {
        if (!silent) onNetworkError?.call();
        throw const ApiException.network();
      }
      throw ApiException.server(e.message);
    }

    final raw = response.data ?? '';
    final Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('not an object');
      json = Map<String, dynamic>.from(decoded);
    } on FormatException {
      debugPrint('API $method $path -> ${response.statusCode}, unreadable body: $raw');
      throw ApiException.server('HTTP ${response.statusCode}');
    }

    if (json['success'] == false) {
      debugPrint('API $method $path rejected: ${json['message']}');
      throw ApiException.rejected(
        userMessage: json['user_message']?.toString(),
        details: json['message']?.toString(),
      );
    }
    return ApiResponse(json);
  }

  bool _isNetworkFailure(DioException e) => switch (e.type) {
        DioExceptionType.connectionError ||
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.unknown =>
          true,
        _ => false,
      };
}
