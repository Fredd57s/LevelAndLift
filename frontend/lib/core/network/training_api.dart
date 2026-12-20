import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_session.dart';

String newRequestKey() =>
    '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';

class TrainingApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool resultUncertain;
  const TrainingApiException(
    this.message, {
    this.statusCode,
    this.resultUncertain = false,
  });
  bool get sessionExpired => statusCode == 401;
  @override
  String toString() => message;
}

/// Shared transport. Widgets never interpret HTTP status codes or raw responses.
class TrainingApi {
  final http.Client? client;
  TrainingApi({this.client});

  Future<dynamic> request(
    String method,
    String path, {
    Object? body,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final transport = client ?? http.Client();
    try {
      final request = http.Request(
        method,
        Uri.parse('${ApiConfig.baseUrl}$path'),
      );
      request.headers.addAll(ApiSession.headers);
      if (body != null) request.body = jsonEncode(body);
      final response = await (() async => http.Response.fromStream(
        await transport.send(request),
      ))().timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (response.body.isEmpty) return null;
        try {
          return jsonDecode(response.body);
        } on FormatException {
          return response.body;
        }
      }
      if (response.statusCode == 401) {
        throw const TrainingApiException(
          'Tu sesión venció. Vuelve a iniciar sesión.',
          statusCode: 401,
        );
      }
      var message = response.statusCode == 429
          ? 'Demasiadas solicitudes. Intenta más tarde.'
          : 'No se pudo completar la operación. Intenta de nuevo.';
      try {
        final data = jsonDecode(response.body);
        if (data is Map && data['message'] is String) {
          message = data['message'] as String;
        }
      } on FormatException {
        /* Do not expose server traces or HTML. */
      }
      throw TrainingApiException(
        message,
        statusCode: response.statusCode,
        resultUncertain: response.statusCode == 504,
      );
    } on TimeoutException {
      throw const TrainingApiException(
        'La respuesta tardó demasiado. Actualiza para comprobar si se guardó antes de reintentar.',
        resultUncertain: true,
      );
    } on http.ClientException {
      throw const TrainingApiException(
        'No hay conexión con el servidor. Comprueba la conexión y vuelve a intentar.',
        resultUncertain: true,
      );
    } finally {
      if (client == null) transport.close();
    }
  }
}
