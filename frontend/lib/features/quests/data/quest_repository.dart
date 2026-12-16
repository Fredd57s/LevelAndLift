import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/network/api_config.dart';
import '../../../core/network/api_session.dart';

class QuestRepository {
  Future<String> completeQuest(
    String userId,
    String questId,
    bool isPersonalRecord,
  ) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/quests/complete');

    final response = await http
        .post(
          url,
          headers: ApiSession.headers,
          body: jsonEncode({
            'userId': userId,
            'questId': questId,
            'isPersonalRecord': isPersonalRecord,
          }),
        )
        .timeout(const Duration(seconds: 5));

    if (response.statusCode == 200) {
      return response.body;
    } else {
      throw Exception(response.body);
    }
  }
}
