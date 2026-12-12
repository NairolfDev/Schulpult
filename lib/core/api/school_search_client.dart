import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:units/core/models/school_profile.dart';

import 'http_client_factory.dart'
    if (dart.library.js_interop) 'http_client_factory_web.dart';

/// Thrown when the query matches too many schools (WebUntis error -6003).
class SchoolSearchTooManyResults implements Exception {
  const SchoolSearchTooManyResults();
}

/// Thrown when the school search cannot be reached.
class SchoolSearchUnavailable implements Exception {
  const SchoolSearchUnavailable(this.message);

  final String message;

  @override
  String toString() => 'SchoolSearchUnavailable: $message';
}

/// Public WebUntis school search (the same service the official apps use).
class SchoolSearchClient {
  SchoolSearchClient({
    http.Client? httpClient,
    String? endpoint,
    this.timeout = const Duration(seconds: 15),
  })  : endpoint = endpoint ??
            // No CORS on the search either: the web app goes through its proxy.
            (kIsWeb
                ? '${Uri.base.origin}/untis/mobile.webuntis.com/ms/schoolquery2'
                : 'https://mobile.webuntis.com/ms/schoolquery2'),
        _httpClient = httpClient ?? createHttpClient(withCredentials: false);

  final http.Client _httpClient;
  final String endpoint;
  final Duration timeout;
  int _counter = 0;

  /// Searches schools by name, city or login name. Queries shorter than three
  /// characters return an empty list.
  Future<List<SchoolSearchResult>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 3) return const [];

    http.Response response;
    try {
      response = await _httpClient
          .post(
            Uri.parse(endpoint),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'id': 'units-${++_counter}',
              'method': 'searchSchool',
              'params': [
                {'search': trimmed},
              ],
              'jsonrpc': '2.0',
            }),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const SchoolSearchUnavailable('timeout');
    } on http.ClientException catch (e) {
      throw SchoolSearchUnavailable(e.message);
    }

    if (response.statusCode >= 400) {
      throw SchoolSearchUnavailable('HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map) return const [];
    final error = decoded['error'];
    if (error is Map) {
      final code = error['code'];
      if (code == -6003) throw const SchoolSearchTooManyResults();
      throw SchoolSearchUnavailable(error['message']?.toString() ?? 'error');
    }
    final result = decoded['result'];
    final schools = result is Map ? result['schools'] : null;
    if (schools is! List) return const [];
    return schools
        .whereType<Map>()
        .map((e) => SchoolSearchResult.fromJson(Map<String, dynamic>.from(e)))
        .where((s) => s.loginName.isNotEmpty && s.server.isNotEmpty)
        .toList(growable: false);
  }

  void close() => _httpClient.close();
}
