import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/api_config.dart';
import '../../../core/network/api_session.dart';

import '../domain/player_stats.dart';

class PlayerRepository {
  Future<PlayerStats> recover(String userId) async {
    final r = await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/player/recover'),
          headers: ApiSession.headers,
        )
        .timeout(const Duration(seconds: 10));
    final data = jsonDecode(r.body) as Map<String, dynamic>;
    if (r.statusCode != 200) {
      throw Exception(
        data['message'] ?? 'No se pudo registrar la recuperación',
      );
    }
    return PlayerStats.fromJson(userId, data);
  }

  Future<PlayerStats> getStats(String userId) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/player/stats')
        .replace(queryParameters: {'userId': userId});

    final response = await http
        .get(uri, headers: ApiSession.headers)
        .timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      throw Exception('No se pudieron cargar las estadísticas');
    }

    return PlayerStats.fromJson(
      userId,
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }
}
