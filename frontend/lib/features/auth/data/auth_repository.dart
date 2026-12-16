import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/api_config.dart';
import '../../../core/network/api_session.dart';
import '../domain/user_entity.dart';

class AuthRepository {
  Future<UserEntity> login(
    String username,
    String password, {
    bool register = false,
  }) async {
    ApiSession.clear();
    final response = await http
        .post(
          Uri.parse(
            '${ApiConfig.baseUrl}/auth/${register ? 'register' : 'login'}',
          ),
          headers: ApiSession.headers,
          body: jsonEncode({'username': username, 'password': password}),
        )
        .timeout(const Duration(seconds: 20));
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(data['message'] ?? 'No se pudo iniciar la sesión');
    }
    ApiSession.token = data['token'] as String;
    return UserEntity.fromJson(data);
  }

  Future<void> logout() async {
    try {
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/auth/logout'),
            headers: ApiSession.headers,
          )
          .timeout(const Duration(seconds: 10));
    } finally {
      ApiSession.clear();
    }
  }
}
