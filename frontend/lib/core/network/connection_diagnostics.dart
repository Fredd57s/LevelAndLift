import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

Future<void> checkBackendConnection() async {
  final uri = Uri.parse('${ApiConfig.baseUrl}/player/stats');
  debugPrint('[LevelLift] Servidor configurado: ${uri.origin}');
  try {
    final response = await http.get(uri).timeout(const Duration(seconds: 5));
    debugPrint(
      '[LevelLift] Conexion desde la app: HTTP ${response.statusCode} (401 sin sesion es esperado)',
    );
  } catch (error) {
    debugPrint(
      '[LevelLift] Fallo de conexion desde la app a ${uri.origin}: $error',
    );
  }
}
