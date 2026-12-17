import '../../../core/network/training_api.dart';
import '../domain/sports_profile.dart';

class SportsProfileRepository {
  final TrainingApi _api;
  SportsProfileRepository({TrainingApi? api}) : _api = api ?? TrainingApi();
  Future<SportsProfile> read() async => SportsProfile.fromJson(
    Map<String, dynamic>.from(
      await _api.request('GET', '/athlete/profile') as Map,
    ),
  );
  Future<SportsProfile> save(SportsProfile profile) async =>
      SportsProfile.fromJson(
        Map<String, dynamic>.from(
          await _api.request('PUT', '/athlete/profile', body: profile.toJson())
              as Map,
        ),
      );
}
